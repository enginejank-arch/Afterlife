--!strict
-- MatchBackend transfer-attempt correlation and LaunchUnknown tests.
local ServerScriptService = game:GetService("ServerScriptService")
local MatchBackendModule = require(ServerScriptService:WaitForChild("RuinedSeasonServices"):WaitForChild("MatchBackend"))

local recordByLobby = {}
local failWrite = false
local repository = {}
function repository:Read(lobbyId: string)
	return recordByLobby[lobbyId], nil
end
function repository:Update(lobbyId: string, transform: (any) -> any)
	if failWrite then
		failWrite = false
		return nil, "Pending"
	end
	local updated = transform(recordByLobby[lobbyId])
	recordByLobby[lobbyId] = updated
	return updated, nil
end

local failureCallback = nil
local teleportEvent = {}
function teleportEvent:Connect(callback: (...any) -> ())
	failureCallback = callback
	return { Disconnect = function() failureCallback = nil end }
end

local backend = MatchBackendModule.new({
	TeleportService = { TeleportInitFailed = teleportEvent },
	Players = {},
	HttpService = { GenerateGUID = function() return "GUID_TEST" end },
	MatchRecordRepository = repository,
	Config = {
		MatchPlaceId = 200,
		Validate = function() return true, nil end,
		MinimumPlayers = 2,
		MaximumPlayers = 12,
		TransferRecovery = {
			MaxPlayerTransferRetries = 3,
			RetryLeaseSeconds = 90,
			MaxFullLaunchAttempts = 2,
		},
	},
	Clock = function() return 1000 end,
})

local function baseRecord()
	return {
		LobbyId = "LOBBY_A",
		StartToken = "SECRET_START_TOKEN",
		MatchId = "MATCH_A",
		ReservedServerId = "RESERVED_A",
		PlaceId = 200,
		State = "LaunchRequested",
		RosterUserIds = { 501, 502 },
		Arrivals = {},
		FailedUserIds = {},
		RetryingUserIds = {},
		RetryAttempts = {},
		PlayerTransferAttemptIds = {
			["501"] = "LAUNCH_A",
			["502"] = "LAUNCH_A",
		},
		LaunchAttemptId = "LAUNCH_A",
	}
end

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

run("current player attempt records exact failure and keeps launch uncertain", function()
	recordByLobby.LOBBY_A = baseRecord()
	local ok, reason = backend:_recordTeleportFailure("LOBBY_A", "MATCH_A", 501, "LAUNCH_A")
	expect(ok, true, "failure accepted")
	expect(reason, nil, "failure reason")
	expect(recordByLobby.LOBBY_A.FailedUserIds["501"], true, "failed user recorded")
	expect(recordByLobby.LOBBY_A.State, "LaunchUnknown", "failure does not assert full match never launched")
end)

run("stale failure cannot overwrite a newer per-player retry attempt", function()
	recordByLobby.LOBBY_A = baseRecord()
	recordByLobby.LOBBY_A.PlayerTransferAttemptIds["501"] = "LAUNCH_NEW"
	recordByLobby.LOBBY_A.LaunchAttemptId = "LAUNCH_NEW"
	local ok, reason = backend:_recordTeleportFailure("LOBBY_A", "MATCH_A", 501, "LAUNCH_OLD")
	expect(ok, false, "stale attempt rejected")
	expect(reason, "StaleTeleportFailure", "stale attempt reason")
	expect(recordByLobby.LOBBY_A.FailedUserIds["501"], nil, "newer attempt unaffected")
end)

run("a verified arrival cannot later be overwritten by a failure", function()
	recordByLobby.LOBBY_A = baseRecord()
	recordByLobby.LOBBY_A.Arrivals["501"] = true
	local ok, reason = backend:_recordTeleportFailure("LOBBY_A", "MATCH_A", 501, "LAUNCH_A")
	expect(ok, false, "failure after arrival rejected")
	expect(reason, "StaleTeleportFailure", "arrival precedence reason")
	expect(recordByLobby.LOBBY_A.Arrivals["501"], true, "arrival remains monotonic")
	expect(recordByLobby.LOBBY_A.FailedUserIds["501"], nil, "arrival not also failed")
end)

