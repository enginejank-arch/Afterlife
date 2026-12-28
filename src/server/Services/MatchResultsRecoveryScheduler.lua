--!strict
-- RUINED SEASON | MatchResultsRecoveryScheduler
-- Separates bounded page continuation from recurring full-store reconciliation.
-- Both delay values and the scheduler adapter are injected; no cadence is defaulted.

local Scheduler = {}
Scheduler.__index = Scheduler

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function finitePositive(value: any): boolean
	return typeof(value) == "number" and value == value
		and value > 0 and value ~= math.huge and value ~= -math.huge
end

function Scheduler.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(typeof(dependencies.Config) == "table", "RecoverySchedulerConfigRequired")
	assert(nonEmpty(dependencies.Config.Version), "RecoverySchedulerVersionRequired")
	assert(finitePositive(dependencies.Config.PageContinuationDelaySeconds),
		"PageContinuationDelayRequired")
	assert(finitePositive(dependencies.Config.FullSweepIntervalSeconds),
		"FullSweepIntervalRequired")
	assert(finitePositive(dependencies.Config.PendingRecoveryIntervalSeconds),
		"PendingRecoveryIntervalRequired")
	assert(typeof(dependencies.ScheduleDelay) == "function", "RecoveryDelaySchedulerRequired")
	assert(dependencies.CancelDelay == nil or typeof(dependencies.CancelDelay) == "function",
		"RecoveryDelayCancellationInvalid")

	return setmetatable({
		_version = dependencies.Config.Version,
		_pageDelay = dependencies.Config.PageContinuationDelaySeconds,
		_sweepDelay = dependencies.Config.FullSweepIntervalSeconds,
		_pendingDelay = dependencies.Config.PendingRecoveryIntervalSeconds,
		_scheduleDelay = dependencies.ScheduleDelay,
		_cancelDelay = dependencies.CancelDelay,
		_pending = nil,
		_destroyed = false,
		_lastCallbackError = nil,
	}, Scheduler)
end

function Scheduler:ScheduleNextPass(cursor: string?, reasonCode: string?, callback: () -> ())
	if self._destroyed then return false, "ServiceUnavailable" end
	if (cursor ~= nil and typeof(cursor) ~= "string")
		or not nonEmpty(reasonCode) or typeof(callback) ~= "function" then
		return false, "InvalidRecoveryPassSchedule"
	end
	if reasonCode ~= "ContinueResultKeyScan"
		and reasonCode ~= "RetryPendingResultRecovery"
		and reasonCode ~= "InitialDiscovery"
		and reasonCode ~= "NextFullReconciliationSweep" then
		return false, "UnknownRecoveryPassReason"
	end
	if self._pending ~= nil then return false, "RecoveryPassAlreadyScheduled" end

	local delaySeconds
	if reasonCode == "ContinueResultKeyScan" then
		delaySeconds = self._pageDelay
	elseif reasonCode == "RetryPendingResultRecovery" then
		delaySeconds = self._pendingDelay
	else
		delaySeconds = self._sweepDelay
	end
	local token = {}
	self._pending = { Token = token, Handle = nil, Cursor = cursor, ReasonCode = reasonCode }
	local fired = false

	local scheduleOk, handle = pcall(self._scheduleDelay, delaySeconds, function()
		fired = true
		if self._destroyed or self._pending == nil or self._pending.Token ~= token then
			return
		end
		self._pending = nil
		local callbackOk, callbackReason = pcall(callback)
		self._lastCallbackError = if callbackOk then nil else tostring(callbackReason)
	end)
	if not scheduleOk or handle == nil then
		if self._pending ~= nil and self._pending.Token == token then
			self._pending = nil
		end
		return false, "RecoveryPassScheduleFailed"
	end
	if not fired and self._pending ~= nil and self._pending.Token == token then
		self._pending.Handle = handle
	end
	return true, nil
end

function Scheduler:GetCallback()
	return function(cursor: string?, reasonCode: string?, callback: () -> ())
		return self:ScheduleNextPass(cursor, reasonCode, callback)
	end
end

function Scheduler:GetStatus()
	return {
		Scheduled = self._pending ~= nil,
		CursorPresent = self._pending ~= nil and self._pending.Cursor ~= nil,
		ReasonCode = if self._pending ~= nil then self._pending.ReasonCode else nil,
		PolicyVersion = self._version,
		LastCallbackError = self._lastCallbackError,
	}
end

function Scheduler:Destroy()
	if self._destroyed then return true, nil end
	local pending = self._pending
	self._pending = nil
	self._destroyed = true
	if pending ~= nil and pending.Handle ~= nil and self._cancelDelay ~= nil then
		local ok = pcall(self._cancelDelay, pending.Handle)
		if not ok then return false, "RecoveryPassCancellationFailed" end
	end
	return true, nil
end

return Scheduler
