--!strict
-- Deterministic service-double tests for restart-safe result work discovery.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Worker = require(Services:WaitForChild("MatchResultsRecoveryWorker"))

local callbacks = {}
local scheduledCursors = {}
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
	},
	MATCH_C = {
		MatchId = "MATCH_C",
		ReturnObligationsCreatedAt = nil,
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
		table.insert(callbacks, callback)
		return true
	end,
	PageSize = 2,
	MaxPagesPerPass = 1,
})
local started, startReason = worker:Start()
assert(started == true and startReason == nil, "worker must schedule initial scan")
assert(#callbacks == 1 and scheduledCursors[1] == nil, "initial pass starts at the first key")

local first = callbacks[1]
first()
assert(rewardCalls.MATCH_A == 1 and rewardCalls.MATCH_B == 1, "first page results must be dispatched")
assert(returnClaimCalls.MATCH_A == nil, "matches without return obligations need no return reconciliation")
assert(returnClaimCalls.MATCH_B == 1, "existing claimed return obligations must be reconciled")
assert(returnDispatchCalls == 0, "worker must not launch new returns without an approved context factory")
assert(#callbacks == 2 and scheduledCursors[2] == "NEXT_PAGE", "bounded pass must schedule exact continuation")

local second = callbacks[2]
second()
assert(rewardCalls.MATCH_C == 1, "second page result must be dispatched")
assert(#callbacks == 3 and scheduledCursors[3] == nil, "completed scan must schedule a fresh full sweep")

local mismatchedRepository = {}
local mismatchOk = pcall(function()
	Worker.new({
		Repository = mismatchedRepository,
		RewardService = rewards,
		ScheduleNextPass = function() return true end,
		PageSize = 2,
		MaxPagesPerPass = 1,
	})
end)
assert(not mismatchOk, "worker must reject a competing result repository instance")

worker:Destroy()
local stopped, stoppedSummary, stoppedReason = worker:RunPass(nil)
assert(stopped == "Unavailable" and stoppedReason == "ServiceUnavailable", "destroyed worker must reject passes")

print("MatchResultsRecoveryWorker self-test: passed")