run("all per-player failures remain LaunchUnknown, never NotLaunched", function()
	recordByLobby.LOBBY_A = baseRecord()
	local first = backend:_recordTeleportFailure("LOBBY_A", "MATCH_A", 501, "LAUNCH_A")
	local second = backend:_recordTeleportFailure("LOBBY_A", "MATCH_A", 502, "LAUNCH_A")
	expect(first, true, "first failure")
	expect(second, true, "second failure")
	expect(recordByLobby.LOBBY_A.FailedUserIds["501"], true, "first user failed")
	expect(recordByLobby.LOBBY_A.FailedUserIds["502"], true, "second user failed")
	expect(recordByLobby.LOBBY_A.State, "LaunchUnknown", "no automatic full relaunch permission")
end)

run("wrong MatchId cannot mutate another transfer record", function()
	recordByLobby.LOBBY_A = baseRecord()
	local ok, reason = backend:_recordTeleportFailure("LOBBY_A", "MATCH_OTHER", 501, "LAUNCH_A")
	expect(ok, false, "wrong match rejected")
	expect(reason, "StaleTeleportFailure", "wrong match reason")
	expect(recordByLobby.LOBBY_A.FailedUserIds["501"], nil, "record unchanged")
end)

run("repository uncertainty remains Pending rather than inventing failure", function()
	recordByLobby.LOBBY_A = baseRecord()
	failWrite = true
	local ok, reason = backend:_recordTeleportFailure("LOBBY_A", "MATCH_A", 501, "LAUNCH_A")
	expect(ok, false, "uncertain write not confirmed")
	expect(reason, "Pending", "uncertain outcome")
	expect(recordByLobby.LOBBY_A.FailedUserIds["501"], nil, "failed write leaves confirmed state unchanged")
end)

run("LaunchUnknown with no definitive per-player failure never relaunches the full roster", function()
	local record = baseRecord()
	record.State = "LaunchUnknown"
	record.FailedUserIds = {}
	recordByLobby.LOBBY_A = record
	local ok, outcome = backend:RetryFailedPlayers("LOBBY_A", "SECRET_START_TOKEN", {
		MatchId = "MATCH_A",
		ReservedServerId = "RESERVED_A",
		PlaceId = 200,
	})
	expect(ok, false, "unknown launch is not retried")
	expect(outcome, "Pending", "unknown launch remains pending")
	expect(recordByLobby.LOBBY_A.State, "LaunchUnknown", "unknown state preserved")
end)

