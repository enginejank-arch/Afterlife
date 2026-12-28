--!strict
-- MatchResultsRecoveryScheduler uses only explicit cadence and cancellation dependencies.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Scheduler = require(Services:WaitForChild("MatchResultsRecoveryScheduler"))

local jobs = {}
local nextHandle = 0
local cancelled = {}
local function scheduleDelay(delaySeconds, callback)
	nextHandle += 1
	local handle = { Id = nextHandle, Delay = delaySeconds }
	jobs[handle.Id] = { Handle = handle, Callback = callback }
	return handle
end
local function cancelDelay(handle)
	cancelled[handle.Id] = true
	jobs[handle.Id] = nil
end

local scheduler = Scheduler.new({
	Config = {
		Version = "recovery-scheduler-test-v1",
		PageContinuationDelaySeconds = 0.25,
		FullSweepIntervalSeconds = 17,
		PendingRecoveryIntervalSeconds = 8,
	},
	ScheduleDelay = scheduleDelay,
	CancelDelay = cancelDelay,
})
local callbackCount = 0
local firstOk = scheduler:ScheduleNextPass(nil, "InitialDiscovery", function() callbackCount += 1 end)
assert(firstOk == true, "initial pass must be scheduled")
assert(jobs[1].Handle.Delay == 17, "initial scan uses the configured full-sweep interval")
local duplicateOk, duplicateReason = scheduler:ScheduleNextPass(nil, "InitialDiscovery", function() end)
assert(duplicateOk == false and duplicateReason == "RecoveryPassAlreadyScheduled",
	"only one recovery callback may be pending")
jobs[1].Callback()
assert(callbackCount == 1, "initial callback must execute")
assert(scheduler:GetStatus().Scheduled == false, "callback must clear the pending schedule")

local pageOk = scheduler:ScheduleNextPass("CURSOR_1", "ContinueResultKeyScan", function() callbackCount += 1 end)
assert(pageOk == true, "page continuation must schedule")
assert(jobs[2].Handle.Delay == 0.25, "page continuation uses the separately configured delay")
jobs[2].Callback()
assert(callbackCount == 2, "page continuation callback")

local pendingOk = scheduler:ScheduleNextPass("CURSOR_2", "RetryPendingResultRecovery", function() end)
assert(pendingOk == true, "pending recovery must schedule")
assert(jobs[3].Handle.Delay == 8, "pending recovery uses its configured retry interval")
local pendingJob = jobs[3]
pendingJob.Callback()

local cancelOk = scheduler:ScheduleNextPass(nil, "NextFullReconciliationSweep", function() end)
assert(cancelOk == true, "next sweep must schedule")
local status = scheduler:GetStatus()
assert(status.Scheduled == true and status.PolicyVersion == "recovery-scheduler-test-v1",
	"scheduler status must expose pending state and policy version")
assert(scheduler:Destroy() == true, "destroy must complete")
assert(cancelled[4] == true, "destroy must cancel a pending callback")
assert(scheduler:GetStatus().Scheduled == false, "destroy clears the pending callback")
local afterDestroy, afterDestroyReason = scheduler:ScheduleNextPass(nil, "InitialDiscovery", function() end)
assert(afterDestroy == false and afterDestroyReason == "ServiceUnavailable", "destroyed scheduler rejects new work")

local syncCalls = 0
local synchronous = Scheduler.new({
	Config = {
		Version = "recovery-sync-test-v1",
		PageContinuationDelaySeconds = 0.1,
		FullSweepIntervalSeconds = 10,
		PendingRecoveryIntervalSeconds = 2,
	},
	ScheduleDelay = function(_, callback)
		callback()
		return { Id = "SYNC" }
	end,
})
local syncOk = synchronous:ScheduleNextPass(nil, "InitialDiscovery", function() syncCalls += 1 end)
assert(syncOk == true and syncCalls == 1, "synchronous scheduler callback must not be re-armed")
assert(synchronous:GetStatus().Scheduled == false, "synchronous callback must leave no stale schedule")
synchronous:Destroy()

local invalidOk = pcall(function()
	Scheduler.new({
		Config = {
			Version = "bad",
			PageContinuationDelaySeconds = 0.1,
			FullSweepIntervalSeconds = 10,
			PendingRecoveryIntervalSeconds = 1,
		},
		ScheduleDelay = scheduleDelay,
	})
end)
assert(not invalidOk, "missing pending recovery interval must fail closed")
local unknownReasonOk, unknownReason = scheduler:ScheduleNextPass(nil, "UnapprovedCadence", function() end)
assert(unknownReasonOk == false and unknownReason == "UnknownRecoveryPassReason",
	"unknown scheduling reasons must not inherit the full-sweep cadence")

print("MatchResultsRecoveryScheduler self-test: passed")
