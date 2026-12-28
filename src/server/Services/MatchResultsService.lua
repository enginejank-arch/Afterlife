--!strict
-- RUINED SEASON | MatchResultsService
-- Builds one immutable result and its complete reward plan, then commits both
-- atomically through MatchResultsRepository before any return is initiated.

local Service = {}
Service.__index = Service

local function contains(values: any, userId: number): boolean
	for _, value in ipairs(values or {}) do if value == userId then return true end end
	return false
end

local function safeId(value: any): string
	local sanitized = string.gsub(tostring(value), "[^%w_%-]", "_")
	return sanitized
end

local function payloadFingerprint(payload: any): string
	return table.concat({
		tostring(payload.Currency or 0),
		tostring(payload.Experience or 0),
		tostring(payload.CosmeticId or ""),
	}, "_")
end

local function stableFingerprint(parts: {string}): string
	local source = table.concat(parts, "|")
	local first, second = 2166136261, 2246822519
	for index = 1, #source do
		local byte = string.byte(source, index)
		first = bit32.bxor(first, byte)
		first = (first * 31 + byte) % 4294967296
		second = bit32.bxor(second, byte)
		second = (second * 131 + byte + 17) % 4294967296
	end
	return string.format("%08x%08x", first, second)
end

function Service.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Repository ~= nil, "MatchResultsRepositoryRequired")
	assert(dependencies.RewardPolicy ~= nil and typeof(dependencies.RewardPolicy.CalculateMatchReward) == "function",
		"RewardPolicyRequired")
	assert(typeof(dependencies.RewardPolicy.Version) == "string", "RewardPolicyVersionRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")
	local self = setmetatable({}, Service)
	self._repository = dependencies.Repository
	self._rewardPolicy = dependencies.RewardPolicy
	self._http = dependencies.HttpService
	self._clock = dependencies.Clock or os.time
	self._destroyed = false
	return self
end

function Service:FinalizeMatch(matchSnapshot: any, outcome: string, matchRecord: any)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(matchSnapshot) ~= "table" or typeof(matchRecord) ~= "table"
		or typeof(matchSnapshot.MatchId) ~= "string" or matchSnapshot.MatchId ~= matchRecord.MatchId
		or typeof(matchSnapshot.Assignments) ~= "table" or typeof(matchSnapshot.RosterUserIds) ~= "table"
		or (outcome ~= "SurvivorVictory" and outcome ~= "ThreatVictory" and outcome ~= "Draw" and outcome ~= "InvalidMatch") then
		return "Invalid", nil, "InvalidMatchResultInput"
	end
	local participants, grants, seen = {}, {}, {}
	local escaped = matchSnapshot.EscapedUserIds or {}
	local disconnected = matchSnapshot.DisconnectedUserIds or {}
	local pendingDisconnects = matchSnapshot.PendingDisconnectUserIds or {}
	local userIds = table.clone(matchSnapshot.RosterUserIds)
	table.sort(userIds)
	for _, userId in ipairs(userIds) do
		local assignment = matchSnapshot.Assignments[userId]
		if typeof(assignment) ~= "table" or seen[userId]
			or (assignment.Role ~= "Threat" and assignment.Role ~= "Survivor") then
			return "Invalid", nil, "InvalidResultParticipant"
		end
		seen[userId] = true
		local state = if contains(escaped, userId) then "Escaped"
			elseif contains(disconnected, userId) then "Disconnected"
			elseif contains(pendingDisconnects, userId) then "DisconnectedPending"
			elseif assignment.Role == "Threat" then "Threat"
			else "Survivor"
		local participant = {
			UserId = userId, Role = assignment.Role, ThreatRole = assignment.ThreatRole,
			State = state, Escaped = state == "Escaped",
			Disconnected = state == "Disconnected",
			RewardEligible = outcome ~= "InvalidMatch",
		}
		table.insert(participants, participant)
		local payload, policyReason = self._rewardPolicy.CalculateMatchReward(
			userId, assignment.Role, outcome, {
				MatchId = matchSnapshot.MatchId, Outcome = outcome,
				EscapedUserIds = escaped, DisconnectedUserIds = disconnected,
				PendingDisconnectUserIds = pendingDisconnects,
			}
		)
		if typeof(payload) ~= "table" then return "Invalid", nil, policyReason or "RewardPolicyFailed" end
		local grantId = matchSnapshot.MatchId .. "_G_" .. tostring(userId)
		table.insert(grants, {
			GrantId = grantId, UserId = userId,
			RewardDefinitionVersion = self._rewardPolicy.Version,
			Payload = payload, PayloadFingerprint = payloadFingerprint(payload),
			EligibilityReason = if outcome == "InvalidMatch" then "InvalidMatchNoGrant" else "MatchParticipation",
		})
	end
	if #participants ~= #matchSnapshot.RosterUserIds then return "Invalid", nil, "ResultRosterMismatch" end
	local endedAt = matchSnapshot.EndedAt or self._clock()
	local startedAt = matchSnapshot.StartedAt or matchSnapshot.PhaseStartedAt or endedAt
	local duration = math.max(0, endedAt - startedAt)
	local fingerprintParts = {
		matchSnapshot.MatchId, matchRecord.TransferId or "", outcome,
		matchSnapshot.MapId or "", matchSnapshot.MapVersion or "",
		tostring(matchSnapshot.MatchConfigVersion or ""),
		tostring(startedAt), tostring(endedAt),
	}
	for _, participant in ipairs(participants) do
		table.insert(fingerprintParts, table.concat({
			tostring(participant.UserId), participant.Role, participant.State,
			participant.ThreatRole or "",
		}, "_"))
	end
	local resultFingerprint = stableFingerprint(fingerprintParts)
	local result = {
		ResultId = matchSnapshot.MatchId .. "_RESULT_V1",
		ResultRevision = 1,
		ResultFingerprint = resultFingerprint,
		MatchId = matchSnapshot.MatchId,
		TransferId = matchRecord.TransferId,
		RosterRevision = matchRecord.RecordRevision,
		RosterUserIds = table.clone(matchSnapshot.RosterUserIds),
		Participants = participants,
		MapId = matchSnapshot.MapId,
		MapVersion = matchSnapshot.MapVersion,
		MatchConfigVersion = matchSnapshot.MatchConfigVersion,
		StartedAt = startedAt, EndedAt = endedAt, DurationSeconds = duration,
		Outcome = outcome, OutcomePolicyVersion = "RS_OUTCOME_V1",
		DisconnectPolicyVersion = "RS_THREAT_DISCONNECT_V1",
		RewardDefinitionVersion = self._rewardPolicy.Version,
		FinalizedAt = endedAt,
	}
	local grantParts = { self._rewardPolicy.Version }
	for _, grant in ipairs(grants) do
		table.insert(grantParts, table.concat({ grant.GrantId, grant.PayloadFingerprint }, "_"))
	end
	local rewardPlan = {
		Version = self._rewardPolicy.Version,
		Fingerprint = stableFingerprint(grantParts),
		Grants = grants,
	}
	local status, aggregate, reason = self._repository:FinalizeResult(
		result, rewardPlan, matchSnapshot.MatchId .. "_FINALIZE_V1", nil
	)
	return status, aggregate, reason
