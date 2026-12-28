--!strict
-- Executes every catalog ability through its production runtime route with deterministic fake services.
-- This verifies server dispatch, profile validation, reservation, telegraph, effect commit and status recovery;
-- it is not a Roblox Studio balance or multiplayer test.

local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local ThreatAbilityCatalog = require(Services:WaitForChild("ThreatAbilityCatalog"))
local ThreatAbilityRuntime = require(Services:WaitForChild("ThreatAbilityRuntime"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end

local mapIds = {
	"HollowForest",
	"ForgottenValley",
	"RookeryFairgrounds",
	"AshglassFoundry",
	"CinderlineRidge",
}
local expectedByMap = {
	HollowForest = 5,
	ForgottenValley = 4,
	RookeryFairgrounds = 4,
	AshglassFoundry = 4,
	CinderlineRidge = 4,
}
local totalAbilities = 0

for _, mapId in ipairs(mapIds) do
	local mapVersion = mapId .. "_RUNTIME_TEST_1"
	local threatPlayer = { UserId = 1001 }
	local survivorPlayer = { UserId = 2001 }
	local players = {}
	threatPlayer.Parent = players
	survivorPlayer.Parent = players
	players.GetPlayerByUserId = function(_, userId)
		if userId == threatPlayer.UserId then return threatPlayer end
		if userId == survivorPlayer.UserId then return survivorPlayer end
		return nil
	end

	local roles = {
		IsThreat = function(_, candidate) return candidate.UserId == threatPlayer.UserId end,
		IsSurvivor = function(_, candidate) return candidate.UserId == survivorPlayer.UserId end,
	}
	local regionFolder = Instance.new("Folder")
	regionFolder.Name = "HazardZones"
	local region = Instance.new("Part")
	region.Name = "REGION_TEST"
	region:SetAttribute("RegionId", "REGION_TEST")
	region.Anchored = true
	region.Parent = regionFolder
	local protectedVolumes = Instance.new("Folder")
	protectedVolumes.Name = "ProtectedVolumes"

	local hazardEffects = {}
	local hazards = {
		CreateEffectFingerprint = function(matchId, map, version, definitionId, targetId, state, expiresAt, signature)
			return table.concat({ matchId, map, version, definitionId, targetId, state, tostring(expiresAt), signature }, "|")
		end,
		ApplyHazard = function(_, matchId, envelope)
			hazardEffects[envelope.EffectId] = { Status = "Succeeded", Snapshot = { EffectId = envelope.EffectId, State = envelope.State } }
			return "Succeeded", hazardEffects[envelope.EffectId].Snapshot, nil
		end,
		ClearHazard = function(_, matchId, effectId)
			local record = hazardEffects[effectId]
			if record == nil then return "Rejected", nil, "EffectNotFound" end
			record.Status = "Cleared"
			return "Succeeded", record.Snapshot, nil
		end,
		GetHazardStatus = function(_, matchId, effectId)
			local record = hazardEffects[effectId]
			if record == nil then return "Rejected", nil, "EffectNotFound" end
			return "Succeeded", record, nil
		end,
		GetReadiness = function()
			return { PendingEffectCount = 0 }, nil
		end,
		ValidateEffectDefinition = function() return true, nil end,
	}
	local combatEffects = {}
	local combat = {
		GetReadiness = function() return true, nil end,
		ApplyEffect = function(_, matchId, _targetPlayer, envelope)
			combatEffects[envelope.EffectId] = {
				Status = "Succeeded",
				Snapshot = { EffectId = envelope.EffectId, TargetUserId = envelope.TargetUserId },
			}
			return "Succeeded", combatEffects[envelope.EffectId].Snapshot, nil
		end,
		GetEffectStatus = function(_, matchId, effectId)
			local record = combatEffects[effectId]
			if record == nil then return "NotFound", nil, "EffectNotFound" end
			return "Found", record, nil
		end,
	}
	local movementEffects = {}
	local movement = {
		InitializeMatch = function() return true, {}, nil end,
		GetReadiness = function() return true, nil end,
		ApplyMovement = function(_, match, version, phaseRevision, player, effectId, fingerprint, targetPosition, parameters)
			local existing = movementEffects[effectId]
			if existing ~= nil then
				if existing.Fingerprint ~= fingerprint then return "Conflict", nil, "FingerprintConflict" end
				return "AlreadyApplied", existing.Snapshot, nil
			end
			local snapshot = { EffectId = effectId, Mode = parameters.Mode, TargetPosition = targetPosition }
			movementEffects[effectId] = { Fingerprint = fingerprint, Status = "Succeeded", Snapshot = snapshot }
			return "Succeeded", snapshot, nil
		end,
		GetMovementStatus = function(_, match, effectId, fingerprint)
			local record = movementEffects[effectId]
			if record == nil then return "NotFound", nil, "EffectNotFound" end
			if record.Fingerprint ~= fingerprint then return "Conflict", nil, "FingerprintConflict" end
			return "Found", record, nil
		end,
		SetMatchPaused = function() return true, nil end,
		DestroyMatch = function() return true, nil end,
		Destroy = function() return true, nil end,
	}
	local definitions = ThreatAbilityCatalog.GetMapAbilities(mapId)
	assert(typeof(definitions) == "table", "Threat ability definitions missing for " .. mapId)
	expect(#definitions, expectedByMap[mapId], mapId .. " ability count")
	totalAbilities += #definitions

	local profiles = {}
	local definitionsById = {}
	for _, definition in ipairs(definitions) do
		definitionsById[definition.AbilityId] = definition
		local profile = {
			MapId = mapId,
			MapVersion = mapVersion,
			AbilityId = definition.AbilityId,
			CatalogVersion = definition.CatalogVersion,
			DefinitionVersion = definition.DefinitionVersion,
			CatalogStatus = "Approved",
			NumericTuningApproved = true,
			ProfileVersion = "RUNTIME_TEST_PROFILE_1",
			CooldownSeconds = 10,
			ResourceCost = 1,
			TelegraphSeconds = 1,
			ActiveSeconds = 2,
			RangeStuds = 100,
			MaxTargets = 1,
			RequireLineOfSight = false,
			CooldownStartPolicy = "OnEffectCommit",
			ResourceConsumptionPolicy = "OnEffectCommit",
			TargetingMode = definition.TargetingMode,
			EffectRoute = definition.EffectRoute,
			TelegraphEffectDefinitionId = definition.EffectDefinitionId,
			TelegraphEffectDefinitionVersion = "1",
			EffectDefinitionId = definition.EffectDefinitionId,
			EffectDefinitionVersion = "1",
			AllowedRegionIds = { "REGION_TEST" },
		}
		if definition.EffectRoute == "Combat" then
			profile.CombatEffectDefinitionId = "COMBAT_" .. definition.AbilityId
			profile.CombatEffectDefinitionVersion = "1"
			profile.TargetRole = if definition.AbilityId == "AF_TEMPERED_HIDE" then "Threat" else "Survivor"
		end
		if definition.AbilityId == "HF_ROOT_SNARE" or definition.AbilityId == "HF_POUNCE" then
			profile.EffectParameters = { TargetWalkSpeed = 8 }
		end
		if definition.AbilityId == "HF_POUNCE" then
			profile.MovementParameters = {
				Mode = "Pounce", Speed = 50, VerticalSpeed = 10,
				MaxTravelStuds = 100, DirectionMode = "Horizontal",
			}
		elseif definition.AbilityId == "AF_RIPPER_CHARGE" then
			profile.MovementParameters = {
				Mode = "Charge", Speed = 50, VerticalSpeed = 0,
				MaxTravelStuds = 100, DirectionMode = "Horizontal",
			}
		end
		profiles[definition.AbilityId] = profile
	end

	local resourcePolicy = {
		MapId = mapId,
		MapVersion = mapVersion,
		ThreatUserId = threatPlayer.UserId,
		PolicyStatus = "Approved",
		NumericTuningApproved = true,
		PolicyVersion = "RUNTIME_TEST_RESOURCE_1",
		InitialBalance = 1000,
		MaximumBalance = 1000,
		RegenerationPerSecond = 0,
	}
	local configProvider = {
		GetResourcePolicy = function(_, requestedMapId, requestedMapVersion, userId)
			if requestedMapId ~= mapId or requestedMapVersion ~= mapVersion or userId ~= threatPlayer.UserId then
				return "Unavailable", nil, "ResourcePolicyMismatch"
			end
			return "Found", resourcePolicy, nil
		end,
		GetAbilityProfile = function(_, requestedMapId, requestedMapVersion, abilityId)
			if requestedMapId ~= mapId or requestedMapVersion ~= mapVersion then return "Unavailable", nil, "MapMismatch" end
			local profile = profiles[abilityId]
			if profile == nil then return "Unavailable", nil, "ProfileMissing" end
			return "Found", profile, nil
		end,
	}
	local targetResolver = {
		ValidateMapContext = function() return true, nil end,
		ResolveTarget = function(_, context, player, definition, aimHint, profile)
			local targetIds = {}
			local targetPlayers = {}
			if profile.TargetRole == "Survivor" then
				table.insert(targetIds, survivorPlayer.UserId)
				table.insert(targetPlayers, survivorPlayer)
			elseif profile.TargetRole == "Threat" and definition.TargetingMode == "Self" then
				table.insert(targetIds, threatPlayer.UserId)
				table.insert(targetPlayers, threatPlayer)
			end
			return {
				RegionId = "REGION_TEST",
				RegionInstance = region,
				Position = Vector3.new(0, 0, 20),
				TargetUserIds = targetIds,
				TargetPlayers = targetPlayers,
				TargetingMode = definition.TargetingMode,
				TargetFingerprint = mapId .. ":" .. definition.AbilityId,
			}, nil
		end,
		GetCoarseIntel = function(_, context, player, definition, target)
			return { Hints = {}, AbilityId = definition.AbilityId }, nil
		end,
	}

	local now = 100
	local runtime = ThreatAbilityRuntime.new({
		Players = players,
		RoleService = roles,
		MapHazardService = hazards,
		CombatService = combat,
		MovementService = movement,
		AbilityConfigProvider = configProvider,
		TargetResolver = targetResolver,
		Now = function() return now end,
		Clock = function() return now + 1000 end,
		IsInstance = function(value) return typeof(value) == "table" and value.ClassName ~= nil end,
		IsPlayer = function(candidate) return typeof(candidate) == "table" and candidate.UserId ~= nil end,
	})
	local context = {
		MatchId = "MATCH_" .. mapId .. "_RUNTIME_TEST",
		MapId = mapId,
		MapVersion = mapVersion,
		Phase = "Active",
		PhaseRevision = 1,
		RosterRevision = 1,
		ThreatUserId = threatPlayer.UserId,
		ControllerMode = definitions[1].ControllerMode,
		MapContext = {
			MapId = mapId,
			MapVersion = mapVersion,
			HazardZones = regionFolder,
			ProtectedVolumes = protectedVolumes,
		},
	}
	local ready, readiness = runtime:ValidateMapReadiness(context, definitions)
	expect(ready, true, mapId .. " runtime readiness")
	expect(readiness.AbilityProfileCount, #definitions, mapId .. " validated profile count")

	for index, definition in ipairs(definitions) do
		local requestSuffix = mapId .. "_" .. definition.AbilityId
		local status, reservation, reserveReason = runtime:ValidateAndReserve(
			context, threatPlayer, definition, nil,
			"CLIENT_" .. requestSuffix,
			"REQUEST_" .. requestSuffix,
			"EFFECT_" .. requestSuffix
		)
		expect(status, "Succeeded", definition.AbilityId .. " reservation")
		assert(reservation ~= nil, definition.AbilityId .. " reservation missing")
		local telegraphStatus = runtime:StartTelegraph(
			context, threatPlayer, definition, reservation,
			"REQUEST_" .. requestSuffix,
			"EFFECT_" .. requestSuffix
		)
		expect(telegraphStatus, "Succeeded", definition.AbilityId .. " telegraph")
		now += 20
		local commitStatus, commitSnapshot, commitReason = runtime:CommitEffect(
			context, threatPlayer, definition, reservation,
			"REQUEST_" .. requestSuffix,
			"EFFECT_" .. requestSuffix
		)
		expect(commitStatus, "Succeeded", definition.AbilityId .. " effect route (reason="
	.. tostring(commitReason) .. ", snapshot=" .. tostring(commitSnapshot and commitSnapshot.Status) .. ")")
		local effectStatus = runtime:GetEffectStatus(context.MatchId, "EFFECT_" .. requestSuffix)
		expect(effectStatus, "Found", definition.AbilityId .. " effect reconciliation")
	end
	local destroyed, destroyReason = runtime:DestroyMatch(context.MatchId, "AllRoutesTested")
	expect(destroyed, true, mapId .. " runtime cleanup")
	expect(destroyReason, nil, mapId .. " runtime cleanup reason")
	expect(runtime:Destroy(), true, mapId .. " runtime destroy")
	regionFolder:Destroy()
	protectedVolumes:Destroy()
end

expect(totalAbilities, 21, "total V1 Threat abilities")
print("ThreatAbilityAllRoutesTest: all 21 catalog abilities executed through their server runtime routes")
