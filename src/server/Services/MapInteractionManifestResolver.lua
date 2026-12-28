--!strict
-- AFTERLIFE | MapInteractionManifestResolver
-- Resolves server-authored stable interaction IDs to world instances.
-- It never resolves by descendant name and never accepts client-supplied instances.

local Resolver = {}

local ALLOWED_INTENTS = table.freeze({
	Objective = true,
	Resource = true,
	Craft = true,
	CraftBegin = true,
	CraftCommit = true,
	ShelterPlace = true,
	ShelterCommit = true,
	ShelterRepair = true,
})

local ALLOWED_ROLES = table.freeze({ Survivor = true, Threat = true })
local ALLOWED_PHASES = table.freeze({
	Preparation = true,
	Active = true,
	Escalation = true,
	FinalObjective = true,
})

local function validToken(value: any, maximum: number): boolean
	return typeof(value) == "string" and #value > 0 and #value <= maximum
		and string.match(value, "^[%w_%-:%.]+$") ~= nil
end

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function positive(value: any): boolean
	return finite(value) and value > 0
end

local function positiveInteger(value: any): boolean
	return positive(value) and value % 1 == 0
end

local function copyMap(source: any, allowed: {[string]: boolean}, label: string)
	if typeof(source) ~= "table" then return nil, "Invalid" .. label end
	local result = {}
	local count = 0
	for key, value in pairs(source) do
		local token = key
		if typeof(key) == "number" then token = value end
		if typeof(token) ~= "string" or allowed[token] ~= true then
			return nil, "Invalid" .. label
		end
		if result[token] then return nil, "Duplicate" .. label end
		if typeof(key) == "string" and value ~= true then return nil, "Invalid" .. label end
		result[token] = true
		count += 1
	end
	if count == 0 then return nil, "Empty" .. label end
	return result, nil
end

local function indexStableMarkers(model: Model)
	local index = {}
	for _, descendant in ipairs(model:GetDescendants()) do
		local stableId = descendant:GetAttribute("MarkerId")
		if stableId ~= nil then
			if not validToken(stableId, 128) then return nil, "InvalidMarkerIdAttribute" end
			if index[stableId] ~= nil then return nil, "DuplicateMarkerId:" .. stableId end
			index[stableId] = descendant
		end
	end
	return index, nil
end

local function indexResourceNodes(folder: any)
	if typeof(folder) ~= "Instance" or not folder:IsA("Folder") then
		return nil, "ResourceSpawnsUnavailable"
	end
	local index = {}
	for _, descendant in ipairs(folder:GetDescendants()) do
		if descendant:IsA("BasePart") then
			local nodeId = descendant:GetAttribute("NodeInstanceId")
			if nodeId ~= nil then
				if not validToken(nodeId, 80) then return nil, "InvalidResourceNodeId" end
				if index[nodeId] ~= nil then return nil, "DuplicateResourceNodeId:" .. nodeId end
				index[nodeId] = descendant
			end
		end
	end
	return index, nil
end

