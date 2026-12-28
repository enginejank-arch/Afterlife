--!strict
-- Durable MatchBackend map-version, roster-revision and per-player arrival fencing.

local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local MatchBackend = require(Services:WaitForChild("MatchBackend"))

local recordByLobby = {}
local repository = {}
function repository:Read(lobbyId: string) return recordByLobby[lobbyId], nil end
function repository:Update(lobbyId: string, transform: (any) -> any)
	local updated = transform(recordByLobby[lobbyId])
	recordByLobby[lobbyId] = updated
	return updated, nil
end

local players = { ByUserId = {} }
function players:GetPlayerByUserId(userId: number) return self.ByUserId[userId] end
local playerA = { UserId = 1001, Parent = players, TestPlayer = true }
local playerB = { UserId = 1002, Parent = players, TestPlayer = true }
players.ByUserId[1001] = playerA
players.ByUserId[1002] = playerB

local guid = 0
local http = { GenerateGUID = function()
	guid += 1
	return "GUID_" .. tostring(guid)
end }
local failureSignal = { Connect = function() return { Disconnect = function() end } end }
local teleportData = nil
local teleport = {
	TeleportInitFailed = failureSignal,
	TeleportAsync = function(_, _, _, options)
		teleportData = options:GetTeleportData()
	end,
}

local versionBundle = {
	MapVersion = "hollow-v1",
	ContentRevision = "content-v1",
	ObjectiveGraphVersion = "objectives-v1",
	ItemCatalogVersion = "items-v1",
	ResourceNodeSetVersion = "resources-v1",
	RecipeCatalogVersion = "recipes-v1",
	ShelterRegionSetVersion = "shelters-v1",
	ThreatAbilityCatalogVersion = "threats-v1",
	AccessibilityProfileVersion = "accessibility-v1",
}
local backend = MatchBackend.new({
	TeleportService = teleport,
	Players = players,
	HttpService = http,
	MatchRecordRepository = repository,
	Config = {
		MatchPlaceId = 200,
		MinimumPlayers = 2,
		MaximumPlayers = 12,
		TransferRecovery = {
			MaxPlayerTransferRetries = 3,
			RetryLeaseSeconds = 90,
			MaxFullLaunchAttempts = 2,
		},
		Validate = function() return true, nil end,
	},
	Clock = function() return 1000 end,
	IsPlayer = function(player) return typeof(player) == "table" and player.Parent == players and player.TestPlayer == true end,
	IsMapRuntimeReady = function(mapId) return mapId == "HollowForest" end,
	GetMapDefinition = function(mapId)
		if mapId ~= "HollowForest" then return nil end
		return { MapVersion = versionBundle.MapVersion }
	end,
	GetMapVersionBundle = function(mapId)
		if mapId ~= "HollowForest" then return nil end
		return table.clone(versionBundle)
	end,
	IsVersionBundleReady = function(mapId) return mapId == "HollowForest" end,
})

local snapshot = {
	Id = "LOBBY_VERSION_PIN",
	HostUserId = 1001,
	MapId = "HollowForest",
	Members = {
		{ UserId = 1001, JoinOrder = 1, JoinedAt = 100 },
		{ UserId = 1002, JoinOrder = 2, JoinedAt = 101 },
	},
	PartyGroups = {
		{ GroupId = "SOLO_1001", GroupKind = "Solo", LobbyId = "LOBBY_VERSION_PIN", LeaderUserId = 1001, MemberUserIds = { 1001 } },
		{ GroupId = "SOLO_1002", GroupKind = "Solo", LobbyId = "LOBBY_VERSION_PIN", LeaderUserId = 1002, MemberUserIds = { 1002 } },
	},
}
local startToken = "START_TOKEN_VERSION_PIN_01"
local preparedOk, prepared, prepareReason = backend:PrepareMatch(playerA, snapshot, startToken)
assert(preparedOk == true and prepared ~= nil, "PrepareMatch failed: " .. tostring(prepareReason))
assert(prepared.MapVersion == versionBundle.MapVersion, "MapVersion was not pinned")
assert(prepared.MapVersionBundle.ContentRevision == versionBundle.ContentRevision, "Version bundle was not pinned")
assert(prepared.RosterRevision == 1, "Initial roster revision must be explicit")

local launched, launchReason = backend:LaunchTransfer("LOBBY_VERSION_PIN", startToken, prepared, snapshot)
assert(launched == true and launchReason == "Launched", "LaunchTransfer failed: " .. tostring(launchReason))
assert(typeof(teleportData) == "table", "TeleportData missing")
assert(teleportData.MapId == "HollowForest", "MapId hint missing")
assert(teleportData.MapVersion == versionBundle.MapVersion, "MapVersion hint missing")
assert(teleportData.RosterRevision == 1, "RosterRevision hint missing")
assert(typeof(teleportData.LaunchAttemptId) == "string" and teleportData.LaunchAttemptId ~= "", "LaunchAttemptId missing")

local staleAccepted, staleReason = backend:RecordArrival(
	"LOBBY_VERSION_PIN", prepared.MatchId, playerA, prepared.ReservedServerId, "STALE_ATTEMPT"
)
assert(staleAccepted == false and staleReason == "StaleTransferAttempt", "Stale arrival attempt was accepted")

local accepted, arrival = backend:RecordArrival(
	"LOBBY_VERSION_PIN", prepared.MatchId, playerA, prepared.ReservedServerId, teleportData.LaunchAttemptId
)
assert(accepted == true and typeof(arrival) == "table", "Current transfer attempt was rejected")
local record = backend:GetMatchRecord("LOBBY_VERSION_PIN", prepared.MatchId, prepared.ReservedServerId)
assert(record.MapVersion == versionBundle.MapVersion, "Durable record lost MapVersion")
assert(record.MapVersionBundle.ContentRevision == versionBundle.ContentRevision, "Durable record lost version bundle")
assert(record.RosterRevision == 1, "Durable record lost roster revision")

backend:Destroy()
print("MatchBackendMapVersionPinningTest: passed")
