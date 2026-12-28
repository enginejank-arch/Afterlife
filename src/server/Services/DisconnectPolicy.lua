--!strict
-- RUINED SEASON | Pure, versioned disconnect policy.
-- MatchService owns phase transitions; this module returns decisions only.
-- Grace deadlines are supplied by trusted server configuration, never by clients.

local Policy = {}
-- OD-021/022 approve ownership and high-level disconnect semantics, not the
-- exact executable policy/grace configuration. Production provider rejects
-- this candidate version until the owner-approved implementation is supplied.
Policy.Version = "RS_DISCONNECT_CANDIDATE_V1"

local TERMINAL_STATES = table.freeze({
	Escaped = true,
	Eliminated = true,
	DisconnectedTerminal = true,
	MatchComplete = true,
})

local RESTORABLE_STATES = table.freeze({
	Active = true,
	Revived = true,
	Downed = true,
})

local function isFinite(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
end

local function isPositiveInteger(value: any): boolean
	return isFinite(value) and value > 0 and value % 1 == 0
end

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function findParticipant(snapshot: any, userId: number): any?
	local participants = snapshot.Participants
	if typeof(participants) ~= "table" then return nil end
	if typeof(participants[userId]) == "table" then return participants[userId] end
	for _, participant in ipairs(participants) do
		if typeof(participant) == "table" and participant.UserId == userId then
			return participant
		end
	end
	return nil
end

local function participantState(participant: any): string?
	if typeof(participant) ~= "table" then return nil end
	return participant.ParticipationState or participant.State
end

local function rejected(reason: string, currentState: string?): (string, string?, string, nil, string)
	return "RejectStaleEvent", currentState, "Unchanged", nil, reason
end

function Policy.Evaluate(snapshot: any, disconnectEvent: any, policyVersion: string)
	if typeof(snapshot) ~= "table" or typeof(disconnectEvent) ~= "table"
		or not nonEmpty(policyVersion)
		or not nonEmpty(snapshot.MatchId)
		or not isPositiveInteger(snapshot.RosterRevision)
		or disconnectEvent.MatchId ~= snapshot.MatchId
		or (disconnectEvent.RosterRevision ~= nil
			and disconnectEvent.RosterRevision ~= snapshot.RosterRevision)
		or (snapshot.DisconnectPolicyVersion ~= nil and snapshot.DisconnectPolicyVersion ~= policyVersion) then
		return rejected("InvalidOrStalePolicyContext", nil)
	end
	if policyVersion ~= Policy.Version then
		return "RecoveryPending", nil, "RecoveryPending", nil, "UnsupportedDisconnectPolicyVersion"
	end

	local eventType = disconnectEvent.Type
	if eventType == "InfrastructureFailure" then
		-- Infrastructure incidents are match-scoped and need not name a player.
		return "RecoveryPending", nil, "RecoveryPending", nil, "InfrastructureFailure"
	end
	if not isPositiveInteger(disconnectEvent.UserId) then
		return rejected("DisconnectUserIdRequired", nil)
	end
	local participant = findParticipant(snapshot, disconnectEvent.UserId)
	if participant == nil then return rejected("ParticipantNotInLockedRoster", nil) end
	local currentState = participantState(participant)
	local role = participant.Role
	if role ~= "Threat" and role ~= "Survivor" then
		return rejected("InvalidParticipantRole", currentState)
	end

	if eventType == "Disconnect" then
		if TERMINAL_STATES[currentState] then
			return rejected("ParticipantAlreadyTerminal", currentState)
		end
		if snapshot.Phase == "Lobby" or snapshot.Phase == "Preparation" then
			return "AbortPreStart", "DisconnectedTerminal", "AbortedNoContest", nil, "DisconnectBeforeActive"
		end
		if not nonEmpty(disconnectEvent.DisconnectId)
			or not isFinite(disconnectEvent.GraceDeadline)
			or not isFinite(disconnectEvent.OccurredAt)
			or disconnectEvent.GraceDeadline < disconnectEvent.OccurredAt then
			return "RecoveryPending", currentState, "RecoveryPending", nil, "GraceDeadlineRequired"
		end
		if (currentState == "DisconnectedPending" or currentState == "Disconnected"
			or currentState == "ReconnectPending")
			and (participant.DisconnectId ~= disconnectEvent.DisconnectId
				or participant.DisconnectGraceDeadline ~= disconnectEvent.GraceDeadline) then
			return rejected("ConflictingDisconnectEvent", currentState)
		end
		if role == "Threat" then
			return "PauseMatch", "DisconnectedPending", "Paused", disconnectEvent.GraceDeadline, nil
		end
		return "MarkDisconnectedPending", "DisconnectedPending", "Unchanged", disconnectEvent.GraceDeadline, nil
	end

	if eventType == "VerifiedRejoin" then
		if disconnectEvent.AdmissionVerified ~= true
			or disconnectEvent.ProfileLeaseVerified ~= true
			or disconnectEvent.MapVersion ~= snapshot.MapVersion
			or disconnectEvent.RosterRevision ~= snapshot.RosterRevision then
			return rejected("ReconnectAdmissionOrIdentityUnverified", currentState)
		end
		if currentState ~= "DisconnectedPending" and currentState ~= "Disconnected"
			and currentState ~= "ReconnectPending" then
			return rejected("ParticipantNotPendingReconnect", currentState)
		end
		if not nonEmpty(participant.DisconnectId)
			or disconnectEvent.DisconnectId ~= participant.DisconnectId then
			return rejected("DisconnectIdentityMismatch", currentState)
		end
		local restoreState = participant.StateBeforeDisconnect
		if not RESTORABLE_STATES[restoreState] then
			return rejected("CanonicalRestoreStateUnavailable", currentState)
		end
		if restoreState == "Downed" and snapshot.DownedEnabled ~= true then
			return rejected("DownedStateNotEnabled", currentState)
		end
		return "RejoinAccepted", restoreState,
			if role == "Threat" then "Resume" else "Unchanged", nil, nil
	end

	if eventType == "GraceExpired" then
		if currentState ~= "DisconnectedPending" and currentState ~= "Disconnected"
			and currentState ~= "ReconnectPending" then
			return rejected("ParticipantNotDisconnectedPending", currentState)
		end
		if not nonEmpty(disconnectEvent.DisconnectId)
			or disconnectEvent.DisconnectId ~= participant.DisconnectId
			or not isFinite(disconnectEvent.GraceDeadline)
			or disconnectEvent.GraceDeadline ~= participant.DisconnectGraceDeadline
			or not isFinite(disconnectEvent.Now)
			or disconnectEvent.Now < disconnectEvent.GraceDeadline then
			return rejected("StaleOrEarlyGraceExpiry", currentState)
		end
		if role == "Threat" then
			return "ThreatForfeit", "DisconnectedTerminal", "SurvivorVictory", nil, "ThreatDisconnectGraceExpired"
		end
		return "MarkDisconnectedTerminal", "DisconnectedTerminal", "Unchanged", nil, "SurvivorDisconnectGraceExpired"
	end

	return rejected("UnknownDisconnectEventType", currentState)
end

return table.freeze(Policy)
