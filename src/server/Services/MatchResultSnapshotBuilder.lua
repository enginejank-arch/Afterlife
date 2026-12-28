--!strict
-- RUINED SEASON | Immutable terminal result facts builder.
-- Builds only from server-owned match, participant, objective and Threat snapshots.
-- MatchService/MatchOutcomeCoordinator determine the winner; this module never does.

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
		local keyType = typeof(key)
		if keyType ~= "string" and not (keyType == "number" and finite(key)) then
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

local function sanitizeThreatSnapshot(source: any): any
	if typeof(source) ~= "table" then return { Requests = {} } end
	local output = {
		MatchId = source.MatchId,
		MapId = source.MapId,
		MapVersion = source.MapVersion,
		RosterRevision = source.RosterRevision,
		ThreatUserId = source.ThreatUserId,
		ThreatArchetypeId = source.ThreatArchetypeId,
		ControllerMode = source.ControllerMode,
		Phase = source.Phase,
		PhaseRevision = source.PhaseRevision,
		IsPaused = source.IsPaused == true,
		ProductionReady = source.ProductionReady == true,
		Revision = source.Revision,
		Requests = {},
	}
	for _, request in ipairs(source.Requests or {}) do
		if typeof(request) ~= "table" then error("InvalidThreatOperationFact") end
		table.insert(output.Requests, {
			UserId = request.UserId,
			AbilityId = request.AbilityId,
			ClientRequestId = request.ClientRequestId,
			AbilityRequestId = request.AbilityRequestId,
			EffectId = request.EffectId,
			PhaseRevision = request.PhaseRevision,
			State = request.State,
			Stage = request.Stage,
			RequestedAt = request.RequestedAt,
			TelegraphStartedAt = request.TelegraphStartedAt,
			TelegraphEndsAt = request.TelegraphEndsAt,
			EffectCommitStartedAt = request.EffectCommitStartedAt,
			CompletedAt = request.CompletedAt,
			CancelReasonCode = request.CancelReasonCode,
			Reason = request.Reason,
			TelegraphStarted = request.TelegraphStartedAt ~= nil,
			EffectCommitted = request.State == "Applied",
		})
	end
	table.sort(output.Requests, function(a, b)
		return tostring(a.AbilityRequestId) < tostring(b.AbilityRequestId)
	end)
	return cloneSerializable(output)
end

local function participantArray(snapshot: any, expectedUserIds: {number})
	if typeof(snapshot) ~= "table" or typeof(snapshot.Participants) ~= "table"
		or typeof(expectedUserIds) ~= "table" then
		error("CanonicalParticipantSnapshotRequired")
	end
	local byUserId = {}
	for _, participant in ipairs(snapshot.Participants) do
		if typeof(participant) ~= "table" or not finite(participant.UserId)
			or participant.UserId <= 0 or participant.UserId % 1 ~= 0 then
			error("InvalidCanonicalParticipant")
		end
		if byUserId[participant.UserId] ~= nil then error("DuplicateCanonicalParticipant") end
		byUserId[participant.UserId] = participant
	end
	local output, expectedSeen = {}, {}
	for _, userId in ipairs(expectedUserIds) do
		if not finite(userId) or userId <= 0 or userId % 1 ~= 0 or expectedSeen[userId] then
			error("InvalidExpectedResultRoster")
		end
		expectedSeen[userId] = true
		local participant = byUserId[userId]
		if participant == nil then error("TerminalRosterParticipantMissing:" .. tostring(userId)) end
		table.insert(output, cloneSerializable(participant))
	end
	if #output ~= #snapshot.Participants then error("TerminalParticipantRosterMismatch") end
	return output
end

local function collectObjectiveContributions(objectiveSnapshot: any, participantsById: any)
	if typeof(objectiveSnapshot) ~= "table" or typeof(objectiveSnapshot.Objectives) ~= "table" then
		error("ObjectiveContributionFactsRequired")
	end
	local byUser = {}
	local seenObjectiveIds = {}
	for _, objective in ipairs(objectiveSnapshot.Objectives) do
		if typeof(objective) ~= "table" or not nonEmpty(objective.ObjectiveId)
			or (objective.ObjectiveType ~= "Primary" and objective.ObjectiveType ~= "Secondary"
				and objective.ObjectiveType ~= "Preparation" and objective.ObjectiveType ~= "FinalEscape"
				and objective.ObjectiveType ~= "Threat" and objective.ObjectiveType ~= "Survivor")
			or typeof(objective.ContributorUserIds) ~= "table" then
			error("InvalidObjectiveContributionFact")
		end
		if seenObjectiveIds[objective.ObjectiveId] then error("DuplicateObjectiveSnapshotIdentity") end
		seenObjectiveIds[objective.ObjectiveId] = true
		local localContributors = {}
		for _, userId in ipairs(objective.ContributorUserIds) do
			if not finite(userId) or userId <= 0 or userId % 1 ~= 0
				or participantsById[userId] == nil then
				error("InvalidObjectiveContributor")
			end
			if not localContributors[userId] then
				localContributors[userId] = true
				local rows = byUser[userId] or {}
				local contributorSide = if objective.ObjectiveType == "Threat" then "Threat" else "Survivor"
				rows[objective.ObjectiveId] = contributorSide
				byUser[userId] = rows
			end
		end
	end
	return byUser
