--!strict
-- RUINED SEASON | Immutable result candidate validator.
-- Validates structural/roster invariants only. Winner and outcome semantics are
-- supplied by the separately approved SurvivorVictory/Disconnect policies.

local Validator = {}

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function isInteger(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge and value % 1 == 0
end

function Validator.ValidateCandidate(candidate: any, matchRecord: any, outcome: string): (boolean, string?)
	if typeof(candidate) ~= "table" or typeof(matchRecord) ~= "table"
		or not nonEmpty(matchRecord.MatchId) or not nonEmpty(outcome) then
		return false, "InvalidResultContext"
	end
	if candidate.MatchId ~= matchRecord.MatchId then return false, "ResultMatchIdentityMismatch" end
	if not nonEmpty(candidate.ResultId) or not nonEmpty(candidate.ResultFingerprint)
		or not nonEmpty(candidate.ResultDefinitionVersion) then
		return false, "ResultIdentityOrVersionMissing"
	end
	if not isInteger(candidate.ResultRevision) or candidate.ResultRevision < 1
		or not isInteger(candidate.RosterRevision) or candidate.RosterRevision < 1 then
		return false, "InvalidResultRevision"
	end
	if candidate.Outcome ~= outcome then return false, "ResultOutcomeMismatch" end
	if matchRecord.MapId ~= nil and candidate.MapId ~= matchRecord.MapId then
		return false, "ResultMapIdentityMismatch"
	end
	if matchRecord.ThreatArchetypeId ~= nil and candidate.ThreatArchetypeId ~= matchRecord.ThreatArchetypeId then
		return false, "ResultThreatIdentityMismatch"
	end
	if matchRecord.RosterRevision ~= nil and candidate.RosterRevision ~= matchRecord.RosterRevision then
		return false, "ResultRosterRevisionMismatch"
	end
	local participants = candidate.Participants
	if typeof(participants) ~= "table" then return false, "ResultParticipantsMissing" end
	local participantKeys = {}
	for key in pairs(participants) do
		if not isInteger(key) or key < 1 then return false, "InvalidResultParticipantArray" end
		table.insert(participantKeys, key)
	end
	table.sort(participantKeys)
	local participantCount = #participantKeys
	local seen = {}
	local threatCount = 0
	local survivorCount = 0
	for expectedIndex, key in ipairs(participantKeys) do
		if key ~= expectedIndex then return false, "InvalidResultParticipantArray" end
		local participant = participants[key]
		if typeof(participant) ~= "table" or not isInteger(participant.UserId)
			or participant.UserId <= 0 then return false, "InvalidResultParticipant" end
		if seen[participant.UserId] then return false, "DuplicateResultParticipant" end
		seen[participant.UserId] = true
		if participant.Role == "Threat" then
			threatCount += 1
		elseif participant.Role == "Survivor" then
			survivorCount += 1
		else
			return false, "InvalidResultParticipantRole"
		end
	end
	if participantCount < 2 or participantCount > 12 or threatCount ~= 1
		or survivorCount < 1 or survivorCount > 11 then
		return false, "InvalidResultRoster"
	end
	return true, nil
end

return table.freeze(Validator)
