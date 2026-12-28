--!strict
-- Client contract test: a finalized map vote must refresh the authoritative lobby snapshot.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LobbyController = require(ReplicatedStorage:WaitForChild("RuinedSeasonLobbyClient"):WaitForChild("LobbyController"))
local player = Players.LocalPlayer
assert(player ~= nil, "LocalPlayerRequired")

local current = {
	Id = "LOBBY_MAP_VOTE_SYNC",
	HostUserId = player.UserId,
	Privacy = "Public",
	Capacity = 24,
	MapId = nil,
	State = "Open",
	Revision = 1,
	Members = {},
}
local store = {}
function store:GetState()
	return { Current = current, PublicLobbies = {} }
end
function store:Apply(snapshot)
	current = snapshot
	return true, nil
end
function store:ClearCurrent()
	current = nil
	return true
end

local calls = {}
local gateway = {}
function gateway:Request(action, fields)
	table.insert(calls, action)
	if action == "GetMapVote" then
		return {
			Success = true,
			Snapshot = {
				LobbyId = "LOBBY_MAP_VOTE_SYNC",
				Finalized = true,
				SelectedMapId = "HollowForest",
				VoteCounts = { HollowForest = 1 },
			},
		}, nil
	elseif action == "GetLobbySnapshot" then
		return {
			Success = true,
			Snapshot = {
				Id = "LOBBY_MAP_VOTE_SYNC",
				HostUserId = player.UserId,
				Privacy = "Public",
				Capacity = 24,
				MapId = "HollowForest",
				State = "Open",
				Revision = 2,
				Members = {},
			},
		}, nil
	end
	return { Success = false, Reason = "UnexpectedAction" }, nil
end
function gateway:Subscribe()
	return nil
end

local controller = LobbyController.new(gateway, store, player)
controller._mapCatalog = {
	{ MapId = "HollowForest", DisplayName = "Hollow Forest", Pillar = "Monster", ThreatArchetypeId = "WARDEN", ControllerMode = "EmbodiedHunter", RuntimeReady = true },
}
local success = controller:RefreshMapVote()
assert(success == true, "Finalized map vote should be accepted")
task.wait(0.1)
assert(current.MapId == "HollowForest", "Authoritative lobby MapId was not refreshed")
assert(calls[1] == "GetMapVote", "Vote snapshot must be requested first")
assert(calls[2] == "GetLobbySnapshot", "Finalized vote must trigger lobby snapshot refresh")
controller:Destroy()
print("LobbyController map-vote synchronization self-test: passed")