end

local function collectThreatAbilityContributions(threatSnapshot: any, threatUserId: number)
	if typeof(threatSnapshot) ~= "table" or typeof(threatSnapshot.Requests) ~= "table" then
		error("ThreatOperationFactsRequired")
	end
	local seen, count = {}, 0
	for _, request in ipairs(threatSnapshot.Requests) do
		if typeof(request) ~= "table" then error("InvalidThreatOperationFact") end
		if request.UserId == threatUserId and request.State == "Applied" then
			if not nonEmpty(request.AbilityRequestId) then error("InvalidResolvedThreatOperationIdentity") end
			if not seen[request.AbilityRequestId] then
				seen[request.AbilityRequestId] = true
				count += 1
			end
		end
	end
	return count
end

local function participantRewardOutcome(outcome: string, participant: any): string
	if outcome == "AbortedNoContest" then return "AbortedNoContest" end
	if participant.Role == "Threat" then
		return if outcome == "ThreatVictory" then "ThreatVictory" else "SurvivorVictory"
	end
	local state = participant.ParticipationState or participant.State
	if state == "Escaped" then return "Escaped" end
	if state == "Eliminated" then return "Eliminated" end
	if state == "DisconnectedTerminal" then return "DisconnectedTerminal" end
	return outcome
end

local function individualOutcome(outcome: string, participant: any): string
	if outcome == "AbortedNoContest" then return "NoContest" end
	if participant.Role == "Threat" then
		return if outcome == "ThreatVictory" then "ThreatVictory" else "ThreatDefeat"
	end
	local state = participant.ParticipationState or participant.State
	if state == "Escaped" then return "Escaped" end
	if state == "Eliminated" then return "Eliminated" end
	if state == "DisconnectedTerminal" then return "Disconnected" end
	return if outcome == "SurvivorVictory" then "Survived" else "Defeated"
end

