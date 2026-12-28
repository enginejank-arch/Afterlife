--!strict
-- RUINED SEASON | MatchResultsRepository
-- Sole durable owner of immutable Result + RewardPlan and mutable grant/return ledgers.
-- Store, key schema, claim lease and retry policy are injected; this module invents none.

local Repository = {}
Repository.__index = Repository

local function isFinite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function isInteger(value: any): boolean
	return isFinite(value) and value % 1 == 0
end

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function copy(value: any): any
	if typeof(value) ~= "table" then return value end
	local result = {}
	for key, child in pairs(value) do result[copy(key)] = copy(child) end
	return result
end

local function denseArrayLength(value: any): number?
	if typeof(value) ~= "table" then return nil end
	local count, maximumIndex = 0, 0
	for key in pairs(value) do
		if not isInteger(key) or key < 1 then return nil end
		count += 1
		maximumIndex = math.max(maximumIndex, key)
	end
	if count ~= maximumIndex then return nil end
	return count
end

local VALID_OUTCOMES = table.freeze({
	SurvivorVictory = true,
	ThreatVictory = true,
	Draw = true,
	InvalidMatch = true,
	AbortedNoContest = true,
})

local function participantSet(participants: any)
	local participantCount = denseArrayLength(participants)
	if participantCount == nil or participantCount < 2 or participantCount > 12 then return nil end
	local seen = {}
	local threatCount, survivorCount = 0, 0
	for index = 1, participantCount do
		local participant = participants[index]
		if typeof(participant) ~= "table" or not isInteger(participant.UserId)
			or participant.UserId <= 0
			or (participant.Role ~= "Threat" and participant.Role ~= "Survivor") then
			return nil
		end
		if seen[participant.UserId] then return nil end
		seen[participant.UserId] = participant.Role
		if participant.Role == "Threat" then threatCount += 1 else survivorCount += 1 end
	end
	if threatCount ~= 1 or survivorCount < 1 or survivorCount > 11 then return nil end
	return seen, participantCount
end

local function validateResultCandidate(candidate: any): (boolean, any?, string?)
	if typeof(candidate) ~= "table" or not nonEmpty(candidate.MatchId)
		or #candidate.MatchId > 128
		or not nonEmpty(candidate.ResultId) or not nonEmpty(candidate.ResultFingerprint)
		or not nonEmpty(candidate.ResultDefinitionVersion)
		or not nonEmpty(candidate.MapId) or not nonEmpty(candidate.MapVersion)
		or not nonEmpty(candidate.ThreatArchetypeId) or not nonEmpty(candidate.ControllerMode)
		or not VALID_OUTCOMES[candidate.Outcome]
		or typeof(candidate.ReachedActive) ~= "boolean"
		or not isInteger(candidate.ResultRevision) or candidate.ResultRevision < 1
		or not isInteger(candidate.RosterRevision) or candidate.RosterRevision < 1 then
		return false, nil, "InvalidResultCandidate"
	end
	local participants = participantSet(candidate.Participants)
	if participants == nil then return false, nil, "InvalidResultParticipants" end
	return true, participants, nil
end

local function validateFinalization(candidate: any, rewardPlan: any): (boolean, string?)
	local candidateValid, participants, candidateReason = validateResultCandidate(candidate)
	if not candidateValid then return false, candidateReason end
	local grantCount = denseArrayLength(rewardPlan and rewardPlan.Grants)
	if typeof(rewardPlan) ~= "table" or not nonEmpty(rewardPlan.RewardPlanId)
		or not nonEmpty(rewardPlan.RewardDefinitionVersion)
		or not nonEmpty(rewardPlan.Fingerprint)
		or grantCount == nil or grantCount > 12 then
		return false, "InvalidRewardPlan"
	end
	if rewardPlan.MatchId ~= candidate.MatchId or rewardPlan.ResultId ~= candidate.ResultId
		or rewardPlan.ResultRevision ~= candidate.ResultRevision
		or rewardPlan.ResultFingerprint ~= candidate.ResultFingerprint then
		return false, "RewardPlanResultIdentityMismatch"
	end
	local grantIds = {}
	local grantUsers = {}
	for index = 1, grantCount do
		local grant = rewardPlan.Grants[index]
		if typeof(grant) ~= "table" or not nonEmpty(grant.GrantId)
			or not isInteger(grant.UserId) or grant.UserId <= 0
			or not nonEmpty(grant.PayloadFingerprint) or typeof(grant.Payload) ~= "table"
			or participants[grant.UserId] == nil
			or grantUsers[grant.UserId] == true
			or grant.RewardDefinitionVersion ~= rewardPlan.RewardDefinitionVersion
			or grant.ResultId ~= candidate.ResultId
			or grant.ResultRevision ~= candidate.ResultRevision then
			return false, "InvalidRewardGrant"
		end
		local payload = grant.Payload
		if payload.MatchId ~= candidate.MatchId or payload.ResultId ~= candidate.ResultId
			or payload.ResultRevision ~= candidate.ResultRevision
			or payload.ResultFingerprint ~= candidate.ResultFingerprint
			or payload.UserId ~= grant.UserId
			or payload.Role ~= participants[grant.UserId] then
			return false, "RewardGrantResultIdentityMismatch"
		end
		grantUsers[grant.UserId] = true
		if grantIds[grant.GrantId] then return false, "DuplicateGrantId" end
		grantIds[grant.GrantId] = true
	end
	return true, nil
end

