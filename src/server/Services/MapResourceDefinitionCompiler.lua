--!strict
-- AFTERLIFE | MapResourceDefinitionCompiler
-- Converts explicitly authored ResourceSpawns instances into ResourceService's
-- exact server input tuple. It never generates map parts, item yields or IDs.

local GameplayCatalog = require(script.Parent:WaitForChild("GameplayCatalog"))
local MapCatalog = require(script.Parent:WaitForChild("MapCatalog"))

local Compiler = {}

local MAX_NODE_ID_LENGTH = 80
local MAX_NODE_QUANTITY = 1000000

local function validString(value: any, maximumLength: number): boolean
	return typeof(value) == "string" and #value > 0 and #value <= maximumLength
end

local function isFinite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function isPositiveInteger(value: any): boolean
	return isFinite(value) and value > 0 and value % 1 == 0
end

local function isInstanceOf(value: any, className: string): boolean
	if typeof(value) == "Instance" then return value:IsA(className) end
	-- Lune's fake Instances are tables with an IsA method; accepting this shape
	-- is confined to server-authored map contexts, never client request payloads.
	if typeof(value) == "table" and typeof(value.IsA) == "function" then
		local ok, result = pcall(value.IsA, value, className)
		return ok and result == true
	end
	return false
end

local function isDescendantOf(value: any, ancestor: any): boolean
	if typeof(value) ~= "table" and typeof(value) ~= "Instance" then return false end
	if typeof(value.IsDescendantOf) == "function" then
		local ok, result = pcall(value.IsDescendantOf, value, ancestor)
		if ok then return result == true end
	end
	local current = value.Parent
	local visited = {}
	while current ~= nil and not visited[current] do
		if current == ancestor then return true end
		visited[current] = true
		current = current.Parent
	end
	return false
end

local function parseResources(manifest: any)
	if typeof(manifest.Resources) ~= "table" or #manifest.Resources == 0 then
		return nil, "ResourceManifestMissing"
	end
	local regions = {}
	if typeof(manifest.Regions) ~= "table" then return nil, "MapRegionsMissing" end
	for _, regionId in ipairs(manifest.Regions) do
		if not validString(regionId, 80) or regions[regionId] then
			return nil, "InvalidOrDuplicateMapRegion"
		end
		regions[regionId] = true
	end

	local byResourceId = {}
	for _, resource in ipairs(manifest.Resources) do
		if typeof(resource) ~= "table"
			or not validString(resource.ResourceId, 80)
			or not validString(resource.RegionId, 80)
			or regions[resource.RegionId] ~= true
			or typeof(resource.ItemIds) ~= "table"
			or #resource.ItemIds == 0
			or byResourceId[resource.ResourceId] ~= nil then
			return nil, "InvalidOrDuplicateResourceManifestEntry"
		end
		local itemIds = {}
		for _, authoredId in ipairs(resource.ItemIds) do
			local canonicalId, reason = GameplayCatalog.NormalizeItemId(authoredId)
			if canonicalId == nil then return nil, reason end
			if itemIds[canonicalId] then return nil, "DuplicateResourceManifestItem" end
			local candidate = GameplayCatalog.GetItemCandidate(canonicalId)
			if candidate == nil or candidate.AllowedMaps[manifest.MapId] ~= true then
				return nil, "ResourceItemNotAllowedOnMap:" .. canonicalId
			end
			itemIds[canonicalId] = true
		end
		byResourceId[resource.ResourceId] = {
			RegionId = resource.RegionId,
			ItemIds = itemIds,
		}
	end
	return byResourceId, nil
end

local function validateRuntimeGate(mapContext: any, manifest: any, versionBundle: any)
	if GameplayCatalog.RuntimeReady ~= true
		or GameplayCatalog.Status ~= "Approved"
		or GameplayCatalog.NumericTuningApproved ~= true then
		return false, "GameplayCatalogNotApproved"
	end
	if manifest.ManifestStatus ~= "Approved" or manifest.RuntimeReady ~= true
		or manifest.NumericTuningApproved ~= true then
		return false, "MapManifestNotProductionReady"
	end
	if typeof(versionBundle) ~= "table"
		or versionBundle.MapVersion ~= mapContext.MapVersion
		or versionBundle.ItemCatalogVersion ~= GameplayCatalog.Version
		or not validString(versionBundle.ResourceNodeSetVersion, 64)
		or versionBundle.ResourceNodeSetVersion == "TBD"
		or MapCatalog.IsVersionBundleReady(manifest.MapId) ~= true then
		return false, "MapVersionBundleNotProductionReady"
	end
	return true, nil
end

