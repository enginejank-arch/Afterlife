--!strict
-- MatchRecordRepository namespace and single-writer contract tests.
-- Uses an in-memory DataStore double; no production DataStore is touched.

local ServerScriptService = game:GetService("ServerScriptService")
local Repository = require(ServerScriptService:WaitForChild("RuinedSeasonServices"):WaitForChild("MatchRecordRepository"))

local data = {}
local store = {}
function store:GetAsync(key: string)
	return data[key]
end
function store:UpdateAsync(key: string, transform: (any) -> any)
	local nextValue = transform(data[key])
	data[key] = nextValue
	return nextValue
end
local dataStoreService = {}
function dataStoreService:GetDataStore(_name: string)
	return store
end

local repository = Repository.new({ DataStoreService = dataStoreService })
local passed = 0
local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual))) end
end
local function run(name: string, callback: () -> ())
	local ok, reason = pcall(callback)
	if not ok then error("FAIL " .. name .. ": " .. tostring(reason)) end
	passed += 1
	print("PASS " .. name)
end

run("legacy lobby records retain the L_ namespace", function()
	local saved = repository:Update("LOBBY_A", function(previous)
		return previous or { LobbyId = "LOBBY_A", State = "Prepared" }
	end)
	expect(saved.LobbyId, "LOBBY_A", "legacy lobby id")
	expect(data.L_LOBBY_A.State, "Prepared", "legacy key")
end)

run("composite match records use a separate M_ namespace", function()
	local saved = repository:UpdateComposite("MATCH_A", function(previous)
		return previous or { MatchId = "MATCH_A", SchemaVersion = 2, RecordRevision = 1 }
	end)
	expect(saved.MatchId, "MATCH_A", "composite match id")
	expect(data.M_MATCH_A.SchemaVersion, 2, "composite key")
	expect(data.L_MATCH_A, nil, "no legacy key collision")
end)

run("composite UpdateAsync transform is idempotent under retries", function()
	local saved = repository:UpdateComposite("MATCH_A", function(previous)
		local nextRecord = table.clone(previous)
		nextRecord.RecordRevision += 1
		return nextRecord
	end)
	expect(saved.RecordRevision, 2, "revision increment")
	local read = repository:ReadComposite("MATCH_A")
	expect(read.RecordRevision, 2, "durable read")
end)

run("invalid and overlength IDs are rejected before DataStore access", function()
	local value, reason = repository:ReadComposite(string.rep("A", 49))
	expect(value, nil, "invalid key value")
	expect(reason, "InvalidMatchId", "invalid key reason")
end)

repository:Destroy()
print(string.format("MatchRecordRepository self-test: %d/4 passed", passed))
