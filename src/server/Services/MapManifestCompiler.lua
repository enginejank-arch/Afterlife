--!strict
-- RUINED SEASON | Deterministic map manifest compiler.
-- Authoring compilation is prototype-only. Production compilation is fail-closed
-- until the manifest, numeric tuning and full runtime version bundle are approved.

local MapManifestCatalog = require(script.Parent:WaitForChild("MapManifestCatalog"))
local MapCatalog = require(script.Parent:WaitForChild("MapCatalog"))
local gameplayCatalogModule = script.Parent:FindFirstChild("GameplayCatalog")
local GameplayCatalog = if gameplayCatalogModule and gameplayCatalogModule:IsA("ModuleScript")
	then require(gameplayCatalogModule)
	else nil

local Compiler = {}

local function isFinite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function isPositiveInteger(value: any): boolean
	return isFinite(value) and value > 0 and value % 1 == 0
end

local function copyStringArray(source: any, allowEmpty: boolean?): {string}?
	if typeof(source) ~= "table" then return nil end
	local keys = {}
	for key in pairs(source) do
		if not isPositiveInteger(key) then return nil end
		table.insert(keys, key)
	end
	table.sort(keys)
	if #keys ~= #source or (not allowEmpty and #keys == 0) then return nil end
	local output, seen = {}, {}
	for index, key in ipairs(keys) do
		if key ~= index then return nil end
		local value = source[key]
		if typeof(value) ~= "string" or value == "" or seen[value] then return nil end
		seen[value] = true
		table.insert(output, value)
	end
	return output
end

local function denseArrayLength(source: any, allowEmpty: boolean?): number?
	if typeof(source) ~= "table" then return nil end
	local keys = {}
	for key in pairs(source) do
		if not isPositiveInteger(key) then return nil end
		table.insert(keys, key)
	end
	table.sort(keys)
	if #keys ~= #source or (not allowEmpty and #keys == 0) then return nil end
	for index, key in ipairs(keys) do if key ~= index then return nil end end
	return #keys
end

local function freezeDeep(value: any): any
	if typeof(value) ~= "table" then return value end
	for _, child in pairs(value) do freezeDeep(child) end
	return table.freeze(value)
end

