--!strict
-- Candidate policy algorithm test with a deliberately injected fake test provider.
-- This does not approve AtLeastOneEscaped for production; the real provider rejects candidate versions.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Coordinator = require(Services:WaitForChild("MatchOutcomeCoordinator"))
local SurvivorVictoryPolicy = require(Services:WaitForChild("SurvivorVictoryPolicy"))
local DisconnectPolicy = require(Services:WaitForChild("DisconnectPolicy"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end

local participantSnapshot = {
	MatchId = "MATCH_OUTCOME_TEST",
	RosterRevision = 1,
	MapVersion = "HF_MAP_TEST_1",
	Phase = "Active",
	PhaseRevision = 2,
	IsPaused = false,
	Participants = {
		{ UserId = 1001, Role = "Threat", ParticipationState = "Active" },
		{ UserId = 2001, Role = "Survivor", ParticipationState = "Escaped" },
		{ UserId = 2002, Role = "Survivor", ParticipationState = "Active" },
	},
}
local participants = {
	GetReadiness = function() return true, nil end,
	GetOutcomeSnapshot = function() return "Found", participantSnapshot, nil end,
}
local objectives = {
	GetOutcomeSnapshot = function(_self, matchId: string)
		return {
			MatchId = matchId,
			MapId = "HollowForest",
			MapVersion = "HF_MAP_TEST_1",
			RosterRevision = 1,
			IsPaused = participantSnapshot.IsPaused,
			ExtractionReady = true,
			Objectives = {},
		}
	end,
}
local policyProvider = {
	GetPolicies = function()
		return "Found", {
			PolicyRevision = "OWNER-APPROVED-TEST-1",
			SurvivorVictoryPolicyVersion = SurvivorVictoryPolicy.Version,
			DisconnectPolicyVersion = DisconnectPolicy.Version,
			DisconnectGraceSeconds = 15,
			ResultDefinitionVersion = "OWNER-APPROVED-RESULT-TEST-1",
		}, nil
	end,
}
local coordinator = Coordinator.new({
	SurvivorStateService = participants,
	ObjectiveService = objectives,
	SurvivorVictoryPolicy = SurvivorVictoryPolicy,
	DisconnectPolicy = DisconnectPolicy,
	PolicyProvider = policyProvider,
	Now = function() return 100 end,
	OperationIdFactory = function(matchId, userId, operationType)
		return table.concat({ matchId, tostring(userId), operationType }, ":")
	end,
})
local context = {
	MatchId = "MATCH_OUTCOME_TEST",
	MapId = "HollowForest",
	MapVersion = "HF_MAP_TEST_1",
	RosterRevision = 1,
	Phase = "Active",
	PhaseRevision = 2,
	IsPaused = false,
}
local initialized, _, initializeReason = coordinator:Initialize(context)
expect(initialized, "Succeeded", "outcome initialization")
expect(initializeReason, nil, "outcome initialization reason")
local readiness, readinessReason = coordinator:GetReadiness(context)
expect(readiness, true, "candidate algorithm test readiness: " .. tostring(readinessReason))

local storedCandidate = {
	MatchId = context.MatchId,
	MapId = context.MapId,
	MapVersion = context.MapVersion,
	RosterRevision = context.RosterRevision,
	Outcome = "SurvivorVictory",
	PolicyRevision = "OWNER-APPROVED-TEST-1",
	SurvivorVictoryPolicyVersion = SurvivorVictoryPolicy.Version,
	DisconnectPolicyVersion = DisconnectPolicy.Version,
	ResultDefinitionVersion = "OWNER-APPROVED-RESULT-TEST-1",
}
expect(coordinator:ValidateStoredCandidate(context, storedCandidate), true, "stored candidate current approved policy")
local stalePolicyCandidate = table.clone(storedCandidate)
stalePolicyCandidate.PolicyRevision = "STALE_POLICY_REVISION"
local stalePolicyValid, stalePolicyReason = coordinator:ValidateStoredCandidate(context, stalePolicyCandidate)
expect(stalePolicyValid, false, "stale stored policy rejected")
expect(stalePolicyReason, "StoredFinalizationPolicyVersionMismatch", "stale stored policy reason")

local originalMapVersion = participantSnapshot.MapVersion
participantSnapshot.MapVersion = "HF_STALE_VERSION"
local staleIdentityStatus, _, staleIdentityReason = coordinator:GetCanonicalSnapshot(context, {})
expect(staleIdentityStatus, "Conflict", "stale participant identity status")
expect(staleIdentityReason, "CanonicalParticipantSnapshotIdentityMismatch", "stale participant identity reason")
participantSnapshot.MapVersion = originalMapVersion

local originalPhaseRevision = participantSnapshot.PhaseRevision
participantSnapshot.PhaseRevision = 1
local stalePhaseStatus, _, stalePhaseReason = coordinator:GetCanonicalSnapshot(context, {})
expect(stalePhaseStatus, "Pending", "stale participant phase status")
expect(stalePhaseReason, "CanonicalParticipantPhaseRevisionStale", "stale participant phase reason")
participantSnapshot.PhaseRevision = originalPhaseRevision

local wrongContext = table.clone(context)
wrongContext.RosterRevision = 2
local contextStatus, _, contextReason = coordinator:GetCanonicalSnapshot(wrongContext, {})
expect(contextStatus, "Conflict", "changed context status")
expect(contextReason, "OutcomeMatchContextConflict", "changed context reason")

local originalObjectiveGetOutcomeSnapshot = objectives.GetOutcomeSnapshot
objectives.GetOutcomeSnapshot = function(matchId: string)
	local snapshot = originalObjectiveGetOutcomeSnapshot(matchId)
	snapshot.MapVersion = "HF_STALE_OBJECTIVE_VERSION"
	return snapshot
end
local staleObjectiveStatus, _, staleObjectiveReason = coordinator:GetCanonicalSnapshot(context, {})
expect(staleObjectiveStatus, "Conflict", "stale objective identity status")
expect(staleObjectiveReason, "ObjectiveSnapshotIdentityMismatch", "stale objective identity reason")
objectives.GetOutcomeSnapshot = originalObjectiveGetOutcomeSnapshot

local originalObjectivePause = participantSnapshot.IsPaused
local originalObjectiveGetOutcomeSnapshot = objectives.GetOutcomeSnapshot
participantSnapshot.IsPaused = true
objectives.GetOutcomeSnapshot = function(_self, matchId: string)
	local snapshot = originalObjectiveGetOutcomeSnapshot(_self, matchId)
	snapshot.IsPaused = false
	return snapshot
end
context.IsPaused = true
local stalePauseStatus, _, stalePauseReason = coordinator:GetCanonicalSnapshot(context, {})
expect(stalePauseStatus, "Pending", "stale objective pause status")
expect(stalePauseReason, "CanonicalParticipantPauseStateStale", "canonical participant pause-state reason")
context.IsPaused = false
participantSnapshot.IsPaused = originalObjectivePause
objectives.GetOutcomeSnapshot = originalObjectiveGetOutcomeSnapshot

local originalGetPolicies = policyProvider.GetPolicies
policyProvider.GetPolicies = function()
	local status, policies, policyReason = originalGetPolicies()
	policies.DisconnectPolicyVersion = "RS_DISCONNECT_FUTURE_OWNER_VERSION"
	return status, policies, policyReason
end
local unsupportedReady, unsupportedReason = coordinator:GetReadiness(context)
expect(unsupportedReady, false, "unimplemented policy version readiness")
expect(unsupportedReason, "DisconnectPolicyImplementationMismatch", "unimplemented policy reason")
policyProvider.GetPolicies = originalGetPolicies

local decision, snapshot, reason = coordinator:Evaluate(context, {})
expect(decision, "SurvivorVictory", "individual escape victory")
expect(snapshot.ExtractionReady, true, "objective extraction readiness")
expect(snapshot.Participants[2].ParticipationState, "Escaped", "individual escape state")
expect(reason, "AtLeastOneIndividualEscape", "escape outcome reason")

context.IsPaused = true
participantSnapshot.IsPaused = true
local pausedDecision, _, pausedReason = coordinator:Evaluate(context, {})
expect(pausedDecision, "Pending", "paused match outcome")
expect(pausedReason, "MatchPaused", "paused match reason")
context.IsPaused = false
participantSnapshot.IsPaused = false

participantSnapshot = {
	MatchId = context.MatchId,
	RosterRevision = context.RosterRevision,
	MapVersion = context.MapVersion,
	Phase = context.Phase,
	PhaseRevision = context.PhaseRevision,
	IsPaused = false,
	Participants = {
		{ UserId = 1001, Role = "Threat", ParticipationState = "Active" },
		{ UserId = 2001, Role = "Survivor", ParticipationState = "Eliminated" },
		{ UserId = 2002, Role = "Survivor", ParticipationState = "DisconnectedTerminal" },
	},
}
local noSurvivorsDecision = coordinator:Evaluate(context, {})
expect(noSurvivorsDecision, "ThreatVictory", "all survivors terminal")

participantSnapshot = {
	MatchId = context.MatchId,
	RosterRevision = context.RosterRevision,
	MapVersion = context.MapVersion,
	Phase = context.Phase,
	PhaseRevision = context.PhaseRevision,
	IsPaused = false,
	Participants = {
		{ UserId = 1001, Role = "Threat", ParticipationState = "Active" },
		{ UserId = 2001, Role = "Survivor", ParticipationState = "Active" },
	},
}
local timeoutDecision, _, timeoutReason = coordinator:Evaluate(context, { DeadlineReached = true })
expect(timeoutDecision, "ThreatVictory", "timeout outcome")
expect(timeoutReason, "ExtractionDeadlineExpiredWithoutEscape", "timeout reason")

local abortDecision = coordinator:Evaluate(context, { PreStartAborted = true })
expect(abortDecision, "AbortedNoContest", "pre-start abort outcome")
local forfeitDecision = coordinator:Evaluate(context, { ThreatForfeit = true })
expect(forfeitDecision, "SurvivorVictory", "threat disconnect forfeit")

expect(coordinator:DestroyMatch(context.MatchId), true, "outcome match cleanup")
expect(coordinator:Destroy(), true, "outcome coordinator cleanup")
print("MatchOutcomeCoordinatorTest: canonical victory, timeout, abort and pause rules passed")
