--!strict
-- Single-owner shutdown drain and bounded completion tests.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Coordinator = require(Services:WaitForChild("ShutdownCoordinator"))

local now = 0
local bindCount = 0
local bindCallback = nil
local taskApi = {}
function taskApi.spawn(callback: () -> ())
	callback()
end
function taskApi.wait(seconds: number)
	now += seconds
end

local coordinator = Coordinator.new({
	BindToClose = function(callback)
		bindCount += 1
		bindCallback = callback
	end,
	DrainBudgetSeconds = 5,
	Clock = function() return now end,
	Task = taskApi,
})
assert(coordinator ~= nil, "Coordinator creation failed")
local same = Coordinator.new({})
assert(same == coordinator, "Coordinator must be process-wide singleton")

local order = {}
assert(coordinator:RegisterDrain("ProfileDrain", 10, function(_remaining)
	table.insert(order, "ProfileDrain")
	now += 1
	return true
end) == true, "Profile drain registration failed")
local duplicate, duplicateReason = coordinator:RegisterDrain("ProfileDrain", 11, function() return true end)
assert(duplicate == false and duplicateReason == "DuplicateDrainName", "Duplicate drain must be rejected")
assert(coordinator:RegisterDrain("SessionDrain", 20, function(getRemainingSeconds)
	table.insert(order, "SessionDrain")
	assert(getRemainingSeconds() == 4, "Drain callback must receive live remaining global budget")
	error("session flush failed")
end) == true, "Session drain registration failed")
assert(coordinator:RegisterDrain("MatchDrain", 30, function(_remaining)
	table.insert(order, "MatchDrain")
	now = 6
	return true
end) == true, "Match drain registration failed")
local pendingRan = false
assert(coordinator:RegisterDrain("ReturnDrain", 40, function(_remaining)
	pendingRan = true
	return true
end) == true, "Return drain registration failed")

local started = coordinator:Start()
assert(started == true and bindCount == 1 and bindCallback ~= nil, "BindToClose must register once")
local startedAgain, alreadyReason = coordinator:Start()
assert(startedAgain == true and alreadyReason == "AlreadyRegistered" and bindCount == 1, "Start must be idempotent")
local late, lateReason = coordinator:RegisterDrain("LateDrain", 50, function() return true end)
assert(late == false and lateReason == "ShutdownAlreadyStarted", "Late drain registration must fail")

bindCallback()
local status = coordinator:GetStatus()
assert(status.State == "Incomplete", "Unresolved drains must not become success")
assert(#status.Completed == 1 and status.Completed[1] == "ProfileDrain", "Completed drain missing")
assert(#status.Failed == 1 and status.Failed[1] == "SessionDrain", "Failed drain missing")
assert(#status.Pending == 2 and status.Pending[1] == "MatchDrain" and status.Pending[2] == "ReturnDrain", "Pending drains missing")
assert(pendingRan == false, "Work past the global deadline must not start")
assert(order[1] == "ProfileDrain" and order[2] == "SessionDrain" and order[3] == "MatchDrain", "Priority order incorrect")

table.insert(status.Completed, "FORGED_SUCCESS")
assert(#coordinator:GetStatus().Completed == 1, "Status must return defensive copies")
local secondDrain = coordinator:Drain()
assert(secondDrain == false and coordinator:GetStatus().State == "Incomplete", "Incomplete drain must not be promoted on retry")

print("ShutdownCoordinator self-test: passed")
