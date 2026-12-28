--!strict
-- RUINED SEASON | MatchResultsRecoveryWorker
-- Discovers immutable match-result aggregates from their owning DataStore and
-- re-drives idempotent reward work after server restart. Return launch remains
-- disabled unless the composition root supplies an approved recovery context.

local Worker = {}
Worker.__index = Worker

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function isInteger(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge and value % 1 == 0
end

local function isPersistenceBackpressure(reasonCode: any): boolean
	return reasonCode == "StandardReadBudgetUnavailable"
		or reasonCode == "StandardReadBudgetExhausted"
		or reasonCode == "StandardWriteBudgetUnavailable"
		or reasonCode == "StandardWriteBudgetExhausted"
		or reasonCode == "StandardListBudgetUnavailable"
		or reasonCode == "StandardListBudgetExhausted"
		or reasonCode == "StoreReadUnavailable"
		or reasonCode == "StoreWriteUnavailable"
		or reasonCode == "WriteOutcomeUnknown"
		or reasonCode == "ResultKeyEnumerationUnavailable"
		or reasonCode == "ResultKeyPageUnavailable"
		or reasonCode == "ResultKeyCursorUnavailable"
		or reasonCode == "OperationInterrupted"
end

function Worker.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Repository ~= nil, "MatchResultsRepositoryRequired")
	assert(typeof(dependencies.Repository.ListMatchIds) == "function", "DurableResultDiscoveryRequired")
	assert(typeof(dependencies.Repository.GetResultFresh) == "function", "FreshResultReadRequired")
	assert(typeof(dependencies.Repository.ReconcileAggregate) == "function", "AggregateReconciliationRequired")
	assert(dependencies.RewardService ~= nil, "RewardServiceRequired")
	assert(typeof(dependencies.RewardService.DeliverPending) == "function", "RewardDispatcherRequired")
	assert(dependencies.RewardService._repository == dependencies.Repository,
		"RecoveryWorkerMustShareResultRepository")
	assert(typeof(dependencies.ScheduleNextPass) == "function", "RecoveryPassSchedulerRequired")
	assert(isInteger(dependencies.PageSize) and dependencies.PageSize >= 1 and dependencies.PageSize <= 50,
		"RecoveryPageSizeRequired")
	assert(isInteger(dependencies.MaxPagesPerPass) and dependencies.MaxPagesPerPass >= 1
		and dependencies.MaxPagesPerPass <= 20, "RecoveryPageBoundRequired")
	assert(dependencies.ReturnCoordinator ~= nil, "ReturnCoordinatorRequired")
	assert(typeof(dependencies.ReturnCoordinator.RecoverClaimedAttempts) == "function",
		"ClaimedReturnRecoveryContractInvalid")
	assert(dependencies.ReturnCoordinator._repository == dependencies.Repository,
		"ReturnCoordinatorMustShareResultRepository")
	assert(dependencies.BuildReturnContext == nil
		or typeof(dependencies.BuildReturnContext) == "function", "ReturnContextFactoryInvalid")

	return setmetatable({
		_repository = dependencies.Repository,
		_rewards = dependencies.RewardService,
		_returns = dependencies.ReturnCoordinator,
		_scheduleNextPass = dependencies.ScheduleNextPass,
		_buildReturnContext = dependencies.BuildReturnContext,
		_pageSize = dependencies.PageSize,
		_maxPagesPerPass = dependencies.MaxPagesPerPass,
		_logger = dependencies.Logger,
		_cursor = nil,
		_scheduled = false,
		_running = false,
		_started = false,
		_destroyed = false,
		_passNumber = 0,
	}, Worker)
end

function Worker:_log(eventName: string, details: any?)
	if typeof(self._logger) == "function" then
		task.defer(function()
			pcall(self._logger, eventName, details)
		end)
	end
end

