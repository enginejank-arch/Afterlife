--!strict
-- Tests the post-persistence reward activation and Results phase handoff.
-- This is a deterministic service-double test, not live Roblox verification.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local MatchService = require(Services:WaitForChild("MatchService"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual))) end
end

local function eventSignal()
	local listeners = {}
	return {
		Connect = function(_, callback)
			table.insert(listeners, callback)
			local connected = true
			return { Disconnect = function()
				if not connected then return end
				connected = false
				for i, candidate in ipairs(listeners) do
					if candidate == callback then table.remove(listeners, i) break end
				end
			end }
		end,
		Fire = function(_, ...)
			for _, callback in ipairs(table.clone(listeners)) do callback(...) end
		end,
		Destroy = function() table.clear(listeners) end,
	}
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
	ObjectiveService = {
		ObjectiveChanged = { Event = eventSignal() },
		SetMatchPaused = function() return true end,
		GetOutcomeSnapshot = function() return { ExtractionReady = false, EscapedUserIds = {}, EscapedCount = 0 } end,
	},
	RewardService = rewards,
	MatchResultsService = {},
	ReturnToHubCoordinator = returns,
	SurvivorStateService = {
		StateChanged = { Event = eventSignal() },
		SetMatchPaused = function() return true end,
		GetOutcomeSnapshot = function() return "Found", { Participants = {} }, nil end,
	},
	CombatService = fakeDomain(),
	ThreatService = {
		ApplyMatchPhase = function() return "Succeeded", nil, nil end,
		SetMatchPaused = function() return true end,
		GetThreatSnapshot = function() return { Requests = {} } end,
		DestroyMatch = function() return true end,
	},
	MatchOutcomeCoordinator = {},
	SurvivorStateConfigProvider = { GetConfig = function() return "Unavailable", nil, "NotUsed" end },
	CombatConfigProvider = { GetConfig = function() return "Unavailable", nil, "NotUsed" end },
	ResultSnapshotBuilder = { Build = function() error("NotUsed") end },
	OperationIdFactory = function() return "result-handoff-test-id" end,
	ScheduleDisconnectExpiry = function() return true end,
	ScheduleCleanupRetry = function() return true end,
	ScheduleResultRetry = function() return true end,
	EscapeCoordinator = { EscapeChanged = { Event = eventSignal() }, SetMatchPaused = function() return true end },
	CreateSignal = eventSignal,
	Spawn = function(callback) callback() end,
	Clock = os.clock,
})