local function indexShelterZones(folder: any, expectedZones: any)
	if typeof(folder) ~= "Instance" or not folder:IsA("Folder") or typeof(expectedZones) ~= "table" or #expectedZones == 0 then
		return nil, "ShelterZonesUnavailable"
	end
	local expected, index = {}, {}
	for _, zone in ipairs(expectedZones) do
		if typeof(zone) ~= "table" or not validToken(zone.ZoneId, 80) or not validToken(zone.RegionId, 128)
			or typeof(zone.CandidateAllowedBuildables) ~= "table" or #zone.CandidateAllowedBuildables == 0
			or expected[zone.ZoneId] then
			return nil, "InvalidShelterZoneDefinition"
		end
		local candidateSet = {}
		for _, buildableId in ipairs(zone.CandidateAllowedBuildables) do
			if not validToken(buildableId, 128) or candidateSet[buildableId] then
				return nil, "InvalidShelterZoneDefinition"
			end
			candidateSet[buildableId] = true
		end
		if zone.AllowedBuildables ~= nil then
			if typeof(zone.AllowedBuildables) ~= "table" or #zone.AllowedBuildables == 0 then
				return nil, "InvalidShelterZoneDefinition"
			end
			local approvedSet = {}
			for _, buildableId in ipairs(zone.AllowedBuildables) do
				if not validToken(buildableId, 128) or approvedSet[buildableId] or not candidateSet[buildableId] then
					return nil, "InvalidShelterZoneDefinition"
				end
				approvedSet[buildableId] = true
			end
		end
		expected[zone.ZoneId] = zone
	end
	for _, marker in ipairs(folder:GetChildren()) do
		if not marker:IsA("BasePart") then return nil, "InvalidShelterZoneMarker" end
		local zoneId = marker:GetAttribute("ZoneId")
		local definition = expected[zoneId]
		if not validToken(zoneId, 80) or marker.Name ~= zoneId or definition == nil or index[zoneId] ~= nil
			or marker:GetAttribute("RegionId") ~= definition.RegionId
			or marker:GetAttribute("CandidateAllowedBuildables") ~= table.concat(definition.CandidateAllowedBuildables, ",") then
			return nil, "ShelterZoneMarkerMismatch:" .. tostring(zoneId)
		end
		local approved = definition.AllowedBuildables
		local physicalApproved = marker:GetAttribute("AllowedBuildables")
		if approved == nil then
			if physicalApproved ~= nil then return nil, "UnapprovedShelterBuildablesPresent:" .. zoneId end
		elseif typeof(approved) ~= "table" or physicalApproved ~= table.concat(approved, ",") then
			return nil, "ShelterApprovedBuildablesMismatch:" .. zoneId
		end
		local bounds = definition.PlacementBounds
		if bounds ~= nil then
			if typeof(bounds) ~= "table" or typeof(bounds.CFrame) ~= "CFrame"
				or typeof(bounds.Size) ~= "Vector3" or bounds.Size.X <= 0 or bounds.Size.Y <= 0 or bounds.Size.Z <= 0
				or marker.CFrame ~= bounds.CFrame or marker.Size ~= bounds.Size then
				return nil, "ShelterZoneBoundsMismatch:" .. zoneId
			end
		end
		local physicalStructureLimit = marker:GetAttribute("StructureLimit")
		if definition.StructureLimit == nil then
			if physicalStructureLimit ~= nil then return nil, "ShelterZoneStructureLimitMismatch:" .. zoneId end
		elseif not positiveInteger(definition.StructureLimit) or physicalStructureLimit ~= definition.StructureLimit then
			return nil, "ShelterZoneStructureLimitMismatch:" .. zoneId
		end
		index[zoneId] = marker
	end
	for zoneId in pairs(expected) do if index[zoneId] == nil then return nil, "ShelterZoneMarkerMissing:" .. zoneId end end
	if #folder:GetChildren() ~= #expectedZones then return nil, "ShelterZoneCountMismatch" end
	return index, nil
end

local function containsString(values: any, expected: string): boolean
	if typeof(values) ~= "table" then return false end
	for _, value in ipairs(values) do if value == expected then return true end end
	return false
end

local function validateDefinition(interactionId: any, definition: any)
	if not validToken(interactionId, 128) or typeof(definition) ~= "table"
		or not validToken(definition.TargetStableId, 128)
		or not validToken(definition.IntentType, 32)
		or not validToken(definition.RegionId, 128)
		or ALLOWED_INTENTS[definition.IntentType] ~= true
		or not positive(definition.MaxDistance)
		or not finite(definition.CooldownSeconds) or definition.CooldownSeconds < 0 then
		return nil, "InvalidInteractionDefinition:" .. tostring(interactionId)
	end

	local roles, roleReason = copyMap(definition.AllowedRoles, ALLOWED_ROLES, "AllowedRoles")
	if roles == nil then return nil, roleReason end
	local phases, phaseReason = copyMap(definition.AllowedPhases, ALLOWED_PHASES, "AllowedPhases")
	if phases == nil then return nil, phaseReason end

	local intent = definition.IntentType
	if intent == "Objective" then
		if not validToken(definition.ObjectiveId, 128) or not positive(definition.ProgressAmount) then
			return nil, "InvalidObjectiveInteraction:" .. interactionId
		end
	elseif intent == "Resource" then
		if not validToken(definition.ResourceNodeId, 80)
			or definition.ResourceNodeId ~= definition.TargetStableId then
			return nil, "InvalidResourceInteraction:" .. interactionId
		end
	elseif intent == "Craft" or intent == "CraftBegin" then
		if not validToken(definition.RecipeId, 128) or typeof(definition.StationContext) ~= "table" then
			return nil, "InvalidCraftInteraction:" .. interactionId
		end
	elseif intent == "ShelterPlace" then
		if not validToken(definition.BuildableId, 128) then
			return nil, "InvalidShelterInteraction:" .. interactionId
		end
	end

	if definition.Generation ~= nil and not positiveInteger(definition.Generation) then
		return nil, "InvalidInteractionGeneration:" .. interactionId
	end

	return {
		InteractionId = interactionId,
		TargetStableId = definition.TargetStableId,
		IntentType = intent,
		RegionId = definition.RegionId,
		ObjectiveId = definition.ObjectiveId,
		ProgressAmount = definition.ProgressAmount,
		ResourceNodeId = definition.ResourceNodeId,
		RecipeId = definition.RecipeId,
		BuildableId = definition.BuildableId,
		AllowedRoles = roles,
		AllowedPhases = phases,
		MaxDistance = definition.MaxDistance,
		CooldownSeconds = definition.CooldownSeconds,
		Generation = definition.Generation or 1,
		StationContext = definition.StationContext,
		Placement = definition.Placement,
	}, nil
