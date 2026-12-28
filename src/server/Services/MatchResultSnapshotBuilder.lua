--!strict
-- RUINED SEASON | Immutable terminal result facts builder.
-- Builds only from server-owned match, participant, objective and approved policy
-- snapshots. It does not decide the winner or invent participant outcomes.

local Builder = {}

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function stableEncode(value: any, ancestors: {[table]: boolean}?): string
	local kind = typeof(value)
	if kind == "nil" then return "nil" end
	if kind == "string" then return "s" .. tostring(#value) .. ":" .. value end
	if kind == "boolean" then return if value then "b1" else "b0" end
	if kind == "number" then
		if not finite(value) then error("NonFiniteResultFact") end
		return "n" .. string.format("%.17g", value)
	end
	if kind ~= "table" then error("UnsupportedResultFact:" .. kind) end
	local seen = ancestors or {}
	if seen[value] then error("CyclicResultFacts") end
	seen[value] = true
	local keys = {}
	for key in pairs(value) do
		if typeof(key) ~= "string" and not (typeof(key) == "number" and finite(key)) then
			error("InvalidResultFactKey")
		end
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	local parts = { "t", tostring(#keys), ":" }
	for _, key in ipairs(keys) do
		table.insert(parts, stableEncode(key, seen))
		table.insert(parts, stableEncode(value[key], seen))
	end
	seen[value] = nil
	return table.concat(parts)
end

local function cloneSerializable(value: any, ancestors: {[table]: boolean}?): any
	local kind = typeof(value)
	if kind == "nil" or kind == "string" or kind == "boolean" then return value end
	if kind == "number" then
		if not finite(value) then error("NonFiniteResultFact") end
		return value
	end
	if kind ~= "table" then error("UnsupportedResultFact:" .. kind) end
	local seen = ancestors or {}
	if seen[value] then error("CyclicResultFacts") end
	seen[value] = true
	local output = {}
	for key, child in pairs(value) do
		local keyType = typeof(key)
		if keyType ~= "string" and not (keyType == "number" and finite(key) and key >= 1 and key % 1 == 0) then
			error("InvalidResultFactKey")
		end
		output[key] = cloneSerializable(child, seen)
	end
	seen[value] = nil
	return output
end

local function participantArray(snapshot: any, expectedUserIds: {number})
	if typeof(snapshot) ~= "table" or typeof(snapshot.Participants) ~= "table" then
		error("CanonicalParticipantSnapshotRequired")
	end
	local byUserId = {}
	for _, participant in ipairs(snapshot.Participants) do
		if typeof(participant) ~= "table" or typeof(participant.UserId) ~= "number"
			or not finite(participant.UserId) or participant.UserId <= 0 then
			error("InvalidCanonicalParticipant")
		end
		if byUserId[participant.UserId] ~= nil then error("DuplicateCanonicalParticipant") end
		byUserId[participant.UserId] = participant
	end
	local output = {}
	for _, userId in ipairs(expectedUserIds) do
		local participant = byUserId[userId]
		if participant == nil then error("TerminalRosterParticipantMissing:" .. tostring(userId)) end
		table.insert(output, cloneSerializable(participant))
	end
	if #output ~= #snapshot.Participants then error("TerminalParticipantRosterMismatch") end
	return output
end

function Builder.Build(matchRecord: any, outcome: string, matchSnapshot: any,
	participantSnapshot: any, objectiveSnapshot: any, outcomeReason: string?)
	if typeof(matchRecord) ~= "table" or not nonEmpty(matchRecord.MatchId)
		or not nonEmpty(outcome) or typeof(matchSnapshot) ~= "table"
		or typeof(participantSnapshot) ~= "table" or typeof(objectiveSnapshot) ~= "table" then
		error("CompleteTerminalFactsRequired")
	end
	local resultVersion = matchSnapshot.ResultDefinitionVersion
	local rosterRevision = matchRecord.RosterRevision
	local mapVersion = matchSnapshot.MapVersion
	local resultId = "RS_RESULT:" .. matchRecord.MatchId .. ":1"
	if not nonEmpty(resultVersion) or not finite(rosterRevision) or rosterRevision < 1
		or not nonEmpty(mapVersion) or not nonEmpty(matchSnapshot.ThreatArchetypeId)
		or not nonEmpty(matchSnapshot.ControllerMode) then
		error("ApprovedResultDefinitionOrMatchIdentityMissing")
	end
	local startedAt = matchSnapshot.StartedAt or matchSnapshot.CreatedAt
	local endedAt = matchSnapshot.EndedAt
	if not finite(startedAt) or not finite(endedAt) or endedAt < startedAt then
		error("InvalidMatchTerminalTimes")
	end
	if typeof(matchRecord.PartyGroups) ~= "table" then error("AuthoritativePartyGroupSnapshotRequired") end
	local participants = participantArray(participantSnapshot, matchRecord.RosterUserIds)
	local result = {
		MatchId = matchRecord.MatchId,
		ResultId = resultId,
		ResultDefinitionVersion = resultVersion,
		ResultRevision = 1,
		RosterRevision = rosterRevision,
		ResultFingerprint = "PENDING",
		Outcome = outcome,
		OutcomeReason = outcomeReason,
		MapId = matchRecord.MapId,
		MapVersion = mapVersion,
		ThreatArchetypeId = matchSnapshot.ThreatArchetypeId,
		ControllerMode = matchSnapshot.ControllerMode,
		StartedAt = startedAt,
		EndedAt = endedAt,
		DurationSeconds = endedAt - startedAt,
		Participants = participants,
		PartyGroups = cloneSerializable(matchRecord.PartyGroups),
		ObjectiveFacts = cloneSerializable(objectiveSnapshot),
		PhaseHistory = cloneSerializable(matchSnapshot.PhaseHistory or {}),
		PolicyRevision = matchSnapshot.PolicyRevision,
		SurvivorVictoryPolicyVersion = matchSnapshot.SurvivorVictoryPolicyVersion,
		DisconnectPolicyVersion = matchSnapshot.DisconnectPolicyVersion,
	}
	local fingerprintInput = cloneSerializable(result)
	fingerprintInput.ResultFingerprint = nil
	result.ResultFingerprint = stableEncode(fingerprintInput)
	return {
		Result = result,
		ParticipantSnapshot = cloneSerializable(participantSnapshot),
		ObjectiveSnapshot = cloneSerializable(objectiveSnapshot),
		ThreatSnapshot = cloneSerializable(matchSnapshot.ThreatSnapshot or {}),
		OutcomePolicyVersion = matchSnapshot.SurvivorVictoryPolicyVersion,
		DisconnectPolicyVersion = matchSnapshot.DisconnectPolicyVersion,
	}
end

return table.freeze(Builder)
