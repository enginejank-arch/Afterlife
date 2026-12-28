--!strict
-- RUINED SEASON | MatchResultsService
-- Result schema and policy are injected; this service never invents winner or reward rules.
-- A match's first validated terminal candidate is retained even while the reward
-- definition is unavailable. Retries must present the same immutable request.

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

		-- Retain the validated result before reward policy evaluation. Reward
		-- configuration may become available later, but result facts must not be
		-- rebuilt from newer mutable state on a persistence retry.
		pending = {
			Candidate = candidate,
			RequestFingerprint = requestFingerprint,
			RewardPlan = nil,
			OperationId = nil,
		}
		self._pendingByMatch[matchId] = pending
	elseif pending.RequestFingerprint ~= requestFingerprint then
		return "Conflict", nil, "FinalizationRequestIdentityConflict"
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

	if pending.OperationId == nil then
		local operationOk, operationId = pcall(self._operationIdFactory, pending.Candidate)
		if not operationOk or not nonEmpty(operationId) then
			return "Invalid", nil, "FinalizeOperationIdentityUnavailable"
		end
		pending.OperationId = operationId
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
		local readStatus, current, readReason = self._repository:GetResult(matchId)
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
