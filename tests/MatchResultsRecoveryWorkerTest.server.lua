--!strict
-- Deterministic service-double tests for restart-safe result work discovery.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Worker = require(Services:WaitForChild("MatchResultsRecoveryWorker"))

local callbacks = {}
local scheduledCursors = {}
local scheduledReasons = {}
local scanned = {}
local rewardCalls = {}
local returnClaimCalls = {}
local returnDispatchCalls = 0

local aggregates = {
	MATCH_A = {
		MatchId = "MATCH_A",
		ReturnObligationsCreatedAt = nil,
	},
	MATCH_B = {
		MatchId = "MATCH_B",
		ReturnObligationsCreatedAt = 100,
		ReturnLedger = { ["101"] = { UserId = 101, State = "Claimed" } },
	},
	MATCH_C = {
		MatchId = "MATCH_C",
		ReturnObligationsCreatedAt = 100,
		ReturnLedger = { ["101"] = { UserId = 101, State = "Pending" } },
	},
}
local repository = {}
function repository:ListMatchIds(cursor, pageSize)
	assert(pageSize == 2, "worker must use injected page size")
	if cursor == nil then
		return "Found", { "MATCH_A", "MATCH_B" }, "NEXT_PAGE", false, nil
	end
	assert(cursor == "NEXT_PAGE", "worker must continue the exact cursor")
	return "Found", { "MATCH_C" }, nil, true, nil
end
function repository:GetResultFresh(matchId)
	return "Found", aggregates[matchId], nil
end
function repository:ReconcileAggregate(matchId)
	return "Reconciled", { MatchId = matchId }, nil
end

local rewards = { _repository = repository }
function rewards:DeliverPending(matchId)
	rewardCalls[matchId] = (rewardCalls[matchId] or 0) + 1
	return "Complete", { MatchId = matchId }, nil
end

local returns = { _repository = repository }
function returns:RecoverClaimedAttempts(matchId)
	returnClaimCalls[matchId] = (returnClaimCalls[matchId] or 0) + 1
	if matchId == "MATCH_B" then return "Pending", { MatchId = matchId }, "ReturnLaunchUncertain" end
	return "Reconciled", { MatchId = matchId }, nil
end
function returns:ReconcileReturn()
	returnDispatchCalls += 1
	return "Pending", nil, nil
end