run("confirmed failed players retry individually to the same reserved server", function()
	local retryRecord = baseRecord()
	retryRecord.State = "LaunchUnknown"
	retryRecord.FailedUserIds = { ["501"] = true, ["502"] = true }
	local retryStore = { Record = retryRecord }
	local retryRepository = {}
	function retryRepository:Read(_lobbyId: string)
		return retryStore.Record, nil
	end
	function retryRepository:Update(_lobbyId: string, transform: (any) -> any)
		retryStore.Record = transform(retryStore.Record)
		return retryStore.Record, nil
	end
	local retryPlayers = {}
	local retryPlayerA = { UserId = 501, Parent = retryPlayers }
	local retryPlayerB = { UserId = 502, Parent = retryPlayers }
	function retryPlayers:GetPlayerByUserId(userId: number)
		if userId == 501 then return retryPlayerA end
		if userId == 502 then return retryPlayerB end
		return nil
	end
	local calls = {}
	local retryTeleportEvent = {
		Connect = function(_self, _callback)
			return { Disconnect = function() end }
		end,
	}
	local retryTeleport = { TeleportInitFailed = retryTeleportEvent }
	function retryTeleport:TeleportAsync(placeId: number, players: {any}, options: any)
		table.insert(calls, {
			PlaceId = placeId,
			Count = #players,
			UserId = players[1].UserId,
			ReservedServerId = options.ReservedServerId,
			Data = options:GetTeleportData(),
		})
	end
	local sequence = 0
	local retryBackend = MatchBackendModule.new({
		TeleportService = retryTeleport,
		CreateTeleportOptions = function()
			local options = {}
			function options:SetTeleportData(data) self._data = data end
			function options:GetTeleportData() return self._data end
			return options
		end,
		Players = retryPlayers,
		HttpService = {
			GenerateGUID = function()
				sequence += 1
				return "RETRY_" .. tostring(sequence)
			end,
		},
		MatchRecordRepository = retryRepository,
		Config = {
			MatchPlaceId = 200,
			Validate = function() return true, nil end,
			MinimumPlayers = 2,
			MaximumPlayers = 12,
			TransferRecovery = {
				MaxPlayerTransferRetries = 3,
				RetryLeaseSeconds = 90,
				MaxFullLaunchAttempts = 2,
			},
		},
		Clock = function() return 1001 end,
	})
	local ok, outcome = retryBackend:RetryFailedPlayers("LOBBY_A", "SECRET_START_TOKEN", {
		MatchId = "MATCH_A",
		ReservedServerId = "RESERVED_A",
		PlaceId = 200,
	})
	expect(ok, true, "failed-player retries initiated (outcome=" .. tostring(outcome) .. ")")
	expect(outcome, "Launched", "retry result")
	expect(#calls, 2, "two individual teleport calls")
	expect(calls[1].Count, 1, "first retry has one player")
	expect(calls[2].Count, 1, "second retry has one player")
	expect(calls[1].ReservedServerId, "RESERVED_A", "first retry preserves destination")
	expect(calls[2].ReservedServerId, "RESERVED_A", "second retry preserves destination")
	expect(calls[1].Data.LaunchAttemptId ~= calls[2].Data.LaunchAttemptId, true, "attempt identities are distinct")
	expect(retryStore.Record.PlayerTransferAttemptIds["501"], calls[1].Data.LaunchAttemptId, "user 501 attempt persisted")
	expect(retryStore.Record.PlayerTransferAttemptIds["502"], calls[2].Data.LaunchAttemptId, "user 502 attempt persisted")
	retryBackend:Destroy()
end)


run("admitted match record preserves cloned authoritative party groups", function()
	local record = baseRecord()
	record.PartyGroups = {
		{
			GroupId = "PARTY_A",
			GroupKind = "Party",
			PartyId = "PARTY_A",
			LobbyId = "LOBBY_A",
			LeaderUserId = 501,
			PartyGeneration = 4,
			PartyRevision = 3,
			MemberUserIds = { 501, 502 },
		},
	}
	recordByLobby.LOBBY_A = record
	local admitted, reason = backend:GetMatchRecord("LOBBY_A", "MATCH_A", "RESERVED_A")
	expect(admitted ~= nil, true, "durable match record returned")
	expect(reason, nil, "durable match record reason")
	expect(#admitted.PartyGroups, 1, "one source group preserved")
	expect(admitted.PartyGroups[1].PartyId, "PARTY_A", "stable party identity preserved")
	expect(admitted.PartyGroups[1].PartyGeneration, 4, "party generation preserved")
	expect(admitted.PartyGroups[1].MemberUserIds[2], 502, "member order preserved")
	expect(admitted.PartyGroups ~= record.PartyGroups, true, "party group table cloned")
	expect(admitted.PartyGroups[1].MemberUserIds ~= record.PartyGroups[1].MemberUserIds,
		true, "nested member array cloned")
	admitted.PartyGroups[1].MemberUserIds[1] = 999
	expect(record.PartyGroups[1].MemberUserIds[1], 501, "admitted record cannot mutate durable party group")
end)

run("arrival identity accepts only the current durable per-player attempt", function()
	local record = baseRecord()
	expect(MatchBackendModule.IsCurrentLaunchAttempt(record, 501, "LAUNCH_A"), true, "current arrival attempt")
	expect(MatchBackendModule.IsCurrentLaunchAttempt(record, 501, "LAUNCH_OLD"), false, "stale arrival attempt")
	record.PlayerTransferAttemptIds["501"] = "LAUNCH_NEW"
	expect(MatchBackendModule.IsCurrentLaunchAttempt(record, 501, "LAUNCH_A"), false, "superseded arrival attempt")
end)

run("missing per-player attempt identity fails closed", function()
	local record = baseRecord()
	record.PlayerTransferAttemptIds = nil
	expect(MatchBackendModule.IsCurrentLaunchAttempt(record, 501, "LAUNCH_A"), false, "missing attempt map")
end)

print(string.format("MatchBackend transfer attempt self-test: %d/11 passed", passed))
