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

local function countUniqueThreatOperations(threatSnapshot: any, userId: number): number
	local seen = {}
	local count = 0
	for _, request in ipairs(threatSnapshot and threatSnapshot.Requests or {}) do
		local state = request.State
		if request.UserId == userId and nonEmpty(request.AbilityRequestId)
			and (state == "Applied" or state == "Committed" or state == "Succeeded") then
			if not seen[request.AbilityRequestId] then
				seen[request.AbilityRequestId] = true
				count += 1
			end
		end
	end
	return count
end

local function countUniqueObjectiveContributions(objectiveSnapshot: any, userId: number): number
	local seen = {}
	local count = 0
	for _, objective in ipairs(objectiveSnapshot and objectiveSnapshot.Objectives or {}) do
		if objective.ObjectiveType == "Survivor" and nonEmpty(objective.ObjectiveId) then
			local contributed = false
			for _, contributorUserId in ipairs(objective.ContributorUserIds or {}) do
				if contributorUserId == userId then contributed = true break end
			end
			if contributed and not seen[objective.ObjectiveId] then
				seen[objective.ObjectiveId] = true
				count += 1
			end
		end
	end
	return count
end

local function individualOutcome(outcome: string, participant: any): string
	if outcome == "AbortedNoContest" then return "NoContest" end
	if participant.Role == "Threat" then
		return if outcome == "SurvivorVictory" then "ThreatDefeat" else "ThreatVictory"
	end
	if participant.ParticipationState == "Escaped" then return "Escaped" end
	if participant.ParticipationState == "Eliminated" then return "Eliminated" end
	if participant.ParticipationState == "DisconnectedTerminal" then return "Disconnected" end
	if outcome == "SurvivorVictory" then return "Survived" end
	return "ThreatVictory"
end

local function buildResultParticipants(snapshot: any, expectedUserIds: {number},
	outcome: string, threatUserId: number, threatSnapshot: any, objectiveSnapshot: any)
	local sourceParticipants = participantArray(snapshot, expectedUserIds)
	local output = {}
	for _, participant in ipairs(sourceParticipants) do
		local contribution = {
			ObjectiveContributions = if participant.Role == "Survivor"
				then countUniqueObjectiveContributions(objectiveSnapshot, participant.UserId) else 0,
			SuccessfulEscapes = if participant.Role == "Survivor"
				and participant.ParticipationState == "Escaped" then 1 else 0,
			ThreatAbilitiesResolved = if participant.UserId == threatUserId
				then countUniqueThreatOperations(threatSnapshot, participant.UserId) else 0,
		}
		local eligible = outcome ~= "AbortedNoContest"
			and (contribution.ObjectiveContributions > 0 or contribution.SuccessfulEscapes > 0
				or contribution.ThreatAbilitiesResolved > 0)
		local enriched = cloneSerializable(participant)
		enriched.Outcome = outcome
		enriched.IndividualOutcome = individualOutcome(outcome, participant)
		enriched.RewardEligible = eligible
		enriched.ValidatedContribution = contribution
		table.insert(output, enriched)
	end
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

local function individualOutcome(role: string, state: string, teamOutcome: string): string
	if state == "Escaped" then return "Escaped" end
	if state == "Eliminated" then return "Eliminated" end
	if state == "DisconnectedTerminal" then return "Disconnected" end
	if teamOutcome == "AbortedNoContest" then return "AbortedNoContest" end
	if role == "Threat" then
		return if teamOutcome == "ThreatVictory" then "ThreatVictory" else "ThreatDefeat"
	end
	return if teamOutcome == "SurvivorVictory" then "Survived" else "Defeated"
end

local function containsUserId(values: any, userId: number): boolean
	if typeof(values) ~= "table" then return false end
	for _, candidate in ipairs(values) do
		if candidate == userId then return true end
	end
	return false
end

