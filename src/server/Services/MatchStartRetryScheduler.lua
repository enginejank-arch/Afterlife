--!strict
-- RUINED SEASON | Bounded MatchRuntimeService retry adapter.
-- Attempt ceiling, policy version and interval are explicit configuration inputs.
local BoundedScheduler = require(script.Parent:WaitForChild("BoundedRetryScheduler"))

local Scheduler = {}
Scheduler.__index = Scheduler

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

function Scheduler.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	local self = setmetatable({}, Scheduler)
	self._core = BoundedScheduler.new(dependencies)
	self._destroyed = false
	return self
end

function Scheduler:ScheduleStartRetry(matchId: string, attempt: number, callback: () -> ())
	if self._destroyed then return false, "ServiceUnavailable" end
	if not nonEmpty(matchId) or typeof(callback) ~= "function" then
		return false, "InvalidMatchStartRetry"
	end
	return self._core:Schedule("match-start:" .. matchId, attempt, callback)
end

function Scheduler:GetStatus(matchId: string)
	if not nonEmpty(matchId) then return nil end
	return self._core:GetStatus("match-start:" .. matchId)
end

function Scheduler:CancelMatch(matchId: string)
	if not nonEmpty(matchId) then return false, "InvalidMatchId" end
	return self._core:Cancel("match-start:" .. matchId)
end

function Scheduler:Destroy()
	if self._destroyed then return true, nil end
	self._destroyed = true
	return self._core:Destroy()
end

return Scheduler
