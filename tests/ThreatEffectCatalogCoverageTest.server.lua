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
	zones.Parent = game:GetService("Workspace")
	local region = Instance.new("Folder")
	region.Name = "REGION_TEST"
	region.Parent = zones

	local function addPart(folderName: string, partName: string): BasePart
		local folder = Instance.new("Folder")
		folder.Name = folderName
		folder.Parent = region
		local part = Instance.new("Part")
		part.Name = partName
		part.Anchored = true
		part.Parent = folder
		return part
	end
	local function addEmitter(folderName: string, emitterName: string)
		local part = addPart(folderName, folderName .. "Node")
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = emitterName
		emitter.Enabled = false
		emitter.Parent = part
		return emitter
	end

	local warningPart = addPart("HazardWarnings", "WarningMarker")
	local warningEmitter = Instance.new("ParticleEmitter")
	warningEmitter.Name = "WarningEmitter"
	warningEmitter.Enabled = false
	warningEmitter.Parent = warningPart
	addPart("RootSnareTraps", "RootTrap")
	local resonanceEmitter = addEmitter("ResonanceNodes", "ResonancePulse")
	local resonanceSound = Instance.new("Sound")
	resonanceSound.Name = "ResonanceSound"
	resonanceSound.Parent = resonanceEmitter.Parent
	addPart("MirrorLureVisuals", "MirrorLure")
	local ride = addPart("RideMechanisms", "RideMechanism")
	ride:SetAttribute("ReversibleMechanic", true)
	ride:SetAttribute("RuinedSeasonReversed", false)
	addPart("ShowtimeStage", "ShowtimeStagePart")
	local forge = addPart("ForgeControls", "ForgeControl")
	forge:SetAttribute("ThreatLockable", true)
	forge:SetAttribute("RuinedSeasonLocked", false)
	addEmitter("WindEffects", "Wind")
	local flood = Instance.new("Part")
	flood.Name = "FloodSurface"
	flood.Anchored = true
	flood.Parent = region
	flood:SetAttribute("FloodRiseStuds", 1)
	flood:SetAttribute("FloodRiseSeconds", 0.01)
	local light = addPart("PowerLights", "PowerLight")
	local pointLight = Instance.new("PointLight")
	pointLight.Parent = light
	local structural = addPart("StructuralShockBlockers", "ShockBlocker")
	structural.CanCollide = false
	structural:SetAttribute("ThreatEffectEligible", true)
	addEmitter("FuelNodes", "Fuel")
	addEmitter("SmokeEffects", "Smoke")
	local timber = addPart("FallingTimber", "Timber")
	timber:SetAttribute("FallAxis", Vector3.new(0, 1, 0))
	timber:SetAttribute("FallAngleRadians", 0.1)
	timber:SetAttribute("FallDurationSeconds", 0.01)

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

	local function applyCatalogEffect(effectId: string, ability: any, state: string, expiresAt: number)
		local signature = "THREAT_EFFECT_COVERAGE:" .. effectId
		local fingerprint = MapHazardService.CreateEffectFingerprint(
			matchId, spec.Id, mapVersion, ability.EffectDefinitionId,
			"REGION_TEST", state, expiresAt, signature
		)
		return service:ApplyHazard(matchId, {
			EffectId = effectId,
			MatchId = matchId,
			MapId = spec.Id,
			MapVersion = mapVersion,
			EffectDefinitionId = ability.EffectDefinitionId,
			EffectDefinitionVersion = "TEST_1",
			TargetId = "REGION_TEST",
			State = state,
			ExpiresAt = expiresAt,
			PayloadFingerprint = fingerprint,
			PayloadSignature = signature,
			SourceUserId = 1001,
			PhaseRevision = 1,
			TargetWalkSpeed = 8,
			TargetUserIds = {},
		})
	end

	local abilities = ThreatAbilityCatalog.GetMapAbilities(spec.Id)
	for _, ability in ipairs(abilities) do
		local requiresActiveMapEffect = ability.EffectRoute == "MapHazard" or ability.EffectRoute == "Movement"
		local valid, validationReason = service:ValidateEffectDefinition(matchId, ability.EffectDefinitionId, requiresActiveMapEffect)
		expect(valid, true, spec.Id .. " " .. ability.AbilityId .. " telegraph definition")
		expect(validationReason, nil, spec.Id .. " " .. ability.AbilityId .. " effect validation reason")
		local effectId = "TELEGRAPH_" .. spec.Id .. "_" .. ability.AbilityId
		local applied, _, applyReason = applyCatalogEffect(effectId, ability, "Warning", now + 5)
		expect(applied, "Succeeded", spec.Id .. " " .. ability.AbilityId .. " warning application: " .. tostring(applyReason))
		local cleared, _, clearReason = service:ClearHazard(matchId, effectId, "TestCleanup")
		expect(cleared, "Succeeded", spec.Id .. " " .. ability.AbilityId .. " warning cleanup: " .. tostring(clearReason))

		if ability.EffectRoute == "MapHazard" then
			local activeEffectId = "ACTIVE_" .. spec.Id .. "_" .. ability.AbilityId
			local activeStatus, _, activeReason = applyCatalogEffect(activeEffectId, ability, "Active", now + 10)
			expect(activeStatus, "Succeeded", spec.Id .. " " .. ability.AbilityId .. " active effect: " .. tostring(activeReason))
			local paused, pauseReason = service:SetMatchPaused(matchId, true)
			expect(paused, true, spec.Id .. " " .. ability.AbilityId .. " active adapter pause: " .. tostring(pauseReason))
			local resumed, resumeReason = service:SetMatchPaused(matchId, false)
			expect(resumed, true, spec.Id .. " " .. ability.AbilityId .. " active adapter resume: " .. tostring(resumeReason))
			local activeCleared, _, activeClearReason = service:ClearHazard(matchId, activeEffectId, "TestCleanup")
			expect(activeCleared, "Succeeded", spec.Id .. " " .. ability.AbilityId .. " active cleanup: " .. tostring(activeClearReason))
		end
		count += 1
	end
	task.wait(0.05)
	local readiness = service:GetReadiness(matchId)
	expect(readiness.PendingEffectCount, 0, spec.Id .. " pending telegraph effects")
	expect(service:DestroyMatch(matchId, "CoverageTest"), true, spec.Id .. " hazard match cleanup")
	expect(service:Destroy(), true, spec.Id .. " hazard service destroy")
	zones:Destroy()
end

expect(count, 21, "all five maps telegraph definitions")
print("ThreatEffectCatalogCoverageTest: all 21 telegraphs and all active MapHazard routes validated and cleared")