end

function Resolver.Resolve(mapData: any, manifest: any)
	if typeof(mapData) ~= "table" or typeof(manifest) ~= "table"
		or not validToken(mapData.MapId, 64) or not validToken(mapData.MapVersion, 64)
		or mapData.MapId ~= manifest.MapId or mapData.MapVersion ~= manifest.MapVersion
		or typeof(mapData.Model) ~= "Instance" or not mapData.Model:IsA("Model") then
		return nil, "InteractionMapIdentityMismatch"
	end
	if typeof(manifest.Interactions) ~= "table" then return nil, "InteractionDefinitionsMissing" end

	local markerIndex, markerReason = indexStableMarkers(mapData.Model)
	if markerIndex == nil then return nil, markerReason end
	local resourceIndex, resourceReason = indexResourceNodes(mapData.ResourceSpawns)
	if resourceIndex == nil then return nil, resourceReason end
	local shelterIndex, shelterReason = indexShelterZones(mapData.ShelterZones, manifest.ShelterZones)
	if shelterIndex == nil then return nil, shelterReason end

	local resolved, seenTargets, count = {}, {}, 0
	for interactionId, definition in pairs(manifest.Interactions) do
		local compiled, definitionReason = validateDefinition(interactionId, definition)
		if compiled == nil then return nil, definitionReason end
		local targetId = compiled.TargetStableId
		if seenTargets[targetId] then return nil, "DuplicateInteractionTarget:" .. targetId end
		seenTargets[targetId] = true

		if compiled.IntentType == "Resource" then
			local resourceNode = resourceIndex[compiled.ResourceNodeId]
			if resourceNode == nil then return nil, "ResourceNodeReferenceMissing:" .. compiled.ResourceNodeId end
			if resourceNode:GetAttribute("RegionId") ~= compiled.RegionId then
				return nil, "ResourceNodeRegionMismatch:" .. compiled.ResourceNodeId
			end
		elseif compiled.IntentType == "ShelterPlace" then
			local shelterZone = shelterIndex[targetId]
			if shelterZone == nil then return nil, "ShelterZoneReferenceMissing:" .. targetId end
			if shelterZone:GetAttribute("RegionId") ~= compiled.RegionId then
				return nil, "ShelterZoneRegionMismatch:" .. targetId
			end
			if typeof(compiled.Placement) ~= "table" or compiled.Placement.ZoneId ~= targetId then
				return nil, "ShelterPlacementZoneMismatch:" .. targetId
			end
			local zoneDefinition
			for _, zone in ipairs(manifest.ShelterZones) do if zone.ZoneId == targetId then zoneDefinition = zone break end end
			local eligibleBuildables = zoneDefinition and (zoneDefinition.AllowedBuildables or zoneDefinition.CandidateAllowedBuildables)
			if not containsString(eligibleBuildables, compiled.BuildableId) then
				return nil, "ShelterBuildableNotAllowed:" .. compiled.BuildableId
			end
			compiled.Instance = shelterZone
		else
			local instance = markerIndex[targetId]
			if instance == nil then return nil, "InteractionMarkerMissing:" .. targetId end
			if not instance:IsA("BasePart") or not instance:IsDescendantOf(mapData.Model) then
				return nil, "InvalidInteractionMarkerInstance:" .. targetId
			end
			if compiled.IntentType == "Objective" then
				local objectivePoints = mapData.ObjectivePoints
				if typeof(objectivePoints) ~= "Instance" or not objectivePoints:IsA("Folder")
					or not instance:IsDescendantOf(objectivePoints) then
					return nil, "ObjectiveMarkerOutsideObjectivePoints:" .. targetId
				end
				if instance:GetAttribute("ObjectiveId") ~= compiled.ObjectiveId
					or instance:GetAttribute("RegionId") ~= compiled.RegionId then
					return nil, "ObjectiveMarkerDefinitionMismatch:" .. targetId
				end
			end
			compiled.Instance = instance
		end
		resolved[interactionId] = compiled
		count += 1
	end
	if count == 0 then return nil, "InteractionDefinitionsEmpty" end

	return table.freeze({
		MapId = mapData.MapId,
		MapVersion = mapData.MapVersion,
		Interactions = table.freeze(resolved),
		InteractionCount = count,
	}), nil
end

return table.freeze(Resolver)