local function buildResultParticipants(snapshot: any, expectedUserIds: {number},
	outcome: string, threatUserId: number, threatSnapshot: any, objectiveSnapshot: any)
	local sourceParticipants = participantArray(snapshot, expectedUserIds)
	local participantsById = {}
	for _, participant in ipairs(sourceParticipants) do participantsById[participant.UserId] = participant end
	local objectiveContributions = collectObjectiveContributions(objectiveSnapshot, participantsById)
	local threatAbilityCount = collectThreatAbilityContributions(threatSnapshot, threatUserId)
	local output = {}
	for _, participant in ipairs(sourceParticipants) do
		local state = participant.ParticipationState or participant.State
		if not nonEmpty(state) or (participant.Role ~= "Threat" and participant.Role ~= "Survivor") then
			error("ParticipantOutcomeIdentityMissing")
		end
		local contribution = {}
		local objectiveCount = 0
		for _, objectiveType in pairs(objectiveContributions[participant.UserId] or {}) do
			if (participant.Role == "Threat" and objectiveType == "Threat")
				or (participant.Role == "Survivor" and objectiveType == "Survivor") then
				objectiveCount += 1
			end
		end
		if objectiveCount > 0 then contribution.ObjectiveContributions = objectiveCount end
		if participant.Role == "Threat" and participant.UserId == threatUserId and threatAbilityCount > 0 then
			contribution.ThreatAbilitiesResolved = threatAbilityCount
		end
		if participant.Role == "Survivor" and state == "Escaped" then
			contribution.SuccessfulEscapes = 1
		end
		local eligible = outcome ~= "AbortedNoContest" and next(contribution) ~= nil
		participant.TeamOutcome = outcome
		participant.Outcome = participantRewardOutcome(outcome, participant)
		participant.IndividualOutcome = individualOutcome(outcome, participant)
		participant.RewardEligible = eligible
		participant.RewardEligibilityReason = if eligible
			then "ValidatedObjectiveOrCommittedThreatOperation"
			else if outcome == "AbortedNoContest" then "PreStartAbortNoOrdinaryReward" else "NoValidatedContribution"
		participant.ValidatedContribution = contribution
		table.insert(output, participant)
	end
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
	local reachedActive = outcome ~= "AbortedNoContest" and matchSnapshot.ReachedActive == true
	if outcome ~= "AbortedNoContest" and matchSnapshot.ReachedActive ~= true then
		error("ActiveMatchReachabilityNotFinalized")
	end
	local resultId = "RS_RESULT:" .. matchRecord.MatchId .. ":1"
	if not nonEmpty(resultVersion) or not finite(rosterRevision) or rosterRevision < 1
		or not nonEmpty(mapVersion) or not nonEmpty(matchSnapshot.ThreatArchetypeId)
		or not nonEmpty(matchSnapshot.ControllerMode) then
		error("ApprovedResultDefinitionOrMatchIdentityMissing")
	end
	if matchSnapshot.MatchId ~= matchRecord.MatchId or matchSnapshot.MapId ~= matchRecord.MapId then
		error("TerminalMatchSnapshotIdentityMismatch")
	end
	if participantSnapshot.MatchId ~= matchRecord.MatchId
		or participantSnapshot.RosterRevision ~= rosterRevision
		or participantSnapshot.MapVersion ~= mapVersion then
		error("TerminalParticipantSnapshotIdentityMismatch")
	end
	if participantSnapshot.Phase ~= matchSnapshot.Phase
		or participantSnapshot.PhaseRevision ~= matchSnapshot.PhaseRevision
		or participantSnapshot.IsPaused ~= (matchSnapshot.IsPaused == true) then
		error("TerminalParticipantSnapshotPhaseMismatch")
	end
	local objectiveOutcome = objectiveSnapshot.Outcome
	if typeof(objectiveOutcome) ~= "table"
		or objectiveOutcome.MatchId ~= matchRecord.MatchId
		or objectiveOutcome.MapId ~= matchRecord.MapId
		or objectiveOutcome.MapVersion ~= mapVersion
		or objectiveOutcome.RosterRevision ~= rosterRevision
		or objectiveOutcome.IsPaused ~= (matchSnapshot.IsPaused == true) then
		error("TerminalObjectiveSnapshotIdentityMismatch")
	end
	for _, objective in ipairs(objectiveSnapshot.Objectives or {}) do
		if typeof(objective) ~= "table" or objective.MapId ~= matchRecord.MapId then
			error("TerminalObjectiveMapIdentityMismatch")
		end
	end
	local startedAt = matchSnapshot.StartedAt or matchSnapshot.CreatedAt
	local endedAt = matchSnapshot.EndedAt
	if not finite(startedAt) or not finite(endedAt) or endedAt < startedAt then
		error("InvalidMatchTerminalTimes")
	end
	if typeof(matchRecord.PartyGroups) ~= "table" then error("AuthoritativePartyGroupSnapshotRequired") end
	local threatSnapshot = sanitizeThreatSnapshot(matchSnapshot.ThreatSnapshot or { Requests = {} })
	if typeof(threatSnapshot.Requests) ~= "table" then error("ThreatRequestSnapshotRequired") end
	local threatUserId = matchSnapshot.ThreatUserId
	if not finite(threatUserId) or threatUserId <= 0 then
		threatUserId = nil
		for _, participant in ipairs(participantSnapshot.Participants or {}) do
			if participant.Role == "Threat" then
				if threatUserId ~= nil then error("DuplicateThreatParticipantInResultSnapshot") end
				threatUserId = participant.UserId
			end
		end
	end
	if not finite(threatUserId) or threatUserId <= 0 then error("ThreatParticipantMissingFromResultSnapshot") end
	if threatSnapshot.MatchId ~= matchRecord.MatchId or threatSnapshot.MapId ~= matchRecord.MapId
		or threatSnapshot.MapVersion ~= mapVersion
		or threatSnapshot.RosterRevision ~= rosterRevision
		or threatSnapshot.ThreatUserId ~= threatUserId then
		error("TerminalThreatSnapshotIdentityMismatch")
	end
	if threatSnapshot.Phase ~= matchSnapshot.Phase
		or threatSnapshot.PhaseRevision ~= matchSnapshot.PhaseRevision
		or threatSnapshot.IsPaused ~= (matchSnapshot.IsPaused == true) then
		error("TerminalThreatSnapshotPhaseMismatch")
	end
	local participants = buildResultParticipants(
		participantSnapshot,
		matchRecord.RosterUserIds,
		outcome,
		threatUserId,
		threatSnapshot,
		objectiveSnapshot
	)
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
		ReachedActive = reachedActive,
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
		OutcomeReason = outcomeReason,
	}
end

return table.freeze(Builder)
