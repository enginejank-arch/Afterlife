--!strict
-- MatchBackend retries a failed TeleportInitFailed persistence acknowledgement
-- using the same durable attempt identity. No TeleportAsync call is made here.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local MatchBackend = require(Services:WaitForChild("MatchBackend"))
local Correlation = require(Services:WaitForChild("TransferAttemptCorrelation"))

local record = {
	MatchId = "MATCH_1",
	LobbyId = "LOBBY_1",
	StartToken = "START_1",
	PlaceId = 2000,
	LaunchAttempts = 1,
	State = "Launched",
	RosterUserIds = { 101 },
	RetryAttempts = {},
	Arrivals = {},
	FailedUserIds = {},
	RetryingUserIds = {},
}
local attemptData = Correlation.BuildTeleportData(record, "Launch")
assert(attemptData ~= nil, "test transfer identity must be valid")

local updateCalls = 0
local repository = {}
function repository:Update(lobbyId, transform)
	assert(lobbyId == "LOBBY_1", "unexpected lobby")
	updateCalls += 1
	if updateCalls < 3 then return nil, "Pending" end
	record = transform(record)
	return record, nil
end
function repository:Destroy() return true end

local signal = Instance.new("BindableEvent")
local backend = MatchBackend.new({
	TeleportService = { TeleportInitFailed = signal.Event },
	Players = {},
	HttpService = {},
	DataStoreService = {},
	MatchRecordRepository = repository,
	Config = {
		MatchPlaceId = 2000,
		Validate = function() return true, nil end,
	},
	Clock = function() return 100 end,
})

backend:_recordTeleportFailure("LOBBY_1", "MATCH_1", 101, attemptData)
assert(updateCalls == 3, "failure write must use the bounded retry schedule")
assert(record.FailedUserIds["101"] == true, "same attempt must be durably marked failed")
assert(record.State == "Launched", "participant failure must not reset aggregate launch state")

backend:Destroy()
signal:Destroy()
print("MatchBackendFailurePersistence self-test: passed")
