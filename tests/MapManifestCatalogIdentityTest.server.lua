--!strict
-- Map manifest identity must exactly match the canonical runtime MapCatalog.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local MapCatalog = require(Services:WaitForChild("MapCatalog"))
local MapManifestCatalog = require(Services:WaitForChild("MapManifestCatalog"))

local ids = MapCatalog.GetIds()
assert(#ids == 5, "Exactly five V1 maps are required")
for _, mapId in ipairs(ids) do
	local definition = MapCatalog.Get(mapId)
	local manifest = MapManifestCatalog.Get(mapId)
	assert(definition ~= nil and manifest ~= nil, "Map definition/manifest missing: " .. mapId)
	assert(manifest.MapId == definition.MapId, "MapId mismatch: " .. mapId)
	assert(manifest.MapVersion == definition.MapVersion, "MapVersion mismatch: " .. mapId)
	assert(manifest.Pillar == definition.Pillar, "Pillar mismatch: " .. mapId)
	assert(manifest.SurvivalPillar == definition.SurvivalPillar, "SurvivalPillar mismatch: " .. mapId)
	assert(manifest.ThreatArchetypeId == definition.ThreatArchetypeId, "Threat identity mismatch: " .. mapId)
	assert(manifest.ControllerMode == definition.ControllerMode, "ControllerMode mismatch: " .. mapId)
	assert(manifest.RuntimeReady == false and manifest.ManifestStatus == "DesignOnly", "Design-only manifest must remain fail-closed: " .. mapId)
	local prefixes = {
		HollowForest = "HF",
		ForgottenValley = "FV",
		RookeryFairgrounds = "RF",
		AshglassFoundry = "AF",
		CinderlineRidge = "CR",
	}
	local candidates = manifest.SurvivorSpawnCandidates
	assert(typeof(candidates) == "table" and #candidates == 11, "Exactly eleven Survivor spawn identities required: " .. mapId)
	for index = 1, 11 do
		local expected = string.format("%s_SURVIVOR_SPAWN_%02d", prefixes[mapId], index)
		assert(candidates[index] == expected, "Canonical Survivor spawn identity mismatch: " .. expected)
	end
	local expectedResourceCounts = { HollowForest = 7, ForgottenValley = 8, RookeryFairgrounds = 7, AshglassFoundry = 7, CinderlineRidge = 8 }
	assert(typeof(manifest.ResourceNodeIds) == "table" and #manifest.ResourceNodeIds == expectedResourceCounts[mapId],
		"Canonical resource node identity count mismatch: " .. mapId)
	local seenResourceNodeIds = {}
	for _, nodeId in ipairs(manifest.ResourceNodeIds) do
		assert(string.sub(nodeId, 1, 3) == prefixes[mapId] .. "_", "Resource node identity prefix mismatch")
		assert(not seenResourceNodeIds[nodeId], "Duplicate resource node identity")
		seenResourceNodeIds[nodeId] = true
	end
	local expectedShelterCounts = { HollowForest = 2, ForgottenValley = 3, RookeryFairgrounds = 2, AshglassFoundry = 2, CinderlineRidge = 2 }
	assert(typeof(manifest.ShelterZones) == "table" and #manifest.ShelterZones == expectedShelterCounts[mapId],
		"Canonical shelter zone count mismatch: " .. mapId)
	local seenShelterIds = {}
	for _, zone in ipairs(manifest.ShelterZones) do
		assert(string.sub(zone.ZoneId, 1, 3) == prefixes[mapId] .. "_", "Shelter zone identity prefix mismatch")
		assert(not seenShelterIds[zone.ZoneId], "Duplicate shelter zone identity")
		local regionExists = false
		for _, regionId in ipairs(manifest.Regions) do if regionId == zone.RegionId then regionExists = true break end end
		assert(regionExists, "Shelter zone must reference a canonical region")
		assert(typeof(zone.CandidateAllowedBuildables) == "table" and #zone.CandidateAllowedBuildables > 0,
			"Shelter candidate buildable set required")
		seenShelterIds[zone.ZoneId] = true
	end
	local protected = manifest.ProtectedVolumes
	assert(typeof(protected) == "table" and #protected == 2, "Exactly two canonical ProtectedVolumes identities required: " .. mapId)
	assert(protected[1] == prefixes[mapId] .. "_SPAWN_PROTECTION_VOLUME", "Spawn ProtectedVolume identity mismatch: " .. mapId)
	assert(protected[2] == prefixes[mapId] .. "_FIRST_OBJECTIVE_PROTECTION_VOLUME", "First-objective ProtectedVolume identity mismatch: " .. mapId)
	assert(typeof(manifest.Interactions) == "table" and #manifest.Interactions == 6, "Six objective interactions required: " .. mapId)
	local seenInteractionIds = {}
	for _, interaction in ipairs(manifest.Interactions) do
		assert(interaction.IntentType == "Objective" and interaction.TargetStableId == interaction.InteractionId,
			"Objective interaction stable identity mismatch")
		assert(not seenInteractionIds[interaction.InteractionId], "Duplicate objective interaction identity")
		seenInteractionIds[interaction.InteractionId] = true
		assert(interaction.ProgressAmount == nil and interaction.MaxDistance == nil and interaction.CooldownSeconds == nil,
			"Unapproved interaction tuning must remain unset")
	end
end

print("MapManifestCatalogIdentity self-test: passed")
