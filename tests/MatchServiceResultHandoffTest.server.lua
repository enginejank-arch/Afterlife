--!strict
-- Tests the post-persistence reward activation and Results phase handoff.
-- This is a deterministic service-double test, not live Roblox verification.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local MatchService = require(Services:WaitForChild("MatchService"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual))) end
end

local function eventSignal()
	return { Connect = function() return { Disconnect = function() end } end }
end
local function fakeDomain()
	return {
		SetMatchPaused = function() return true, nil end,
		ApplyMatchPhase = function() return "Succeeded", nil, nil end,
		DestroyMatch = function() return true, nil end,
		Destroy = function() return true, nil end,
	}
end

local rewards = { ActivationCalls = 0, DeliveryCalls = 0, FailActivation = true }
function rewards:SetActiveMatch(_matchId)
	self.ActivationCalls += 1
	if self.FailActivation then return false, "InjectedRewardActivationFailure" end
	return true, nil
end
function rewards:DeliverPending(_matchId)
	self.DeliveryCalls += 1
	return "Complete", { Applied = 1 }, nil
end

local returns = { ReturnReady = { Event = eventSignal() }, ReturnCompleted = { Event = eventSignal() } }
local service = MatchService.new({
	Players = {},
	Config = { Validate = function() return true, nil end },
	RoleService = {},
	MapLoader = {},
	MapHazardService = fakeDomain(),
	WildfireSpreadService = fakeDomain(),
	DisasterEffectCatalog = { GetForMap = function() return {} end },
	MonsterEffectCatalog = { GetForMap = function() return {} end },
	ObjectiveService = { ObjectiveChanged = { Event = eventSignal() }, SetMatchPaused = function() return true end },
	RewardService = rewards,
	MatchResultsService = {},
	ReturnToHubCoordinator = returns,
	SurvivorStateService = { StateChanged = { Event = eventSignal() }, SetMatchPaused = function() return true end },
	CombatService = fakeDomain(),
	ThreatService = fakeDomain(),
	MatchOutcomeCoordinator = {},
	SurvivorStateConfigProvider = { GetConfig = function() return "Unavailable", nil, "NotUsed" end },
	CombatConfigProvider = { GetConfig = function() return "Unavailable", nil, "NotUsed" end },
	ResultSnapshotBuilder = { Build = function() error("NotUsed") end },
	OperationIdFactory = function() return "result-handoff-test-id" end,
	ScheduleDisconnectExpiry = function() return true end,
	ScheduleCleanupRetry = function() return true end,
	ScheduleResultRetry = function() return true end,
	EscapeCoordinator = { EscapeChanged = { Event = eventSignal() }, SetMatchPaused = function() return true end },
	Clock = os.clock,
})

service._match = {
	MatchId = "MATCH_RESULT_HANDOFF_TEST",
	Phase = "Active",
	PhaseRevision = 2,
	Outcome = "SurvivorVictory",
	RewardHandoffPending = true,
	ResultTransitionPending = true,
}
service._scheduleResultRetry = function(self, _outcome)
	self._resultRetryScheduled = false
	self.RetryCalls = (self.RetryCalls or 0) + 1
	return true
end
service._setPhase = function(self, phase)
	self._match.Phase = phase
	self._match.PhaseRevision += 1
	return true, nil
end

local firstOk, firstReason = service:ResolveMatch("SurvivorVictory")
expect(firstOk, false, "first activation")
expect(firstReason, "InjectedRewardActivationFailure", "first activation reason")
expect(service._match.RewardHandoffPending, true, "reward handoff remains pending")
expect(service._match.Phase, "Active", "Results phase must wait for reward activation")
expect(service.RetryCalls, 1, "retry scheduled")

rewards.FailActivation = false
local secondOk, secondReason = service:ResolveMatch("SurvivorVictory")
expect(secondOk, true, "retry activation")
expect(secondReason, nil, "retry reason")
expect(service._match.RewardHandoffPending, false, "reward handoff cleared")
expect(service._match.Phase, "Results", "Results phase committed")
expect(rewards.ActivationCalls, 2, "activation attempts")
task.wait()
expect(rewards.DeliveryCalls, 1, "pending reward delivery started")

local duplicateOk, duplicateReason = service:ResolveMatch("SurvivorVictory")
expect(duplicateOk, true, "duplicate completion")
expect(duplicateReason, nil, "duplicate completion reason")
expect(rewards.ActivationCalls, 2, "duplicate must not reactivate reward handoff")
expect(rewards.DeliveryCalls, 1, "duplicate must not start reward delivery twice")

service._match.Phase = "Active"
service._match.ResultTransitionPending = true
local phaseAttempts = 0
service._setPhase = function(self, phase)
	phaseAttempts += 1
	if phaseAttempts == 1 then return false, "InjectedPhaseSynchronizationFailure" end
	self._match.Phase = phase
	self._match.PhaseRevision += 1
	return true, nil
end
local phaseFirstOk, phaseFirstReason = service:ResolveMatch("SurvivorVictory")
expect(phaseFirstOk, false, "first Results transition")
expect(phaseFirstReason, "InjectedPhaseSynchronizationFailure", "first Results transition reason")
expect(service._match.ResultTransitionPending, true, "Results transition remains pending")
local phaseRetryOk, phaseRetryReason = service:ResolveMatch("SurvivorVictory")
expect(phaseRetryOk, true, "Results transition retry")
expect(phaseRetryReason, nil, "Results transition retry reason")
expect(service._match.Phase, "Results", "Results phase after retry")
expect(phaseAttempts, 2, "Results transition attempts")

service._match = nil
service:Destroy()
print("MatchServiceResultHandoffTest: reward activation retry, Results transition and duplicate completion passed")
