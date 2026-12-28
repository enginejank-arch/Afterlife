--!strict
-- Immutable participant outcome and contribution facts are derived only from
-- canonical objective contributors and successfully committed Threat operations.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Builder = require(Services:WaitForChild("MatchResultSnapshotBuilder"))

local matchRecord = {
	MatchId = "result-builder-01",
	MapId = "HollowForest",
	RosterRevision = 7,
	RosterUserIds = { 1001, 2001, 2002 },
	PartyGroups = {},
}
local matchSnapshot = {
	MatchId = "result-builder-01",
	MapId = "HollowForest",
	MapVersion = "HF_V1_TEST",
	ThreatUserId = 1001,
	ThreatArchetypeId = "WARDEN",
	ControllerMode = "EmbodiedHunter",
	Phase = "Active",
	PhaseRevision = 2,
	IsPaused = true,
	StartedAt = 100,
	EndedAt = 220,
	ReachedActive = true,
	ResultDefinitionVersion = "RS_RESULT_V1_TEST",
	PolicyRevision = "RS_POLICY_TEST",
	SurvivorVictoryPolicyVersion = "RS_SVP_AT_LEAST_ONE_ESCAPED_CANDIDATE_V1",
	DisconnectPolicyVersion = "RS_DISCONNECT_V1_TEST",
	ThreatSnapshot = {
		MatchId = "result-builder-01",
		MapId = "HollowForest",
		MapVersion = "HF_V1_TEST",
		RosterRevision = 7,
		ThreatUserId = 1001,
		Phase = "Active",
		PhaseRevision = 2,
		IsPaused = true,
		Requests = {
			{ UserId = 1001, AbilityRequestId = "threat-op-1", State = "Applied" },
			{ UserId = 1001, AbilityRequestId = "threat-op-1", State = "Applied" }, -- duplicate snapshot identity
			{ UserId = 1001, AbilityRequestId = "threat-op-2", State = "Rejected" },
		},
	},
}
local participantSnapshot = {
	MatchId = "result-builder-01",
	RosterRevision = 7,
	MapVersion = "HF_V1_TEST",
	Phase = "Active",
	PhaseRevision = 2,
	IsPaused = true,
	Participants = {
		{ UserId = 1001, Role = "Threat", ParticipationState = "Active" },
		{ UserId = 2001, Role = "Survivor", ParticipationState = "Escaped" },
		{ UserId = 2002, Role = "Survivor", ParticipationState = "Active" },
	},
}
local objectiveSnapshot = {
	Outcome = {
		MatchId = "result-builder-01",
		MapId = "HollowForest",
		MapVersion = "HF_V1_TEST",
		RosterRevision = 7,
		IsPaused = true,
		ExtractionReady = true,
	},
	Objectives = {
		{ ObjectiveId = "S_01", MapId = "HollowForest", ObjectiveType = "Primary", ContributorUserIds = { 2001, 2001 } },
		{ ObjectiveId = "T_01", MapId = "HollowForest", ObjectiveType = "Threat", ContributorUserIds = { 1001 } },
	},
}

local built = Builder.Build(matchRecord, "SurvivorVictory", matchSnapshot, participantSnapshot, objectiveSnapshot, "AtLeastOneIndividualEscape")
assert(built.Result ~= nil, "Immutable result is required")
local participants = {}
for _, participant in ipairs(built.Result.Participants) do participants[participant.UserId] = participant end
assert(participants[1001].Outcome == "SurvivorVictory" and participants[1001].IndividualOutcome == "ThreatDefeat", "Threat individual outcome mismatch")
assert(participants[1001].RewardEligible == true and participants[1001].ValidatedContribution.ThreatAbilitiesResolved == 1, "Only unique committed Threat ability operations count")
assert(participants[2001].IndividualOutcome == "Escaped", "Escaped state must be preserved")
assert(participants[2001].RewardEligible == true and participants[2001].ValidatedContribution.ObjectiveContributions == 1, "Unique validated Survivor objective must count once")
assert(participants[2001].ValidatedContribution.SuccessfulEscapes == 1, "Individual escape contribution must be present")
assert(participants[2002].IndividualOutcome == "Survived" and participants[2002].RewardEligible == false, "No-action Survivor must not receive a fabricated eligibility fact")
assert(participantSnapshot.Participants[2].RewardEligible == nil, "Builder must not mutate canonical participant state")

local originalObjectiveVersion = objectiveSnapshot.Outcome.MapVersion
objectiveSnapshot.Outcome.MapVersion = "STALE_MAP_VERSION"
local objectiveOk, objectiveReason = pcall(
	Builder.Build, matchRecord, "SurvivorVictory", matchSnapshot, participantSnapshot, objectiveSnapshot
)
assert(objectiveOk == false and string.find(tostring(objectiveReason), "TerminalObjectiveSnapshotIdentityMismatch", 1, true) ~= nil,
	"Builder must reject objective facts from a different map version")
objectiveSnapshot.Outcome.MapVersion = originalObjectiveVersion

local originalParticipantRosterRevision = participantSnapshot.RosterRevision
participantSnapshot.RosterRevision = 8
local participantOk, participantReason = pcall(
	Builder.Build, matchRecord, "SurvivorVictory", matchSnapshot, participantSnapshot, objectiveSnapshot
)
assert(participantOk == false and string.find(tostring(participantReason), "TerminalParticipantSnapshotIdentityMismatch", 1, true) ~= nil,
	"Builder must reject participant facts from a different roster revision")
participantSnapshot.RosterRevision = originalParticipantRosterRevision

local originalThreatRosterRevision = matchSnapshot.ThreatSnapshot.RosterRevision
matchSnapshot.ThreatSnapshot.RosterRevision = 6
local threatOk, threatReason = pcall(
	Builder.Build, matchRecord, "SurvivorVictory", matchSnapshot, participantSnapshot, objectiveSnapshot
)
assert(threatOk == false and string.find(tostring(threatReason), "TerminalThreatSnapshotIdentityMismatch", 1, true) ~= nil,
	"Builder must reject Threat facts from a different roster revision")
matchSnapshot.ThreatSnapshot.RosterRevision = originalThreatRosterRevision

local aborted = Builder.Build(matchRecord, "AbortedNoContest", matchSnapshot, participantSnapshot, objectiveSnapshot, "MatchAbortedBeforeActive")
for _, participant in ipairs(aborted.Result.Participants) do
	assert(participant.RewardEligible == false, "Pre-start abort must not issue ordinary rewards")
end
print("MatchResultSnapshotBuilderTest: participant outcomes and validated contribution facts passed")
