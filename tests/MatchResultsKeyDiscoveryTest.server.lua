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
local emitEmptyPageOnce = false
local requestBudget = 5
local readBudget = 5
local writeBudget = 5
local readCalls = 0
local writeCalls = 0
local store = {}

function store:GetAsync(key)
	readCalls += 1
	return { MatchId = string.gsub(key, "^RESULT:", ""), SchemaVersion = "schema-v1" }
end
function store:UpdateAsync(key, transform)
	writeCalls += 1
	return transform(nil)
end
function store:ListKeysAsync(prefix, pageSize, cursor, excludeDeleted)
	assert(prefix == "RESULT:", "wrong result key prefix")
	assert(pageSize == 2, "wrong page size")
	assert(excludeDeleted == true, "deleted result keys must not be rediscovered")
	listCalls += 1
	lastCursor = cursor
	if emitEmptyPageOnce then
		emitEmptyPageOnce = false
		local emptyPages = { IsFinished = false, Cursor = "3" }
		function emptyPages:GetCurrentPage() return {} end
		return emptyPages
	end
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
	GetReadRequestBudget = function() return readBudget end,
	GetWriteRequestBudget = function() return writeBudget end,
	GetOptions = { UseCache = false },
	CreateSignal = function()
		return { Event = { Wait = function() end }, Fire = function() end, Destroy = function() end }
	end,
	Spawn = function(callback) callback() end,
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

emitEmptyPageOnce = true
local emptyStatus, emptyIds, emptyCursor, emptyFinished = repository:ListMatchIds(nil, 2)
assert(emptyStatus == "Found" and #emptyIds == 0, "empty pages with continuation are valid")
assert(emptyCursor == "3" and emptyFinished == false, "empty page must preserve its continuation cursor")
local resumedStatus, resumedIds, resumedCursor, resumedFinished = repository:ListMatchIds(emptyCursor, 2)
assert(resumedStatus == "Found" and #resumedIds == 1 and resumedIds[1] == "MATCH_003",
	"resumed scan must continue from the empty page cursor")
assert(resumedCursor == nil and resumedFinished == true, "resumed scan must complete")

requestBudget = 0
local before = listCalls
local budgetStatus, _, budgetCursor, budgetFinished, budgetReason = repository:ListMatchIds(nil, 2)
assert(budgetStatus == "Pending", "empty StandardList budget must defer discovery")
assert(budgetReason == "StandardListBudgetExhausted", "budget exhaustion must be explicit")
assert(budgetCursor == nil and budgetFinished == false, "deferred scan must retain its cursor")
assert(listCalls == before, "budget check must happen before ListKeysAsync")

readBudget = 0
local readsBefore = readCalls
local readStatus, _, readReason = repository:GetResult("MATCH_001")
assert(readStatus == "Pending" and readReason == "StandardReadBudgetExhausted",
	"empty StandardRead budget must defer aggregate reads")
assert(readCalls == readsBefore, "read budget check must happen before GetAsync")

readBudget = 5
writeBudget = 0
local writesBefore = writeCalls
local writeStatus, _, writeReason = repository:_update("MATCH_004", function(current)
	return { MatchId = "MATCH_004", SchemaVersion = "schema-v1" }, "Finalized", nil
end)
assert(writeStatus == "Pending" and writeReason == "StandardWriteBudgetExhausted",
	"empty StandardWrite budget must defer UpdateAsync")
assert(writeCalls == writesBefore, "budget check must happen before UpdateAsync")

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
	GetReadRequestBudget = function() return 1 end,
	GetWriteRequestBudget = function() return 1 end,
	GetOptions = { UseCache = false },
	CreateSignal = function()
		return { Event = { Wait = function() end }, Fire = function() end, Destroy = function() end }
	end,
	Spawn = function(callback) callback() end,
})
local badStatus, _, _, _, badReason = badRepository:ListMatchIds(nil, 5)
assert(badStatus == "RecoveryRequired" and badReason == "ResultKeyIdentityMismatch",
	"non-canonical keys must stop recovery rather than be silently skipped")
badRepository:Destroy()

print("MatchResultsKeyDiscovery self-test: passed")
