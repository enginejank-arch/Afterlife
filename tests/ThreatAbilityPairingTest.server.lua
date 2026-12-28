--!strict
-- Regression coverage for all five canonical Threat/map/controller/effect pairings.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Catalog = require(Services:WaitForChild("ThreatAbilityCatalog"))
local MonsterEffects = require(Services:WaitForChild("MonsterEffectCatalog"))
local DisasterEffects = require(Services:WaitForChild("DisasterEffectCatalog"))

local expected = {
	HollowForest = { Archetype = "WARDEN", Mode = "EmbodiedHunter", Count = 5, Pillar = "Monster" },
	ForgottenValley = { Archetype = "TEMPEST", Mode = "EnvironmentController", Count = 4, Pillar = "Disaster" },
	RookeryFairgrounds = { Archetype = "BELLMAN", Mode = "EmbodiedHunter", Count = 4, Pillar = "Monster" },
	AshglassFoundry = { Archetype = "BREAKER", Mode = "EmbodiedHunter", Count = 4, Pillar = "Monster" },
	CinderlineRidge = { Archetype = "WILDFIRE", Mode = "EnvironmentController", Count = 4, Pillar = "Disaster" },
}

local seen = {}
local total = 0
for mapId, expectation in pairs(expected) do
	local profile = Catalog.GetMapProfile(mapId)
	assert(profile ~= nil, "Missing map profile: " .. mapId)
	assert(profile.ThreatArchetypeId == expectation.Archetype, "Threat identity mismatch: " .. mapId)
	assert(profile.ControllerMode == expectation.Mode, "Controller mode mismatch: " .. mapId)
	local abilities = Catalog.GetMapAbilities(mapId)
	assert(typeof(abilities) == "table" and #abilities == expectation.Count, "Ability count mismatch: " .. mapId)
	local effectCatalog = if expectation.Pillar == "Monster" then MonsterEffects.GetForMap(mapId) else DisasterEffects.GetForMap(mapId)
	assert(typeof(effectCatalog) == "table", "Missing effect catalog: " .. mapId)
	for _, ability in ipairs(abilities) do
		assert(ability.MapId == mapId and ability.ThreatArchetypeId == expectation.Archetype, "Ability identity mismatch: " .. ability.AbilityId)
		assert(ability.ControllerMode == expectation.Mode, "Ability controller mismatch: " .. ability.AbilityId)
		assert(not seen[ability.AbilityId], "Duplicate ability identity: " .. ability.AbilityId)
		seen[ability.AbilityId] = true
		local adapter = effectCatalog[ability.EffectDefinitionId]
		assert(adapter ~= nil, "Missing warning/effect adapter: " .. ability.AbilityId .. " -> " .. tostring(ability.EffectDefinitionId))
		assert(adapter.MapId == mapId and typeof(adapter.Apply) == "function" and typeof(adapter.Clear) == "function", "Invalid adapter contract: " .. ability.AbilityId)
		assert(typeof(adapter.Pause) == "function" and typeof(adapter.Resume) == "function",
			"Effect adapter pause/resume contract missing: " .. ability.AbilityId)
		if ability.EffectRoute == "MapHazard" or ability.EffectRoute == "Movement" then
			assert(adapter.SupportsActive == true, "Active map effect route is warning-only: " .. ability.AbilityId)
		end
		total += 1
	end
end
assert(total == 21, "Exactly 21 V1 ability pairings are required")
print(string.format("ThreatAbilityPairingTest: all %d catalogued map/effect pairings are registered", total))
