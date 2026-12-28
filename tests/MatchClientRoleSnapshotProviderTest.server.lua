--!strict
-- AFTERLIFE | Self-only Match role snapshot provider tests.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Provider = require(Services:WaitForChild("MatchClientRoleSnapshotProvider"))

local function expect(condition: boolean, message: string)
	if not condition then error("MatchClientRoleSnapshotProviderTest:" .. message) end
end

local assignments = {
	[101] = { Role = "Survivor" },
	[202] = { Role = "Threat" },
}
local roleService = {}
function roleService:GetAssignments(matchId: string)
	if matchId ~= "match-1" then return nil, "AssignmentsNotFound" end
	return assignments
end
function roleService:GetPlayerRole(player: any)
	local assignment = assignments[player.UserId]
	return assignment and assignment.Role or nil
end

local provider = Provider.new({
	RoleService = roleService,
	IsPlayer = function(player)
		return typeof(player) == "table" and typeof(player.UserId) == "number"
	end,
})
local context = {
	MatchId = "match-1",
	MapId = "HollowForest",
	MapVersion = "map-v1",
	MatchConfigVersion = "config-v1",
	Phase = "Active",
	PhaseRevision = 3,
	RosterRevision = 7,
}

local survivor = provider:GetSafeSnapshot({ UserId = 101 }, context)
expect(survivor ~= nil, "project assigned Survivor role")
expect(survivor.SnapshotType == "OwnRole" and survivor.DomainRevision == 7, "pin role snapshot to roster revision")
expect(survivor.Payload.OwnRole == "Survivor", "publish only invoking player's role")
expect(survivor.Payload.ThreatUserId == nil and survivor.Payload.Assignments == nil, "do not expose other participants' roles")

local threat = provider:GetSafeSnapshot({ UserId = 202 }, context)
expect(threat ~= nil and threat.Payload.OwnRole == "Threat", "project invoking Threat role")

expect(provider:GetSafeSnapshot({ UserId = 303 }, context) == nil, "reject player outside match roster")
expect(provider:GetSafeSnapshot({ UserId = 101 }, {
	MatchId = "match-1", MapId = "HollowForest", MapVersion = "map-v1",
	MatchConfigVersion = "config-v1", Phase = "Active", PhaseRevision = 3,
}) == nil, "reject context without pinned roster revision")

local observerAssignments = { [101] = { Role = "Observer" } }
local observerService = {
	GetAssignments = function() return observerAssignments end,
	GetPlayerRole = function() return "Observer" end,
}
local observerProvider = Provider.new({
	RoleService = observerService,
	IsPlayer = function(player) return typeof(player) == "table" and typeof(player.UserId) == "number" end,
})
expect(observerProvider:GetSafeSnapshot({ UserId = 101 }, context) == nil, "reject unsupported role")

print("MatchClientRoleSnapshotProviderTest: passed")