local function validateAggregate(record: any, matchId: string, schemaVersion: string): (boolean, string?)
	if typeof(record) ~= "table" or record.MatchId ~= matchId
		or record.SchemaVersion ~= schemaVersion
		or not isInteger(record.RecordRevision) or record.RecordRevision < 1
		or not isFinite(record.CreatedAt) or not isFinite(record.UpdatedAt) then
		return false, "AggregateShapeInvalid"
	end

	local intent = record.FinalizationIntent
	if intent ~= nil then
		if record.Result ~= nil or record.RewardPlan ~= nil or record.FinalizeOperationId ~= nil
			or record.ReturnPolicyVersion ~= nil or record.ReturnObligationsCreatedAt ~= nil then
			return false, "FinalizationIntentAggregateConflict"
		end
		if typeof(intent) ~= "table" or not nonEmpty(intent.OperationId)
			or not isFinite(intent.StoredAt) or typeof(intent.Candidate) ~= "table" then
			return false, "FinalizationIntentInvalid"
		end
		local candidateValid, _, candidateReason = validateResultCandidate(intent.Candidate)
		if not candidateValid or intent.Candidate.MatchId ~= matchId then
			return false, candidateReason or "FinalizationIntentCandidateInvalid"
		end
		if typeof(record.GrantDeliveryLedger) ~= "table" or next(record.GrantDeliveryLedger) ~= nil
			or typeof(record.ReturnLedger) ~= "table" or next(record.ReturnLedger) ~= nil then
			return false, "FinalizationIntentLedgerNotEmpty"
		end
		return true, nil
	end

	local result = record.Result
	local rewardPlan = record.RewardPlan
	local finalizationValid, finalizationReason = validateFinalization(result, rewardPlan)
	if not finalizationValid then return false, finalizationReason or "AggregateResultPlanInvalid" end

	local _, participantCount = participantSet(result.Participants)
	local participantIds = {}
	for _, participant in ipairs(result.Participants) do
		participantIds[participant.UserId] = true
	end

	local grantLedger = record.GrantDeliveryLedger
	if typeof(grantLedger) ~= "table" then return false, "GrantLedgerMissing" end
	local ledgerCount = 0
	for grantId, entry in pairs(grantLedger) do
		if not nonEmpty(grantId) or typeof(entry) ~= "table" then
			return false, "GrantLedgerEntryInvalid"
		end
		ledgerCount += 1
	end

	local plannedGrantIds = {}
	for _, grant in ipairs(rewardPlan.Grants) do
		if plannedGrantIds[grant.GrantId] then return false, "DuplicatePlannedGrant" end
		plannedGrantIds[grant.GrantId] = true
		local entry = grantLedger[grant.GrantId]
		if typeof(entry) ~= "table" or entry.GrantId ~= grant.GrantId
			or entry.UserId ~= grant.UserId
			or entry.PayloadFingerprint ~= grant.PayloadFingerprint
			or not isInteger(entry.AttemptCount) or entry.AttemptCount < 0 then
			return false, "GrantLedgerMismatch"
		end
		if entry.State == "Pending" then
			if entry.ClaimIdentity ~= nil or entry.ClaimUntil ~= nil then
				return false, "RewardPendingLedgerHasClaim"
			end
		elseif entry.State == "Claimed" then
			if not nonEmpty(entry.ClaimIdentity) or not isFinite(entry.ClaimUntil)
				or entry.AttemptCount < 1 then
				return false, "RewardClaimLeaseIdentityInvalid"
			end
		elseif entry.State == "Applied" then
			if not isInteger(entry.ProfileRevision) or entry.ProfileRevision < 0
				or entry.ClaimUntil ~= nil then
				return false, "RewardAppliedLedgerInvalid"
			end
		elseif entry.State == "Conflict" then
			if not nonEmpty(entry.LastReason) or entry.ClaimUntil ~= nil then
				return false, "RewardConflictLedgerInvalid"
			end
		else
			return false, "GrantLedgerStateInvalid"
		end
	end
	for grantId in pairs(grantLedger) do
		if not plannedGrantIds[grantId] then return false, "UnexpectedGrantLedgerEntry" end
	end
	if ledgerCount ~= #rewardPlan.Grants then return false, "GrantLedgerSetMismatch" end

	local returnLedger = record.ReturnLedger
	if typeof(returnLedger) ~= "table" then return false, "ReturnLedgerMissing" end
	local returnCount = 0
	for userKey, entry in pairs(returnLedger) do
		if typeof(userKey) ~= "string" or typeof(entry) ~= "table"
			or not nonEmpty(entry.ReturnId) or not isInteger(entry.UserId)
			or entry.UserId <= 0 or userKey ~= tostring(entry.UserId)
			or participantIds[entry.UserId] ~= true
			or entry.ReturnId ~= matchId .. ":return:" .. tostring(entry.UserId)
			or entry.MatchId ~= matchId or entry.ResultId ~= result.ResultId
			or entry.TargetDestinationPolicyVersion ~= record.ReturnPolicyVersion
			or not isInteger(entry.AttemptCount) or entry.AttemptCount < 0 then
			return false, "ReturnLedgerMismatch"
		end
		if entry.State == "Claimed" then
			if not nonEmpty(entry.ReturnAttemptId) or not nonEmpty(entry.ClaimIdentity)
				or not isFinite(entry.ClaimUntil) or entry.AttemptCount < 1 then
				return false, "ReturnClaimLeaseInvalid"
			end
		elseif entry.State == "Completed" then
			if not isFinite(entry.ArrivalVerifiedAt)
				or not isInteger(entry.DestinationPlaceId) or entry.DestinationPlaceId <= 0
				or not nonEmpty(entry.DestinationJobId) or entry.ClaimUntil ~= nil then
				return false, "ReturnArrivalLedgerInvalid"
			end
		elseif entry.State == "RetryEligible" or entry.State == "Failed" then
			if not nonEmpty(entry.LastFailureAttemptId)
				or not nonEmpty(entry.LastFailureClass) or entry.ClaimUntil ~= nil then
				return false, "ReturnFailureLedgerInvalid"
			end
		elseif entry.State == "Pending" then
			if entry.ClaimUntil ~= nil then return false, "ReturnPendingLedgerHasClaim" end
		elseif entry.State ~= "TeleportRequested" and entry.State ~= "ArrivalVerified"
			and entry.State ~= "Disconnected" and entry.State ~= "RecoveryRequired" then
			return false, "ReturnLedgerStateInvalid"
		end
		returnCount += 1
	end

	if record.ReturnObligationsCreatedAt ~= nil then
		if not isFinite(record.ReturnObligationsCreatedAt)
			or not nonEmpty(record.ReturnPolicyVersion) then
			return false, "ReturnPolicyVersionMissing"
		end
		for userId in pairs(participantIds) do
			if returnLedger[tostring(userId)] == nil then return false, "ReturnObligationMissing" end
		end
		if returnCount ~= participantCount then return false, "ReturnLedgerCountMismatch" end
	elseif returnCount ~= 0 or record.ReturnPolicyVersion ~= nil then
		return false, "ReturnLedgerWithoutObligations"
	end

	return true, nil
