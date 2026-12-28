--!strict
-- MatchRecordRepository tests with a deterministic DataStore double.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Repository = require(Services:WaitForChild("MatchRecordRepository"))

local records = {}
local requestedStoreName = nil
local updateMode = "Normal"
local updateCalls = 0
local freshReadCalls = 0
local store = {}
function store:GetAsync(key: string, options: any?)
	if options ~= nil then
		assert(options.UseCache == false, "ReadFresh must bypass the DataStore cache")
		freshReadCalls += 1
	end
	return records[key]
end
function store:UpdateAsync(key: string, transform: (any) -> any)
	updateCalls += 1
	if updateMode == "FailBeforeCommit" then error("InjectedBeforeCommit") end
	local nextValue = transform(records[key])
	records[key] = nextValue
	if updateMode == "CommitThenFail" then
		updateMode = "Normal"
		error("InjectedLostWriteResponse")
	end
	return nextValue
end
local dataStoreService = {}
function dataStoreService:GetDataStore(name: string)
	requestedStoreName = name
	return store
end

local repository = Repository.new({ DataStoreService = dataStoreService })
assert(requestedStoreName == "AFTERLIFE_MatchTransfers_v1", "Legacy transfer store name changed")

local invalidRead, invalidReadReason = repository:Read("")
assert(invalidRead == nil and invalidReadReason == "InvalidLobbyId", "Invalid lobby read must fail closed")
local invalidUpdate, invalidUpdateReason = repository:Update("lobby-01", nil)
assert(invalidUpdate == nil and invalidUpdateReason == "InvalidTransform", "Invalid transform must fail closed")

local updated, updateReason = repository:Update("lobby-01", function(previous)
	assert(previous == nil, "First update must receive nil")
	return { LobbyId = "lobby-01", State = "Prepared", MatchId = "match-01" }
end)
assert(updateReason == nil and updated ~= nil and updated.State == "Prepared", "Update must persist record")
local read, readReason = repository:Read("lobby-01")
assert(readReason == nil and read ~= nil and read.MatchId == "match-01", "Read must return durable record")

updateMode = "FailBeforeCommit"
local failedBefore, failedBeforeReason = repository:Update("lobby-fail-before", function()
	return { LobbyId = "lobby-fail-before", State = "Prepared" }
end)
assert(failedBefore == nil and failedBeforeReason == "Pending", "Pre-commit failure must remain pending")
assert(records["L_lobby-fail-before"] == nil, "Pre-commit failure must not mutate the record")

updateMode = "CommitThenFail"
local unknown, unknownReason = repository:Update("lobby-unknown", function()
	return { LobbyId = "lobby-unknown", State = "LaunchRequested", MatchId = "match-unknown" }
end)
assert(unknown == nil and unknownReason == "Pending", "Lost write response must not be assumed successful")
assert(updateCalls == 3, "Unknown write must not be blindly replayed")
local reconciled, reconcileReason = repository:ReadFresh("lobby-unknown")
assert(reconcileReason == nil and reconciled ~= nil and reconciled.MatchId == "match-unknown",
	"Uncached reconciliation must discover a write that committed before the response was lost")
assert(freshReadCalls == 1, "Uncertain writes should be checked through a cache-bypassing read")

assert(repository:Destroy() == true, "Destroy must succeed")
local afterDestroy, afterDestroyReason = repository:Read("lobby-01")
assert(afterDestroy == nil and afterDestroyReason == "Unavailable", "Destroyed repository must reject reads")

print("MatchRecordRepository self-test: passed")
