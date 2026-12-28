--!strict
-- RUINED SEASON | MatchResultsRepository
-- Sole durable writer for immutable result/reward plans and mutable per-player
-- grant/return ledgers. Player profile and teleport writes are separate systems.

local Repository = {}
Repository.__index = Repository

local RESULT_STORE = "AFTERLIFE_MatchResults_v1"
local USER_INDEX_STORE = "AFTERLIFE_MatchObligationIndex_v1"
local MAX_KEY_MATCH_ID = 48
local CLAIM_SECONDS = 60

local function validId(value: any, maximum: number?): boolean
	return typeof(value) == "string" and #value > 0 and #value <= (maximum or 96)
		and string.match(value, "^[%w_%-]+$") ~= nil
end

local function positiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value and value > 0
		and value ~= math.huge and value ~= -math.huge and value % 1 == 0
end

local function resultKey(matchId: string): string return "R_" .. matchId end
local function userKey(userId: number): string return "U_" .. tostring(userId) end

local function cloneAggregate(previous: any): any
	if previous == nil then
		return {
			SchemaVersion = 1, MatchId = nil, RecordRevision = 0,
			Result = nil, RewardPlan = nil, GrantDeliveryLedger = {}, ReturnLedger = {},
			CreatedAt = nil, UpdatedAt = nil, ReturnObligationsCreatedAt = nil,
			ReturnPolicyVersion = nil,
		}
	end
	local nextRecord = table.clone(previous)
	nextRecord.GrantDeliveryLedger = table.clone(previous.GrantDeliveryLedger or {})
	nextRecord.ReturnLedger = table.clone(previous.ReturnLedger or {})
	return nextRecord
end

function Repository.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.DataStoreService ~= nil, "DataStoreServiceRequired")
	local self = setmetatable({}, Repository)
	self._store = dependencies.DataStoreService:GetDataStore(RESULT_STORE)
	self._indexStore = dependencies.DataStoreService:GetDataStore(USER_INDEX_STORE)
	self._queues = {}
	self._clock = dependencies.Clock or os.time
	self._allowedReturnPlaceId = dependencies.AllowedReturnPlaceId
	self._destroyed = false
	return self
end

function Repository:_now(): number return self._clock() end

function Repository:_withQueue(matchId: string, callback: () -> (any, string?))
	if self._destroyed then return nil, "Unavailable" end
	local queue = self._queues[matchId]
	if queue == nil then
		queue = { Waiters = {} }
		self._queues[matchId] = queue
	else
		local waiter = Instance.new("BindableEvent")
		table.insert(queue.Waiters, waiter)
		waiter.Event:Wait()
		waiter:Destroy()
	end
	local result, reason
	if self._destroyed then
		reason = "Unavailable"
	else
		local ok, value, valueReason = pcall(callback)
		if ok then result, reason = value, valueReason else reason = "Pending" end
	end
	local nextWaiter = table.remove(queue.Waiters, 1)
	if nextWaiter ~= nil then nextWaiter:Fire() else self._queues[matchId] = nil end
	return result, reason
end

function Repository:_readRaw(matchId: string)
	local ok, result = pcall(function() return self._store:GetAsync(resultKey(matchId)) end)
	if not ok then return nil, "Pending" end
	return result, nil
end

function Repository:_update(matchId: string, transform: (any) -> any)
	return self:_withQueue(matchId, function()
		local ok, result = pcall(function()
			return self._store:UpdateAsync(resultKey(matchId), transform)
		end)
		if not ok then return nil, "Pending" end
		return result, nil
	end)
end

function Repository:_updateUserIndex(userId: number, kind: string, matchId: string, add: boolean)
	if not positiveInteger(userId) or (kind ~= "Grants" and kind ~= "Returns") then return false, "InvalidIndexRequest" end
	local ok, result = pcall(function()
		return self._indexStore:UpdateAsync(userKey(userId), function(previous)
			local index = if typeof(previous) == "table" then table.clone(previous) else { SchemaVersion = 1, Grants = {}, Returns = {} }
			index.Grants = table.clone(index.Grants or {})
			index.Returns = table.clone(index.Returns or {})
			if add then index[kind][matchId] = true else index[kind][matchId] = nil end
			index.UpdatedAt = self:_now()
			return index
		end)
	end)
	if not ok or typeof(result) ~= "table" then return false, "Pending" end
	return true, nil