end

function Service:FinalizeAdmissionFailure(matchRecord: any, reasonCode: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(matchRecord) ~= "table" or typeof(matchRecord.MatchId) ~= "string"
		or typeof(matchRecord.RosterUserIds) ~= "table" or #matchRecord.RosterUserIds < 2
		or typeof(reasonCode) ~= "string" or reasonCode == "" then
		return "Invalid", nil, "InvalidAdmissionFailure"
	end
	local userIds = table.clone(matchRecord.RosterUserIds)
	table.sort(userIds)
	local participants, seen = {}, {}
	for _, userId in ipairs(userIds) do
		if typeof(userId) ~= "number" or userId <= 0 or seen[userId] then
			return "Invalid", nil, "InvalidAdmissionRoster"
		end
		seen[userId] = true
		table.insert(participants, {
			UserId = userId, Role = "Unassigned", State = "AdmissionFailed",
			Escaped = false, Disconnected = false, RewardEligible = false,
		})
	end
	local now = self._clock()
	local result = {
		ResultId = matchRecord.MatchId .. "_RESULT_V1",
		ResultRevision = 1,
		ResultFingerprint = stableFingerprint({
			matchRecord.MatchId, matchRecord.TransferId or "", "InvalidMatch",
			matchRecord.MapId or "", matchRecord.MapVersion or "",
			matchRecord.MatchConfigVersion or "", safeId(reasonCode),
		}),
		MatchId = matchRecord.MatchId,
		TransferId = matchRecord.TransferId,
		RosterRevision = matchRecord.RecordRevision,
		RosterUserIds = userIds,
		Participants = participants,
		MapId = matchRecord.MapId,
		MapVersion = matchRecord.MapVersion,
		MatchConfigVersion = matchRecord.MatchConfigVersion,
		StartedAt = now, EndedAt = now, DurationSeconds = 0,
		Outcome = "InvalidMatch", OutcomePolicyVersion = "RS_ADMISSION_FAILURE_V1",
		DisconnectPolicyVersion = "RS_THREAT_DISCONNECT_V1",
		RewardDefinitionVersion = self._rewardPolicy.Version,
		AdmissionFailureCode = string.sub(reasonCode, 1, 96),
		FinalizedAt = now,
	}
	local rewardPlan = {
		Version = self._rewardPolicy.Version,
		Fingerprint = stableFingerprint({ self._rewardPolicy.Version, "INVALID_MATCH_NO_GRANTS" }),
		Grants = {},
	}
	return self._repository:FinalizeResult(
		result, rewardPlan, matchRecord.MatchId .. "_ADMISSION_FAIL_V1", nil
	)
end

function Service:Destroy()
	self._destroyed = true
	return true
end

return Service
