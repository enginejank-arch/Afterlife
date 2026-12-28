--!strict
-- SurvivorStateService roster/state/idempotency tests.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local SurvivorStateService = require(Services:WaitForChild("SurvivorStateService"))

local function createSignal()
	return { Fire = function() end, Destroy = function() end }
end

local now = 100
local service = SurvivorStateService.new({
	Now = function()
		now += 1
		return now
	end,
	CreateSignal = createSignal,
})
local context = {
	MatchId = "match-state-01",
	RosterRevision = 8,
	MapVersion = "HOLLOW-FOREST-V1",
	Phase = "Active",
	PhaseRevision = 2,
}
local roster = { 1001, 2001, 2002 }
local assignments = {
	[1001] = { UserId = 1001, Role = "Threat", ThreatRole = "WARDEN" },
	[2001] = { UserId = 2001, Role = "Survivor" },
	[2002] = { UserId = 2002, Role = "Survivor" },
}
local config = {
	PolicyVersion = "RS_PARTICIPANT_STATE_V1",
	DownedEnabled = true,
	ReconnectEnabled = false,
}

local status, initial = service:Initialize(context, roster, assignments, config)
assert(status == "Succeeded" and initial ~= nil, "Valid match initialization failed")
assert(initial.Counts.ActiveSurvivorCount == 2 and initial.Counts.ThreatControllerUserId == 1001, "Initial outcome counts incorrect")
assert(table.isfrozen(initial) and table.isfrozen(initial.Participants)
	and table.isfrozen(initial.Participants[1]), "Outcome and participant snapshots must be immutable")
local repeatedOutcomeStatus, repeatedOutcome = service:GetOutcomeSnapshot(context.MatchId)
assert(repeatedOutcomeStatus == "Found" and table.isfrozen(repeatedOutcome)
	and table.isfrozen(repeatedOutcome.Participants[1]), "Repeated outcome snapshots must remain immutable")
local repeatedInit = service:Initialize(context, roster, assignments, config)
assert(repeatedInit == "AlreadyApplied", "Same match initialization must be idempotent")
local conflictingContext = table.clone(context)
conflictingContext.RosterRevision = 9
local conflictingInit = service:Initialize(conflictingContext, roster, assignments, config)
assert(conflictingInit == "Conflict", "Changed match initialization must conflict")

local downedStatus, downed = service:MarkDowned(context.MatchId, 2001, "effect-001")
assert(downedStatus == "Succeeded" and downed.ParticipationState == "Downed", "Downed transition failed")
local duplicateStatus, duplicate = service:MarkDowned(context.MatchId, 2001, "effect-001")
assert(duplicateStatus == "AlreadyApplied" and duplicate.StateRevision == downed.StateRevision, "Duplicate effect must not mutate state")
local conflictStatus = service:MarkDowned(context.MatchId, 2002, "effect-001")
assert(conflictStatus == "Conflict", "Same operation ID with a different target must conflict")

local downedOutcomeStatus, downedOutcome = service:GetOutcomeSnapshot(context.MatchId)
assert(downedOutcomeStatus == "Found" and downedOutcome.Counts.ActiveSurvivorCount == 1
	and downedOutcome.Counts.DownedSurvivorCount == 1, "Downed outcome counts incorrect")

local reviveStatus, revived = service:MarkRevived(context.MatchId, 2001, "revive-001")
assert(reviveStatus == "Succeeded" and revived.ParticipationState == "Revived", "Revive transition failed")

local escapeStatus, escaped = service:MarkEscaped(context.MatchId, 2001, "escape-001", {
	ExtractionId = "HF_EXTRACTION",
	MapVersion = context.MapVersion,
})
assert(escapeStatus == "Succeeded" and escaped.ParticipationState == "Escaped", "Individual escape transition failed")
local escapedAgain = service:MarkEscaped(context.MatchId, 2001, "escape-001", {
	ExtractionId = "HF_EXTRACTION",
	MapVersion = context.MapVersion,
})
assert(escapedAgain == "AlreadyApplied", "Duplicate escape must be idempotent")

local eliminateStatus, eliminated = service:MarkEliminated(context.MatchId, 2002, "BleedOut", "eliminate-001")
assert(eliminateStatus == "Succeeded" and eliminated.ParticipationState == "Eliminated", "Elimination transition failed")
local escapedAfterElimination = service:MarkEscaped(context.MatchId, 2002, "escape-002", {
	ExtractionId = "HF_EXTRACTION",
	MapVersion = context.MapVersion,
})
assert(escapedAfterElimination == "Rejected", "Eliminated participant cannot escape")

local disconnectStatus, disconnected = service:MarkDisconnected(context.MatchId, 1001, "disconnect-threat-001")
assert(disconnectStatus == "Succeeded" and disconnected.ParticipationState == "Disconnected", "Threat disconnect must be recorded without auto-elimination")
local finalStatus, finalSnapshot = service:GetOutcomeSnapshot(context.MatchId)
assert(finalStatus == "Found" and finalSnapshot.Counts.EscapedSurvivorCount == 1
	and finalSnapshot.Counts.EliminatedSurvivorCount == 1
	and finalSnapshot.Counts.ActiveSurvivorCount == 0
	and finalSnapshot.Counts.ThreatControllerState == "Disconnected", "Final outcome snapshot incorrect")