local worker = Worker.new({
	Repository = repository,
	RewardService = rewards,
	ReturnCoordinator = returns,
	ScheduleNextPass = function(cursor, reason, callback)
		table.insert(scheduledCursors, cursor)
		table.insert(scheduledReasons, reason)
		table.insert(callbacks, callback)
		return true
	end,
	PageSize = 2,
	MaxPagesPerPass = 1,
})
local started, startReason = worker:Start()
assert(started == true and startReason == nil, "worker must schedule initial scan")
assert(#callbacks == 1 and scheduledCursors[1] == nil, "initial pass starts at the first key")
assert(scheduledReasons[1] == "InitialDiscovery", "initial scan scheduling reason")

local first = callbacks[1]
first()
assert(rewardCalls.MATCH_A == 1 and rewardCalls.MATCH_B == 1, "first page results must be dispatched")
assert(returnClaimCalls.MATCH_A == nil, "matches without return obligations need no return reconciliation")
assert(returnClaimCalls.MATCH_B == 1, "existing claimed return obligations must be reconciled")
assert(returnDispatchCalls == 0, "worker must not launch new returns without an approved context factory")
assert(#callbacks == 2 and scheduledCursors[2] == "NEXT_PAGE", "bounded pass must schedule exact continuation")
assert(scheduledReasons[2] == "RetryPendingResultRecovery", "unresolved return claim uses pending recovery cadence")

local second = callbacks[2]
second()
assert(rewardCalls.MATCH_C == 1, "second page result must be dispatched")
assert(returnClaimCalls.MATCH_C == 1, "pending return obligations must be discovered")
assert(#callbacks == 3 and scheduledCursors[3] == nil, "completed scan must schedule a fresh full sweep")
assert(scheduledReasons[3] == "RetryPendingResultRecovery", "unclaimed return obligation uses pending recovery cadence")

local budgetCallbacks = {}
local budgetCursors = {}
local budgetReasons = {}
local budgetListCalls = 0
local budgetRepository = {}
function budgetRepository:ListMatchIds(cursor, pageSize)
	budgetListCalls += 1
	return "Found", { "MATCH_BUDGET" }, "NEXT_BUDGET_PAGE", false, nil
end
function budgetRepository:GetResultFresh(_)
	return "Pending", nil, "StandardReadBudgetExhausted"
end
function budgetRepository:ReconcileAggregate()
	error("budget-exhausted reads must stop before aggregate reconciliation")
end
local budgetRewards = { _repository = budgetRepository }
local budgetReturns = { _repository = budgetRepository }
function budgetReturns:RecoverClaimedAttempts() return "Reconciled", {}, nil end
function budgetRewards:DeliverPending()
	error("budget-exhausted reads must stop before reward dispatch")
end
local budgetWorker = Worker.new({
	Repository = budgetRepository,
	RewardService = budgetRewards,
	ReturnCoordinator = budgetReturns,
	ScheduleNextPass = function(cursor, reason, callback)
		table.insert(budgetCursors, cursor)
		table.insert(budgetReasons, reason)
		table.insert(budgetCallbacks, callback)
		return true
	end,
	PageSize = 1,
	MaxPagesPerPass = 1,
})
assert(budgetWorker:Start() == true, "budget worker starts")
budgetCallbacks[1]()
assert(budgetListCalls == 1, "one page should be requested before budget exhaustion")
assert(#budgetCallbacks == 2, "budget exhaustion must schedule a retry")
assert(budgetCursors[2] == nil, "budget exhaustion must preserve the current page cursor")
assert(budgetReasons[2] == "RetryPendingResultRecovery",
	"budget exhaustion must use the pending recovery interval")
assert(budgetWorker:GetStatus().Cursor == nil, "worker cursor must not advance past unprocessed results")
budgetWorker:Destroy()

local adapterFailureCallbacks = {}
local adapterFailureReasons = {}
local throwingListRepository = {}
function throwingListRepository:ListMatchIds()
	error("InjectedListKeysAsyncFailure")
end
function throwingListRepository:GetResultFresh()
	error("must not read after list failure")
end
function throwingListRepository:ReconcileAggregate()
	error("must not reconcile after list failure")
end
local throwingListRewards = { _repository = throwingListRepository }
function throwingListRewards:DeliverPending()
	error("must not dispatch after list failure")
end
local throwingListReturns = { _repository = throwingListRepository }
function throwingListReturns:RecoverClaimedAttempts()
	return "Reconciled", {}, nil
end
local throwingListWorker = Worker.new({
	Repository = throwingListRepository,
	RewardService = throwingListRewards,
	ReturnCoordinator = throwingListReturns,
	ScheduleNextPass = function(cursor, reason, callback)
		table.insert(adapterFailureReasons, reason)
		table.insert(adapterFailureCallbacks, callback)
		return true
	end,
	PageSize = 1,
	MaxPagesPerPass = 1,
})
assert(throwingListWorker:Start() == true, "throwing list worker starts")
adapterFailureCallbacks[1]()
assert(throwingListWorker:GetStatus().Running == false,
	"list adapter exception must not leave recovery worker stuck")
assert(#adapterFailureCallbacks == 2 and adapterFailureReasons[2] == "RetryPendingResultRecovery",
	"list adapter exception must schedule pending recovery")
throwingListWorker:Destroy()

local throwingReadCallbacks = {}
local throwingReadRepository = {}
function throwingReadRepository:ListMatchIds()
	return "Found", { "MATCH_READ_THROW" }, nil, true, nil
end
function throwingReadRepository:GetResultFresh()
	error("InjectedFreshReadFailure")
end
function throwingReadRepository:ReconcileAggregate()
	error("must not reconcile after read failure")
end
local throwingReadRewards = { _repository = throwingReadRepository }
function throwingReadRewards:DeliverPending()
	error("must not dispatch after read failure")
end
local throwingReadReturns = { _repository = throwingReadRepository }
function throwingReadReturns:RecoverClaimedAttempts()
	return "Reconciled", {}, nil
end
local throwingReadWorker = Worker.new({
	Repository = throwingReadRepository,
	RewardService = throwingReadRewards,
	ReturnCoordinator = throwingReadReturns,
	ScheduleNextPass = function(cursor, reason, callback)
		table.insert(throwingReadCallbacks, callback)
		return true
	end,
	PageSize = 1,
	MaxPagesPerPass = 1,
})
assert(throwingReadWorker:Start() == true, "throwing read worker starts")
throwingReadCallbacks[1]()
assert(throwingReadWorker:GetStatus().Running == false,
	"fresh read exception must not leave recovery worker stuck")
assert(#throwingReadCallbacks == 2, "fresh read exception must schedule a retry")
throwingReadWorker:Destroy()

local mismatchedRepository = {}
function mismatchedRepository:ListMatchIds() return "Found", {}, nil, true, nil end
function mismatchedRepository:GetResultFresh() return "NotFound", nil, nil end
function mismatchedRepository:ReconcileAggregate() return "Reconciled", {}, nil end
local mismatchOk = pcall(function()
	Worker.new({
		Repository = mismatchedRepository,
		RewardService = rewards,
		ReturnCoordinator = returns,
		ScheduleNextPass = function() return true end,
		PageSize = 2,
		MaxPagesPerPass = 1,
	})
end)
assert(not mismatchOk, "worker must reject a RewardService with a competing repository")

local mismatchedReturnCoordinator = { _repository = mismatchedRepository }
function mismatchedReturnCoordinator:RecoverClaimedAttempts() return "Reconciled", {}, nil end
local returnMismatchOk = pcall(function()
	Worker.new({
		Repository = repository,
		RewardService = rewards,
		ReturnCoordinator = mismatchedReturnCoordinator,
		ScheduleNextPass = function() return true end,
		PageSize = 2,
		MaxPagesPerPass = 1,
	})
end)
assert(not returnMismatchOk, "worker must reject a ReturnCoordinator with a competing repository")

local enteredRead = Instance.new("BindableEvent")
local releaseRead = Instance.new("BindableEvent")
local shutdownRepository = {}
function shutdownRepository:ListMatchIds()
	return "Found", { "MATCH_SHUTDOWN" }, nil, true, nil
end
function shutdownRepository:GetResultFresh(_)
	enteredRead:Fire()
	releaseRead.Event:Wait()
	return "Found", { MatchId = "MATCH_SHUTDOWN" }, nil
end
function shutdownRepository:ReconcileAggregate()
	return "Reconciled", {}, nil
end
local shutdownRewardCalls = 0
local shutdownRewards = { _repository = shutdownRepository }
local shutdownReturns = { _repository = shutdownRepository }
function shutdownReturns:RecoverClaimedAttempts() return "Reconciled", {}, nil end
function shutdownRewards:DeliverPending()
	shutdownRewardCalls += 1
	return "Complete", {}, nil
end
local shutdownWorker = Worker.new({
	Repository = shutdownRepository,
	RewardService = shutdownRewards,
	ReturnCoordinator = shutdownReturns,
	ScheduleNextPass = function() return true end,
	PageSize = 1,
	MaxPagesPerPass = 1,
})
assert(shutdownWorker:Start() == true, "shutdown worker starts")
local runningResult = nil
task.spawn(function()
	runningResult = shutdownWorker:RunPass(nil)
end)
enteredRead.Event:Wait()
local firstDestroy, firstDestroyReason = shutdownWorker:Destroy()
assert(firstDestroy == false and firstDestroyReason == "RecoveryPassStillRunning",
	"shutdown must not report completion while a repository read is yielding")
releaseRead:Fire()
while shutdownWorker:GetStatus().Running do task.wait() end
assert(runningResult == "Unavailable", "in-flight pass stops after shutdown")
assert(shutdownRewardCalls == 0, "shutdown must prevent subsequent reward dispatch")
local secondDestroy = shutdownWorker:Destroy()
assert(secondDestroy == true, "worker destroy completes after the pass drains")
enteredRead:Destroy()
releaseRead:Destroy()

worker:Destroy()
local stopped, stoppedSummary, stoppedReason = worker:RunPass(nil)
assert(stopped == "Unavailable" and stoppedReason == "ServiceUnavailable", "destroyed worker must reject passes")

print("MatchResultsRecoveryWorker self-test: passed")
