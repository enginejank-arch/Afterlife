--!strict
-- MapManifestCompiler authoring/production and graph validation tests.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Compiler = require(Services:WaitForChild("MapManifestCompiler"))
local MapCatalog = require(Services:WaitForChild("MapCatalog"))
local MapManifestCatalog = require(Services:WaitForChild("MapManifestCatalog"))

local function deepClone(value: any): any
	if typeof(value) ~= "table" then return value end
	local output = {}
	for key, child in pairs(value) do output[key] = deepClone(child) end
	return output
end

local ids = MapCatalog.GetIds()
assert(#ids == 5, "Exactly five maps must compile")
for _, mapId in ipairs(ids) do
	local compiled, reason = Compiler.Compile(mapId, { Purpose = "Authoring" })
	assert(compiled ~= nil and reason == nil, "Authoring compile failed for " .. mapId .. ": " .. tostring(reason))
	assert(compiled.PrototypeOnly == true and compiled.RuntimeReady == false, "Authoring compile must remain prototype-only")
	assert(#compiled.Regions > 0 and #compiled.Objectives > 0, "Compiled map graph is empty")
	assert(#compiled.ResourceNodeIds == #MapManifestCatalog.Get(mapId).ResourceNodeIds,
		"Compiled resource node identity set must match the canonical map register")
	for index, nodeId in ipairs(compiled.ResourceNodeIds) do
		assert(nodeId == MapManifestCatalog.Get(mapId).ResourceNodeIds[index], "Resource node identity order mismatch")
	end
	assert(compiled.InteractionCount == 6, "Every map must compile six authored objective interactions")
	for _, zone in ipairs(compiled.ShelterZones) do
		assert(typeof(zone.CandidateBuildableCatalogComplete) == "boolean", "Shelter candidate catalog completeness must be explicit")
		assert(typeof(zone.UnresolvedCandidateBuildables) == "table", "Shelter candidate catalog diagnostics must be retained")
		if Services:FindFirstChild("GameplayCatalog") == nil then
			assert(zone.CandidateBuildableCatalogComplete == false and zone.CandidateBuildableCatalogStatus == "CatalogUnavailable",
				"Map-content-only branch must explicitly report the deferred GameplayCatalog dependency")
		elseif mapId == "ForgottenValley" then
			assert(zone.CandidateBuildableCatalogComplete == true and zone.CandidateBuildableCatalogStatus == "DraftOnly",
				"Forgotten Valley shelter candidates must resolve to draft map-allowed catalog identities")
		else
			assert(zone.CandidateBuildableCatalogComplete == false and zone.CandidateBuildableCatalogStatus == "UnresolvedCandidateIds",
				"Unregistered or map-disallowed shelter candidates must be diagnosed")
		end
	end
	local interactionCount = 0
	for interactionId, interaction in pairs(compiled.Interactions) do
		interactionCount += 1
		assert(interactionId == interaction.InteractionId, "Interaction registry key mismatch")
		assert(interaction.TargetStableId ~= nil and interaction.IntentType == "Objective", "Stable objective interaction identity missing")
		assert(interaction.ProgressAmount == nil and interaction.MaxDistance == nil and interaction.CooldownSeconds == nil,
			"Unapproved interaction tuning must remain unset")
	end
	assert(interactionCount == 6, "Compiled interaction registry count mismatch")
	for _, objective in ipairs(compiled.Objectives) do
		assert(objective.RequiredProgress == nil, "Unapproved objective progress must remain unset")
	end
	for _, hazard in ipairs(compiled.HazardZones) do
		assert(typeof(hazard.HazardType) == "string", "Hazard type identity must survive compilation")
		assert(hazard.PrototypeOnly == true and hazard.RuntimeEffectImplemented == false,
			"Hazard effect readiness must remain explicitly false")
		assert(hazard.FuelLoad == nil and hazard.FloodEligible == nil and hazard.FirebreakActive == nil,
			"Unapproved hazard tuning and eligibility flags must not leak into compiled output")
	end
	for _, zone in ipairs(compiled.ShelterZones) do
		assert(zone.PrototypeOnly == true and zone.PlacementValidationImplemented == false,
			"Shelter placement must remain explicitly prototype-only")
		assert(typeof(zone.CandidateAllowedBuildables) == "table" and #zone.CandidateAllowedBuildables > 0,
			"Shelter candidate buildable identities must survive compilation")
		assert(zone.AllowedBuildables == nil, "Candidate buildables must not be promoted to approved allowlists")
	end
	for _, resource in ipairs(compiled.Resources) do
		assert(resource.PrototypeOnly == true and resource.Quantity == nil,
			"Resource definitions must remain identity-only until quantity approval")
	end
	assert(table.isfrozen(compiled) and table.isfrozen(compiled.Objectives) and table.isfrozen(compiled.Interactions),
		"Compiled output must be deeply frozen")
	local production, productionReason = Compiler.Compile(mapId, { Purpose = "Production" })
	assert(production == nil and productionReason == "ManifestNotProductionReady", "Design-only map must fail production compile")
end

local base = MapManifestCatalog.Get("HollowForest")
local definition = MapCatalog.Get("HollowForest")

local identityMismatch = deepClone(base)
identityMismatch.Pillar = "Disaster"
local identityResult, identityReason = Compiler.CompileManifest(identityMismatch, definition, { Purpose = "Authoring" })
assert(identityResult == nil and identityReason == "MapIdentityMismatch", "Manifest/runtime identity mismatch must fail")

local staleVersion = deepClone(base)
staleVersion.MapVersion = "STALE-MAP-VERSION"
local staleVersionResult, staleVersionReason = Compiler.CompileManifest(staleVersion, definition, { Purpose = "Authoring" })
assert(staleVersionResult == nil and staleVersionReason == "MapVersionMismatch", "Manifest/template map version mismatch must fail")

local invalidStatus = deepClone(base)
invalidStatus.ManifestStatus = "Draft"
local statusResult, statusReason = Compiler.CompileManifest(invalidStatus, definition, { Purpose = "Authoring" })
assert(statusResult == nil and statusReason == "InvalidManifestStatusOrVersion", "Unknown manifest status must fail")

local sparseObjectives = deepClone(base)
sparseObjectives.RequiredObjectives = {
	[1] = sparseObjectives.RequiredObjectives[1],
	[3] = sparseObjectives.RequiredObjectives[3],
}
local sparseResult, sparseReason = Compiler.CompileManifest(sparseObjectives, definition, { Purpose = "Authoring" })
assert(sparseResult == nil and sparseReason == "ObjectiveCollectionsMissing", "Sparse objective collections must fail")

local invalidInteractionTarget = deepClone(base)
invalidInteractionTarget.Interactions[1].TargetStableId = ""
local invalidTargetResult, invalidTargetReason = Compiler.CompileManifest(invalidInteractionTarget, definition, { Purpose = "Authoring" })
assert(invalidTargetResult == nil and invalidTargetReason == "InvalidOrDuplicateInteractionDefinition",
	"Missing stable interaction target must fail")

local invalidInteractionObjective = deepClone(base)
invalidInteractionObjective.Interactions[1].ObjectiveId = "UNKNOWN_OBJECTIVE"
local invalidObjectiveResult, invalidObjectiveReason = Compiler.CompileManifest(invalidInteractionObjective, definition, { Purpose = "Authoring" })
assert(invalidObjectiveResult == nil and invalidObjectiveReason == "InteractionObjectiveReferenceInvalid:INT_HF_FACILITY_ACCESS",
	"Interaction must reference a known non-final objective")

local missingInteractionCoverage = deepClone(base)
table.remove(missingInteractionCoverage.Interactions, 1)
local missingCoverageResult, missingCoverageReason = Compiler.CompileManifest(missingInteractionCoverage, definition, { Purpose = "Authoring" })
assert(missingCoverageResult == nil and string.find(missingCoverageReason, "ObjectiveInteractionMissing:", 1, true) ~= nil,
	"Every non-final objective must have an authored interaction")

local duplicateInteractionTarget = deepClone(base)
duplicateInteractionTarget.Interactions[2].TargetStableId = duplicateInteractionTarget.Interactions[1].TargetStableId
local duplicateTargetResult, duplicateTargetReason = Compiler.CompileManifest(duplicateInteractionTarget, definition, { Purpose = "Authoring" })
assert(duplicateTargetResult == nil and string.find(duplicateTargetReason, "DuplicateInteractionTarget:", 1, true) ~= nil,
	"Duplicate interaction target IDs must fail")

local mixedIntents = deepClone(base)
table.insert(mixedIntents.Interactions, {
	InteractionId = "INT_HF_RESOURCE_WOOD", TargetStableId = "HF_NODE_WOOD_01",
	IntentType = "Resource", ResourceNodeId = "HF_NODE_WOOD_01", RegionId = "HF_FOREST_EDGE",
	AllowedRoles = { "Survivor" }, AllowedPhases = { "Active" },
})
table.insert(mixedIntents.Interactions, {
	InteractionId = "INT_HF_CRAFT_TEST", TargetStableId = "INT_HF_CRAFT_TEST",
	IntentType = "CraftBegin", RecipeId = "RECIPE_TEST", StationContext = { StationTag = "TEST_STATION" },
	RegionId = "HF_FOREST_EDGE", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active" },
})
table.insert(mixedIntents.Interactions, {
	InteractionId = "INT_HF_SHELTER_TEST", TargetStableId = "HF_SHELTER_CLEARING",
	IntentType = "ShelterPlace", BuildableId = "KIT_CONCEALED_SHELTER",
	Placement = { ZoneId = "HF_SHELTER_CLEARING" }, RegionId = "HF_SHELTER_CLEARINGS",
	AllowedRoles = { "Survivor" }, AllowedPhases = { "Active" },
})
local mixedResult, mixedReason = Compiler.CompileManifest(mixedIntents, definition, { Purpose = "Authoring" })
assert(mixedResult ~= nil and mixedReason == nil and mixedResult.InteractionCount == 9,
	"Compiler must preserve supported Resource, CraftBegin and ShelterPlace interaction intents")
assert(mixedResult.Interactions.INT_HF_RESOURCE_WOOD.ResourceNodeId == "HF_NODE_WOOD_01",
	"Resource node identity must survive compilation")
assert(mixedResult.Interactions.INT_HF_CRAFT_TEST.StationContext.StationTag == "TEST_STATION",
	"Crafting station context must survive compilation")
assert(mixedResult.Interactions.INT_HF_SHELTER_TEST.BuildableId == "KIT_CONCEALED_SHELTER",
	"Shelter buildable identity must survive compilation")

local invalidResourceInteraction = deepClone(base)
table.insert(invalidResourceInteraction.Interactions, {
	InteractionId = "INT_HF_RESOURCE_BAD", TargetStableId = "HF_NODE_WOOD_01",
	IntentType = "Resource", ResourceNodeId = "HF_NODE_WRONG", RegionId = "HF_FOREST_EDGE",
	AllowedRoles = { "Survivor" }, AllowedPhases = { "Active" },
})
local invalidResourceResult, invalidResourceReason = Compiler.CompileManifest(invalidResourceInteraction, definition, { Purpose = "Authoring" })
assert(invalidResourceResult == nil and invalidResourceReason == "InvalidResourceInteraction:INT_HF_RESOURCE_BAD",
	"Resource interaction node and target identities must match")

local invalidCraftInteraction = deepClone(base)
table.insert(invalidCraftInteraction.Interactions, {
	InteractionId = "INT_HF_CRAFT_BAD", TargetStableId = "INT_HF_CRAFT_BAD",
	IntentType = "CraftBegin", RecipeId = "RECIPE_TEST", RegionId = "HF_FOREST_EDGE",
	AllowedRoles = { "Survivor" }, AllowedPhases = { "Active" },
})
local invalidCraftResult, invalidCraftReason = Compiler.CompileManifest(invalidCraftInteraction, definition, { Purpose = "Authoring" })
assert(invalidCraftResult == nil and invalidCraftReason == "InvalidCraftInteraction:INT_HF_CRAFT_BAD",
	"Craft interactions require a station context")

local invalidShelterZoneInteraction = deepClone(base)
table.insert(invalidShelterZoneInteraction.Interactions, {
	InteractionId = "INT_HF_SHELTER_ZONE_BAD", TargetStableId = "HF_UNKNOWN_SHELTER_ZONE",
	IntentType = "ShelterPlace", BuildableId = "KIT_CONCEALED_SHELTER", RegionId = "HF_FOREST_EDGE",
	AllowedRoles = { "Survivor" }, AllowedPhases = { "Active" },
})
local invalidShelterZoneResult, invalidShelterZoneReason = Compiler.CompileManifest(invalidShelterZoneInteraction, definition, { Purpose = "Authoring" })
assert(invalidShelterZoneResult == nil and invalidShelterZoneReason == "ShelterZoneReferenceMissing:INT_HF_SHELTER_ZONE_BAD",
	"Shelter placement must target a canonical shelter zone")

local invalidShelterBuildable = deepClone(base)
table.insert(invalidShelterBuildable.Interactions, {
	InteractionId = "INT_HF_SHELTER_BUILDABLE_BAD", TargetStableId = "HF_SHELTER_CLEARING",
	IntentType = "ShelterPlace", BuildableId = "KIT_FLOOD_BARRIER",
	Placement = { ZoneId = "HF_SHELTER_CLEARING" }, RegionId = "HF_SHELTER_CLEARINGS",
	AllowedRoles = { "Survivor" }, AllowedPhases = { "Active" },
})
local invalidShelterBuildableResult, invalidShelterBuildableReason = Compiler.CompileManifest(invalidShelterBuildable, definition, { Purpose = "Authoring" })
assert(invalidShelterBuildableResult == nil and invalidShelterBuildableReason == "ShelterBuildableNotAllowed:INT_HF_SHELTER_BUILDABLE_BAD",
	"Shelter placement must respect the zone's candidate buildable restriction")

local invalidShelterRegion = deepClone(base)
table.insert(invalidShelterRegion.Interactions, {
	InteractionId = "INT_HF_SHELTER_REGION_BAD", TargetStableId = "HF_SHELTER_CLEARING",
	IntentType = "ShelterPlace", BuildableId = "KIT_CONCEALED_SHELTER",
	Placement = { ZoneId = "HF_SHELTER_CLEARING" }, RegionId = "HF_FOREST_EDGE",
	AllowedRoles = { "Survivor" }, AllowedPhases = { "Active" },
})
local invalidShelterRegionResult, invalidShelterRegionReason = Compiler.CompileManifest(invalidShelterRegion, definition, { Purpose = "Authoring" })
assert(invalidShelterRegionResult == nil and invalidShelterRegionReason == "ShelterZoneRegionMismatch:INT_HF_SHELTER_REGION_BAD",
	"Shelter placement region must match the canonical zone region")

local invalidShelterPlacementZone = deepClone(base)
table.insert(invalidShelterPlacementZone.Interactions, {
	InteractionId = "INT_HF_SHELTER_PLACEMENT_ZONE_BAD", TargetStableId = "HF_SHELTER_CLEARING",
	IntentType = "ShelterPlace", BuildableId = "KIT_CONCEALED_SHELTER",
	Placement = { ZoneId = "HF_SHELTER_FOREST_EDGE" }, RegionId = "HF_SHELTER_CLEARINGS",
	AllowedRoles = { "Survivor" }, AllowedPhases = { "Active" },
})
local invalidShelterPlacementZoneResult, invalidShelterPlacementZoneReason = Compiler.CompileManifest(invalidShelterPlacementZone, definition, { Purpose = "Authoring" })
assert(invalidShelterPlacementZoneResult == nil and invalidShelterPlacementZoneReason == "ShelterPlacementZoneMismatch:INT_HF_SHELTER_PLACEMENT_ZONE_BAD",
	"Shelter placement payload must be pinned to the interaction's canonical zone")

local invalidApprovedShelterBuildables = deepClone(base)
invalidApprovedShelterBuildables.ShelterZones[1].AllowedBuildables = { "KIT_NOT_A_CANDIDATE" }
local invalidApprovedShelterResult, invalidApprovedShelterReason = Compiler.CompileManifest(invalidApprovedShelterBuildables, definition, { Purpose = "Authoring" })
assert(invalidApprovedShelterResult == nil and invalidApprovedShelterReason == "ApprovedShelterBuildableOutsideCandidateSet:HF_SHELTER_FOREST_EDGE",
	"Approved shelter buildables must be a subset of the reviewed candidate set")

local invalidShelterStructureLimit = deepClone(base)
invalidShelterStructureLimit.ShelterZones[1].StructureLimit = 0
local invalidShelterStructureResult, invalidShelterStructureReason = Compiler.CompileManifest(invalidShelterStructureLimit, definition, { Purpose = "Authoring" })
assert(invalidShelterStructureResult == nil and invalidShelterStructureReason == "InvalidShelterStructureLimit:HF_SHELTER_FOREST_EDGE",
	"Shelter structure limits must be positive integers when supplied")

local invalidShelterValidationFlag = deepClone(base)
invalidShelterValidationFlag.ShelterZones[1].PlacementValidationImplemented = "true"
local invalidShelterValidationResult, invalidShelterValidationReason = Compiler.CompileManifest(invalidShelterValidationFlag, definition, { Purpose = "Authoring" })
assert(invalidShelterValidationResult == nil and invalidShelterValidationReason == "InvalidShelterPlacementValidationFlag:HF_SHELTER_FOREST_EDGE",
	"Shelter placement implementation state must be an explicit boolean")

local invalidApprovedShelterList = deepClone(base)
invalidApprovedShelterList.ShelterZones[1].AllowedBuildables = "KIT_NOISE_DECOY"
local invalidApprovedShelterListResult, invalidApprovedShelterListReason = Compiler.CompileManifest(invalidApprovedShelterList, definition, { Purpose = "Authoring" })
assert(invalidApprovedShelterListResult == nil and invalidApprovedShelterListReason == "InvalidApprovedShelterBuildables:HF_SHELTER_FOREST_EDGE",
	"Malformed approved shelter lists must fail closed")

local emptyApprovedShelterList = deepClone(base)
emptyApprovedShelterList.ShelterZones[1].AllowedBuildables = {}
local emptyApprovedShelterResult, emptyApprovedShelterReason = Compiler.CompileManifest(emptyApprovedShelterList, definition, { Purpose = "Authoring" })
assert(emptyApprovedShelterResult == nil and emptyApprovedShelterReason == "EmptyApprovedShelterBuildables:HF_SHELTER_FOREST_EDGE",
	"Empty approved shelter allowlists must fail closed")

local invalidShelterBounds = deepClone(base)
invalidShelterBounds.ShelterZones[1].PlacementBounds = { CFrame = CFrame.new(), Size = Vector3.new(0, 10, 10) }
local invalidShelterBoundsResult, invalidShelterBoundsReason = Compiler.CompileManifest(invalidShelterBounds, definition, { Purpose = "Authoring" })
assert(invalidShelterBoundsResult == nil and invalidShelterBoundsReason == "InvalidShelterPlacementBounds:HF_SHELTER_FOREST_EDGE",
	"Malformed shelter footprint bounds must fail closed")

local invalidShelterInteraction = deepClone(base)
table.insert(invalidShelterInteraction.Interactions, {
	InteractionId = "INT_HF_SHELTER_BAD", TargetStableId = "INT_HF_SHELTER_BAD",
	IntentType = "ShelterPlace", RegionId = "HF_FOREST_EDGE",
	AllowedRoles = { "Survivor" }, AllowedPhases = { "Active" },
})
local invalidShelterResult, invalidShelterReason = Compiler.CompileManifest(invalidShelterInteraction, definition, { Purpose = "Authoring" })
assert(invalidShelterResult == nil and invalidShelterReason == "InvalidShelterInteraction:INT_HF_SHELTER_BAD",
	"Shelter placement interactions require a buildable identity")

local missingHazardType = deepClone(base)
missingHazardType.HazardZones[1].HazardType = nil
local missingHazardResult, missingHazardReason = Compiler.CompileManifest(missingHazardType, definition, { Purpose = "Authoring" })
assert(missingHazardResult == nil and missingHazardReason == "HazardTypeMissing:" .. base.HazardZones[1].HazardId,
	"Hazard definitions require explicit type identity")

local invalidRegion = deepClone(base)
invalidRegion.HazardZones[1].RegionId = "UNKNOWN_REGION"
local regionResult, regionReason = Compiler.CompileManifest(invalidRegion, definition, { Purpose = "Authoring" })
assert(regionResult == nil and string.find(regionReason, "InvalidOrDuplicateRecord:HazardId", 1, true) ~= nil, "Unknown hazard region must fail")

local cyclic = deepClone(base)
local firstId = cyclic.RequiredObjectives[1].ObjectiveId
local secondId = cyclic.RequiredObjectives[2].ObjectiveId
cyclic.RequiredObjectives[1].Dependencies = { secondId }
cyclic.RequiredObjectives[2].Dependencies = { firstId }
local cycleResult, cycleReason = Compiler.CompileManifest(cyclic, definition, { Purpose = "Authoring" })
assert(cycleResult == nil and cycleReason == "ObjectiveGraphCycle", "Objective cycles must fail")

local requiredDependsOnOptional = deepClone(base)
requiredDependsOnOptional.RequiredObjectives[1].Dependencies = { requiredDependsOnOptional.OptionalObjectives[1].ObjectiveId }
local optionalResult, optionalReason = Compiler.CompileManifest(requiredDependsOnOptional, definition, { Purpose = "Authoring" })
assert(optionalResult == nil and string.find(optionalReason, "RequiredObjectiveDependsOnOptional", 1, true) ~= nil, "Optional objectives must not gate required progress")

local nonSoloObjective = deepClone(base)
nonSoloObjective.RequiredObjectives[1].RequiredPlayers = 2
local soloResult, soloReason = Compiler.CompileManifest(nonSoloObjective, definition, { Purpose = "Authoring" })
assert(soloResult == nil and string.find(soloReason, "InvalidObjectiveTuning", 1, true) ~= nil, "Every required objective must be solo-completable")

print("MapManifestCompiler self-test: passed")
