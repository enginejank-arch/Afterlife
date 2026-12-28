--!strict
-- Verifies every V1 ability's canonical telegraph definition is registered and reversible.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local ThreatAbilityCatalog = require(Services:WaitForChild("ThreatAbilityCatalog"))
local MonsterEffectCatalog = require(Services:WaitForChild("MonsterEffectCatalog"))
local DisasterEffectCatalog = require(Services:WaitForChild("DisasterEffectCatalog"))
local MapHazardService = require(Services:WaitForChild("MapHazardService"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then error(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual)) end
end

local mapSpecs = {
	{ Id = "HollowForest", Mode = "EmbodiedHunter", Definitions = MonsterEffectCatalog.GetForMap("HollowForest") },
	{ Id = "ForgottenValley", Mode = "EnvironmentController", Definitions = DisasterEffectCatalog.GetForMap("ForgottenValley") },
	{ Id = "RookeryFairgrounds", Mode = "EmbodiedHunter", Definitions = MonsterEffectCatalog.GetForMap("RookeryFairgrounds") },
	{ Id = "AshglassFoundry", Mode = "EmbodiedHunter", Definitions = MonsterEffectCatalog.GetForMap("AshglassFoundry") },
	{ Id = "CinderlineRidge", Mode = "EnvironmentController", Definitions = DisasterEffectCatalog.GetForMap("CinderlineRidge") },
}
local count = 0
local now = 100

for _, spec in ipairs(mapSpecs) do
	local matchId = "MATCH_EFFECT_COVERAGE_" .. spec.Id
	local mapVersion = spec.Id .. "_EFFECT_TEST_1"
	local zones = Instance.new("Folder")
	zones.Name = "HazardZones"
	local region = Instance.new("Folder")
	region.Name = "REGION_TEST"
	local warnings = Instance.new("Folder")
	warnings.Name = "HazardWarnings"
	warnings.Parent = region
	local warningPart = Instance.new("Part")
	warningPart.Name = "WarningMarker"
	warningPart.Anchored = true
	warningPart.Parent = warnings
	local warningEmitter = Instance.new("ParticleEmitter")
	warningEmitter.Name = "WarningEmitter"
	warningEmitter.Enabled = false
	warningEmitter.Parent = warningPart
	region.Parent = zones

	local service = MapHazardService.new({ Clock = function() return now end })
	local context = {
		MatchId = matchId,
		MapId = spec.Id,
		MapVersion = mapVersion,
		ControllerMode = spec.Mode,
		ThreatUserId = 1001,
		Phase = "Active",
		PhaseRevision = 1,
		RosterRevision = 1,
	}
	local mapContext = {
		MapId = spec.Id,
		MapVersion = mapVersion,
		HazardZones = zones,
		Manifest = { Regions = { "REGION_TEST" } },
	}
	local initialized, initializeReason = service:Initialize(context, mapContext, spec.Definitions)
	expect(initialized, true, spec.Id .. " hazard service initialization")
	expect(initializeReason, nil, spec.Id .. " hazard initialization reason")

	local abilities = ThreatAbilityCatalog.GetMapAbilities(spec.Id)
	for _, ability in ipairs(abilities) do
		local requiresActiveMapEffect = ability.EffectRoute == "MapHazard" or ability.EffectRoute == "Movement"
		local valid, validationReason = service:ValidateEffectDefinition(matchId, ability.EffectDefinitionId, requiresActiveMapEffect)
		expect(valid, true, spec.Id .. " " .. ability.AbilityId .. " telegraph definition")
		expect(validationReason, nil, spec.Id .. " " .. ability.AbilityId .. " effect validation reason")
		local effectId = "TELEGRAPH_" .. spec.Id .. "_" .. ability.AbilityId
		local applied, _, applyReason = service:ApplyHazard(matchId, {
			EffectId = effectId,
			EffectDefinitionId = ability.EffectDefinitionId,
			EffectDefinitionVersion = "TEST_1",
			MapVersion = mapVersion,
			RegionId = "REGION_TEST",
			TargetId = "REGION_TEST",
			SourceUserId = 1001,
			PhaseRevision = 1,
			State = "Warning",
			ExpiresAt = now + 5,
			PayloadFingerprint = "WARNING_" .. effectId,
		})
		expect(applied, "Succeeded", spec.Id .. " " .. ability.AbilityId .. " warning application: " .. tostring(applyReason))
		local cleared, _, clearReason = service:ClearHazard(matchId, effectId, "TestCleanup")
		expect(cleared, "Succeeded", spec.Id .. " " .. ability.AbilityId .. " warning cleanup: " .. tostring(clearReason))
		count += 1
	end
	local readiness = service:GetReadiness(matchId)
	expect(readiness.PendingEffectCount, 0, spec.Id .. " pending telegraph effects")
	expect(service:DestroyMatch(matchId, "CoverageTest"), true, spec.Id .. " hazard match cleanup")
	expect(service:Destroy(), true, spec.Id .. " hazard service destroy")
	zones:Destroy()
end

expect(count, 21, "all five maps telegraph definitions")
print("ThreatEffectCatalogCoverageTest: all 21 map-specific telegraph definitions validated and cleared")