function Worker:_schedule(cursor: string?, reasonCode: string?)
	if self._destroyed or self._scheduled then return false, "AlreadyScheduled" end
	-- Set before calling the injected scheduler so even a synchronous test
	-- scheduler cannot re-enter and then be overwritten by this frame.
	self._scheduled = true
	local ok, scheduled = pcall(self._scheduleNextPass, cursor, reasonCode, function()
		self._scheduled = false
		if not self._destroyed then
			self:RunPass(cursor)
		end
	end)
	if not ok or scheduled ~= true then
		self._scheduled = false
		self:_log("ResultRecoveryScheduleUnavailable", {
			ReasonCode = reasonCode or "ScheduleRejected",
			CursorPresent = cursor ~= nil,
		})
		return false, "RecoveryScheduleUnavailable"
	end
	return true, nil
end

function Worker:Start()
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._started then return false, "AlreadyStarted" end
	self._started = true
	local scheduled, reason = self:_schedule(nil, "InitialDiscovery")
	if not scheduled then self._started = false end
	return scheduled, reason
end

function Worker:RunPass(cursor: string?)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if not self._started then return "Rejected", nil, "WorkerNotStarted" end
	if self._running then return "Pending", nil, "RecoveryPassAlreadyRunning" end
	if cursor ~= nil and typeof(cursor) ~= "string" then
		return "Invalid", nil, "InvalidResultDiscoveryCursor"
	end

	self._running = true
	self._passNumber += 1
	local summary = {
		Pass = self._passNumber,
		Pages = 0,
		Discovered = 0,
		Reconciled = 0,
		RewardsComplete = 0,
		RewardsPending = 0,
		ReturnsReconciled = 0,
		ReturnsPending = 0,
		RecoveryRequired = 0,
		Unavailable = 0,
	}
	local currentCursor = cursor
	local nextCursor = cursor
	local isFinished = false
	local passStatus = "Reconciled"
	local passReason = nil

	for pageIndex = 1, self._maxPagesPerPass do
		if self._destroyed then
			passStatus = "Unavailable"
			passReason = "ServiceUnavailable"
			nextCursor = currentCursor
			break
		end
		local pageBudgetBlocked = false
		local listOk, listStatus, matchIds, pageCursor, finished, listReason = pcall(function()
			return self._repository:ListMatchIds(currentCursor, self._pageSize)
		end)
		if not listOk then
			listStatus = "Pending"
			matchIds = nil
			pageCursor = currentCursor
			finished = false
			listReason = "ResultKeyEnumerationUnavailable"
		end

		if listStatus == "Pending" or listStatus == "Unavailable" then
			passStatus = "Pending"
			passReason = listReason or listStatus
			nextCursor = currentCursor
			break
		elseif listStatus ~= "Found" or typeof(matchIds) ~= "table" then
			passStatus = if listStatus == "RecoveryRequired" then "RecoveryRequired" else "Pending"
			passReason = listReason or listStatus
			nextCursor = currentCursor
			if passStatus == "RecoveryRequired" then summary.RecoveryRequired += 1 end
			break
		end

		summary.Pages += 1
		for _, matchId in ipairs(matchIds) do
			if self._destroyed then
				passStatus = "Unavailable"
				passReason = "ServiceUnavailable"
				nextCursor = currentCursor
				pageBudgetBlocked = true
				break
			end
			summary.Discovered += 1
			local readOk, readStatus, aggregate, readReason = pcall(function()
				return self._repository:GetResultFresh(matchId)
			end)
			if not readOk then
				readStatus = "Pending"
				aggregate = nil
				readReason = "StoreReadUnavailable"
			end
			if self._destroyed then
				pageBudgetBlocked = true
				passStatus = "Unavailable"
				passReason = "ServiceUnavailable"
				break
			end
			if readStatus ~= "Found" or aggregate == nil then
				if isPersistenceBackpressure(readReason) then
					passStatus = "Pending"
					passReason = readReason
					summary.Unavailable += 1
					pageBudgetBlocked = true
					break
				elseif readStatus == "NotFound" then
					summary.Unavailable += 1
				elseif readStatus == "UnsupportedSchema" or readStatus == "Conflict" then
					summary.RecoveryRequired += 1
					passStatus = "RecoveryRequired"
					passReason = readReason or readStatus
				else
					summary.Unavailable += 1
					if passStatus ~= "RecoveryRequired" then passStatus = "Pending" end
					passReason = readReason or readStatus
				end
				continue
			end

			local reconcileOk, reconcileStatus, _, reconcileReason = pcall(function()
				return self._repository:ReconcileAggregate(matchId)
			end)
			if not reconcileOk then
				reconcileStatus = "Pending"
				reconcileReason = "AggregateReconciliationUnavailable"
			end
			if self._destroyed then
				pageBudgetBlocked = true
				passStatus = "Unavailable"
				passReason = "ServiceUnavailable"
				break
			end
			if reconcileStatus == "Reconciled" then
				summary.Reconciled += 1
			elseif reconcileStatus == "NotFound" then
				summary.Unavailable += 1
				continue
			elseif reconcileStatus == "Pending" or reconcileStatus == "Unavailable" then
				summary.Unavailable += 1
				if passStatus ~= "RecoveryRequired" then passStatus = "Pending" end
				passReason = reconcileReason or reconcileStatus
				if isPersistenceBackpressure(reconcileReason) then
					pageBudgetBlocked = true
					break
				end
				continue
			else
				summary.RecoveryRequired += 1
				passStatus = "RecoveryRequired"
				passReason = reconcileReason or reconcileStatus
				continue
			end

			-- The result aggregate is authoritative. Dispatcher claims and profile
			-- grant fingerprints make repeated scans safe across servers and restarts.
			local rewardOk, rewardStatus, rewardSummary, rewardReason = pcall(function()
				return self._rewards:DeliverPending(matchId)
			end)
			if self._destroyed then
				pageBudgetBlocked = true
				passStatus = "Unavailable"
				passReason = "ServiceUnavailable"
				break
			end
			if not rewardOk then
				summary.RewardsPending += 1
				if passStatus ~= "RecoveryRequired" then passStatus = "Pending" end
				passReason = "RewardDispatchUnavailable"
			elseif rewardStatus == "Complete" then
				summary.RewardsComplete += 1
			elseif rewardStatus == "RecoveryRequired" or rewardStatus == "Conflict" then
				summary.RecoveryRequired += 1
				passStatus = "RecoveryRequired"
				passReason = rewardReason or rewardStatus
			else
				summary.RewardsPending += 1
				if passStatus ~= "RecoveryRequired" then passStatus = "Pending" end
				if isPersistenceBackpressure(rewardReason) then
					passReason = rewardReason
					pageBudgetBlocked = true
					break
				end
			end

			if aggregate.ReturnObligationsCreatedAt ~= nil then
				local returnOk, returnStatus, _, returnReason = pcall(function()
					return self._returns:RecoverClaimedAttempts(matchId)
				end)
				if not returnOk then
					returnStatus = "Pending"
					returnReason = "ReturnRecoveryUnavailable"
				end
				if self._destroyed then
					pageBudgetBlocked = true
					passStatus = "Unavailable"
					passReason = "ServiceUnavailable"
					break
				end
				if returnStatus == "Reconciled" then
					summary.ReturnsReconciled += 1
				elseif returnStatus == "RecoveryRequired" then
					summary.RecoveryRequired += 1
					passStatus = "RecoveryRequired"
					passReason = returnReason or "ReturnRecoveryRequired"
				else
					summary.ReturnsPending += 1
					if passStatus ~= "RecoveryRequired" then passStatus = "Pending" end
					if isPersistenceBackpressure(returnReason) then
						passReason = returnReason
						pageBudgetBlocked = true
						break
					end
				end

				-- A fresh server does not possess the old in-memory MatchRecord.
				-- New return attempts require an injected, owner-approved context
				-- factory; otherwise only existing claim receipts are reconciled.
				local hasUnclaimedReturnWork = false
				local hasAnyReturnWork = false
				for _, returnEntry in pairs(aggregate.ReturnLedger or {}) do
					if returnEntry.State ~= "Completed" and returnEntry.State ~= "Failed"
						and returnEntry.State ~= "RecoveryRequired" then
						hasAnyReturnWork = true
					end
					if returnEntry.State == "Pending" or returnEntry.State == "RetryEligible" then
						hasUnclaimedReturnWork = true
					end
				end

				if hasAnyReturnWork and typeof(self._buildReturnContext) == "function" then
					local contextOk, returnContext = pcall(self._buildReturnContext, aggregate)
					if self._destroyed then
						pageBudgetBlocked = true
						passStatus = "Unavailable"
						passReason = "ServiceUnavailable"
						break
					end
					if contextOk and typeof(returnContext) == "table"
						and returnContext.MatchId == matchId then
						local dispatchOk, dispatchStatus, _, dispatchReason = pcall(function()
							return self._returns:ReconcileReturn(matchId, returnContext)
						end)
						if not dispatchOk then
							dispatchStatus = "Pending"
							dispatchReason = "ReturnDispatchUnavailable"
						end
						if self._destroyed then
							pageBudgetBlocked = true
							passStatus = "Unavailable"
							passReason = "ServiceUnavailable"
							break
						end
						if dispatchStatus == "RecoveryRequired" then
							summary.RecoveryRequired += 1
							passStatus = "RecoveryRequired"
							passReason = dispatchReason or "ReturnDispatchRecoveryRequired"
						elseif dispatchStatus == "Pending" then
							summary.ReturnsPending += 1
							if passStatus ~= "RecoveryRequired" then passStatus = "Pending" end
							if isPersistenceBackpressure(dispatchReason) then
								passReason = dispatchReason
								pageBudgetBlocked = true
								break
							end
						end
					else
						summary.ReturnsPending += 1
						if passStatus ~= "RecoveryRequired" then passStatus = "Pending" end
						passReason = if contextOk then "ReturnContextInvalid" else "ReturnContextUnavailable"
					end
				elseif hasUnclaimedReturnWork then
					-- Pending/retry-eligible obligations cannot be dispatched without
					-- the canonical server-side return context and approved destination.
					summary.ReturnsPending += 1
					if passStatus ~= "RecoveryRequired" then passStatus = "Pending" end
					passReason = "ReturnContextUnavailable"
				end
			end
		end

		if self._destroyed or pageBudgetBlocked then
			nextCursor = currentCursor
			if self._destroyed then
				passStatus = "Unavailable"
				passReason = "ServiceUnavailable"
			end
			break
		end
		currentCursor = pageCursor
		nextCursor = pageCursor
		isFinished = finished
		if finished then break end
	end

	self._running = false
	if self._destroyed then
		self._cursor = currentCursor
		return "Unavailable", summary, "ServiceUnavailable"
	end
	self._cursor = if isFinished then nil else nextCursor

	local scheduleReasonCode
	if passStatus == "Pending" then
		scheduleReasonCode = "RetryPendingResultRecovery"
	elseif isFinished then
		scheduleReasonCode = "NextFullReconciliationSweep"
	else
		scheduleReasonCode = "ContinueResultKeyScan"
	end
	local scheduled, scheduleReason = self:_schedule(self._cursor, scheduleReasonCode)
	if not scheduled and passStatus ~= "RecoveryRequired" then
		passStatus = "Pending"
		passReason = scheduleReason
	end

	if self._cursor ~= nil and summary.Pages >= self._maxPagesPerPass then
		self:_log("ResultRecoveryPageBudgetReached", {
			Pass = summary.Pass,
			Pages = summary.Pages,
			Discovered = summary.Discovered,
		})
	end
	self:_log("ResultRecoveryPassCompleted", summary)
	return passStatus, summary, passReason
end

function Worker:GetStatus()
	return {
		Started = self._started,
		Running = self._running,
		Destroyed = self._destroyed,
		Scheduled = self._scheduled,
		Cursor = self._cursor,
		PassNumber = self._passNumber,
	}
end

function Worker:Destroy()
	if not self._destroyed then
		self._destroyed = true
		self._scheduled = false
		self._started = false
	end
	if self._running then return false, "RecoveryPassStillRunning" end
	self._cursor = nil
	return true, nil
end

return Worker
