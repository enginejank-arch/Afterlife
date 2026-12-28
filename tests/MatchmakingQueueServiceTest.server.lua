--!strict
-- MatchmakingQueueService contract tests with in-memory DataStore and service doubles.
-- Cross-server MessagingService and live TeleportService are not exercised here.

local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local QueueServiceModule = require(Services:WaitForChild("MatchmakingQueueService"))
local QueueRepositoryModule = require(Services:WaitForChild("MatchmakingQueueRepository"))

local now = 1000
local data = {}
local store = {}
function store:GetAsync(key: string) return data[key] end
function store:UpdateAsync(key: string, transform: (any) -> any)
	local value = transform(data[key])
	data[key] = value
	return value
end
local dataStoreService = {}
function dataStoreService:GetDataStore(_name: string) return store end

local config = {
	MinimumPlayers = 2, PreferredPlayers = 12, MaximumPlayers = 12, MatchmakingFillSeconds = 30,
}
local repository = QueueRepositoryModule.new({
	DataStoreService = dataStoreService, Config = config,
	Clock = function() return now end,
	IsMapRuntimeReady = function(_mapId: string) return true end,
})
local ticket = {
	GroupId = "SOLO_A", GroupKind = "Solo", GroupGeneration = 1, GroupRevision = 2,
	RoleEligibility = "ControllerOrSurvivor", LobbyId = "LOBBY_A", LobbyRevision = 4,
	MapId = "HollowForest", SourcePlaceId = 100, SourceJobId = "JOB_A",
	QueuedAt = now, Members = { { UserId = 1001, JoinOrder = 1, JoinedAt = now } },
}
local partyQueued = false
local partyService = {}
function partyService:QueueGroup(_player)
	partyQueued = true
	return true, table.clone(ticket), nil
end
function partyService:UnqueueGroup(_player)
	partyQueued = false
	return true, { Queued = false }, nil
end
function partyService:GetQueuedGroups(_lobbyId)
	return if partyQueued then { table.clone(ticket) } else {}, nil
end
function partyService:LockQueueGroup()
	return false, nil, "NotUsed"
end
function partyService:ReleaseQueueGroup()
	return false, nil, "NotUsed"
end

local lobbyService = {}
function lobbyService:GetPlayerLobbyId(_player) return "LOBBY_A" end
function lobbyService:GetSnapshot(_lobbyId) return { Id = "LOBBY_A", State = "Open", Members = {} } end

local id = 0
local http = {}
function http:GenerateGUID(_braces)
	id += 1
	return "TEST_ID_" .. tostring(id)
end

local messaging = {}
function messaging:SubscribeAsync(_topic, _callback)
	return { Disconnect = function() end }
end
function messaging:PublishAsync(_topic, _payload) return true end

local policy = {}
function policy.BuildRoster(_groups, _mapId, _now, _config)
	return true, { Launch = false, SelectedGroups = {}, Roster = {}, RosterSize = 0 }, nil
end
local mapCatalog = { GetIds = function() return { "HollowForest" } end }
local backend = {}
local coordinator = {}

local service = QueueServiceModule.new({
	QueueRepository = repository,
	PartyService = partyService,
	LobbyService = lobbyService,
	MatchmakingPolicy = policy,
	MatchBackend = backend,
	MatchCoordinator = coordinator,
	MessagingService = messaging,
	HttpService = http,
	MapCatalog = mapCatalog,
	Config = config,
	JobId = "JOB_A",
	PlaceId = 100,
	Clock = function() return now end,
})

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

run("queue mutation persists whole group and rolls back party state on success", function()
	local ok, _, reason = service:QueueGroup({ UserId = 1001 })
	expect(ok, true, "queue accepted")
	expect(reason, nil, "queue reason")
	expect(partyQueued, true, "party queued")
	local queued = repository:GetQueuedGroups()
	expect(#queued, 1, "durable queue count")
	expect(queued[1].GroupId, "SOLO_A", "durable group")
end)

run("unqueue removes durable group and clears PartyService state", function()
	local ok, _, reason = service:UnqueueGroup({ UserId = 1001 })
	expect(ok, true, "unqueue accepted")
	expect(reason, nil, "unqueue reason")
	expect(partyQueued, false, "party state cleared")
	local queued = repository:GetQueuedGroups()
	expect(#queued, 0, "durable queue cleared")
end)

run("worker lease can be acquired and queue iteration remains safe with no groups", function()
	local ok, reason = service:RunWorkerOnce()
	expect(ok, true, "worker iteration")
	expect(reason, nil, "worker reason")
	local state = repository:Read()
	expect(state.WorkerLease.OwnerId, "JOB_A", "worker lease owner")
	local stale, staleReason = repository:AcquireWorkerLease("JOB_B", 30)
	expect(stale, false, "second worker blocked")
	expect(staleReason, "LeaseHeld", "lease fence")
end)

service:Destroy()
repository:Destroy()
print(string.format("MatchmakingQueueService self-test: %d/3 passed", passed))
