--!strict
-- MatchRecordRepository tests with a deterministic DataStore double.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Repository = require(Services:WaitForChild("MatchRecordRepository"))

local records = {}
local requestedStoreName = nil
local store = {}
function store:GetAsync(key: string)
	return records[key]
end
function store:UpdateAsync(key: string, transform: (any) -> any)
	local nextValue = transform(records[key])
	records[key] = nextValue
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

assert(repository:Destroy() == true, "Destroy must succeed")
local afterDestroy, afterDestroyReason = repository:Read("lobby-01")
assert(afterDestroy == nil and afterDestroyReason == "Unavailable", "Destroyed repository must reject reads")

print("MatchRecordRepository self-test: passed")
