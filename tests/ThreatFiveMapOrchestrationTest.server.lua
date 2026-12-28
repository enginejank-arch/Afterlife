--!strict
-- Five-map ThreatService orchestration coverage using an injected deterministic executor.
-- This validates authorization and orchestration for 21 ability definitions; it is not
-- evidence that physical map assets or live effect adapters have been Studio-executed.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local ThreatService = require(Services:WaitForChild("ThreatService"))
local Catalog = require(Services:WaitForChild("ThreatAbilityCatalog"))

local expected = {
	{ MapId = "HollowForest", Count = 5 },
	{ MapId = "ForgottenValley", Count = 4 },
	{ MapId = "RookeryFairgrounds", Count = 4 },
	{ MapId = "AshglassFoundry", Count = 4 },
	{ MapId = "CinderlineRidge", Count = 4 },
}
local nextOperation = 0
local runtime = { Effects = {} }
function runtime:ValidateAndReserve(context, player, definition, _aim, _clientId, requestId, effectId)
	return "Succeeded", { MatchId = context.MatchId, UserId = player.UserId, AbilityId = definition.AbilityId, AbilityRequestId = requestId, EffectId = effectId }, nil
end
function runtime:StartTelegraph(_context, _player, _definition, _reservation, requestId, effectId)
	return "Succeeded", { AbilityRequestId = requestId, EffectId = effectId, DurationSeconds = 0 }, nil
end
function runtime:CommitEffect(_context, _player, definition, _reservation, requestId, effectId)
	local result = { Status = "Succeeded", Snapshot = { EffectId = effectId, AbilityRequestId = requestId, AbilityId = definition.AbilityId } }
	self.Effects[effectId] = result
	return "Succeeded", result, nil
end
function runtime:GetEffectStatus(_matchId, effectId)
	local result = self.Effects[effectId]
	if result ~= nil then return "Found", result, nil end
	return "NotFound", nil, "EffectNotFound"
end
function runtime:ReleaseReservation(_context, _reservation, _reason) return true end
function runtime:CancelTelegraph(_context, _requestId, _reason) return true end
function runtime:SetMatchPaused(_matchId, _paused) return true, nil end
function runtime:DestroyMatch(_matchId, _reason) return true, nil end
function runtime:ValidateMapReadiness(context, definitions)
	return true, {
		MatchId = context.MatchId,
		MapId = context.MapId,
		MapVersion = context.MapVersion,
		AbilityProfileCount = #definitions,
	}, nil
end

local total = 0
for index, entry in ipairs(expected) do
	local profile = Catalog.GetMapProfile(entry.MapId)
	assert(profile ~= nil, "Missing canonical Threat profile: " .. entry.MapId)
	local definitions = Catalog.GetMapAbilities(entry.MapId)
	assert(typeof(definitions) == "table" and #definitions == entry.Count, "Ability count mismatch: " .. entry.MapId)
	local threatUserId = 10000 + index
	local survivorUserId = 20000 + index
	local roles = {
		IsThreat = function(_self, player) return player.UserId == threatUserId end,
	}
	local service = ThreatService.new({
		Players = {},
		RoleService = roles,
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
		OperationIdFactory = function()
			nextOperation += 1
			return "threat-test-operation-" .. tostring(nextOperation)
		end,
	})
	local abilityIds = {}
	for _, definition in ipairs(definitions) do table.insert(abilityIds, definition.AbilityId) end
	local context = {
		MatchId = "threat-orchestration-" .. entry.MapId,
		MapId = entry.MapId,
		MapVersion = "AUTHORED-TEST-V1",
		Phase = "Active",
		PhaseRevision = 1,
		RosterRevision = 1,
	}
	local manifest = {
		MapId = context.MapId,
		MapVersion = context.MapVersion,
		ThreatArchetypeId = profile.ThreatArchetypeId,
		ControllerMode = profile.ControllerMode,
		ThreatAbilities = abilityIds,
		RuntimeReady = true,
		PrototypeOnly = false,
		NumericTuningApproved = true,
	}
	local assignments = {
		[threatUserId] = { UserId = threatUserId, Role = "Threat", ThreatRole = profile.ThreatArchetypeId },
		[survivorUserId] = { UserId = survivorUserId, Role = "Survivor" },
	}
	local initialized, _, initializeReason = service:Initialize(context, { Manifest = manifest }, assignments, { Purpose = "Production" })
	assert(initialized == "Succeeded", "Threat initialization failed for " .. entry.MapId .. ": " .. tostring(initializeReason))
	local controller = { UserId = threatUserId }
	local survivor = { UserId = survivorUserId }
	local forgedStatus = service:RequestAbility(survivor, abilityIds[1], "survivor-forged")
	assert(forgedStatus == "Rejected", "Survivor ability request must be denied for " .. entry.MapId)
	for abilityIndex, abilityId in ipairs(abilityIds) do
		local status, snapshot, reason = service:RequestAbility(controller, abilityId,
			"request-" .. entry.MapId .. "-" .. tostring(abilityIndex))
		assert(status == "Succeeded" and snapshot.State == "Applied",
			"Ability orchestration did not apply " .. entry.MapId .. "/" .. abilityId .. ": " .. tostring(reason))
		total += 1
	end
	local threatSnapshot = service:GetThreatSnapshot(context.MatchId)
	assert(threatSnapshot ~= nil and #threatSnapshot.Requests == entry.Count, "Threat request ledger incomplete: " .. entry.MapId)
	local destroyed, destroyReason = service:DestroyMatch(context.MatchId, "TestComplete")
	assert(destroyed == true, "Threat cleanup failed: " .. tostring(destroyReason))
	service:Destroy()
end
assert(total == 21, "Expected exactly 21 successful Threat orchestration requests")
print(string.format("ThreatFiveMapOrchestrationTest: %d map/ability orchestration cases completed", total))