end

function Repository.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Store ~= nil, "StoreRequired")
	assert(typeof(dependencies.Store.GetAsync) == "function", "StoreGetAsyncRequired")
	assert(typeof(dependencies.Store.UpdateAsync) == "function", "StoreUpdateAsyncRequired")
	assert(typeof(dependencies.KeyBuilder) == "function", "KeyBuilderRequired")
	assert(nonEmpty(dependencies.SchemaVersion), "SchemaVersionRequired")
	assert(isFinite(dependencies.ClaimLeaseSeconds) and dependencies.ClaimLeaseSeconds > 0, "ClaimLeaseSecondsRequired")
	-- ReturnFailurePolicy is called inside UpdateAsync and must be pure, deterministic and non-yielding.
	assert(typeof(dependencies.ReturnFailurePolicy) == "function", "ReturnFailurePolicyRequired")
	assert(dependencies.Clock == nil or typeof(dependencies.Clock) == "function", "InvalidClock")

	local self = setmetatable({}, Repository)
	self._store = dependencies.Store
	self._keyBuilder = dependencies.KeyBuilder
	self._schemaVersion = dependencies.SchemaVersion
	self._claimLeaseSeconds = dependencies.ClaimLeaseSeconds
	self._returnFailurePolicy = dependencies.ReturnFailurePolicy
	self._clock = dependencies.Clock or os.time
	local getOptions = dependencies.GetOptions
	if getOptions == nil then
		-- Production always creates the Roblox option class so GetAsync bypasses
		-- its four-second local cache during unknown-write recovery.
		getOptions = Instance.new("DataStoreGetOptions")
		getOptions.UseCache = false
	else
		-- Injected option doubles are used only by deterministic repository tests.
		-- A caller cannot accidentally enable cached recovery reads.
		assert((typeof(getOptions) == "Instance" or typeof(getOptions) == "table")
			and getOptions.UseCache == false, "FreshReadOptionsRequired")
	end
	assert(getOptions.UseCache == false, "FreshReadOptionsRequired")
	self._getOptions = getOptions
	self._signalFactory = dependencies.CreateSignal or function() return Instance.new("BindableEvent") end
	self._spawn = dependencies.Spawn or task.spawn
	self._queues = {}
	self._destroyed = false

	-- Recovery discovery is opt-in and uses the exact result store.
	-- The composition root owns the key prefix and reverse parser.
	self._listKeyPrefix = dependencies.ListKeyPrefix
	self._matchIdFromKey = dependencies.MatchIdFromKey
	self._getListRequestBudget = dependencies.GetListRequestBudget
	self._getReadRequestBudget = dependencies.GetReadRequestBudget
	self._getWriteRequestBudget = dependencies.GetWriteRequestBudget
	local discoveryConfigured = self._listKeyPrefix ~= nil
		or self._matchIdFromKey ~= nil
		or self._getListRequestBudget ~= nil
	if discoveryConfigured then
		assert(nonEmpty(self._listKeyPrefix), "ResultListKeyPrefixRequired")
		assert(typeof(self._matchIdFromKey) == "function", "MatchIdFromResultKeyParserRequired")
		assert(typeof(self._getListRequestBudget) == "function", "StandardListBudgetProviderRequired")
		assert(typeof(self._store.ListKeysAsync) == "function", "ResultStoreListKeysAsyncRequired")
		assert(typeof(self._getReadRequestBudget) == "function", "StandardReadBudgetProviderRequired")
		assert(typeof(self._getWriteRequestBudget) == "function", "StandardWriteBudgetProviderRequired")
	end
	if self._getReadRequestBudget ~= nil or self._getWriteRequestBudget ~= nil then
		assert(typeof(self._getReadRequestBudget) == "function", "StandardReadBudgetProviderRequired")
		assert(typeof(self._getWriteRequestBudget) == "function", "StandardWriteBudgetProviderRequired")
	end
	self._discoveryEnabled = discoveryConfigured
	return self
end

function Repository:_key(matchId: string)
	local ok, key = pcall(self._keyBuilder, matchId)
	if not ok or not nonEmpty(key) then return nil end
	return key
end

function Repository:_serialize(matchId: string, operation: () -> (any, any?, any?))
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	local queue = self._queues[matchId]
	if queue == nil then
		queue = { Items = {}, Running = false }
		self._queues[matchId] = queue
	end

	local signal = self._signalFactory()
	local item = { Operation = operation, Signal = signal, Done = false, Result = nil }
	table.insert(queue.Items, item)

	if not queue.Running then
		queue.Running = true
		self._spawn(function()
			while #queue.Items > 0 do
				local current = table.remove(queue.Items, 1)
				current.Result = table.pack(pcall(current.Operation))
				current.Done = true
				current.Signal:Fire()
			end
			queue.Running = false
			if #queue.Items == 0 and self._queues[matchId] == queue then
				self._queues[matchId] = nil
			end
		end)
	end

	if not item.Done then signal.Event:Wait() end
	signal:Destroy()
	local result = item.Result
	if result == nil or result[1] ~= true then
		return "Pending", nil, if result then tostring(result[2]) else "OperationInterrupted"
	end
	return result[2], result[3], result[4]
