--!strict
-- RUINED SEASON | Canonical participant-snapshot victory policy.
-- Candidate only: AtLeastOneEscaped. OD-020 approves individual escape ownership,
-- not this team-victory threshold. Production provider must reject this version.
-- Extraction readiness is never treated as an individual escape.

local Policy = {}
Policy.Version = "RS_SVP_AT_LEAST_ONE_ESCAPED_CANDIDATE_V1"

local TERMINAL_STATES = table.freeze({
	Escaped = true,
	Eliminated = true,
	DisconnectedTerminal = true,
})

local PENDING_STATES = table.freeze({
	Downed = true,
	Disconnected = true,
	DisconnectedPending = true,
	ReconnectPending = true,
})

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function isPositiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value
		and value > 0 and value < math.huge and value % 1 == 0
end

local function readState(participant: any): string?
	return participant.ParticipationState or participant.State
end

function Policy.Evaluate(snapshot: any, policyVersion: string)
	if typeof(snapshot) ~= "table" or not nonEmpty(snapshot.MatchId)
		or not isPositiveInteger(snapshot.RosterRevision)
		or typeof(snapshot.Participants) ~= "table" or not nonEmpty(policyVersion) then
		return "Pending", "InvalidCanonicalOutcomeSnapshot", policyVersion
	end
	if policyVersion ~= Policy.Version then
		return "Pending", "UnsupportedSurvivorVictoryPolicyVersion", policyVersion
	end

	if snapshot.PreStartAborted == true then
		return "AbortedNoContest", "MatchAbortedBeforeActive", policyVersion
	end
	if snapshot.InfrastructureTerminalFailure == true then
		return "AbortedNoContest", "InfrastructureFailure", policyVersion
	end
	if snapshot.InfrastructureRecoveryPending == true or snapshot.RecoveryPending == true then
		return "Pending", "InfrastructureRecoveryPending", policyVersion
	end

	local survivorCount = 0
	local escapedCount = 0
	local activeCount = 0
	local pendingCount = 0
	local downedCount = 0
	local terminalCount = 0
	local threatCount = 0
	local threatState = snapshot.ThreatState

	for _, participant in pairs(snapshot.Participants) do
		if typeof(participant) ~= "table" or not isPositiveInteger(participant.UserId) then
			return "Pending", "InvalidParticipantSnapshot", policyVersion
		end
		local state = readState(participant)
		if not nonEmpty(state) then
			return "Pending", "ParticipantStateMissing", policyVersion
		end
		if participant.Role == "Threat" then
			threatCount += 1
			threatState = threatState or state
			if state ~= "Active" and state ~= "DisconnectedPending" and state ~= "Disconnected"
				and state ~= "ReconnectPending" and state ~= "DisconnectedTerminal"
				and state ~= "Forfeited" and state ~= "MatchComplete" then
				return "Pending", "UnknownThreatState", policyVersion
			end
		elseif participant.Role == "Survivor" then
			survivorCount += 1
			if state == "Escaped" then
				escapedCount += 1
				terminalCount += 1
			elseif state == "Active" or state == "Revived" then
				activeCount += 1
			elseif PENDING_STATES[state] then
				pendingCount += 1
				if state == "Downed" then downedCount += 1 end
			elseif TERMINAL_STATES[state] then
				terminalCount += 1
			else
				return "Pending", "UnknownParticipantState", policyVersion
			end
		else
			return "Pending", "InvalidParticipantRole", policyVersion
		end
	end

	if survivorCount < 1 or threatCount ~= 1 then
		return "AbortedNoContest", "InvalidCanonicalRoster", policyVersion
	end
	if snapshot.ThreatForfeit == true or threatState == "Forfeited" then
		return "SurvivorVictory", "ThreatForfeit", policyVersion
	end
	if threatState == "DisconnectedPending" or threatState == "Disconnected"
		or threatState == "ReconnectPending" then
		return "Pending", "ThreatDisconnectResolution", policyVersion
	end
	if threatState == "DisconnectedTerminal" then
		return "Pending", "ThreatForfeitDecisionRequired", policyVersion
	end
	if pendingCount > 0 then
		return "Pending",
			if downedCount > 0 then "DownedStateRequiresCombatResolution" else "PendingDisconnectResolution",
			policyVersion
	end
	if escapedCount > 0 then
		return "SurvivorVictory", "AtLeastOneIndividualEscape", policyVersion
	end
	if snapshot.DeadlineReached == true then
		return "ThreatVictory", "ExtractionDeadlineExpiredWithoutEscape", policyVersion
	end
	if activeCount == 0 and terminalCount == survivorCount then
		return "ThreatVictory", "AllSurvivorsTerminalWithoutEscape", policyVersion
	end
	return "Continue", "SurvivorsRemainEligible", policyVersion
end

return table.freeze(Policy)
