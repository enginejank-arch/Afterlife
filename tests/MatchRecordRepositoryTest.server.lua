--!strict
-- MatchRecordRepository Phase A contract tests.
-- Uses an in-memory DataStore double; does not access production persistence.

local ServerScriptService = game:GetService("ServerScriptService")
local RepositoryModule = require(ServerScriptService:WaitForChild("RuinedSeasonServices"):WaitForChild("MatchRecordRepository"))

local stores = {}
local requestedStoreName = nil
local store = {}
local failNextRead = false
local failNextWrite = false
local activeByKey = {}
local maxActiveByKey = {}

function store:GetAsync(key: string)
	if failNextRead then
		failNextRead = false
		error("InjectedReadFailure")
	end
	return stores[key]
end

function store:UpdateAsync(key: string, transform: (any) -> any)
	activeByKey[key] = (activeByKey[key] or 0) + 1
	maxActiveByKey[key] = math.max(maxActiveByKey[key] or 0, activeByKey[key])
	-- Simulate a slow DataStore request outside the transform callback.
	task.wait(0.02)
	if failNextWrite then
		failNextWrite = false
		activeByKey[key] -= 1
		error("InjectedWriteFailure")
	end
	local nextValue = transform(stores[key])
	stores[key] = nextValue
	activeByKey[key] -= 1
	return nextValue
end

local dataStoreService = {}
function dataStoreService:GetDataStore(name: string)
	requestedStoreName = name
	return store
end

local repository = RepositoryModule.new({ DataStoreService = dataStoreService })
local passed = 0

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end

local function run(name: string, callback: () -> ())
	local ok, reason = pcall(callback)
	if not ok then error("FAIL " .. name .. ": " .. tostring(reason)) end
	passed += 1
	print("PASS " .. name)
end

run("uses the legacy transfer store name", function()
	expect(requestedStoreName, "AFTERLIFE_MatchTransfers_v1", "store name")
end)

run("reads and writes the legacy L_LobbyId key", function()
	local initial, initialReason = repository:Read("LOBBY_A")
	expect(initial, nil, "initial missing record")
	expect(initialReason, nil, "missing record is not an error")
	local written = repository:Update("LOBBY_A", function(previous)
		local record = if typeof(previous) == "table" then table.clone(previous) else {}
		record.MatchId = "MATCH_A"
		return record
	end)
	expect(written.MatchId, "MATCH_A", "written record")
	expect(stores.L_LOBBY_A.MatchId, "MATCH_A", "physical legacy key")
end)

run("same-LobbyId operations are serialized in FIFO ownership", function()
	local order = {}
	local completed = 0
	local function operation(label: string)
		local result = repository:Update("LOBBY_SERIAL", function(previous)
			table.insert(order, label)
			local record = if typeof(previous) == "table" then table.clone(previous) else { Count = 0 }
			record.Count += 1
			return record
		end)
		if result ~= nil then completed += 1 end
	end
	local first = task.spawn(operation, "first")
	task.wait()
	local second = task.spawn(operation, "second")
	task.wait(0.1)
	expect(completed, 2, "both queued operations completed")
	expect(maxActiveByKey.L_LOBBY_SERIAL, 1, "only one same-key store operation in flight")
	expect(order[1], "first", "FIFO first transform")
	expect(order[2], "second", "FIFO second transform")
	expect(stores.L_LOBBY_SERIAL.Count, 2, "both transitions retained")
end)

run("different LobbyIds have independent local serialization queues", function()
	local doneA, doneB = false, false
	task.spawn(function()
		repository:Update("LOBBY_X", function() task.wait(); return { Value = "X" } end)
		doneA = true
	end)
	task.spawn(function()
		repository:Update("LOBBY_Y", function() task.wait(); return { Value = "Y" } end)
		doneB = true
	end)
	task.wait(0.1)
	expect(doneA, true, "lobby X completes")
	expect(doneB, true, "lobby Y completes")
	expect(stores.L_LOBBY_X.Value, "X", "lobby X record")
	expect(stores.L_LOBBY_Y.Value, "Y", "lobby Y record")
end)

run("DataStore exceptions are surfaced as Pending", function()
	failNextRead = true
	local value, reason = repository:Read("LOBBY_FAIL_READ")
	expect(value, nil, "failed read value")
	expect(reason, "Pending", "failed read reason")
	failNextWrite = true
	value, reason = repository:Update("LOBBY_FAIL_WRITE", function() return { Value = 1 } end)
	expect(value, nil, "failed write value")
	expect(reason, "Pending", "failed write reason")
end)

run("invalid keys and transforms fail before touching the store", function()
	local value, reason = repository:Read("")
	expect(value, nil, "invalid lobby read")
	expect(reason, "InvalidLobbyId", "invalid lobby reason")
	value, reason = repository:Update("LOBBY_INVALID", "not-a-function" :: any)
	expect(value, nil, "invalid transform value")
	expect(reason, "InvalidTransform", "invalid transform reason")
end)

run("destroy preserves records and rejects later mutations", function()
	local before = stores.L_LOBBY_A
	expect(repository:Destroy(), true, "destroy")
	local value, reason = repository:Read("LOBBY_A")
	expect(value, nil, "read after destroy")
	expect(reason, "Unavailable", "read after destroy reason")
	value, reason = repository:Update("LOBBY_A", function() return {} end)
	expect(value, nil, "write after destroy")
	expect(reason, "Unavailable", "write after destroy reason")
	expect(stores.L_LOBBY_A, before, "durable record retained")
end)

print(string.format("MatchRecordRepository Phase A self-test: %d/6 passed", passed))
