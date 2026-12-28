--!strict
-- RUINED SEASON | Per-player return-arrival retry adapter.
-- Maps ReturnArrivalService's (userId, ReturnAttemptId, callback) contract
-- onto the shared BoundedRetryScheduler's (key, attempt, callback) contract.
local Adapter = {}

local function positiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value and value > 0
		and value ~= math.huge and value ~= -math.huge and value % 1 == 0
end
local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

function Adapter.new(scheduler: any)
	assert(typeof(scheduler) == "table" and typeof(scheduler.Schedule) == "function",
		"BoundedRetrySchedulerRequired")
	local attemptsByKey = {}
	local destroyed = false
	local instance = { _scheduler = scheduler }

	function instance:Schedule(userId: number, returnAttemptId: string, callback: () -> ())
		if destroyed then return false, "ServiceUnavailable" end
		if not positiveInteger(userId) or not nonEmpty(returnAttemptId) or typeof(callback) ~= "function" then
			return false, "InvalidReturnArrivalRetry"
		end
		local key = "return-arrival:" .. tostring(userId) .. ":" .. returnAttemptId
		local attempt = (attemptsByKey[key] or 0) + 1
		local scheduled, reason = self._scheduler:Schedule(key, attempt, callback)
		if scheduled then attemptsByKey[key] = attempt end
		return scheduled, reason
	end

	function instance:GetCallback()
		return function(...)
			return self:Schedule(...)
		end
	end

	function instance:Destroy()
		if destroyed then return true, nil end
		destroyed = true
		table.clear(attemptsByKey)
		return true, nil
	end
	return table.freeze(instance)
end

return table.freeze(Adapter)
