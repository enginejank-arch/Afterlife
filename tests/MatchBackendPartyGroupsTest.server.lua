--!strict
-- MatchBackend validates party groups as a complete partition of the roster.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local MatchBackend = require(Services:WaitForChild("MatchBackend"))

local backend = {
	_config = { MinimumPlayers = 2, MaximumPlayers = 12 },
}
local snapshot = {
	Id = "lobby-01",
	Members = {
		{ UserId = 1001, JoinOrder = 1, JoinedAt = 10 },
		{ UserId = 1002, JoinOrder = 2, JoinedAt = 11 },
		{ UserId = 1003, JoinOrder = 3, JoinedAt = 12 },
	},
	PartyGroups = {
		{
			GroupId = "party-01",
			GroupKind = "Party",
			PartyId = "party-01",
			LobbyId = "lobby-01",
			LeaderUserId = 1001,
			PartyGeneration = 3,
			PartyRevision = 7,
			MemberUserIds = { 1001, 1002 },
		},
		{
			GroupId = "SOLO_1003",
			GroupKind = "Solo",
			LobbyId = "lobby-01",
			LeaderUserId = 1003,
			MemberUserIds = { 1003 },
		},
	},
}
local valid, reason, roster, _entries, groups = MatchBackend._validateSnapshot(backend, snapshot)
assert(valid == true and reason == nil, "Valid party-group partition rejected")
assert(#roster == 3 and #groups == 2, "Validated roster/group counts incorrect")
assert(groups[1].GroupId == "SOLO_1003" or groups[2].GroupId == "SOLO_1003", "Solo group missing")

local missingMember = table.clone(snapshot)
missingMember.PartyGroups = { snapshot.PartyGroups[1] }
local missingValid, missingReason = MatchBackend._validateSnapshot(backend, missingMember)
assert(missingValid == false and missingReason == "PartyGroupSnapshotIncomplete", "Missing roster member group must fail")

local overlap = table.clone(snapshot)
overlap.PartyGroups = {
	snapshot.PartyGroups[1],
	{
		GroupId = "SOLO_1002",
		GroupKind = "Solo",
		LobbyId = "lobby-01",
		LeaderUserId = 1002,
		MemberUserIds = { 1002 },
	},
	{
		GroupId = "SOLO_1003",
		GroupKind = "Solo",
		LobbyId = "lobby-01",
		LeaderUserId = 1003,
		MemberUserIds = { 1003 },
	},
}
local overlapValid, overlapReason = MatchBackend._validateSnapshot(backend, overlap)
assert(overlapValid == false and overlapReason == "PartyGroupRosterConflict", "Overlapping group membership must fail")

local partialParty = table.clone(snapshot)
partialParty.PartyGroups = {
	{
		GroupId = "party-01",
		GroupKind = "Party",
		PartyId = "party-01",
		LobbyId = "lobby-01",
		LeaderUserId = 1001,
		PartyGeneration = 3,
		PartyRevision = 7,
		MemberUserIds = { 1001 },
	},
	{
		GroupId = "SOLO_1002",
		GroupKind = "Solo",
		LobbyId = "lobby-01",
		LeaderUserId = 1002,
		MemberUserIds = { 1002 },
	},
	{
		GroupId = "SOLO_1003",
		GroupKind = "Solo",
		LobbyId = "lobby-01",
		LeaderUserId = 1003,
		MemberUserIds = { 1003 },
	},
}
local partialValid, partialReason = MatchBackend._validateSnapshot(backend, partialParty)
assert(partialValid == false and partialReason == "InvalidPartyGroupIdentity", "Party cannot be split into solo groups")

print("MatchBackendPartyGroups self-test: passed")