service._match = {
	RosterUserIds = {},
	PhaseHistory = {},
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

local recoveryRewards = {
	ActivationCalls = 0,
	DeliveryCalls = 0,
	SetActiveMatch = function(self, _matchId)
		self.ActivationCalls += 1
		return true, nil
	end,
	DeliverPending = function(self, _matchId)
		self.DeliveryCalls += 1
		return "Complete", { Applied = 1 }, nil
	end,
}
local recoveryCandidate = {
	MatchId = "MATCH_TERMINAL_INTENT_RECOVERY",
	MapId = "HollowForest",
	MapVersion = "HF_RECOVERY_TEST_1",
	RosterRevision = 9,
	Outcome = "SurvivorVictory",
	ResultId = "RECOVERED_RESULT_1",
	ResultFingerprint = "RECOVERED_RESULT_FP_1",
}
local recoveryAggregate = {
	Result = recoveryCandidate,
	RewardPlan = { Fingerprint = "RECOVERED_REWARD_PLAN_FP_1" },
}
local recoveryResults = {
	GetFinalizationIntent = function()
		return "Found", {
			OperationId = "RECOVERY_FINALIZE_OP_1",
			Candidate = recoveryCandidate,
		}, nil
	end,
	ResumeFinalization = function()
		return "Finalized", recoveryAggregate, nil
	end,
}
local recoveryOutcome = {
	ValidateStoredCandidate = function(_self, context, candidate)
		return context.MatchId == candidate.MatchId
			and candidate.ResultFingerprint == "RECOVERED_RESULT_FP_1", nil
	end,
}
local recoveryService = MatchService.new({
	Players = {},
	Config = { Validate = function() return true, nil end },
	RoleService = {},
	MapLoader = {},
	MapHazardService = fakeDomain(),
	WildfireSpreadService = fakeDomain(),
	DisasterEffectCatalog = { GetForMap = function() return {} end },
	MonsterEffectCatalog = { GetForMap = function() return {} end },
	ObjectiveService = {
		ObjectiveChanged = { Event = eventSignal() },
		SetMatchPaused = function() return true end,
		GetOutcomeSnapshot = function() return { ExtractionReady = false, EscapedUserIds = {}, EscapedCount = 0 } end,
	},
	RewardService = recoveryRewards,
	MatchResultsService = recoveryResults,
	ReturnToHubCoordinator = {
		ReturnReady = { Event = eventSignal() },
		ReturnCompleted = { Event = eventSignal() },
	},
	SurvivorStateService = {
		StateChanged = { Event = eventSignal() },
		SetMatchPaused = function() return true end,
		GetOutcomeSnapshot = function() return "Found", { Participants = {} }, nil end,
	},
	CombatService = fakeDomain(),
	ThreatService = {
		ApplyMatchPhase = function() return "Succeeded", nil, nil end,
		SetMatchPaused = function() return true end,
		GetThreatSnapshot = function() return { Requests = {} } end,
		DestroyMatch = function() return true end,
	},
	MatchOutcomeCoordinator = recoveryOutcome,
	SurvivorStateConfigProvider = { GetConfig = function() return "Unavailable", nil, "NotUsed" end },
	CombatConfigProvider = { GetConfig = function() return "Unavailable", nil, "NotUsed" end },
	ResultSnapshotBuilder = { Build = function() error("MustNotRebuildRecoveredTerminalFacts") end },
	OperationIdFactory = function() return "recovery-test-operation-id" end,
	ScheduleDisconnectExpiry = function() return true end,
	ScheduleCleanupRetry = function() return true end,
	ScheduleResultRetry = function() return true end,
	EscapeCoordinator = { EscapeChanged = { Event = eventSignal() }, SetMatchPaused = function() return true end },
	CreateSignal = eventSignal,
	Spawn = function(callback) callback() end,
	Clock = os.clock,
})
recoveryService._match = {
	RosterUserIds = {},
	PhaseHistory = {},
	MatchId = recoveryCandidate.MatchId,
	MapId = "HollowForest",
	MapVersion = "HF_RECOVERY_TEST_1",
	RosterRevision = 9,
	Phase = "Lobby",
	PhaseRevision = 1,
	RuntimeContext = {
		MatchId = recoveryCandidate.MatchId,
		MapId = "HollowForest",
		MapVersion = "HF_RECOVERY_TEST_1",
		RosterRevision = 9,
		Phase = "Lobby",
		PhaseRevision = 1,
	},
	MatchRecord = {
		MatchId = recoveryCandidate.MatchId,
		MapId = "HollowForest",
		MapVersion = "HF_RECOVERY_TEST_1",
		RosterRevision = 9,
	},
	IsPaused = false,
	FinalizationIntentPending = true,
}
recoveryService._setGameplayPaused = function(self, paused)
	self._match.IsPaused = paused
	return true, nil
end
recoveryService._setPhase = function(self, phase)
	self._match.Phase = phase
	self._match.PhaseRevision += 1
	return true, nil
end
local recoveryOk, recoveryReason = recoveryService:ResumePendingFinalization()
expect(recoveryOk, true, "resume durable terminal intent")
expect(recoveryReason, nil, "resume durable terminal intent reason")
expect(recoveryService._match.Outcome, "SurvivorVictory", "recovered outcome")
expect(recoveryService._match.ResultAggregate, recoveryAggregate, "recovered result aggregate")
expect(recoveryService._match.Phase, "Results", "recovered match enters Results")
expect(recoveryRewards.ActivationCalls, 1, "recovered reward activation")
expect(recoveryRewards.DeliveryCalls, 1, "recovered rewards delivered")

-- A result aggregate already committed under an earlier approved policy version
-- remains immutable and must still be delivered after the live policy register
-- advances. Recovery must not re-evaluate its historical winner.
recoveryResults.GetFinalizationIntent = function()
	return "AlreadyFinalized", recoveryAggregate, nil
end
recoveryOutcome.ValidateStoredCandidate = function()
	error("FinalizedHistoricalOutcomeMustNotBeReevaluated")
end
recoveryService._match = {
	RosterUserIds = {},
	PhaseHistory = {},
	MatchId = recoveryCandidate.MatchId,
	MapId = "HollowForest",
	MapVersion = "HF_RECOVERY_TEST_1",
	RosterRevision = 9,
	Phase = "Lobby",
	PhaseRevision = 1,
	RuntimeContext = {
		MatchId = recoveryCandidate.MatchId,
		MapId = "HollowForest",
		MapVersion = "HF_RECOVERY_TEST_1",
		RosterRevision = 9,
		Phase = "Lobby",
		PhaseRevision = 1,
	},
	MatchRecord = {
		MatchId = recoveryCandidate.MatchId,
		MapId = "HollowForest",
		MapVersion = "HF_RECOVERY_TEST_1",
		RosterRevision = 9,
	},
	IsPaused = false,
	FinalizationIntentPending = true,
}
local finalizedRecoveryOk, finalizedRecoveryReason = recoveryService:ResumePendingFinalization()
expect(finalizedRecoveryOk, true, "already-finalized result recovery")
expect(finalizedRecoveryReason, nil, "already-finalized result recovery reason")
expect(recoveryService._match.Phase, "Results", "already-finalized result enters Results")
expect(recoveryRewards.ActivationCalls, 2, "finalized result reward handoff reactivated")
expect(recoveryRewards.DeliveryCalls, 2, "finalized result pending rewards delivered")

recoveryService._match.Phase = "Closed"
recoveryService:Destroy()

local noIntentResults = {
	GetFinalizationIntent = function() return "NotFound", nil, nil end,
	ResumeFinalization = function() error("NoIntentMustNotResume") end,
}
local noIntentService = MatchService.new({
	Players = {},
	Config = { Validate = function() return true, nil end },
	RoleService = {},
	MapLoader = {},
	MapHazardService = fakeDomain(),
	WildfireSpreadService = fakeDomain(),
	DisasterEffectCatalog = { GetForMap = function() return {} end },
	MonsterEffectCatalog = { GetForMap = function() return {} end },
	ObjectiveService = {
		ObjectiveChanged = { Event = eventSignal() },
		SetMatchPaused = function() return true end,
		GetOutcomeSnapshot = function() return { ExtractionReady = false, EscapedUserIds = {}, EscapedCount = 0 } end,
	},
	RewardService = recoveryRewards,
	MatchResultsService = noIntentResults,
	ReturnToHubCoordinator = {
		ReturnReady = { Event = eventSignal() },
		ReturnCompleted = { Event = eventSignal() },
	},
	SurvivorStateService = {
		StateChanged = { Event = eventSignal() },
		SetMatchPaused = function() return true end,
		GetOutcomeSnapshot = function() return "Found", { Participants = {} }, nil end,
	},
	CombatService = fakeDomain(),
	ThreatService = {
		ApplyMatchPhase = function() return "Succeeded", nil, nil end,
		SetMatchPaused = function() return true end,
		GetThreatSnapshot = function() return { Requests = {} } end,
		DestroyMatch = function() return true end,
	},
	MatchOutcomeCoordinator = recoveryOutcome,
	SurvivorStateConfigProvider = { GetConfig = function() return "Unavailable", nil, "NotUsed" end },
	CombatConfigProvider = { GetConfig = function() return "Unavailable", nil, "NotUsed" end },
	ResultSnapshotBuilder = { Build = function() error("NotUsed") end },
	OperationIdFactory = function() return "no-intent-operation" end,
	ScheduleDisconnectExpiry = function() return true end,
	ScheduleCleanupRetry = function() return true end,
	ScheduleResultRetry = function() return true end,
	EscapeCoordinator = { EscapeChanged = { Event = eventSignal() }, SetMatchPaused = function() return true end },
	CreateSignal = eventSignal,
	Spawn = function(callback) callback() end,
	Clock = os.clock,
})
noIntentService._match = {
	MatchId = "MATCH_WITHOUT_TERMINAL_INTENT",
	Phase = "Lobby",
	RuntimeContext = { MatchId = "MATCH_WITHOUT_TERMINAL_INTENT", MapId = "HollowForest", MapVersion = "HF", RosterRevision = 1 },
	MatchRecord = { MatchId = "MATCH_WITHOUT_TERMINAL_INTENT" },
}
local noIntentOk, noIntentReason = noIntentService:ResumePendingFinalization()
expect(noIntentOk, true, "no intent allows normal startup")
expect(noIntentReason, "NotFound", "no intent startup result")
expect(noIntentService._match.IsPaused, nil, "normal startup is not paused")
noIntentService._match = nil
noIntentService:Destroy()

print("MatchServiceResultHandoffTest: reward activation retry, Results phase handoff and durable intent recovery passed")
