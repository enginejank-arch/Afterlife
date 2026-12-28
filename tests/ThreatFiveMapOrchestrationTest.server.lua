--!strict
-- Five-map ThreatService orchestration test with an injected deterministic executor.
-- This proves role/map/controller/allowlist flow for all 21 definitions; it does not
-- claim that Roblox world effects or authored map assets were executed.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local ThreatService = require(Services:WaitForChild("ThreatService"))
local Catalog = require(Services:WaitForChild("ThreatAbilityCatalog"))

local maps = {
	{ Id = "HollowForest", Count = 5 },
	{ Id = "ForgottenValley", Count = 4 },
	{ Id = "RookeryFairgrounds", Count = 4 },
	{ Id = "AshglassFoundry", Count = 4 },
	{ Id = "CinderlineRidge", Count = 4 },
}
local operation = 0
local runtime = { Effects = {} }
function runtime:ValidateAndReserve(context, player, definition, aim, clientId, requestId, effectId)
	return "Succeeded", { ReservationId = requestId, EffectId = effectId }, nil
end
function runtime:StartTelegraph(_context, _player, _definition, _reservation, _requestId, effectId)
	return "Succeeded", { DurationSeconds = 0, EffectId = effectId }, nil
end
function runtime:CommitEffect(_context, _player, definition, reservation, _requestId, effectId)
	local result = { Status = "Succeeded", Snapshot = { EffectId = effectId, AbilityId = definition.AbilityId } }
	self.Effects[effectId] = result
	return "Succeeded", result, nil
end
function runtime:GetEffectStatus(_context, effectId)
	local result = self.Effects[effectId]
	if result then return "Found", result, nil end
	return "NotFound", nil, "EffectNotFound"
end
function runtime:ReleaseReservation(_context, _reservation, _reason) return true end
function runtime:CancelTelegraph(_context, _requestId, _reason) return true end

for index, map in ipairs(maps) do
	local profile = Catalog.GetMapProfile(map.Id)
	assert(profile ~= nil, "Missing profile: " .. map.Id)
	local abilities = Catalog.GetMapAbilities(map.Id)
	assert(#abilities == map.Count, "Ability count mismatch: " .. map.Id)
	local threatUserId = 10000 + index
	local survivorUserId = 20000 + index
	local service = ThreatService.new({
		Players = {},
		RoleService = { IsThreat = function(_self, player) return player.UserId == threatUserId end },
		AbilityCatalog = {
			GetMapProfile = Catalog.GetMapProfile,
			ValidateManifest = Catalog.ValidateManifest,
			IsProductionReady = function(_mapId) return true, nil end,
			Get = Catalog.Get,
			GetMapAbilities = Catalog.GetMapAbilities,
		},
		AbilityRuntime = runtime,
		Now = os.clock,
		IsPlayer = function(player) return typeof(player) == "table" and typeof(player.UserId) == "number" end,
		OperationIdFactory = function() operation += 1 return "rs-threat-test-" .. tostring(operation) end,
	})
	local manifest = {
		MapId = map.Id, MapVersion = "TEST_MAP_V1",
		ThreatArchetypeId = profile.ThreatArchetypeId,
		ControllerMode = profile.ControllerMode,
		ThreatAbilities = (function() local ids = {} for _, ability in ipairs(abilities) do table.insert(ids, ability.AbilityId) end return ids end)(),
		RuntimeReady = true, PrototypeOnly = false, NumericTuningApproved = true,
	}
	local context = {
		MatchId = "threat-five-map-" .. map.Id, MapId = map.Id, MapVersion = "TEST_MAP_V1",
		Phase = "Active", PhaseRevision = 1, RosterRevision = 1,
	}
	local assignments = {
		[threatUserId] = { UserId = threatUserId, Role = "Threat", ThreatRole = profile.ThreatArchetypeId },
		[survivorUserId] = { UserId = survivorUserId, Role = "Survivor" },
	}
	local status, snapshot, reason = service:Initialize(context, { Manifest = manifest }, assignments, { Purpose = "Production" })
	assert(status == "Succeeded", "Initialize failed for " .. map.Id .. ": " .. tostring(reason))
	assert(snapshot.ThreatUserId == threatUserId and snapshot.ControllerMode == profile.ControllerMode, "Controller identity mismatch: " .. map.Id)
	local threatPlayer = { UserId = threatUserId }
	local survivorPlayer = { UserId = survivorUserId }
	local denied = service:RequestAbility(survivorPlayer, abilities[1].AbilityId, "survivor-forged-request")
	assert(denied == "Rejected", "Survivor request must be rejected: " .. map.Id)
	for abilityIndex, ability in ipairs(abilities) do
		local requestStatus, requestSnapshot = service:RequestAbility(
			threatPlayer, ability.AbilityId, "request-" .. map.Id .. "-" .. tostring(abilityIndex)
		)
		assert(requestStatus == "Succeeded" and requestSnapshot.State == "Applied",
			"Ability orchestration failed: " .. map.Id .. "/" .. ability.AbilityId .. ":" .. tostring(requestStatus))
	end
	local threatSnapshot = service:GetThreatSnapshot(context.MatchId)
	assert(threatSnapshot ~= nil and #threatSnapshot.Requests == map.Count, "Request ledger incomplete: " .. map.Id)
	assert(service:DestroyMatch(context.MatchId, "TestComplete") == true, "Threat cleanup failed: " .. map.Id)
	service:Destroy()
end
print("ThreatFiveMapOrchestrationTest: all five pairings and 21 ability requests passed in injected-runtime harness")
