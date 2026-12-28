--!strict
-- Bounded MatchStartRetryScheduler adapter tests.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Scheduler = require(Services:WaitForChild("MatchStartRetryScheduler"))

local callbacks = {}
local scheduler = Scheduler.new({
	Config = {
		Version = "RS_MATCH_START_RETRY_TEST_V1",
		IntervalSeconds = 1,
		MaximumAttempts = 2,
	},
	ScheduleDelay = function(_, callback)
		local handle = {}
		table.insert(callbacks, { Handle = handle, Callback = callback })
		return handle
	end,
	CancelDelay = function() return true end,
})

local fired = 0
local scheduled = scheduler:ScheduleStartRetry("match-retry-01", 1, function() fired += 1 end)
assert(scheduled == true, "First bounded retry was not scheduled")
local duplicate = scheduler:ScheduleStartRetry("match-retry-01", 1, function() fired += 1 end)
assert(duplicate == false, "Duplicate pending retry must be rejected")
callbacks[1].Callback()
assert(fired == 1, "Scheduled callback did not run")
local status = scheduler:GetStatus("match-retry-01")
assert(status.LastAttempt == 1 and status.PolicyVersion == "RS_MATCH_START_RETRY_TEST_V1",
	"Retry attempt/policy metadata was not retained")
assert(scheduler:ScheduleStartRetry("match-retry-01", 2, function() fired += 1 end) == true,
	"Second retry should be within the configured ceiling")
callbacks[2].Callback()
assert(fired == 2, "Second callback did not run")
local exhausted, reason = scheduler:ScheduleStartRetry("match-retry-01", 3, function() fired += 1 end)
assert(exhausted == false and reason == "RetryAttemptsExhausted", "Retry ceiling was not enforced")
assert(scheduler:Destroy() == true, "Scheduler cleanup failed")
print("[MatchStartRetrySchedulerTest] PASS")