local function compileObjectives(manifest: any, purpose: string)
	local requiredCount = denseArrayLength(manifest.RequiredObjectives)
	local optionalCount = denseArrayLength(manifest.OptionalObjectives, true)
	if requiredCount == nil or optionalCount == nil then return nil, "ObjectiveCollectionsMissing" end
	local objectives, byId, requiredIds, finalCount = {}, {}, {}, 0
	local function append(source: any, count: number, isOptional: boolean): (boolean, string?)
		for index = 1, count do
			local node = source[index]
			if typeof(node) ~= "table" or typeof(node.ObjectiveId) ~= "string" or node.ObjectiveId == ""
				or byId[node.ObjectiveId] ~= nil then
				return false, "InvalidOrDuplicateObjectiveId"
			end
			local dependencies = copyStringArray(node.Dependencies, true)
			if dependencies == nil then return false, "InvalidObjectiveDependencies:" .. node.ObjectiveId end
			if node.RequiredPlayers ~= 1
				or (node.RequiredProgress ~= nil and not isPositiveInteger(node.RequiredProgress))
				or (purpose == "Production" and not isPositiveInteger(node.RequiredProgress)) then
				return false, "InvalidObjectiveTuning:" .. node.ObjectiveId
			end
			local objectiveType = node.ObjectiveType
			if objectiveType ~= "RequiredObjective" and objectiveType ~= "OptionalObjective" and objectiveType ~= "FinalEscape" then
				return false, "InvalidObjectiveType:" .. node.ObjectiveId
			end
			if objectiveType == "FinalEscape" then
				finalCount += 1
				if isOptional then return false, "FinalEscapeCannotBeOptional" end
			elseif not isOptional and objectiveType == "OptionalObjective" then
				return false, "RequiredObjectiveMarkedOptional:" .. node.ObjectiveId
			end
			local compiled = {
				ObjectiveId = node.ObjectiveId,
				Name = if typeof(node.Name) == "string" and node.Name ~= "" then node.Name else node.ObjectiveId,
				Description = if typeof(node.Description) == "string" then node.Description else "",
				ObjectiveType = objectiveType,
				IsOptional = isOptional,
				RequiredProgress = node.RequiredProgress,
				RequiredPlayers = node.RequiredPlayers,
				Dependencies = dependencies,
			}
			byId[node.ObjectiveId] = compiled
			table.insert(objectives, compiled)
			if not isOptional then requiredIds[node.ObjectiveId] = true end
		end
		return true, nil
	end
	local requiredOk, requiredReason = append(manifest.RequiredObjectives, requiredCount, false)
	if not requiredOk then return nil, requiredReason end
	local optionalOk, optionalReason = append(manifest.OptionalObjectives, optionalCount, true)
	if not optionalOk then return nil, optionalReason end
	if finalCount ~= 1 then return nil, "ExactlyOneFinalEscapeRequired" end
	if manifest.ExtractionReadinessObjectiveId ~= manifest.RequiredObjectives[#manifest.RequiredObjectives].ObjectiveId
		or byId[manifest.ExtractionReadinessObjectiveId] == nil
		or byId[manifest.ExtractionReadinessObjectiveId].ObjectiveType ~= "FinalEscape"
		or #byId[manifest.ExtractionReadinessObjectiveId].Dependencies == 0 then
		return nil, "ExtractionReadinessObjectiveMismatch"
	end
	local finalEscapeId = manifest.ExtractionReadinessObjectiveId
	for _, objective in ipairs(objectives) do
		for _, dependencyId in ipairs(objective.Dependencies) do
			if byId[dependencyId] == nil then return nil, "UnknownObjectiveDependency:" .. dependencyId end
			if dependencyId == finalEscapeId then return nil, "ObjectiveDependsOnFinalEscape" end
			if not objective.IsOptional and not requiredIds[dependencyId] then
				return nil, "RequiredObjectiveDependsOnOptional:" .. objective.ObjectiveId
			end
		end
	end
	local visiting, visited = {}, {}
	local function visit(id: string): boolean
		if visiting[id] then return false end
		if visited[id] then return true end
		local objective = byId[id]
		if objective == nil then return false end
		visiting[id] = true
		for _, dependencyId in ipairs(objective.Dependencies) do
			if not visit(dependencyId) then return false end
		end
		visiting[id] = nil
		visited[id] = true
		return true
	end
	for id in pairs(byId) do if not visit(id) then return nil, "ObjectiveGraphCycle" end end
	table.sort(objectives, function(a, b) return a.ObjectiveId < b.ObjectiveId end)
	return objectives, nil
end

local function compileRegions(manifest: any)
	local regions = copyStringArray(manifest.Regions)
	if regions == nil then return nil, nil, "InvalidRegions" end
	local regionSet = {}
	for _, id in ipairs(regions) do regionSet[id] = true end
	return regions, regionSet, nil
end

local function compileResourceNodeIds(source: any)
	local ids = copyStringArray(source)
	if ids == nil or #ids == 0 then return nil, "ResourceNodeManifestMissing" end
	return ids, nil
end

local function compileRecords(source: any, idKey: string, regionSet: {[string]: boolean}, itemIdsRequired: boolean?, purpose: string, mapId: string?)
	local count = denseArrayLength(source)
	if count == nil then return nil, "InvalidCollection:" .. idKey end
	local output, seen = {}, {}
	for index = 1, count do
		local record = source[index]
		if typeof(record) ~= "table" or typeof(record[idKey]) ~= "string" or record[idKey] == ""
			or seen[record[idKey]] or not regionSet[record.RegionId] then
			return nil, "InvalidOrDuplicateRecord:" .. idKey
		end
		seen[record[idKey]] = true
		if idKey == "HazardId" and (typeof(record.HazardType) ~= "string" or record.HazardType == "") then
			return nil, "HazardTypeMissing:" .. record[idKey]
		end
		local compiled = {
			[idKey] = record[idKey],
			RegionId = record.RegionId,
			PrototypeOnly = purpose ~= "Production",
		}
		if idKey == "HazardId" then
			compiled.HazardType = record.HazardType
			compiled.EffectDefinitionId = record.EffectDefinitionId
			compiled.EffectDefinitionVersion = record.EffectDefinitionVersion
			compiled.RuntimeEffectImplemented = record.RuntimeEffectImplemented == true
			if purpose == "Production" and (record.RuntimeEffectImplemented ~= true
				or typeof(record.EffectDefinitionId) ~= "string" or record.EffectDefinitionId == ""
				or typeof(record.EffectDefinitionVersion) ~= "string" or record.EffectDefinitionVersion == "") then
				return nil, "HazardEffectDefinitionMissing:" .. record[idKey]
			end
			if compiled.RuntimeEffectImplemented ~= true then compiled.PrototypeOnly = true end
		elseif idKey == "ZoneId" then
			local candidateBuildables = copyStringArray(record.CandidateAllowedBuildables)
			if candidateBuildables == nil or #candidateBuildables == 0 then
				return nil, "InvalidCandidateAllowedBuildables:" .. record[idKey]
			end
			compiled.CandidateAllowedBuildables = candidateBuildables
			local mapBuildableIds = if GameplayCatalog ~= nil then GameplayCatalog.GetBuildableIds(mapId) else {}
			local mapBuildableSet = {}
			for _, buildableId in ipairs(mapBuildableIds) do mapBuildableSet[buildableId] = true end
			local unresolvedCandidateBuildables = {}
			for _, buildableId in ipairs(candidateBuildables) do
				if GameplayCatalog == nil or not mapBuildableSet[buildableId] then
					table.insert(unresolvedCandidateBuildables, buildableId)
				end
			end
			compiled.UnresolvedCandidateBuildables = unresolvedCandidateBuildables
			compiled.CandidateBuildableCatalogComplete = GameplayCatalog ~= nil and #unresolvedCandidateBuildables == 0
			compiled.GameplayCatalogStatus = if GameplayCatalog ~= nil then GameplayCatalog.Status else "Unavailable"
			compiled.CandidateBuildableCatalogStatus = if GameplayCatalog == nil then "CatalogUnavailable"
				elseif #unresolvedCandidateBuildables > 0 then "UnresolvedCandidateIds"
				elseif GameplayCatalog.RuntimeReady == true and GameplayCatalog.Status == "Approved"
					and GameplayCatalog.NumericTuningApproved == true then "Approved"
				else "DraftOnly"
			local candidateSet = {}
			for _, buildableId in ipairs(candidateBuildables) do candidateSet[buildableId] = true end
			local allowedBuildables = copyStringArray(record.AllowedBuildables, true)
			if record.AllowedBuildables ~= nil and allowedBuildables == nil then
				return nil, "InvalidApprovedShelterBuildables:" .. record[idKey]
			end
			if allowedBuildables ~= nil then
				if #allowedBuildables == 0 then return nil, "EmptyApprovedShelterBuildables:" .. record[idKey] end
				if GameplayCatalog == nil then return nil, "ShelterBuildableCatalogUnavailable:" .. record[idKey] end
				for _, buildableId in ipairs(allowedBuildables) do
					if not candidateSet[buildableId] then return nil, "ApprovedShelterBuildableOutsideCandidateSet:" .. record[idKey] end
					if not mapBuildableSet[buildableId] then
						return nil, "ApprovedShelterBuildableNotInGameplayCatalog:" .. record[idKey] .. ":" .. buildableId
					end
				end
				compiled.AllowedBuildables = allowedBuildables
			end
			if record.PlacementValidationImplemented ~= nil and typeof(record.PlacementValidationImplemented) ~= "boolean" then
				return nil, "InvalidShelterPlacementValidationFlag:" .. record[idKey]
			end
			compiled.PlacementValidationImplemented = record.PlacementValidationImplemented == true
			local bounds = record.PlacementBounds
			local validBoundsCFrame = typeof(bounds) == "table" and typeof(bounds.CFrame) == "CFrame"
			if validBoundsCFrame then
				for _, component in ipairs({ bounds.CFrame:GetComponents() }) do
					if not isFinite(component) then validBoundsCFrame = false break end
				end
			end
			local validBounds = validBoundsCFrame and typeof(bounds.Size) == "Vector3"
				and isFinite(bounds.Size.X) and isFinite(bounds.Size.Y) and isFinite(bounds.Size.Z)
				and bounds.Size.X > 0 and bounds.Size.Y > 0 and bounds.Size.Z > 0
			if record.PlacementBounds ~= nil and not validBounds then
				return nil, "InvalidShelterPlacementBounds:" .. record[idKey]
			end
			if validBounds then compiled.PlacementBounds = { CFrame = bounds.CFrame, Size = bounds.Size } end
			if record.StructureLimit ~= nil and not isPositiveInteger(record.StructureLimit) then
				return nil, "InvalidShelterStructureLimit:" .. record[idKey]
			end
			compiled.StructureLimit = record.StructureLimit
			if purpose == "Production" and (GameplayCatalog == nil or GameplayCatalog.RuntimeReady ~= true
				or GameplayCatalog.Status ~= "Approved" or GameplayCatalog.NumericTuningApproved ~= true) then
				return nil, "ShelterBuildableCatalogNotApproved:" .. record[idKey]
			end
			if purpose == "Production" and (not compiled.CandidateBuildableCatalogComplete
				or compiled.PlacementValidationImplemented ~= true
				or allowedBuildables == nil or #allowedBuildables == 0
				or not validBounds or not isPositiveInteger(record.StructureLimit)) then
				return nil, "ShelterPlacementDefinitionMissing:" .. record[idKey]
			end
			if compiled.PlacementValidationImplemented ~= true or not validBounds or record.StructureLimit == nil then
				compiled.PrototypeOnly = true
			end
		end
		if itemIdsRequired then
			local itemIds = copyStringArray(record.ItemIds)
			if itemIds == nil then return nil, "InvalidResourceItemIds:" .. record[idKey] end
			compiled.ItemIds = itemIds
			if purpose == "Production" and record.ResourceDefinitionStatus ~= "Approved" then
				return nil, "ResourceDefinitionNotApproved:" .. record[idKey]
			end
		end
		table.insert(output, compiled)
	end
	return output, nil
end

local function compileInteractions(manifest: any, objectives: any, regionSet: {[string]: boolean}, purpose: string, shelterZones: any)
	local count = denseArrayLength(manifest.Interactions)
	if count == nil then return nil, nil, "InvalidCollection:InteractionId" end

	local objectiveById, coveredObjectives, shelterById = {}, {}, {}
	for _, objective in ipairs(objectives) do objectiveById[objective.ObjectiveId] = objective end
	for _, zone in ipairs(shelterZones) do shelterById[zone.ZoneId] = zone end
	local output, seenIds, seenTargets = {}, {}, {}
	local allowedRoles = { Survivor = true, Threat = true }
	local allowedPhases = {
		Preparation = true, Active = true, Escalation = true, FinalObjective = true,
	}
	local allowedActions = { Interact = true, Repair = true, Deliver = true }
	local allowedIntents = {
		Objective = true, Resource = true, Craft = true, CraftBegin = true, CraftCommit = true,
		ShelterPlace = true, ShelterCommit = true, ShelterRepair = true,
	}

	for index = 1, count do
		local record = manifest.Interactions[index]
		local interactionId = if typeof(record) == "table" then record.InteractionId else nil
		local intent = if typeof(record) == "table" then record.IntentType else nil
		if typeof(record) ~= "table" or typeof(interactionId) ~= "string" or interactionId == ""
			or seenIds[interactionId] or typeof(record.TargetStableId) ~= "string" or record.TargetStableId == ""
			or not allowedIntents[intent] or not regionSet[record.RegionId] then
			return nil, nil, "InvalidOrDuplicateInteractionDefinition"
		end
		if seenTargets[record.TargetStableId] then
			return nil, nil, "DuplicateInteractionTarget:" .. record.TargetStableId
		end

		local roles = copyStringArray(record.AllowedRoles)
		local phases = copyStringArray(record.AllowedPhases)
		if roles == nil or phases == nil then return nil, nil, "InvalidInteractionAllowlist:" .. interactionId end
		for _, role in ipairs(roles) do
			if not allowedRoles[role] then return nil, nil, "InvalidInteractionRole:" .. interactionId end
		end
		for _, phase in ipairs(phases) do
			if not allowedPhases[phase] then return nil, nil, "InvalidInteractionPhase:" .. interactionId end
		end
		if record.ActionType ~= nil and not allowedActions[record.ActionType] then
			return nil, nil, "InvalidInteractionActionType:" .. interactionId
		end

		if intent == "Objective" then
			local objective = objectiveById[record.ObjectiveId]
			if objective == nil or objective.ObjectiveType == "FinalEscape" then
				return nil, nil, "InteractionObjectiveReferenceInvalid:" .. interactionId
			end
			if record.ActionType == nil then return nil, nil, "InteractionActionTypeMissing:" .. interactionId end
			if record.ProgressAmount ~= nil and not (isFinite(record.ProgressAmount) and record.ProgressAmount > 0) then
				return nil, nil, "InvalidInteractionProgress:" .. interactionId
			end
			coveredObjectives[record.ObjectiveId] = true
		elseif intent == "Resource" then
			if typeof(record.ResourceNodeId) ~= "string" or record.ResourceNodeId == ""
				or record.ResourceNodeId ~= record.TargetStableId then
				return nil, nil, "InvalidResourceInteraction:" .. interactionId
			end
		elseif intent == "Craft" or intent == "CraftBegin" then
			if typeof(record.RecipeId) ~= "string" or record.RecipeId == ""
				or typeof(record.StationContext) ~= "table" then
				return nil, nil, "InvalidCraftInteraction:" .. interactionId
			end
		elseif intent == "ShelterPlace" then
			if typeof(record.BuildableId) ~= "string" or record.BuildableId == "" then
				return nil, nil, "InvalidShelterInteraction:" .. interactionId
			end
			local zone = shelterById[record.TargetStableId]
			if zone == nil then return nil, nil, "ShelterZoneReferenceMissing:" .. interactionId end
			if zone.RegionId ~= record.RegionId then return nil, nil, "ShelterZoneRegionMismatch:" .. interactionId end
			if typeof(record.Placement) ~= "table" or record.Placement.ZoneId ~= record.TargetStableId then
				return nil, nil, "ShelterPlacementZoneMismatch:" .. interactionId
			end
			local eligibleBuildables = if purpose == "Production" then zone.AllowedBuildables else zone.CandidateAllowedBuildables
			local buildableEligible = false
			for _, buildableId in ipairs(eligibleBuildables or {}) do
				if buildableId == record.BuildableId then buildableEligible = true break end
			end
			if not buildableEligible then return nil, nil, "ShelterBuildableNotAllowed:" .. interactionId end
		end

		if record.MaxDistance ~= nil and not (isFinite(record.MaxDistance) and record.MaxDistance > 0) then
			return nil, nil, "InvalidInteractionRange:" .. interactionId
		end
		if record.CooldownSeconds ~= nil and not (isFinite(record.CooldownSeconds) and record.CooldownSeconds >= 0) then
			return nil, nil, "InvalidInteractionCooldown:" .. interactionId
		end
		if purpose == "Production" and (record.MaxDistance == nil or record.CooldownSeconds == nil
			or (intent == "Objective" and record.ProgressAmount == nil)) then
			return nil, nil, "InteractionTuningMissing:" .. interactionId
		end

		if record.Generation ~= nil and not isPositiveInteger(record.Generation) then
			return nil, nil, "InvalidInteractionGeneration:" .. interactionId
		end
		seenIds[interactionId] = true
		seenTargets[record.TargetStableId] = true
		output[interactionId] = {
			InteractionId = interactionId,
			TargetStableId = record.TargetStableId,
			IntentType = intent,
			ObjectiveId = record.ObjectiveId,
			ResourceNodeId = record.ResourceNodeId,
			RecipeId = record.RecipeId,
			BuildableId = record.BuildableId,
			ActionType = record.ActionType,
			RegionId = record.RegionId,
			AllowedRoles = roles,
			AllowedPhases = phases,
			ProgressAmount = record.ProgressAmount,
			MaxDistance = record.MaxDistance,
			CooldownSeconds = record.CooldownSeconds,
			Generation = record.Generation,
			StationContext = record.StationContext,
			Placement = record.Placement,
			BuildableCatalogStatus = if intent == "ShelterPlace" then shelterById[record.TargetStableId].CandidateBuildableCatalogStatus else nil,
			BuildableCatalogResolved = if intent == "ShelterPlace" then not table.find(shelterById[record.TargetStableId].UnresolvedCandidateBuildables, record.BuildableId) else nil,
		}
	end

	for _, objective in ipairs(objectives) do
		if objective.ObjectiveType ~= "FinalEscape" and coveredObjectives[objective.ObjectiveId] ~= true then
			return nil, nil, "ObjectiveInteractionMissing:" .. objective.ObjectiveId
		end
	end
	return output, count, nil
end

function Compiler.CompileManifest(manifest: any, definition: any, options: any?)
	local purpose = if typeof(options) == "table" then options.Purpose else nil
	if purpose == nil then purpose = "Authoring" end
	if purpose ~= "Authoring" and purpose ~= "Production" then return nil, "InvalidCompilePurpose" end
	if typeof(manifest) ~= "table" or typeof(definition) ~= "table" then return nil, "ManifestOrDefinitionMissing" end
	if (manifest.ManifestStatus ~= "DesignOnly" and manifest.ManifestStatus ~= "Approved")
		or typeof(manifest.RuntimeReady) ~= "boolean"
		or typeof(manifest.MapVersion) ~= "string" or manifest.MapVersion == "" then
		return nil, "InvalidManifestStatusOrVersion"
	end
	if manifest.MapId ~= definition.MapId or manifest.Pillar ~= definition.Pillar
		or manifest.SurvivalPillar ~= definition.SurvivalPillar
		or manifest.ThreatArchetypeId ~= definition.ThreatArchetypeId
		or manifest.ControllerMode ~= definition.ControllerMode then
		return nil, "MapIdentityMismatch"
	end
	if manifest.MapVersion ~= definition.MapVersion then return nil, "MapVersionMismatch" end
	if manifest.RuntimeReady == true and manifest.ManifestStatus ~= "Approved" then
		return nil, "ManifestReadinessStateMismatch"
	end
	if purpose == "Production" then
		if manifest.RuntimeReady ~= true or manifest.ManifestStatus ~= "Approved"
			or manifest.NumericTuningApproved ~= true or manifest.MapVersion ~= definition.MapVersion
			or not MapCatalog.IsVersionBundleReady(manifest.MapId) then
			return nil, "ManifestNotProductionReady"
		end
	end

	local regions, regionSet, regionReason = compileRegions(manifest)
	if regions == nil then return nil, regionReason end
	local objectives, objectiveReason = compileObjectives(manifest, purpose)
	if objectives == nil then return nil, objectiveReason end
	local hazardZones, hazardReason = compileRecords(manifest.HazardZones, "HazardId", regionSet, false, purpose)
	if hazardZones == nil then return nil, hazardReason end
	local resources, resourceReason = compileRecords(manifest.Resources, "ResourceId", regionSet, true, purpose)
	if resources == nil then return nil, resourceReason end
	local resourceNodeIds, resourceNodeReason = compileResourceNodeIds(manifest.ResourceNodeIds)
	if resourceNodeIds == nil then return nil, resourceNodeReason end
	local shelters, shelterReason = compileRecords(manifest.ShelterZones, "ZoneId", regionSet, false, purpose, manifest.MapId)
	if shelters == nil then return nil, shelterReason end
	local interactions, interactionCount, interactionReason = compileInteractions(manifest, objectives, regionSet, purpose, shelters)
	if interactions == nil then return nil, interactionReason end
	local threatAbilities = copyStringArray(manifest.ThreatAbilities)
	local protectedVolumes = copyStringArray(manifest.ProtectedVolumes)
	local spawnCandidates = copyStringArray(manifest.SurvivorSpawnCandidates)
	if threatAbilities == nil or protectedVolumes == nil or spawnCandidates == nil then
		return nil, "InvalidMapMarkerOrAbilityCatalog"
	end
	if typeof(manifest.ExtractionMarkerId) ~= "string" or manifest.ExtractionMarkerId == ""
		or typeof(manifest.HazardRegionFolder) ~= "string" or manifest.HazardRegionFolder == "" then
		return nil, "ExtractionOrHazardFolderMissing"
	end
	if definition.ControllerMode == "EmbodiedHunter" then
		if typeof(manifest.ThreatStartMarkerId) ~= "string" or manifest.ThreatStartMarkerId == ""
			or manifest.ControllerAnchorMarkerId ~= nil then return nil, "InvalidEmbodiedThreatMarker" end
	elseif definition.ControllerMode == "EnvironmentController" then
		if typeof(manifest.ControllerAnchorMarkerId) ~= "string" or manifest.ControllerAnchorMarkerId == ""
			or manifest.ThreatStartMarkerId ~= nil then return nil, "InvalidEnvironmentControllerMarker" end
	else
		return nil, "UnsupportedControllerMode"
	end

	local versionBundle = MapCatalog.GetVersionBundle(manifest.MapId)
	local compiled = {
		MapId = manifest.MapId,
		MapVersion = manifest.MapVersion,
		ManifestStatus = manifest.ManifestStatus,
		Pillar = manifest.Pillar,
		SurvivalPillar = manifest.SurvivalPillar,
		ThreatArchetypeId = manifest.ThreatArchetypeId,
		ControllerMode = manifest.ControllerMode,
		ThreatStartMarkerId = manifest.ThreatStartMarkerId,
		ControllerAnchorMarkerId = manifest.ControllerAnchorMarkerId,
		SurvivorSpawnCandidates = spawnCandidates,
		ProtectedVolumes = protectedVolumes,
		Regions = regions,
		Objectives = objectives,
		Interactions = interactions,
		InteractionCount = interactionCount,
		HazardZones = hazardZones,
		Resources = resources,
		ResourceNodeIds = resourceNodeIds,
		ShelterZones = shelters,
		ThreatAbilities = threatAbilities,
		ExtractionMarkerId = manifest.ExtractionMarkerId,
		ExtractionReadinessObjectiveId = manifest.ExtractionReadinessObjectiveId,
		HazardRegionFolder = manifest.HazardRegionFolder,
		VersionBundle = versionBundle,
		Purpose = purpose,
		PrototypeOnly = purpose == "Authoring",
		RuntimeReady = purpose == "Production",
		NumericTuningApproved = purpose == "Production",
	}
	return freezeDeep(compiled), nil
end

function Compiler.Compile(mapId: string, options: any?)
	local manifest = MapManifestCatalog.Get(mapId)
	local definition = MapCatalog.Get(mapId)
	if manifest == nil or definition == nil then return nil, "UnknownMap" end
	return Compiler.CompileManifest(manifest, definition, options)
end

return table.freeze(Compiler)
