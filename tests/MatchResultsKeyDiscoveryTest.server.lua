--!strict
-- Tests durable MatchResultsRepository discovery through the same DataStore.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Repository = require(Services:WaitForChild("MatchResultsRepository"))

local keys = {
	"RESULT:MATCH_001",
	"RESULT:MATCH_002",
	"RESULT:MATCH_003",
}
local listCalls = 0
local lastCursor = nil
local requestBudget = 5
local store = {}

function store:GetAsync(key)
	return { MatchId = string.gsub(key, "^RESULT:", ""), SchemaVersion = "schema-v1" }
end
function store:UpdateAsync(key, transform)
	return transform(nil)
end
function store:ListKeysAsync(prefix, pageSize, cursor, excludeDeleted)
	assert(prefix == "RESULT:", "wrong result key prefix")
	assert(pageSize == 2, "wrong page size")
	assert(excludeDeleted == true, "deleted result keys must not be rediscovered")
	listCalls += 1
	lastCursor = cursor
	local first = if cursor == "" then 1 else tonumber(cursor)
	assert(first ~= nil, "cursor must be opaque numeric test cursor")
	local current = {}
	local last = math.min(#keys, first + pageSize - 1)
	for index = first, last do
		if string.sub(keys[index], 1, #prefix) == prefix then
			table.insert(current, { KeyName = keys[index] })
		end
	end
	local finished = last >= #keys
	local pages = {
		IsFinished = finished,
		Cursor = if finished then "" else tostring(last + 1),
	}
	function pages:GetCurrentPage() return current end
	return pages
end

local repository = Repository.new({
	Store = store,
	KeyBuilder = function(matchId) return "RESULT:" .. matchId end,
	SchemaVersion = "schema-v1",
	ClaimLeaseSeconds = 30,
	ReturnFailurePolicy = function() return false end,
	ListKeyPrefix = "RESULT:",
	MatchIdFromKey = function(keyName) return string.match(keyName, "^RESULT:(.+)$") end,
	GetListRequestBudget = function() return requestBudget end,
})

local status, firstIds, nextCursor, finished = repository:ListMatchIds(nil, 2)
assert(status == "Found", "first key page must be read")
assert(#firstIds == 2 and firstIds[1] == "MATCH_001" and firstIds[2] == "MATCH_002",
	"first key page must decode stable MatchIds")
assert(nextCursor == "3" and finished == false, "first page must expose continuation cursor")

local secondStatus, secondIds, secondCursor, secondFinished = repository:ListMatchIds(nextCursor, 2)
assert(secondStatus == "Found", "second key page must be read")
assert(#secondIds == 1 and secondIds[1] == "MATCH_003", "second key page must decode final MatchId")
assert(secondCursor == nil and secondFinished == true, "last page must terminate enumeration")
assert(listCalls == 2 and lastCursor == "3", "each page must use the prior cursor")

requestBudget = 0
local before = listCalls
local budgetStatus, _, budgetCursor, budgetFinished, budgetReason = repository:ListMatchIds(nil, 2)
assert(budgetStatus == "Pending", "empty StandardList budget must defer discovery")
assert(budgetReason == "StandardListBudgetExhausted", "budget exhaustion must be explicit")
assert(budgetCursor == nil and budgetFinished == false, "deferred scan must retain its cursor")
assert(listCalls == before, "budget check must happen before ListKeysAsync")

repository:Destroy()

local badStore = {
	GetAsync = function() return nil end,
	UpdateAsync = function(_, _, transform) return transform(nil) end,
	ListKeysAsync = function()
		local pages = { IsFinished = true, Cursor = "" }
		function pages:GetCurrentPage() return { { KeyName = "RESULT:wrong" } } end
		return pages
	end,
}
local badRepository = Repository.new({
	Store = badStore,
	KeyBuilder = function(matchId) return "RESULT:" .. matchId end,
	SchemaVersion = "schema-v1",
	ClaimLeaseSeconds = 30,
	ReturnFailurePolicy = function() return false end,
	ListKeyPrefix = "RESULT:",
	MatchIdFromKey = function() return "DIFFERENT_MATCH" end,
	GetListRequestBudget = function() return 1 end,
})
local badStatus, _, _, _, badReason = badRepository:ListMatchIds(nil, 5)
assert(badStatus == "RecoveryRequired" and badReason == "ResultKeyIdentityMismatch",
	"non-canonical keys must stop recovery rather than be silently skipped")
badRepository:Destroy()

print("MatchResultsKeyDiscovery self-test: passed")
