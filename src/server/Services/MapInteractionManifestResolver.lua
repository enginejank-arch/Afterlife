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

local function isInstanceOf(value: any, className: string): boolean
	if typeof(value) == "Instance" then return value:IsA(className) end
	-- Lune test doubles model Instances as tables. This resolver only receives
	-- server-authored active-map data; clients never supply these references.
	if typeof(value) == "table" and typeof(value.IsA) == "function" then
		local ok, result = pcall(value.IsA, value, className)
		return ok and result == true
	end
	return false
end

local function isDescendantOf(value: any, ancestor: any): boolean
	if typeof(value) ~= "Instance" and typeof(value) ~= "table" then return false end
	if typeof(value.IsDescendantOf) == "function" then
		local ok, result = pcall(value.IsDescendantOf, value, ancestor)
		if ok and result == true then return true end
	end
	-- Test doubles and partially hydrated server instances can report false
	-- through IsDescendantOf; the authoritative Parent chain remains decisive.
	local current = value.Parent
	local visited = {}
	while current ~= nil and not visited[current] do
		if current == ancestor then return true end
		visited[current] = true
		current = current.Parent
	end
	return false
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
	if not isInstanceOf(folder, "Folder") then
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

local function validateDefinition(interactionId: any, definition: any)
	if not validToken(interactionId, 128) or typeof(definition) ~= "table"
		or not validToken(definition.TargetStableId, 128)
		or not validToken(definition.IntentType, 32)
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
		or not isInstanceOf(mapData.Model, "Model") then
		return nil, "InteractionMapIdentityMismatch"
	end
	if typeof(manifest.Interactions) ~= "table" then return nil, "InteractionDefinitionsMissing" end

	local markerIndex, markerReason = indexStableMarkers(mapData.Model)
	if markerIndex == nil then return nil, markerReason end
	local resourceIndex, resourceReason = indexResourceNodes(mapData.ResourceSpawns)
	if resourceIndex == nil then return nil, resourceReason end

	local resolved, seenTargets, count = {}, {}, 0
	for interactionId, definition in pairs(manifest.Interactions) do
		local compiled, definitionReason = validateDefinition(interactionId, definition)
		if compiled == nil then return nil, definitionReason end
		local targetId = compiled.TargetStableId
		if seenTargets[targetId] then return nil, "DuplicateInteractionTarget:" .. targetId end
		seenTargets[targetId] = true

		if compiled.IntentType == "Resource" then
			if resourceIndex[compiled.ResourceNodeId] == nil then
				return nil, "ResourceNodeReferenceMissing:" .. compiled.ResourceNodeId
			end
		else
			local instance = markerIndex[targetId]
			if instance == nil then return nil, "InteractionMarkerMissing:" .. targetId end
			if not isInstanceOf(instance, "BasePart") or not isDescendantOf(instance, mapData.Model) then
				return nil, "InvalidInteractionMarkerInstance:" .. targetId
			end
			if compiled.IntentType == "Objective" then
				local objectivePoints = mapData.ObjectivePoints
				if not isInstanceOf(objectivePoints, "Folder")
					or not isDescendantOf(instance, objectivePoints) then
					return nil, "ObjectiveMarkerOutsideObjectivePoints:" .. targetId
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