function Compiler.Compile(mapContext: any, manifest: any, options: any?)
	local purpose = if typeof(options) == "table" then options.Purpose else "Authoring"
	if purpose ~= "Authoring" and purpose ~= "Runtime" then
		return nil, "InvalidCompilePurpose"
	end
	if typeof(mapContext) ~= "table"
		or not validString(mapContext.MapId, 64)
		or not validString(mapContext.MapVersion, 64)
		or not isInstanceOf(mapContext.Model, "Model")
		or not isInstanceOf(mapContext.ResourceSpawns, "Folder")
		or not isDescendantOf(mapContext.ResourceSpawns, mapContext.Model)
		or typeof(manifest) ~= "table"
		or manifest.MapId ~= mapContext.MapId
		or manifest.MapVersion ~= mapContext.MapVersion then
		return nil, "InvalidMapResourceCompileContext"
	end
	if MapCatalog.IsKnown(mapContext.MapId) ~= true then return nil, "UnknownMap" end

	local versionBundle = mapContext.VersionBundle
	if purpose == "Runtime" then
		local ready, reason = validateRuntimeGate(mapContext, manifest, versionBundle)
		if not ready then return nil, reason end
	end

	local resourceRegistry, registryReason = parseResources(manifest)
	if resourceRegistry == nil then return nil, registryReason end

	local expectedNodeIds = {}
	if typeof(manifest.ResourceNodeIds) ~= "table" or #manifest.ResourceNodeIds == 0 then
		return nil, "ResourceNodeManifestMissing"
	end
	for _, expectedNodeId in ipairs(manifest.ResourceNodeIds) do
		if not validString(expectedNodeId, MAX_NODE_ID_LENGTH) or expectedNodeIds[expectedNodeId] then
			return nil, "InvalidOrDuplicateResourceNodeId"
		end
		expectedNodeIds[expectedNodeId] = true
	end

	local definitions = {}
	local seenNodeIds = {}
	local count = 0
	for _, instance in ipairs(mapContext.ResourceSpawns:GetDescendants()) do
		if instance:IsA("BasePart") then
			count += 1
			if not instance.Anchored then return nil, "ResourceNodeMustBeAnchored" end
			local nodeId = instance:GetAttribute("NodeInstanceId")
			local resourceId = instance:GetAttribute("ResourceId")
			local authoredItemId = instance:GetAttribute("ItemId")
			local quantity = instance:GetAttribute("Quantity")
			local definitionVersion = instance:GetAttribute("DefinitionVersion")
			local enabled = instance:GetAttribute("Enabled")
			local requiredTool = instance:GetAttribute("RequiredTool")
			local respawnPolicy = instance:GetAttribute("RespawnPolicy")
			local respawnDelay = instance:GetAttribute("RespawnDelaySeconds")

			if not validString(nodeId, MAX_NODE_ID_LENGTH)
				or not validString(resourceId, 80)
				or not isPositiveInteger(quantity)
				or quantity > MAX_NODE_QUANTITY then
				return nil, "InvalidAuthoredResourceNodeAttributes"
			end
			if expectedNodeIds[nodeId] ~= true then return nil, "ResourceNodeIdNotInManifest:" .. nodeId end
			if seenNodeIds[nodeId] then return nil, "DuplicateNodeInstanceId:" .. nodeId end
			seenNodeIds[nodeId] = true

			local resource = resourceRegistry[resourceId]
			if resource == nil then return nil, "ResourceIdNotInManifest:" .. resourceId end
			local nodeRegionId = instance:GetAttribute("RegionId")
			if nodeRegionId ~= resource.RegionId then return nil, "ResourceNodeRegionMismatch:" .. nodeId end
			local itemId, itemReason = GameplayCatalog.NormalizeItemId(authoredItemId)
			if itemId == nil then return nil, itemReason end
			if resource.ItemIds[itemId] ~= true then
				return nil, "ItemNotAllowedForResource:" .. resourceId .. ":" .. itemId
			end
			if enabled ~= nil and typeof(enabled) ~= "boolean" then
				return nil, "InvalidResourceEnabledAttribute"
			end
			if respawnPolicy ~= nil and respawnPolicy ~= "Never" then
				return nil, "UnsupportedResourceRespawnPolicy"
			end
			if respawnDelay ~= nil then
				if not isFinite(respawnDelay) or respawnDelay <= 0 then
					return nil, "InvalidResourceRespawnDelay"
				end
				return nil, "RespawnDelayRequiresImplementedPolicy"
			end
			if requiredTool ~= nil then
				local canonicalTool, toolReason = GameplayCatalog.NormalizeItemId(requiredTool)
				if canonicalTool == nil then return nil, toolReason end
				local toolCandidate = GameplayCatalog.GetItemCandidate(canonicalTool)
				if toolCandidate.AllowedMaps[mapContext.MapId] ~= true then
					return nil, "RequiredToolNotAllowedOnMap:" .. canonicalTool
				end
				requiredTool = canonicalTool
			end

			if definitionVersion ~= nil and not validString(definitionVersion, 64) then
				return nil, "InvalidResourceDefinitionVersion"
			end
			local expectedNodeVersion = if typeof(versionBundle) == "table"
				then versionBundle.ResourceNodeSetVersion else nil
			if purpose == "Runtime" and definitionVersion ~= expectedNodeVersion then
				return nil, "ResourceNodeVersionMismatch"
			end

			table.insert(definitions, {
				NodeInstanceId = nodeId,
				ItemId = itemId,
				Quantity = quantity,
				Instance = instance,
				RequiredTool = requiredTool,
				RespawnPolicy = "Never",
				Enabled = if enabled == nil then true else enabled,
				DefinitionVersion = if definitionVersion ~= nil then definitionVersion
					elseif purpose == "Runtime" then expectedNodeVersion else "AUTHORING_ONLY",
				RegionId = resource.RegionId,
				ResourceId = resourceId,
			})
		end
	end

	if count == 0 then return nil, "NoAuthoredResourceNodeParts" end
	if purpose == "Runtime" and count ~= #manifest.ResourceNodeIds then
		return nil, "ResourceNodeSetIncomplete"
	end
	table.sort(definitions, function(a, b) return a.NodeInstanceId < b.NodeInstanceId end)
	return {
		MapId = mapContext.MapId,
		MapVersion = mapContext.MapVersion,
		ItemCatalogVersion = if typeof(versionBundle) == "table"
			then versionBundle.ItemCatalogVersion else nil,
		ResourceNodeSetVersion = if typeof(versionBundle) == "table"
			then versionBundle.ResourceNodeSetVersion else "AUTHORING_ONLY",
		Purpose = purpose,
		RuntimeReady = purpose == "Runtime",
		NodeCount = #definitions,
		Definitions = definitions,
	}, nil
end

return table.freeze(Compiler)