end

function Repository:_checkStandardReadBudget(): (boolean, string?)
	if self._getReadRequestBudget == nil then return true, nil end
	local ok, budget = pcall(self._getReadRequestBudget)
	if not ok or not isFinite(budget) then return false, "StandardReadBudgetUnavailable" end
	if budget < 1 then return false, "StandardReadBudgetExhausted" end
	return true, nil
end

function Repository:_checkStandardWriteBudget(): (boolean, string?)
	if self._getWriteRequestBudget == nil then return true, nil end
	local ok, budget = pcall(self._getWriteRequestBudget)
	if not ok or not isFinite(budget) then return false, "StandardWriteBudgetUnavailable" end
	if budget < 1 then return false, "StandardWriteBudgetExhausted" end
	return true, nil
end

function Repository:_read(matchId: string)
	local budgetOk, budgetReason = self:_checkStandardReadBudget()
	if not budgetOk then return "Pending", nil, budgetReason end
	local key = self:_key(matchId)
	if key == nil then return "Invalid", nil, "InvalidAggregateKey" end
	-- Bypass the engine's local GetAsync cache for recovery and unknown-write
	-- reconciliation. A cached nil or old ledger can otherwise misclassify a
	-- write that reached the backend but did not return a successful response.
	local ok, record = pcall(function() return self._store:GetAsync(key, self._getOptions) end)
	if not ok then return "Pending", nil, "StoreReadUnavailable" end
	if record == nil then return "NotFound", nil, nil end
	if typeof(record) ~= "table" or record.MatchId ~= matchId then
		return "Conflict", nil, "AggregateIdentityMismatch"
	end
	if record.SchemaVersion ~= self._schemaVersion then
		return "UnsupportedSchema", nil, "UnsupportedSchema"
	end
	return "Found", copy(record), nil
end

function Repository:_update(matchId: string, transform: (any) -> (any, string, string?))
	-- UpdateAsync consumes StandardRead and StandardWrite. These are preflight
	-- observations, not reservations against later backend throttling.
	local readBudgetOk, readBudgetReason = self:_checkStandardReadBudget()
	if not readBudgetOk then return "Pending", nil, readBudgetReason end
	local writeBudgetOk, writeBudgetReason = self:_checkStandardWriteBudget()
	if not writeBudgetOk then return "Pending", nil, writeBudgetReason end
	local key = self:_key(matchId)
	if key == nil then return "Invalid", nil, "InvalidAggregateKey" end
	local decision = nil
	local ok, updated = pcall(function()
		return self._store:UpdateAsync(key, function(current)
			if current ~= nil and (typeof(current) ~= "table" or current.SchemaVersion ~= self._schemaVersion) then
				decision = { Status = "UnsupportedSchema", Reason = "UnsupportedSchema" }
				return current
			end
			if current ~= nil then
				local aggregateValid, aggregateReason = validateAggregate(current, matchId, self._schemaVersion)
				if not aggregateValid then
					decision = { Status = "RecoveryRequired", Reason = aggregateReason or "AggregateShapeInvalid" }
					return current
				end
			end
			local nextRecord, status, reason = transform(current)
			decision = { Status = status, Reason = reason }
			return nextRecord
		end)
	end)
	if not ok then return "Pending", nil, "StoreWriteUnavailable" end
	if updated == nil then
		if decision ~= nil and decision.Status ~= "Finalized" and decision.Status ~= "Claimed" then
			return decision.Status, nil, decision.Reason
		end
		return "Pending", nil, "WriteOutcomeUnknown"
	end
	if decision == nil then return "Pending", copy(updated), "MissingTransformDecision" end
	return decision.Status, copy(updated), decision.Reason
end

