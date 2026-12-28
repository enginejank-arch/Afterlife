--!strict
-- PartyService captures indivisible match groups without assigning roles.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local PartyService = require(Services:WaitForChild("PartyService"))

local function newSignal()
	local listeners = {}
	local signal = {}
	function signal:Connect(callback)
		table.insert(listeners, callback)
		return { Disconnect = function()
			for index, existing in ipairs(listeners) do
				if existing == callback then table.remove(listeners, index) break end
			end
		end }
	end
	function signal:Fire(...)
		for _, callback in ipairs(table.clone(listeners)) do callback(...) end
	end
	return signal
end
local lobbyChanged = { Event = newSignal() }
local partyService = PartyService.new({
	Players = {},
	LobbyService = { LobbyChanged = lobbyChanged.Event },
	HttpService = { GenerateGUID = function() return "test-guid" end },
	MapCatalog = {},
	SourcePlaceId = 100,
	SourceJobId = "test-job",
})

partyService._parties["party-01"] = {
	PartyId = "party-01",
	LobbyId = "lobby-01",
	State = "Open",
	LeaderUserId = 1001,
	Generation = 3,
	Revision = 7,
	Members = {
		{ UserId = 1001, JoinOrder = 1, JoinedAt = 1 },
		{ UserId = 1002, JoinOrder = 2, JoinedAt = 2 },
	},
}
partyService._partyByUser[1001] = "party-01"
partyService._partyByUser[1002] = "party-01"

local queueTicket = partyService:_groupSnapshot("Party", partyService._parties["party-01"], nil, {
	Id = "lobby-01",
	Revision = 8,
	MapId = "HollowForest",
})
assert(queueTicket ~= nil and queueTicket.RoleEligibility == "ControllerOrSurvivor",
	"OD-070 queue ticket must preserve atomic party identity while allowing a member to be initial Threat")

local groups, reason = partyService:GetGroupsForRoster("lobby-01", { 1001, 1002, 1003 })
assert(reason == nil and groups ~= nil and #groups == 2, "Party and solo groups should cover roster")
assert(groups[1].GroupId == "SOLO_1003" or groups[2].GroupId == "SOLO_1003", "Solo group missing")
local partyGroup = if groups[1].GroupKind == "Party" then groups[1] else groups[2]
assert(partyGroup.PartyId == "party-01" and partyGroup.PartyGeneration == 3, "Party identity/generation missing")
assert(#partyGroup.MemberUserIds == 2 and partyGroup.MemberUserIds[1] == 1001 and partyGroup.MemberUserIds[2] == 1002, "Party members must be sorted and complete")

local partial, partialReason = partyService:GetGroupsForRoster("lobby-01", { 1001, 1003 })
assert(partial == nil and partialReason == "PartyGroupIncomplete", "Partial party roster must be rejected")

local duplicate, duplicateReason = partyService:GetGroupsForRoster("lobby-01", { 1001, 1001 })
assert(duplicate == nil and duplicateReason == "DuplicateRosterUser", "Duplicate roster users must be rejected")

local wrongLobby, wrongLobbyReason = partyService:GetGroupsForRoster("lobby-02", { 1001, 1002 })
assert(wrongLobby == nil and wrongLobbyReason == "PartySnapshotUnavailable", "Cross-lobby party must be rejected")

partyService:Destroy()
print("PartyServiceGroupSnapshot self-test: passed")