local function buildContributionFacts(participants: {any}, outcome: string,
	objectiveSnapshot: any, threatSnapshot: any)
	local objectiveRows = objectiveSnapshot.Objectives
	if typeof(objectiveRows) ~= "table" then error("ObjectiveContributionFactsRequired") end
	local threatRequests = threatSnapshot and threatSnapshot.Requests or {}
	if typeof(threatRequests) ~= "table" then error("ThreatOperationFactsInvalid") end

	local objectivesByUser = {}
	for _, objective in ipairs(objectiveRows) do
		if typeof(objective) ~= "table" or not nonEmpty(objective.ObjectiveId)
			or typeof(objective.ContributorUserIds) ~= "table" then
			error("InvalidObjectiveContributionFact")
		end
		for _, userId in ipairs(objective.ContributorUserIds) do
			if typeof(userId) ~= "number" or not finite(userId) or userId <= 0 then
				error("InvalidObjectiveContributor")
			end
			local byId = objectivesByUser[userId] or {}
			byId[objective.ObjectiveId] = objective.ObjectiveType
			objectivesByUser[userId] = byId
		end
	end

	local abilitiesByUser = {}
	local seenAbilityOperations = {}
	for _, request in ipairs(threatRequests) do
		if typeof(request) ~= "table" then error("InvalidThreatOperationFact") end
		if request.State == "Applied" then
			if typeof(request.UserId) ~= "number" or not finite(request.UserId)
				or not nonEmpty(request.AbilityRequestId) then
				error("InvalidResolvedThreatOperationIdentity")
			end
			local operationKey = tostring(request.UserId) .. ":" .. request.AbilityRequestId
			if not seenAbilityOperations[operationKey] then
				seenAbilityOperations[operationKey] = true
				abilitiesByUser[request.UserId] = (abilitiesByUser[request.UserId] or 0) + 1
			end
		end
	end

	for _, participant in ipairs(participants) do
		local state = participant.ParticipationState or participant.State
		if not nonEmpty(state) or (participant.Role ~= "Threat" and participant.Role ~= "Survivor") then
			error("ParticipantOutcomeIdentityMissing")
		end
		local contribution = {}
		local objectiveCount = 0
		for objectiveId, objectiveType in pairs(objectivesByUser[participant.UserId] or {}) do
			if (participant.Role == "Threat" and objectiveType == "Threat")
				or (participant.Role == "Survivor" and objectiveType ~= "Threat") then
				objectiveCount += 1
			end
		end
		if objectiveCount > 0 then contribution.ObjectiveContributions = objectiveCount end

		local resolvedAbilities = if participant.Role == "Threat" then (abilitiesByUser[participant.UserId] or 0) else 0
		if resolvedAbilities > 0 then contribution.ThreatAbilitiesResolved = resolvedAbilities end
		if participant.Role == "Survivor" and state == "Escaped" then
			contribution.SuccessfulEscapes = 1
		end

		local eligible = next(contribution) ~= nil and outcome ~= "AbortedNoContest"
		participant.Outcome = outcome
		participant.IndividualOutcome = individualOutcome(participant.Role, state, outcome)
		participant.RewardEligible = eligible
		participant.RewardEligibilityReason = if eligible
			then "ValidatedObjectiveOrThreatOperationContribution"
			else if outcome == "AbortedNoContest" then "PreStartAbortNoOrdinaryReward" else "NoValidatedContribution"
		participant.ValidatedContribution = contribution
	end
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
	local threatSnapshot = cloneSerializable(matchSnapshot.ThreatSnapshot or {})
	local threatUserId = matchSnapshot.ThreatUserId
	if not finite(threatUserId) or threatUserId <= 0 then
		for _, participant in ipairs(participantSnapshot.Participants or {}) do
			if participant.Role == "Threat" then
				if threatUserId ~= nil then error("DuplicateThreatParticipantInResultSnapshot") end
				threatUserId = participant.UserId
			end
		end
	end
	if not finite(threatUserId) or threatUserId <= 0 then error("ThreatParticipantMissingFromResultSnapshot") end
	local participants = buildResultParticipants(
		participantSnapshot,
		matchRecord.RosterUserIds,
		outcome,
		threatUserId,
		threatSnapshot,
		objectiveSnapshot
	)
	local threatSnapshot = matchSnapshot.ThreatSnapshot or {}
	buildContributionFacts(participants, outcome, objectiveSnapshot, threatSnapshot)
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
		ThreatSnapshot = threatSnapshot,
		OutcomePolicyVersion = matchSnapshot.SurvivorVictoryPolicyVersion,
		DisconnectPolicyVersion = matchSnapshot.DisconnectPolicyVersion,
	}
end

return table.freeze(Builder)