function Repository:StoreFinalizationIntent(candidate: any, operationId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	local valid, _, validationReason = validateResultCandidate(candidate)
	if not valid or not nonEmpty(operationId) then
		return "Invalid", nil, validationReason or "FinalizationIntentIdentityInvalid"
	end
	local matchId = candidate.MatchId
	return self:_serialize(matchId, function()
		local now = self._clock()
		if not isFinite(now) then return "Unavailable", nil, "FinalizationIntentClockUnavailable" end
		local proposed = {
			SchemaVersion = self._schemaVersion,
			MatchId = matchId,
			RecordRevision = 1,
			CreatedAt = now,
			UpdatedAt = now,
			FinalizationIntent = {
				Candidate = copy(candidate),
				OperationId = operationId,
				StoredAt = now,
			},
			GrantDeliveryLedger = {},
			ReturnLedger = {},
		}
		return self:_update(matchId, function(current)
			if current == nil then return proposed, "IntentStored", nil end
			if current.FinalizationIntent ~= nil then
				local existing = current.FinalizationIntent
				if existing.OperationId == operationId
					and existing.Candidate.ResultFingerprint == candidate.ResultFingerprint
					and existing.Candidate.ResultId == candidate.ResultId then
					return current, "AlreadyStored", nil
				end
				return current, "Conflict", "FinalizationIntentIdentityConflict"
			end
			if current.Result ~= nil then
				if current.Result.ResultFingerprint == candidate.ResultFingerprint
					and current.Result.ResultId == candidate.ResultId then
					return current, "AlreadyFinalized", nil
				end
				return current, "Conflict", "ImmutableResultConflict"
			end
			return current, "RecoveryRequired", "AggregateMissingFinalizationState"
		end)
	end)
end

function Repository:GetFinalizationIntent(matchId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if not self:_validMatchId(matchId) then return "Invalid", nil, "InvalidMatchId" end
	return self:_serialize(matchId, function()
		local status, aggregate, reason = self:_read(matchId)
		if status ~= "Found" or aggregate == nil then return status, nil, reason end
		local valid, validationReason = validateAggregate(aggregate, matchId, self._schemaVersion)
		if not valid then return "RecoveryRequired", nil, validationReason or "AggregateShapeInvalid" end
		if aggregate.FinalizationIntent ~= nil then
			return "Found", copy(aggregate.FinalizationIntent), nil
		end
		if aggregate.Result ~= nil then
			return "AlreadyFinalized", copy(aggregate), nil
		end
		return "RecoveryRequired", nil, "AggregateFinalizationStateMissing"
	end)
end

function Repository:FinalizeResult(candidate: any, rewardPlan: any, operationId: string, expectedRevision: number)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	local valid, validationReason = validateFinalization(candidate, rewardPlan)
	if not valid or not nonEmpty(operationId) or not isInteger(expectedRevision) or expectedRevision < 0 then
		return "Invalid", nil, validationReason or "InvalidFinalizationRequest"
	end
	local matchId = candidate.MatchId
	return self:_serialize(matchId, function()
		local now = self._clock()
		local grantLedger = {}
		for _, grant in ipairs(rewardPlan.Grants) do
			grantLedger[grant.GrantId] = {
				GrantId = grant.GrantId,
				UserId = grant.UserId,
				PayloadFingerprint = grant.PayloadFingerprint,
				State = "Pending",
				AttemptCount = 0,
			}
		end
		local proposed = {
			SchemaVersion = self._schemaVersion,
			MatchId = matchId,
			RecordRevision = 1,
			CreatedAt = now,
			UpdatedAt = now,
			Result = copy(candidate),
			RewardPlan = copy(rewardPlan),
			GrantDeliveryLedger = grantLedger,
			ReturnLedger = {},
			FinalizeOperationId = operationId,
		}
		return self:_update(matchId, function(current)
			if current == nil then
				if expectedRevision ~= 0 then return nil, "Conflict", "RevisionMismatch" end
				return proposed, "Finalized", nil
			end
			if typeof(current) ~= "table" or current.MatchId ~= matchId then
				return current, "Conflict", "AggregateIdentityMismatch"
			end
			if current.SchemaVersion ~= self._schemaVersion then
				return current, "UnsupportedSchema", "UnsupportedSchema"
			end
			if current.Result ~= nil then
				if current.FinalizeOperationId == operationId
					and current.Result.ResultFingerprint == candidate.ResultFingerprint
					and current.RewardPlan ~= nil and current.RewardPlan.Fingerprint == rewardPlan.Fingerprint then
					return current, "AlreadyFinalized", nil
				end
				if current.Result.ResultFingerprint == candidate.ResultFingerprint
					and current.RewardPlan ~= nil and current.RewardPlan.Fingerprint == rewardPlan.Fingerprint then
					return current, "AlreadyFinalized", nil
				end
				return current, "Conflict", "ImmutableResultConflict"
			end
			if current.FinalizationIntent ~= nil then
				local intent = current.FinalizationIntent
				if intent.OperationId ~= operationId
					or intent.Candidate.ResultFingerprint ~= candidate.ResultFingerprint
					or intent.Candidate.ResultId ~= candidate.ResultId then
					return current, "Conflict", "FinalizationIntentIdentityConflict"
				end
			elseif current.RecordRevision ~= expectedRevision then
				return current, "Conflict", "RevisionMismatch"
			end
			local nextRecord = copy(current)
			nextRecord.FinalizationIntent = nil
			nextRecord.Result = copy(candidate)
			nextRecord.RewardPlan = copy(rewardPlan)
			nextRecord.GrantDeliveryLedger = grantLedger
			nextRecord.ReturnLedger = {}
			nextRecord.FinalizeOperationId = operationId
			nextRecord.RecordRevision = current.RecordRevision + 1
			nextRecord.UpdatedAt = now
			return nextRecord, "Finalized", nil
		end)
	end)
end

function Repository:ListMatchIds(cursor: string?, pageSize: number)
	if self._destroyed then return "Unavailable", nil, nil, true, "ServiceUnavailable" end
	if not self._discoveryEnabled then
		return "Unavailable", nil, nil, true, "ResultKeyDiscoveryNotConfigured"
	end
	if typeof(pageSize) ~= "number" or pageSize % 1 ~= 0 or pageSize < 1 or pageSize > 50
		or (cursor ~= nil and typeof(cursor) ~= "string") then
		return "Invalid", nil, nil, true, "InvalidResultListRequest"
	end

	local budgetOk, budget = pcall(self._getListRequestBudget)
	if not budgetOk or not isFinite(budget) then
		return "Unavailable", nil, cursor, false, "StandardListBudgetUnavailable"
	end
	if budget < 1 then
		return "Pending", nil, cursor, false, "StandardListBudgetExhausted"
	end

	local pagesOk, pages = pcall(function()
		return self._store:ListKeysAsync(self._listKeyPrefix, pageSize, cursor or "", true)
	end)
	if not pagesOk or pages == nil then
		return "Pending", nil, cursor, false, "ResultKeyEnumerationUnavailable"
	end

	local currentOk, currentPage = pcall(function()
		return pages:GetCurrentPage()
	end)
	if not currentOk or typeof(currentPage) ~= "table" then
		return "Pending", nil, cursor, false, "ResultKeyPageUnavailable"
	end

	local matchIds, seen = {}, {}
	for _, keyInfo in ipairs(currentPage) do
		local keyName = nil
		local keyReadOk = pcall(function()
			keyName = keyInfo.KeyName
		end)
		if not keyReadOk or not nonEmpty(keyName)
			or string.sub(keyName, 1, #self._listKeyPrefix) ~= self._listKeyPrefix then
			return "RecoveryRequired", nil, cursor, false, "ResultKeyPrefixMismatch"
		end

		local parseOk, matchId = pcall(self._matchIdFromKey, keyName)
		if not parseOk or not self:_validMatchId(matchId) then
			return "RecoveryRequired", nil, cursor, false, "ResultKeyIdentityUnparseable"
		end
		local canonicalKey = self:_key(matchId)
		if canonicalKey ~= keyName then
			return "RecoveryRequired", nil, cursor, false, "ResultKeyIdentityMismatch"
		end
		if not seen[matchId] then
			seen[matchId] = true
			table.insert(matchIds, matchId)
		end
	end

	local finishedOk, isFinished = pcall(function() return pages.IsFinished end)
	local cursorOk, nextCursor = pcall(function() return pages.Cursor end)
	if not finishedOk or typeof(isFinished) ~= "boolean" or not cursorOk
		or (not isFinished and (typeof(nextCursor) ~= "string" or nextCursor == "")) then
		return "Pending", nil, cursor, false, "ResultKeyCursorUnavailable"
	end
	return "Found", matchIds, if isFinished then nil else nextCursor, isFinished, nil
end


function Repository:GetResult(matchId: string)
	if not self:_validMatchId(matchId) then return "Invalid", nil, "InvalidMatchId" end
	return self:_serialize(matchId, function()
		local status, aggregate, reason = self:_read(matchId)
		if status ~= "Found" or aggregate == nil then return status, aggregate, reason end
		local valid, validationReason = validateAggregate(aggregate, matchId, self._schemaVersion)
		if not valid then return "RecoveryRequired", nil, validationReason or "AggregateShapeInvalid" end
		if aggregate.FinalizationIntent ~= nil then
			return "Pending", nil, "FinalizationIntentPending"
		end
		return "Found", aggregate, nil
	end)
end

function Repository:GetResultFresh(matchId: string)
	-- _read always disables the GetAsync local cache.
	return self:GetResult(matchId)
end

function Repository:_validMatchId(matchId: any): boolean
	return nonEmpty(matchId) and #matchId <= 128
end

function Repository:ClaimGrant(matchId: string, grantId: string, claimIdentity: string, expectedRevision: number)
	if not self:_validMatchId(matchId) or not nonEmpty(grantId) or not nonEmpty(claimIdentity)
		or not isInteger(expectedRevision) or expectedRevision < 1 then
		return "Invalid", nil, "InvalidGrantClaim"
	end
	return self:_serialize(matchId, function()
		local now = self._clock()
		return self:_update(matchId, function(current)
			if current == nil then return nil, "NotFound", nil end
			local grant = current.GrantDeliveryLedger and current.GrantDeliveryLedger[grantId]
			if grant == nil then return current, "NotFound", "GrantNotFound" end
			if grant.State == "Applied" then return current, "Applied", nil end
			if grant.State == "Conflict" then return current, "Conflict", grant.LastReason end
			if grant.State == "Claimed" then
				if not isFinite(grant.ClaimUntil) then return current, "RecoveryRequired", "GrantClaimLeaseInvalid" end
				if grant.ClaimUntil > now then return current, "AlreadyClaimed", nil end
			end
			if current.RecordRevision ~= expectedRevision then return current, "Conflict", "RevisionMismatch" end
			local nextRecord = copy(current)
			local nextGrant = nextRecord.GrantDeliveryLedger[grantId]
			nextGrant.State = "Claimed"
			nextGrant.ClaimIdentity = claimIdentity
			nextGrant.ClaimGeneration = (nextGrant.ClaimGeneration or 0) + 1
			nextGrant.ClaimUntil = now + self._claimLeaseSeconds
			nextGrant.AttemptCount += 1
			nextGrant.LastAttemptAt = now
			nextRecord.RecordRevision += 1
			nextRecord.UpdatedAt = now
			return nextRecord, "Claimed", nil
		end)
	end)
end

function Repository:MarkGrantApplied(matchId: string, grantId: string, claimIdentity: string, profileRevision: number, expectedRevision: number)
	if not self:_validMatchId(matchId) or not nonEmpty(grantId) or not nonEmpty(claimIdentity)
		or not isInteger(profileRevision) or profileRevision < 0
		or not isInteger(expectedRevision) or expectedRevision < 1 then
		return "Invalid", nil, "InvalidGrantApplied"
	end
	return self:_serialize(matchId, function()
		local now = self._clock()
		return self:_update(matchId, function(current)
			if current == nil then return nil, "NotFound", nil end
			local grant = current.GrantDeliveryLedger and current.GrantDeliveryLedger[grantId]
			if grant == nil then return current, "NotFound", "GrantNotFound" end
			if grant.State == "Applied" then return current, "AlreadyApplied", nil end
			if grant.State == "Conflict" or grant.ClaimIdentity ~= claimIdentity then
				return current, "Conflict", "GrantClaimMismatch"
			end
			if current.RecordRevision ~= expectedRevision then return current, "Conflict", "RevisionMismatch" end
			local nextRecord = copy(current)
			local nextGrant = nextRecord.GrantDeliveryLedger[grantId]
			nextGrant.State = "Applied"
			nextGrant.ProfileRevision = profileRevision
			nextGrant.AppliedAt = now
			nextGrant.ClaimUntil = nil
			nextGrant.LastReason = nil
			nextRecord.RecordRevision += 1
			nextRecord.UpdatedAt = now
			return nextRecord, "Applied", nil
		end)
	end)
end

function Repository:MarkGrantConflict(matchId: string, grantId: string, reasonCode: string, expectedRevision: number)
	if not self:_validMatchId(matchId) or not nonEmpty(grantId) or not nonEmpty(reasonCode)
		or not isInteger(expectedRevision) or expectedRevision < 1 then
		return "Invalid", nil, "InvalidGrantConflict"
	end
	return self:_serialize(matchId, function()
		local now = self._clock()
		return self:_update(matchId, function(current)
			if current == nil then return nil, "NotFound", nil end
			local grant = current.GrantDeliveryLedger and current.GrantDeliveryLedger[grantId]
			if grant == nil then return current, "NotFound", "GrantNotFound" end
			if grant.State == "Conflict" then return current, "AlreadyConflict", nil end
			if grant.State == "Applied" then return current, "Conflict", "GrantAlreadyApplied" end
			if current.RecordRevision ~= expectedRevision then return current, "Conflict", "RevisionMismatch" end
			local nextRecord = copy(current)
			local nextGrant = nextRecord.GrantDeliveryLedger[grantId]
			nextGrant.State = "Conflict"
			nextGrant.LastReason = reasonCode
			nextGrant.ClaimUntil = nil
			nextRecord.RecordRevision += 1
			nextRecord.UpdatedAt = now
			return nextRecord, "Conflict", nil
		end)
	end)
end

function Repository:ReleaseGrantClaim(
	matchId: string,
	grantId: string,
	claimIdentity: string,
	reasonCode: string,
	expectedRevision: number
)
	if not self:_validMatchId(matchId) or not nonEmpty(grantId) or not nonEmpty(claimIdentity)
		or not nonEmpty(reasonCode) or not isInteger(expectedRevision) or expectedRevision < 1 then
		return "Invalid", nil, "InvalidGrantRelease"
	end
	return self:_serialize(matchId, function()
		local now = self._clock()
		return self:_update(matchId, function(current)
			if current == nil then return nil, "NotFound", nil end
			local grant = current.GrantDeliveryLedger and current.GrantDeliveryLedger[grantId]
			if grant == nil then return current, "NotFound", "GrantNotFound" end
			if grant.State == "Applied" then return current, "AlreadyApplied", nil end
			if grant.State ~= "Claimed" or grant.ClaimIdentity ~= claimIdentity then
				return current, "Conflict", "GrantClaimMismatch"
			end
			if current.RecordRevision ~= expectedRevision then return current, "Conflict", "RevisionMismatch" end
			local nextRecord = copy(current)
			local nextGrant = nextRecord.GrantDeliveryLedger[grantId]
			nextGrant.State = "Pending"
			nextGrant.ClaimIdentity = nil
			nextGrant.ClaimUntil = nil
			nextGrant.LastReason = reasonCode
			nextGrant.LastReleasedAt = now
			nextRecord.RecordRevision += 1
			nextRecord.UpdatedAt = now
			return nextRecord, "Released", nil
		end)
	end)
end

function Repository:CreateReturnObligations(matchId: string, returnPolicyVersion: string, expectedRevision: number)
	if not self:_validMatchId(matchId) or not nonEmpty(returnPolicyVersion)
		or not isInteger(expectedRevision) or expectedRevision < 1 then
		return "Invalid", nil, "InvalidReturnObligations"
	end
	return self:_serialize(matchId, function()
		local now = self._clock()
		return self:_update(matchId, function(current)
			if current == nil then return nil, "NotFound", nil end
			if current.ReturnObligationsCreatedAt ~= nil then
				if current.ReturnPolicyVersion == returnPolicyVersion then return current, "AlreadyCreated", nil end
				return current, "Conflict", "ReturnPolicyVersionConflict"
			end
			if current.RecordRevision ~= expectedRevision then return current, "Conflict", "RevisionMismatch" end
			local participants = current.Result and current.Result.Participants
			local seen = participantSet(participants)
			if seen == nil then return current, "RecoveryRequired", "InvalidResultParticipants" end
			local nextRecord = copy(current)
			local ledger = {}
			for _, participant in ipairs(participants) do
				local userId = participant.UserId
				local returnId = matchId .. ":return:" .. tostring(userId)
				ledger[tostring(userId)] = {
					ReturnId = returnId,
					ResultId = current.Result.ResultId,
					MatchId = matchId,
					UserId = userId,
					TargetDestinationPolicyVersion = returnPolicyVersion,
					State = "Pending",
					AttemptCount = 0,
				}
			end
			nextRecord.ReturnLedger = ledger
			nextRecord.ReturnPolicyVersion = returnPolicyVersion
			nextRecord.ReturnObligationsCreatedAt = now
			nextRecord.RecordRevision += 1
			nextRecord.UpdatedAt = now
			return nextRecord, "Created", nil
		end)
	end)
end

function Repository:ClaimReturn(matchId: string, userId: number, returnAttemptId: string, claimIdentity: string, expectedRevision: number)
	if not self:_validMatchId(matchId) or not isInteger(userId) or userId <= 0
		or not nonEmpty(returnAttemptId) or not nonEmpty(claimIdentity)
		or not isInteger(expectedRevision) or expectedRevision < 1 then
		return "Invalid", nil, "InvalidReturnClaim"
	end
	return self:_serialize(matchId, function()
		local now = self._clock()
		return self:_update(matchId, function(current)
			if current == nil then return nil, "NotFound", nil end
			local entry = current.ReturnLedger and current.ReturnLedger[tostring(userId)]
			if entry == nil then return current, "NotFound", "ReturnNotFound" end
			if entry.State == "Completed" then return current, "Completed", nil end
			if entry.State == "Failed" then return current, "Conflict", "ReturnNotRetryable" end
			if entry.State == "Claimed" then
				if not isFinite(entry.ClaimUntil) then return current, "RecoveryRequired", "ReturnClaimLeaseInvalid" end
				if entry.ClaimUntil > now then return current, "AlreadyClaimed", nil end
			end
			if entry.State ~= "Pending" and entry.State ~= "RetryEligible" and entry.State ~= "Claimed" then
				return current, "Conflict", "ReturnStateConflict"
			end
			if current.RecordRevision ~= expectedRevision then return current, "Conflict", "RevisionMismatch" end
			local nextRecord = copy(current)
			local nextEntry = nextRecord.ReturnLedger[tostring(userId)]
			nextEntry.State = "Claimed"
			nextEntry.ReturnAttemptId = returnAttemptId
			nextEntry.ClaimIdentity = claimIdentity
			nextEntry.ClaimGeneration = (nextEntry.ClaimGeneration or 0) + 1
			nextEntry.ClaimUntil = now + self._claimLeaseSeconds
			nextEntry.AttemptCount += 1
			nextEntry.LastAttemptAt = now
			nextRecord.RecordRevision += 1
			nextRecord.UpdatedAt = now
			return nextRecord, "Claimed", nil
		end)
	end)
end

function Repository:RecordReturnArrival(matchId: string, userId: number, returnAttemptId: string, arrivalContext: any, expectedRevision: number)
	if not self:_validMatchId(matchId) or not isInteger(userId) or userId <= 0
		or not nonEmpty(returnAttemptId) or typeof(arrivalContext) ~= "table"
		or not isInteger(arrivalContext.DestinationPlaceId) or arrivalContext.DestinationPlaceId <= 0
		or not nonEmpty(arrivalContext.DestinationJobId)
		or not isInteger(expectedRevision) or expectedRevision < 1 then
		return "Invalid", nil, "InvalidReturnArrival"
	end
	return self:_serialize(matchId, function()
		local now = self._clock()
		return self:_update(matchId, function(current)
			if current == nil then return nil, "NotFound", nil end
			local entry = current.ReturnLedger and current.ReturnLedger[tostring(userId)]
			if entry == nil then return current, "NotFound", "ReturnNotFound" end
			if entry.State == "Completed" then return current, "AlreadyCompleted", nil end
			if entry.ReturnId ~= arrivalContext.ReturnId or entry.ResultId ~= arrivalContext.ResultId
				or entry.MatchId ~= arrivalContext.MatchId or entry.UserId ~= arrivalContext.UserId
				or entry.ReturnAttemptId ~= returnAttemptId
				or arrivalContext.ReturnAttemptId ~= returnAttemptId then
				return current, "Conflict", "ReturnArrivalIdentityMismatch"
			end
			if current.RecordRevision ~= expectedRevision then return current, "Conflict", "RevisionMismatch" end
			local nextRecord = copy(current)
			local nextEntry = nextRecord.ReturnLedger[tostring(userId)]
			nextEntry.State = "Completed"
			nextEntry.ArrivalVerifiedAt = now
			nextEntry.DestinationPlaceId = arrivalContext.DestinationPlaceId
			nextEntry.DestinationJobId = arrivalContext.DestinationJobId
			nextEntry.ClaimUntil = nil
			nextRecord.RecordRevision += 1
			nextRecord.UpdatedAt = now
			return nextRecord, "Completed", nil
		end)
	end)
end

function Repository:RecordReturnFailure(matchId: string, userId: number, returnAttemptId: string, failureClass: string, expectedRevision: number)
	if not self:_validMatchId(matchId) or not isInteger(userId) or userId <= 0
		or not nonEmpty(returnAttemptId) or not nonEmpty(failureClass)
		or not isInteger(expectedRevision) or expectedRevision < 1 then
		return "Invalid", nil, "InvalidReturnFailure"
	end
	return self:_serialize(matchId, function()
		local now = self._clock()
		return self:_update(matchId, function(current)
			if current == nil then return nil, "NotFound", nil end
			local entry = current.ReturnLedger and current.ReturnLedger[tostring(userId)]
			if entry == nil then return current, "NotFound", "ReturnNotFound" end
			if entry.State == "Completed" then return current, "Completed", nil end
			if entry.LastFailureAttemptId == returnAttemptId and entry.LastFailureClass == failureClass then
				return current, entry.State, nil
			end
			if entry.State ~= "Claimed" or entry.ReturnAttemptId ~= returnAttemptId then
				return current, "Conflict", "ReturnAttemptMismatch"
			end
			if current.RecordRevision ~= expectedRevision then return current, "Conflict", "RevisionMismatch" end
			-- ReturnFailurePolicy must be deterministic, pure and non-yielding because
			-- UpdateAsync may invoke this transform more than once.
			local ok, retryEligible = pcall(self._returnFailurePolicy, failureClass, entry.AttemptCount, copy(entry))
			if not ok or typeof(retryEligible) ~= "boolean" then
				return current, "Pending", "ReturnFailurePolicyUnavailable"
			end
			local nextRecord = copy(current)
			local nextEntry = nextRecord.ReturnLedger[tostring(userId)]
			nextEntry.State = if retryEligible then "RetryEligible" else "Failed"
			nextEntry.LastFailureClass = failureClass
			nextEntry.LastFailureAttemptId = returnAttemptId
			nextEntry.LastFailureAt = now
			nextEntry.ClaimUntil = nil
			nextRecord.RecordRevision += 1
			nextRecord.UpdatedAt = now
			return nextRecord, if retryEligible then "RetryEligible" else "Failed", nil
		end)
	end)
end

function Repository:ReconcileAggregate(matchId: string)
	local status, aggregate, reason = self:GetResult(matchId)
	if status == "Pending" or status == "Unavailable" then return "Pending", nil, reason end
	if status == "NotFound" then return "NotFound", nil, nil end
	if status ~= "Found" or aggregate == nil then
		return "RecoveryRequired", nil, reason or status
	end

	local appliedCount, pendingGrantCount = 0, 0
	for _, grant in ipairs(aggregate.RewardPlan.Grants) do
		local ledger = aggregate.GrantDeliveryLedger[grant.GrantId]
		if ledger.State == "Applied" then
			appliedCount += 1
		elseif ledger.State == "Pending" or ledger.State == "Claimed" then
			pendingGrantCount += 1
		end
	end

	local completedReturnCount = 0
	for _, entry in pairs(aggregate.ReturnLedger) do
		if entry.State == "Completed" then completedReturnCount += 1 end
	end

	local returnCount = 0
	for _ in pairs(aggregate.ReturnLedger) do returnCount += 1 end
	return "Reconciled", {
		MatchId = matchId,
		RecordRevision = aggregate.RecordRevision,
		GrantCount = #aggregate.RewardPlan.Grants,
		AppliedGrantCount = appliedCount,
		PendingGrantCount = pendingGrantCount,
		ReturnCount = returnCount,
		CompletedReturnCount = completedReturnCount,
	}, nil
end

function Repository:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	return true
end

return Repository