local reconnectRejected = service:ReconcileRejoin(context.MatchId, Instance.new("Folder"), {
	MatchId = context.MatchId,
	TransferId = "transfer-001",
})
assert(reconnectRejected == "Rejected", "Reconnect must remain disabled unless explicitly configured")

local disconnectNow = 300
local disconnectService = SurvivorStateService.new({
	Now = function() disconnectNow += 1; return disconnectNow end,
	CreateSignal = createSignal,
})
local disconnectInit = disconnectService:Initialize({
	MatchId = "match-disconnect-state",
	RosterRevision = 1,
	MapVersion = "HOLLOW-FOREST-V1",
	Phase = "Active",
	PhaseRevision = 1,
}, { 1001, 2001 }, {
	[1001] = { UserId = 1001, Role = "Threat" },
	[2001] = { UserId = 2001, Role = "Survivor" },
}, {
	PolicyVersion = "RS_PARTICIPANT_STATE_V1",
	DownedEnabled = false,
	ReconnectEnabled = false,
})
assert(disconnectInit == "Succeeded", "Disconnect fixture initialization failed")
local pendingStatus, pendingSnapshot = disconnectService:MarkDisconnectedPending(
	"match-disconnect-state", 2001, "survivor-disconnect-001", 330
)
assert(pendingStatus == "Succeeded" and pendingSnapshot.ParticipationState == "DisconnectedPending",
	"Disconnect pending transition failed")
assert(pendingSnapshot.StateBeforeDisconnect == "Active"
	and pendingSnapshot.DisconnectGraceDeadline == 330,
	"Disconnect recovery context was not preserved")
local pendingOutcomeStatus, pendingOutcome = disconnectService:GetOutcomeSnapshot("match-disconnect-state")
assert(pendingOutcomeStatus == "Found"
	and pendingOutcome.Counts.DisconnectedSurvivorCount == 1
	and pendingOutcome.Counts.ActiveSurvivorCount == 0,
	"Pending disconnect counts were incorrect")
local terminalStatus, terminalSnapshot = disconnectService:MarkDisconnectedTerminal(
	"match-disconnect-state", 2001, "survivor-disconnect-001", 330
)
assert(terminalStatus == "Succeeded"
	and terminalSnapshot.ParticipationState == "DisconnectedTerminal",
	"Disconnect grace expiry transition failed")
local duplicateTerminalStatus = disconnectService:MarkDisconnectedTerminal(
	"match-disconnect-state", 2001, "survivor-disconnect-001", 330
)
assert(duplicateTerminalStatus == "AlreadyApplied", "Disconnect expiry must be idempotent")
local changedExpiryReplay = disconnectService:MarkDisconnectedTerminal(
	"match-disconnect-state", 2001, "survivor-disconnect-001", 331
)
assert(changedExpiryReplay == "Conflict", "Changed expiry payload must conflict under the same operation ID")
disconnectService:Destroy()

local disabledNow = 200
local disabledService = SurvivorStateService.new({
	Now = function() disabledNow += 1; return disabledNow end,
	CreateSignal = createSignal,
})
local disabledConfig = table.clone(config)
disabledConfig.DownedEnabled = false
local disabledInit = disabledService:Initialize({
	MatchId = "match-no-downed",
	RosterRevision = 1,
	MapVersion = "HOLLOW-FOREST-V1",
	Phase = "Active",
	PhaseRevision = 1,
}, roster, assignments, disabledConfig)
assert(disabledInit == "Succeeded", "Explicit no-downed configuration should initialize")
local disabledDowned, _, disabledReason = disabledService:MarkDowned("match-no-downed", 2001, "effect-disabled")
assert(disabledDowned == "Rejected" and disabledReason == "DownedDisabled", "Downed must remain disabled when policy says so")
disabledService:Destroy()

local badRosterStatus = service:Initialize({
	MatchId = "bad-match",
	RosterRevision = 1,
	MapVersion = "V1",
	Phase = "Lobby",
	PhaseRevision = 1,
}, { 1, 2, 3 }, {
	[1] = { Role = "Threat" },
	[2] = { Role = "Threat" },
	[3] = { Role = "Survivor" },
}, config)
assert(badRosterStatus == "Rejected", "Multiple Threat Controllers must be rejected")

local destroyed = service:DestroyMatch(context.MatchId, "TestComplete")
assert(destroyed == true, "DestroyMatch failed")
local afterDestroy = service:GetOutcomeSnapshot(context.MatchId)
assert(afterDestroy == "NotFound", "Destroyed match state must not remain readable")
service:Destroy()
print("SurvivorStateService self-test: passed")
