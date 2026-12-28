--!strict
-- PlayerDataService shutdown must preserve unresolved work as failure.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local PlayerDataService = require(Services:WaitForChild("PlayerDataService"))

local function newService()
	local dataStoreService: any = {}
	function dataStoreService:GetDataStore(_name: string)
		return {}
	end
	return PlayerDataService.new({
		DataStoreService = dataStoreService,
		Players = {},
		HttpService = {},
		JobId = "shutdown-test-job",
		ShutdownDrainBudgetSeconds = 5,
	})
end

local failedRelease = newService()
failedRelease._playersByUserId[1001] = { UserId = 1001 }
failedRelease.ReleaseProfile = function(_self, _player)
	return false, "PersistencePending"
end
local failed, failedReason = failedRelease:Destroy(0)
assert(failed == false, "Unresolved profile release must not report success")
assert(string.find(failedReason, "LeaseReleasePending:1001:PersistencePending", 1, true) ~= nil, "Release failure must be surfaced")
local failedAgain, failedAgainReason = failedRelease:Destroy(5)
assert(failedAgain == false and failedAgainReason == failedReason, "Repeated Destroy must not promote unresolved work")

local pendingQueue = newService()
pendingQueue._mutationQueues[1002] = { Busy = true, Waiters = {} }
local queueDrained, queueReason = pendingQueue:Destroy(0)
assert(queueDrained == false, "Unresolved mutation queue must not report success")
assert(string.find(queueReason, "MutationQueuePending", 1, true) ~= nil, "Pending queue reason missing")
assert(pendingQueue._mutationQueues[1002] ~= nil, "Unresolved queue must not be cleared")

local complete = newService()
complete._playersByUserId[1003] = { UserId = 1003 }
complete.ReleaseProfile = function(_self, _player)
	return true, nil
end
local completeResult, completeReason = complete:Destroy(5)
assert(completeResult == true and completeReason == nil, "Fully drained profile service should complete")
local completeAgain = complete:Destroy(5)
assert(completeAgain == true, "Completed shutdown should remain complete")

print("PlayerDataService shutdown self-test: passed")