end

function Repository:FinalizeResult(resultCandidate: any, rewardPlan: any, operationId: string, expectedRevision: number?)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(resultCandidate) ~= "table" or not validId(resultCandidate.MatchId, MAX_KEY_MATCH_ID)
		or not validId(resultCandidate.ResultId) or not validId(resultCandidate.ResultFingerprint, 512)
		or typeof(resultCandidate.Participants) ~= "table" or #resultCandidate.Participants < 2
		or typeof(rewardPlan) ~= "table" or not validId(rewardPlan.Version, 96)
		or not validId(rewardPlan.Fingerprint, 512) or typeof(rewardPlan.Grants) ~= "table"
		or #rewardPlan.Grants ~= (if resultCandidate.Outcome == "InvalidMatch" then 0 else #resultCandidate.Participants)
		or not validId(operationId) then
		return "Invalid", nil, "InvalidResultCandidate"
	end
	local matchId = resultCandidate.MatchId
	local participantUsers = {}
	for _, participant in ipairs(resultCandidate.Participants) do
		if typeof(participant) ~= "table" or not positiveInteger(participant.UserId)
			or participantUsers[participant.UserId] then return "Invalid", nil, "InvalidResultParticipant" end
		participantUsers[participant.UserId] = true
	end
	local grantLedger, seenUsers, seenGrants = {}, {}, {}
	for _, grant in ipairs(rewardPlan.Grants) do
		if typeof(grant) ~= "table" or not validId(grant.GrantId) or not positiveInteger(grant.UserId)
			or not validId(grant.PayloadFingerprint, 512) or typeof(grant.Payload) ~= "table"
			or not participantUsers[grant.UserId]
			or seenUsers[grant.UserId] or seenGrants[grant.GrantId] then
			return "Invalid", nil, "InvalidRewardPlan"
		end
		seenUsers[grant.UserId], seenGrants[grant.GrantId] = true, true
		grantLedger[grant.GrantId] = {
			GrantId = grant.GrantId, UserId = grant.UserId,
			Payload = table.clone(grant.Payload), PayloadFingerprint = grant.PayloadFingerprint,
			RewardDefinitionVersion = rewardPlan.Version, State = "Pending",
			ClaimGeneration = 0, AttemptCount = 0, LastReason = nil,
		}
	end
	local existingStatus, existing = self:GetResult(matchId)
	if existingStatus == "Found" and existing ~= nil then
		if existing.Result == nil or existing.Result.ResultFingerprint ~= resultCandidate.ResultFingerprint
			or existing.RewardPlan == nil or existing.RewardPlan.Fingerprint ~= rewardPlan.Fingerprint
			or existing.FinalizeOperationId ~= operationId then
			return "Conflict", existing, "ResultFingerprintConflict"
		end
	elseif existingStatus ~= "NotFound" then
		return "Pending", nil, "ResultPreflightReadPending"
	end
	local result = table.clone(resultCandidate)
	local plan = table.clone(rewardPlan)
	-- Publish discoverability before the immutable aggregate commit. This can
	-- create harmless stale index entries, but a committed result can never
	-- become undiscoverable merely because a later projection write failed.
	for _, grant in ipairs(rewardPlan.Grants) do
		local indexed, indexReason = self:_updateUserIndex(grant.UserId, "Grants", matchId, true)
		if not indexed then return "Pending", nil, indexReason or "GrantIndexPending" end
	end
	local disposition = "Finalized"
	local saved, reason = self:_update(matchId, function(previous)
		if previous ~= nil and previous.Result ~= nil then
			if previous.Result.ResultFingerprint == result.ResultFingerprint
				and previous.RewardPlan ~= nil
				and previous.RewardPlan.Fingerprint == plan.Fingerprint
				and previous.FinalizeOperationId == operationId then
				disposition = "AlreadyFinalized"
				return previous
			end
			disposition = "Conflict"
			return previous
		end
		if previous ~= nil and expectedRevision ~= nil and previous.RecordRevision ~= expectedRevision then
			disposition = "Conflict"
			return previous
		end
		local now = self:_now()
		return {
			SchemaVersion = 1, MatchId = matchId, RecordRevision = 1,
			CreatedAt = now, UpdatedAt = now, Result = result, RewardPlan = plan,
			GrantDeliveryLedger = grantLedger, ReturnLedger = {},
			FinalizeOperationId = operationId, ReturnObligationsCreatedAt = nil,
			ReturnPolicyVersion = nil,
		}
	end)
	if saved == nil then return "Pending", nil, reason end
	if disposition == "Conflict" then return "Conflict", saved, "ResultFingerprintConflict" end
	return disposition, saved, nil
