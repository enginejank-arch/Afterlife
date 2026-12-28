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
end

print("MapManifestCatalogIdentity self-test: passed")
