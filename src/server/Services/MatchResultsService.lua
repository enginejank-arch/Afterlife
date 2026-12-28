--!strict
-- RUINED SEASON | MatchResultsService
-- The first validated terminal candidate is durably recorded before reward
-- planning. A process restart resumes that exact candidate rather than reading
-- mutable gameplay state and calculating a second result.

local Service = {}
Service.__index = Service

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function stableEncode(value: any, ancestors: {[table]: boolean}?): string
	local kind = typeof(value)
	if kind == "nil" then return "nil" end
	if kind == "string" then return "s" .. tostring(#value) .. ":" .. value end
	if kind == "boolean" then return if value then "b1" else "b0" end
	if kind == "number" then
		if not finite(value) then error("NonFiniteFinalizationRequest") end
		return "n" .. string.format("%.17g", value)
	end
	if kind ~= "table" then error("UnsupportedFinalizationRequestValue:" .. kind) end

	local seen = ancestors or {}
	if seen[value] then error("CyclicFinalizationRequest") end
	seen[value] = true
	local keys = {}
	for key in pairs(value) do
		local keyType = typeof(key)
		if keyType ~= "string" and not (keyType == "number" and finite(key)) then
			error("InvalidFinalizationRequestKey")
		end
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b)
		local typeA, typeB = typeof(a), typeof(b)
		if typeA ~= typeB then return typeA == "number" end
		return a < b
	end)

	local parts = { "t", tostring(#keys), ":" }
	for _, key in ipairs(keys) do
		table.insert(parts, stableEncode(key, seen))
		table.insert(parts, stableEncode(value[key], seen))
	end
	seen[value] = nil
	return table.concat(parts)
end

local function validRewardPlan(plan: any, candidate: any): boolean
	return typeof(plan) == "table"
		and nonEmpty(plan.RewardPlanId)
		and nonEmpty(plan.RewardDefinitionVersion)
		and nonEmpty(plan.Fingerprint)
		and plan.MatchId == candidate.MatchId
		and plan.ResultId == candidate.ResultId
		and plan.ResultRevision == candidate.ResultRevision
		and plan.ResultFingerprint == candidate.ResultFingerprint
		and typeof(plan.Grants) == "table"
end

function Service.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Repository ~= nil, "MatchResultsRepositoryRequired")
	assert(typeof(dependencies.Repository.StoreFinalizationIntent) == "function", "FinalizationIntentStoreRequired")
	assert(typeof(dependencies.Repository.GetFinalizationIntent) == "function", "FinalizationIntentReadRequired")
	assert(typeof(dependencies.Repository.FinalizeResult) == "function", "ResultFinalizationRequired")
	assert(typeof(dependencies.Repository.GetResult) == "function", "ResultReadRequired")
	assert(typeof(dependencies.BuildCandidate) == "function", "ResultBuilderRequired")
	assert(typeof(dependencies.ValidateCandidate) == "function", "ResultValidatorRequired")
	assert(dependencies.RewardPolicy ~= nil and typeof(dependencies.RewardPolicy.BuildRewardPlan) == "function", "RewardPolicyRequired")
	assert(typeof(dependencies.OperationIdFactory) == "function", "OperationIdFactoryRequired")
	return setmetatable({
		_repository = dependencies.Repository,
		_buildCandidate = dependencies.BuildCandidate,
		_validateCandidate = dependencies.ValidateCandidate,
		_rewardPolicy = dependencies.RewardPolicy,
		_operationIdFactory = dependencies.OperationIdFactory,
		_pendingByMatch = {},
		_destroyed = false,
	}, Service)
end

function Service:_ensureIntent(pending: any)
	if pending.IntentStored then return "Stored", nil, nil end
	local status, aggregate, reason = self._repository:StoreFinalizationIntent(
		pending.Candidate,
		pending.OperationId
	)
	if status == "IntentStored" or status == "AlreadyStored" then
		pending.IntentStored = true
		return "Stored", aggregate, nil
	end
	if status == "AlreadyFinalized" then return "AlreadyFinalized", aggregate, nil end
	if status == "Pending" or status == "Unavailable" then
		local readStatus, intent, readReason = self._repository:GetFinalizationIntent(pending.Candidate.MatchId)
		if readStatus == "Found" and typeof(intent) == "table"
			and intent.OperationId == pending.OperationId
			and intent.Candidate.ResultFingerprint == pending.Candidate.ResultFingerprint then
			pending.IntentStored = true
			return "Stored", nil, nil
		end
		if readStatus == "AlreadyFinalized" then return "AlreadyFinalized", intent, nil end
		return "Pending", nil, reason or readReason or "FinalizationIntentPersistencePending"
	end
	return status, aggregate, reason
end

function Service:_completePending(matchRecord: any, pending: any)
	local intentStatus, intentAggregate, intentReason = self:_ensureIntent(pending)
	if intentStatus == "AlreadyFinalized" then
		return "AlreadyFinalized", intentAggregate, nil
	elseif intentStatus ~= "Stored" then
		return intentStatus, nil, intentReason or "FinalizationIntentNotDurable"
	end

	if pending.RewardPlan == nil then
		local planOk, plan, planReason, planStatus = pcall(function()
			return self._rewardPolicy:BuildRewardPlan(pending.Candidate)
		end)
		if not planOk then return "Invalid", nil, "RewardPlanBuildFailed" end
		if typeof(plan) ~= "table" then
			if planStatus == "Pending" or planStatus == "Unavailable" then
				return planStatus, nil, planReason or "RewardPlanNotReady"
			end
			return "Invalid", nil, planReason or "RewardPlanBuildFailed"
		end
		if not validRewardPlan(plan, pending.Candidate) then
			return "Invalid", nil, "InvalidRewardPlanForTerminalCandidate"
		end
		pending.RewardPlan = plan
	end

	local status, aggregate, reason = self._repository:FinalizeResult(
		pending.Candidate,
		pending.RewardPlan,
		pending.OperationId,
		0
	)
	if status == "Finalized" or status == "AlreadyFinalized" then
		return status, aggregate, nil
	end
	if status == "Pending" or status == "Unavailable" then
		local readStatus, current, readReason = self._repository:GetResult(pending.Candidate.MatchId)
		if readStatus == "Found" and current ~= nil then
			if current.Result and current.Result.ResultFingerprint == pending.Candidate.ResultFingerprint
				and current.RewardPlan and current.RewardPlan.Fingerprint == pending.RewardPlan.Fingerprint then
				return "AlreadyFinalized", current, nil
			end
			return "Conflict", nil, "ImmutableResultConflict"
		end
		if readStatus == "RecoveryRequired" or readStatus == "UnsupportedSchema"
			or readStatus == "Conflict" or readStatus == "Invalid" then
			return readStatus, nil, readReason or "StoredResultAggregateInvalid"
		end
		return "Pending", nil, reason or readReason or "ResultPersistencePending"
	end
	return status, aggregate, reason
end

function Service:FinalizeMatch(matchRecord: any, outcome: string, terminalSnapshot: any)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(matchRecord) ~= "table" or not nonEmpty(matchRecord.MatchId) or not nonEmpty(outcome)
		or typeof(terminalSnapshot) ~= "table" then
		return "Invalid", nil, "InvalidFinalizationContext"
	end

	local matchId = matchRecord.MatchId
	local fingerprintOk, requestFingerprint = pcall(stableEncode, {
		MatchRecord = matchRecord,
		Outcome = outcome,
		TerminalSnapshot = terminalSnapshot,
	})
	if not fingerprintOk or not nonEmpty(requestFingerprint) then
		return "Invalid", nil, "InvalidFinalizationRequestSnapshot"
	end

	local pending = self._pendingByMatch[matchId]
	if pending == nil then
		local buildOk, candidate = pcall(self._buildCandidate, matchRecord, outcome, terminalSnapshot)
		if not buildOk or typeof(candidate) ~= "table" or candidate.MatchId ~= matchId then
			return "Invalid", nil, if buildOk then "InvalidResultCandidate" else "ResultBuilderFailed"
		end
		local validOk, valid, validationReason = pcall(self._validateCandidate, candidate, matchRecord, outcome)
		if not validOk or valid ~= true then
			return "Invalid", nil, validationReason or "ResultValidationFailed"
		end

		local operationOk, operationId = pcall(self._operationIdFactory, candidate)
		if not operationOk or not nonEmpty(operationId) then
			return "Invalid", nil, "FinalizeOperationIdentityUnavailable"
		end
		pending = {
			Candidate = candidate,
			RequestFingerprint = requestFingerprint,
			RewardPlan = nil,
			OperationId = operationId,
			IntentStored = false,
		}
		self._pendingByMatch[matchId] = pending
	elseif pending.RequestFingerprint ~= requestFingerprint then
		return "Conflict", nil, "FinalizationRequestIdentityConflict"
	end

	return self:_completePending(matchRecord, pending)
end

-- Called by the MatchService recovery path after it has reconstructed the
-- exact match/map/roster runtime context. It never builds a new candidate.
function Service:ResumeFinalization(matchRecord: any)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(matchRecord) ~= "table" or not nonEmpty(matchRecord.MatchId) then
		return "Invalid", nil, "InvalidFinalizationContext"
	end
	local matchId = matchRecord.MatchId
	local status, intent, reason = self._repository:GetFinalizationIntent(matchId)
	if status == "AlreadyFinalized" then return status, intent, nil end
	if status ~= "Found" or typeof(intent) ~= "table" or typeof(intent.Candidate) ~= "table" then
		return status, nil, reason or "FinalizationIntentUnavailable"
	end

	local candidate = intent.Candidate
	local outcome = candidate.Outcome
	if not nonEmpty(outcome) or candidate.MatchId ~= matchId then
		return "RecoveryRequired", nil, "StoredFinalizationIntentIdentityInvalid"
	end
	local validOk, valid, validationReason = pcall(self._validateCandidate, candidate, matchRecord, outcome)
	if not validOk or valid ~= true then
		return "RecoveryRequired", nil, validationReason or "StoredFinalizationIntentContextMismatch"
	end
	if not nonEmpty(intent.OperationId) then
		return "RecoveryRequired", nil, "StoredFinalizationOperationIdentityMissing"
	end

	local pending = self._pendingByMatch[matchId]
	if pending ~= nil then
		if pending.Candidate.ResultFingerprint ~= candidate.ResultFingerprint
			or pending.OperationId ~= intent.OperationId then
			return "Conflict", nil, "InMemoryFinalizationIntentConflict"
		end
	else
		pending = {
			Candidate = candidate,
			RequestFingerprint = nil,
			RewardPlan = nil,
			OperationId = intent.OperationId,
			IntentStored = true,
		}
		self._pendingByMatch[matchId] = pending
	end
	return self:_completePending(matchRecord, pending)
end

function Service:GetFinalizationIntent(matchId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	return self._repository:GetFinalizationIntent(matchId)
end

function Service:GetResult(matchId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	return self._repository:GetResult(matchId)
end

function Service:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	table.clear(self._pendingByMatch)
	return true
end

return Service
