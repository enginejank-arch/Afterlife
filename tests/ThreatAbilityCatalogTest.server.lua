--!strict
-- Five-map Threat ability catalog identity and release-gate tests.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local MapCatalog = require(Services:WaitForChild("MapCatalog"))
local MapManifestCatalog = require(Services:WaitForChild("MapManifestCatalog"))
local ThreatAbilityCatalog = require(Services:WaitForChild("ThreatAbilityCatalog"))
local MonsterEffectCatalog = require(Services:WaitForChild("MonsterEffectCatalog"))
local DisasterEffectCatalog = require(Services:WaitForChild("DisasterEffectCatalog"))

local mapIds = MapCatalog.GetIds()
assert(#mapIds == 5, "Exactly five map ability kits are required")
local expectedCounts = { HollowForest = 5, ForgottenValley = 4, RookeryFairgrounds = 4, AshglassFoundry = 4, CinderlineRidge = 4 }
local totalAbilityCount = 0
for _, mapId in ipairs(mapIds) do
	local manifest = MapManifestCatalog.Get(mapId)
	assert(manifest ~= nil, "Map manifest missing: " .. mapId)
	local valid, reason = ThreatAbilityCatalog.ValidateManifest(mapId, manifest.ThreatAbilities)
	assert(valid == true, "Threat ability manifest mismatch for " .. mapId .. ": " .. tostring(reason))
	local abilities = ThreatAbilityCatalog.GetMapAbilities(mapId)
	assert(abilities ~= nil and #abilities == #manifest.ThreatAbilities, "Ability catalog incomplete for " .. mapId)
	assert(#abilities == expectedCounts[mapId], "Per-Threat V1 ability count mismatch for " .. mapId)
	totalAbilityCount += #abilities
	local mapDefinition = MapCatalog.Get(mapId)
	local effectDefinitions = if mapDefinition.ControllerMode == "EmbodiedHunter"
		then MonsterEffectCatalog.GetForMap(mapId) else DisasterEffectCatalog.GetForMap(mapId)
	local productionReady, productionReason = ThreatAbilityCatalog.IsProductionReady(mapId)
	assert(productionReady == false and productionReason == "ThreatAbilityCatalogNotProductionReady",
		"Design-only ability kit must not pass production readiness")
	for _, definition in ipairs(abilities) do
		assert(definition.CatalogStatus == "DesignOnly" and definition.NumericTuningApproved == false,
			"Ability must remain explicitly design-only")
		assert(definition.EffectDefinitionId ~= nil and definition.Telegraph ~= nil and definition.Counterplay ~= nil,
			"Ability must have an effect route, telegraph and counterplay description")
		assert(effectDefinitions[definition.EffectDefinitionId] ~= nil,
			"Ability effect definition missing for " .. definition.AbilityId .. ": " .. tostring(definition.EffectDefinitionId))
		assert(string.sub(definition.CooldownProfileId, 1, 4) == "TBD_", "Unapproved cooldown profile must remain unresolved")
	end
end

assert(totalAbilityCount == 21, "All 21 V1 Threat abilities must be represented")

local hollow = MapManifestCatalog.Get("HollowForest")
local incomplete = table.clone(hollow.ThreatAbilities)
table.remove(incomplete, 1)
local invalid, invalidReason = ThreatAbilityCatalog.ValidateManifest("HollowForest", incomplete)
assert(invalid == false and invalidReason == "ManifestAbilitySetIncomplete", "Missing map ability must fail validation")
local sparse = { [1] = hollow.ThreatAbilities[1], [3] = hollow.ThreatAbilities[3] }
local sparseValid = ThreatAbilityCatalog.ValidateManifest("HollowForest", sparse)
assert(sparseValid == false, "Sparse manifest ability arrays must fail validation")
print("ThreatAbilityCatalog self-test: passed")