end

function Repository:GetResult(matchId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if not validId(matchId, MAX_KEY_MATCH_ID) then return "Invalid", nil, "InvalidMatchId" end
	local record, reason = self:_readRaw(matchId)
	if record == nil then return if reason then "Pending" else "NotFound", nil, reason end
	if typeof(record) ~= "table" or record.SchemaVersion ~= 1 or record.MatchId ~= matchId then
		return "UnsupportedSchema", nil, "InvalidResultAggregate"
	end
	return "Found", record, nil
end

function Repository:ClaimGrant(matchId: string, grantId: string, claimIdentity: string, expectedRevision: number)
	if not validId(matchId, MAX_KEY_MATCH_ID) or not validId(grantId) or not validId(claimIdentity)
		or not positiveInteger(expectedRevision) then return "Invalid", nil, "InvalidGrantClaim" end
	local disposition = "Pending"
	local saved, reason = self:_update(matchId, function(previous)
		if previous == nil then disposition = "Conflict"; return previous end
		local entry = previous.GrantDeliveryLedger and previous.GrantDeliveryLedger[grantId]
		if entry == nil then disposition = "Conflict"; return previous end
		if entry.State == "Applied" then disposition = "Applied"; return previous end
		if entry.State == "Conflict" or entry.State == "RecoveryRequired" then disposition = "Conflict"; return previous end
		if entry.State == "Claimed" and (entry.ClaimUntil or math.huge) > self:_now() then
			disposition = if entry.ClaimIdentity == claimIdentity then "Claimed" else "AlreadyClaimed"
			return previous
		end
		if previous.RecordRevision ~= expectedRevision then disposition = "Pending"; return previous end
		local nextRecord = cloneAggregate(previous)
		local nextEntry = table.clone(entry)
		nextEntry.State = "Claimed"
		nextEntry.ClaimIdentity = claimIdentity
		nextEntry.ClaimGeneration = (entry.ClaimGeneration or 0) + 1
		nextEntry.ClaimUntil = self:_now() + CLAIM_SECONDS
		nextEntry.AttemptCount = (entry.AttemptCount or 0) + 1
		nextEntry.LastAttemptAt = self:_now()
		nextRecord.GrantDeliveryLedger[grantId] = nextEntry
		nextRecord.RecordRevision += 1
		nextRecord.UpdatedAt = self:_now()
		disposition = "Claimed"
		return nextRecord
	end)
	if saved == nil then return "Pending", nil, reason end
	local entry = saved.GrantDeliveryLedger and saved.GrantDeliveryLedger[grantId]
	return disposition, if entry then { Aggregate = saved, Grant = entry } else nil, nil
end

function Repository:MarkGrantApplied(matchId: string, grantId: string, claimIdentity: string, profileRevision: number, expectedRevision: number)
	local disposition = "Pending"
	local saved, reason = self:_update(matchId, function(previous)
		if previous == nil then disposition = "Conflict"; return previous end
		local entry = previous.GrantDeliveryLedger and previous.GrantDeliveryLedger[grantId]
		if entry == nil then disposition = "Conflict"; return previous end
		if entry.State == "Applied" then disposition = "AlreadyApplied"; return previous end
		if entry.State ~= "Claimed" or entry.ClaimIdentity ~= claimIdentity then disposition = "Conflict"; return previous end
		local nextRecord = cloneAggregate(previous)
		local nextEntry = table.clone(entry)
		nextEntry.State = "Applied"
		nextEntry.AppliedAt = self:_now()
		nextEntry.ProfileRevision = profileRevision
		nextEntry.ClaimUntil = nil
		nextRecord.GrantDeliveryLedger[grantId] = nextEntry
		nextRecord.RecordRevision += 1
		nextRecord.UpdatedAt = self:_now()
		disposition = "Applied"
		return nextRecord
	end)
	if saved == nil then return "Pending", nil, reason end
	if disposition == "Applied" or disposition == "AlreadyApplied" then
		local entry = saved.GrantDeliveryLedger[grantId]
		if entry ~= nil then self:_updateUserIndex(entry.UserId, "Grants", matchId, false) end
	end
	return disposition, saved.GrantDeliveryLedger and saved.GrantDeliveryLedger[grantId], nil
end

function Repository:MarkGrantConflict(matchId: string, grantId: string, reasonCode: string, expectedRevision: number)
	local disposition = "Pending"
	local saved, reason = self:_update(matchId, function(previous)
		if previous == nil then disposition = "Conflict"; return previous end
		local entry = previous.GrantDeliveryLedger and previous.GrantDeliveryLedger[grantId]
		if entry == nil then disposition = "Conflict"; return previous end
		if entry.State == "Applied" then disposition = "Conflict"; return previous end
		if entry.State == "Conflict" then disposition = "AlreadyConflict"; return previous end
		if previous.RecordRevision ~= expectedRevision then disposition = "Pending"; return previous end
		local nextRecord = cloneAggregate(previous)
		local nextEntry = table.clone(entry)
		nextEntry.State = "Conflict"
		nextEntry.LastReason = reasonCode
		nextEntry.ConflictAt = self:_now()
		nextRecord.GrantDeliveryLedger[grantId] = nextEntry
		nextRecord.RecordRevision += 1
		nextRecord.UpdatedAt = self:_now()
		disposition = "Conflict"
		return nextRecord
	end)
	if saved == nil then return "Pending", nil, reason end
	if disposition == "Conflict" or disposition == "AlreadyConflict" then
		local entry = saved.GrantDeliveryLedger and saved.GrantDeliveryLedger[grantId]
		if entry ~= nil then self:_updateUserIndex(entry.UserId, "Grants", matchId, false) end
	end
	return disposition, saved.GrantDeliveryLedger and saved.GrantDeliveryLedger[grantId], nil
end

function Repository:CreateReturnObligations(matchId: string, returnPolicyVersion: string, expectedRevision: number)
	if not validId(matchId, MAX_KEY_MATCH_ID) or not validId(returnPolicyVersion)
		or not positiveInteger(expectedRevision) then return "Invalid", nil, "InvalidReturnObligations" end
	local readStatus, current = self:GetResult(matchId)
	if readStatus ~= "Found" or current == nil then return "Pending", nil, "ReturnResultReadPending" end
	if current.ReturnObligationsCreatedAt ~= nil and current.ReturnPolicyVersion == returnPolicyVersion then
		for userId in pairs(current.ReturnLedger or {}) do
			local indexed, indexReason = self:_updateUserIndex(tonumber(userId), "Returns", matchId, true)
			if not indexed then return "Pending", current, indexReason or "ReturnIndexPending" end
		end
		return "AlreadyCreated", current, nil
	end
	if current.RecordRevision ~= expectedRevision then return "Pending", current, "RevisionMismatch" end
	for _, participant in ipairs(current.Result.Participants or {}) do
		local indexed, indexReason = self:_updateUserIndex(participant.UserId, "Returns", matchId, true)
		if not indexed then return "Pending", current, indexReason or "ReturnIndexPending" end
	end
	local disposition = "Pending"
	local saved, reason = self:_update(matchId, function(previous)
		if previous == nil or previous.Result == nil then disposition = "Conflict"; return previous end
		if previous.ReturnObligationsCreatedAt ~= nil then
			if previous.ReturnPolicyVersion == returnPolicyVersion then disposition = "AlreadyCreated"
			else disposition = "Conflict" end
			return previous
		end
		if previous.RecordRevision ~= expectedRevision then disposition = "Pending"; return previous end
		local nextRecord = cloneAggregate(previous)
		for _, participant in ipairs(previous.Result.Participants or {}) do
			local userId = participant.UserId
			if positiveInteger(userId) then
				nextRecord.ReturnLedger[tostring(userId)] = {
					ReturnId = matchId .. "_R_" .. tostring(userId),
					ResultId = previous.Result.ResultId, MatchId = matchId, UserId = userId,
					TargetDestinationPolicyVersion = returnPolicyVersion,
					State = "Pending", AttemptCount = 0,
				}
			end
		end
		nextRecord.ReturnPolicyVersion = returnPolicyVersion
		nextRecord.ReturnObligationsCreatedAt = self:_now()
		nextRecord.RecordRevision += 1
		nextRecord.UpdatedAt = self:_now()
		disposition = "Created"
		return nextRecord
	end)
	if saved == nil then return "Pending", nil, reason end
	return disposition, saved, if disposition == "Conflict" then "ReturnPolicyConflict" else nil
end

function Repository:ClaimReturn(matchId: string, userId: number, returnAttemptId: string, claimIdentity: string, expectedRevision: number)
	if not validId(matchId, MAX_KEY_MATCH_ID) or not positiveInteger(userId)
		or not validId(returnAttemptId) or not validId(claimIdentity)
		or not positiveInteger(expectedRevision) then return "Invalid", nil, "InvalidReturnClaim" end
	local disposition = "Pending"
	local saved, reason = self:_update(matchId, function(previous)
		if previous == nil then disposition = "Conflict"; return previous end
		local entry = previous.ReturnLedger and previous.ReturnLedger[tostring(userId)]
		if entry == nil then disposition = "Conflict"; return previous end
		if entry.State == "Completed" then disposition = "Completed"; return previous end
		if entry.State == "Claimed" or entry.State == "TeleportRequested" then
			if entry.ReturnAttemptId == returnAttemptId and entry.ClaimIdentity == claimIdentity then
				disposition = if entry.State == "Claimed" then "Claimed" else "AlreadyClaimed"
				return previous
			end
			if entry.State == "TeleportRequested" or entry.TeleportRequestedAt ~= nil then
				disposition = "Pending"
				return previous
			end
		end
		if previous.RecordRevision ~= expectedRevision then disposition = "Pending"; return previous end
		if entry.State ~= "Pending" and entry.State ~= "RetryEligible" and entry.State ~= "Claimed" then
			disposition = "Conflict"
			return previous
		end
		local nextRecord = cloneAggregate(previous)
		local nextEntry = table.clone(entry)
		nextEntry.State = "Claimed"
		nextEntry.ReturnAttemptId = returnAttemptId
		nextEntry.ClaimIdentity = claimIdentity
		nextEntry.AttemptCount = (entry.AttemptCount or 0) + 1
		nextEntry.ClaimedAt = self:_now()
		nextRecord.ReturnLedger[tostring(userId)] = nextEntry
		nextRecord.RecordRevision += 1
		nextRecord.UpdatedAt = self:_now()
		disposition = "Claimed"
		return nextRecord
	end)
	if saved == nil then return "Pending", nil, reason end
	return disposition, saved, nil
end

function Repository:MarkReturnTeleportRequested(matchId: string, userId: number, returnAttemptId: string, claimIdentity: string, expectedRevision: number)
	local disposition = "Pending"
	local saved, reason = self:_update(matchId, function(previous)
		if previous == nil then disposition = "Conflict"; return previous end
		local entry = previous.ReturnLedger and previous.ReturnLedger[tostring(userId)]
		if entry == nil then disposition = "Conflict"; return previous end
		if entry.State == "TeleportRequested" and entry.ReturnAttemptId == returnAttemptId
			and entry.ClaimIdentity == claimIdentity then disposition = "AlreadyRequested"; return previous end
		if entry.State ~= "Claimed" or entry.ReturnAttemptId ~= returnAttemptId
			or entry.ClaimIdentity ~= claimIdentity then
			disposition = "Conflict"; return previous
		end
		local nextRecord = cloneAggregate(previous)
		local nextEntry = table.clone(entry)
		nextEntry.State = "TeleportRequested"
		nextEntry.TeleportRequestedAt = self:_now()
		nextRecord.ReturnLedger[tostring(userId)] = nextEntry
		nextRecord.RecordRevision += 1
		nextRecord.UpdatedAt = self:_now()
		disposition = "Requested"
		return nextRecord
	end)
	if saved == nil then return "Pending", nil, reason end
	return disposition, saved, nil
end

function Repository:RecordReturnArrival(matchId: string, userId: number, returnAttemptId: string, arrivalContext: any, expectedRevision: number)
	local disposition = "Pending"
	local saved, reason = self:_update(matchId, function(previous)
		if previous == nil then disposition = "Conflict"; return previous end
		local entry = previous.ReturnLedger and previous.ReturnLedger[tostring(userId)]
		if entry == nil then disposition = "Conflict"; return previous end
		if entry.State == "Completed" and entry.ReturnAttemptId == returnAttemptId then disposition = "AlreadyCompleted"; return previous end
		if entry.ReturnAttemptId ~= returnAttemptId
			or (entry.State ~= "Claimed" and entry.State ~= "TeleportRequested")
			or typeof(arrivalContext) ~= "table"
			or arrivalContext.MatchId ~= matchId or arrivalContext.UserId ~= userId
			or arrivalContext.ReturnId ~= entry.ReturnId or arrivalContext.ResultId ~= entry.ResultId
			or arrivalContext.ReturnAttemptId ~= returnAttemptId
			or arrivalContext.ClaimIdentity ~= entry.ClaimIdentity
			or arrivalContext.DestinationPolicyVersion ~= entry.TargetDestinationPolicyVersion then
			disposition = "Conflict"; return previous
		end
		local nextRecord = cloneAggregate(previous)
		local nextEntry = table.clone(entry)
		nextEntry.State = "Completed"
		nextEntry.ArrivalMode = "VerifiedTeleport"
		nextEntry.DestinationPlaceId = arrivalContext.DestinationPlaceId
		nextEntry.DestinationJobId = arrivalContext.DestinationJobId
		nextEntry.CompletedAt = self:_now()
		nextRecord.ReturnLedger[tostring(userId)] = nextEntry
		nextRecord.RecordRevision += 1
		nextRecord.UpdatedAt = self:_now()
		disposition = "Completed"
		return nextRecord
	end)
	if saved == nil then return "Pending", nil, reason end
	if disposition == "Completed" or disposition == "AlreadyCompleted" then
		self:_updateUserIndex(userId, "Returns", matchId, false)
	end
	return disposition, saved.ReturnLedger and saved.ReturnLedger[tostring(userId)], nil
end

function Repository:RecordReturnFailure(matchId: string, userId: number, returnAttemptId: string, failureClass: string, expectedRevision: number)
	local retryable = failureClass == "TeleportInitFailed" or failureClass == "TransientTeleportFailure"
	local disposition = "Pending"
	local saved, reason = self:_update(matchId, function(previous)
		if previous == nil then disposition = "Conflict"; return previous end
		local entry = previous.ReturnLedger and previous.ReturnLedger[tostring(userId)]
		if entry == nil or entry.ReturnAttemptId ~= returnAttemptId then disposition = "Conflict"; return previous end
		if entry.State == "Completed" then disposition = "Conflict"; return previous end
		if entry.State ~= "Claimed" and entry.State ~= "TeleportRequested" then disposition = "Pending"; return previous end
		local nextRecord = cloneAggregate(previous)
		local nextEntry = table.clone(entry)
		nextEntry.State = if retryable then "RetryEligible" else "Failed"
		nextEntry.LastFailureClass = failureClass
		nextEntry.LastFailureAt = self:_now()
		nextEntry.ClaimIdentity = nil
		nextEntry.ClaimUntil = nil
		nextRecord.ReturnLedger[tostring(userId)] = nextEntry
		nextRecord.RecordRevision += 1
		nextRecord.UpdatedAt = self:_now()
		disposition = if retryable then "RetryEligible" else "Failed"
		return nextRecord
	end)
	if saved == nil then return "Pending", nil, reason end
	if disposition == "Failed" then self:_updateUserIndex(userId, "Returns", matchId, false) end
	return disposition, saved.ReturnLedger and saved.ReturnLedger[tostring(userId)], nil
end

function Repository:CompleteReturnAtDestination(matchId: string, userId: number, destinationPlaceId: number, destinationJobId: string)
	if not validId(matchId, MAX_KEY_MATCH_ID) or not positiveInteger(userId)
		or not positiveInteger(destinationPlaceId) or not validId(destinationJobId)
		or (self._allowedReturnPlaceId ~= nil and destinationPlaceId ~= self._allowedReturnPlaceId) then
		return "Invalid", nil, "InvalidDestinationRecovery"
	end
	local disposition = "Pending"
	local saved, reason = self:_update(matchId, function(previous)
		if previous == nil then disposition = "Conflict"; return previous end
		local entry = previous.ReturnLedger and previous.ReturnLedger[tostring(userId)]
		if entry == nil then disposition = "Conflict"; return previous end
		if entry.State == "Completed" then disposition = "AlreadyCompleted"; return previous end
		if entry.State == "Failed" or entry.State == "RecoveryRequired" then disposition = "Conflict"; return previous end
		local nextRecord = cloneAggregate(previous)
		local nextEntry = table.clone(entry)
		nextEntry.State = "Completed"
		nextEntry.ArrivalMode = "RejoinedDestination"
		nextEntry.DestinationPlaceId = destinationPlaceId
		nextEntry.DestinationJobId = destinationJobId
		nextEntry.ReturnAttemptId = nextEntry.ReturnAttemptId or ("REJOINED_" .. tostring(userId))
		nextEntry.CompletedAt = self:_now()
		nextRecord.ReturnLedger[tostring(userId)] = nextEntry
		nextRecord.RecordRevision += 1
		nextRecord.UpdatedAt = self:_now()
		disposition = "Completed"
		return nextRecord
	end)
	if saved == nil then return "Pending", nil, reason end
	if disposition == "Completed" or disposition == "AlreadyCompleted" then self:_updateUserIndex(userId, "Returns", matchId, false) end
	return disposition, saved.ReturnLedger and saved.ReturnLedger[tostring(userId)], nil
end

function Repository:GetPendingGrantMatchIds(userId: number)
	if not positiveInteger(userId) then return nil, "InvalidUserId" end
	local ok, index = pcall(function() return self._indexStore:GetAsync(userKey(userId)) end)
	if not ok then return nil, "Pending" end
	local result = {}
	for matchId in pairs(typeof(index) == "table" and index.Grants or {}) do table.insert(result, matchId) end
	table.sort(result)
	return result, nil
end

function Repository:GetPendingReturnMatchIds(userId: number)
	if not positiveInteger(userId) then return nil, "InvalidUserId" end
	local ok, index = pcall(function() return self._indexStore:GetAsync(userKey(userId)) end)
	if not ok then return nil, "Pending" end
	local result = {}
	for matchId in pairs(typeof(index) == "table" and index.Returns or {}) do table.insert(result, matchId) end
	table.sort(result)
	return result, nil
end

function Repository:ReconcileAggregate(matchId: string)
	local status, aggregate, reason = self:GetResult(matchId)
	if status ~= "Found" or aggregate == nil then return status, nil, reason end
	local grants = { Pending = 0, Claimed = 0, Applied = 0, Conflict = 0 }
	for _, entry in pairs(aggregate.GrantDeliveryLedger or {}) do
		grants[entry.State] = (grants[entry.State] or 0) + 1
	end
	local returns = { Pending = 0, Claimed = 0, TeleportRequested = 0, Completed = 0, Failed = 0 }
	for _, entry in pairs(aggregate.ReturnLedger or {}) do
		returns[entry.State] = (returns[entry.State] or 0) + 1
	end
	return "Reconciled", {
		MatchId = matchId, RecordRevision = aggregate.RecordRevision,
		GrantDelivery = grants, Returns = returns,
		ResultFinalized = aggregate.Result ~= nil and aggregate.RewardPlan ~= nil,
		ReturnObligationsCreated = aggregate.ReturnObligationsCreatedAt ~= nil,
	}, nil
end

function Repository:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	return true
end

return table.freeze(Repository)
