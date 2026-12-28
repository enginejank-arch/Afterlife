--!strict
-- Party continuity preserves OD-067 Survivor-only premade parties; solo requeue remains independent.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Policy = require(Services:WaitForChild("PartyContinuityPolicy"))

local result = {
	MatchId = "match-party-01",
	Participants = {
		{ UserId = 1001, Role = "Threat" },
		{ UserId = 1002, Role = "Survivor" },
		{ UserId = 1003, Role = "Survivor" },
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
local aggregate = {
	ReturnLedger = {
		["1001"] = { State = "Completed" },
		["1002"] = { State = "Completed" },
		["1003"] = { State = "Completed" },
	},
}
local partySnapshot = {
	PartyId = "party-01",
	LobbyId = "lobby-01",
	LeaderUserId = 1001,
	Generation = 3,
	Members = {
		{ UserId = 1001 },
		{ UserId = 1002 },
	},
}
local partyApproved, partyReason = Policy.ValidateRequeue({ UserId = 1001 }, result, partySnapshot, aggregate, { 1001, 1002 })
assert(partyApproved == false and partyReason == "PartyContinuitySurvivorsOnly", "A party containing the Threat Controller must not be requeued as a premade Survivor party")

local survivorResult = table.clone(result)
survivorResult.Participants = table.clone(result.Participants)
survivorResult.Participants[1] = { UserId = 1001, Role = "Survivor" }
local survivorPartyApproved, survivorPartyReason = Policy.ValidateRequeue({ UserId = 1001 }, survivorResult, partySnapshot, aggregate, { 1001, 1002 })
assert(survivorPartyApproved == true and survivorPartyReason == nil, "An intact all-Survivor party may requeue after every member returns")

local wrongGeneration = table.clone(partySnapshot)
wrongGeneration.Generation = 4
local generationApproved = Policy.ValidateRequeue({ UserId = 1001 }, result, wrongGeneration, aggregate, { 1001, 1002 })
assert(generationApproved == false, "Changed party generation must be rejected")

local changedMembers = table.clone(partySnapshot)
changedMembers.Members = { { UserId = 1001 }, { UserId = 1003 } }
local membershipApproved = Policy.ValidateRequeue({ UserId = 1001 }, result, changedMembers, aggregate, { 1001, 1003 })
assert(membershipApproved == false, "Changed party membership must be rejected")

local incompleteLedger = {
	ReturnLedger = {
		["1001"] = { State = "Completed" },
		["1002"] = { State = "Pending" },
	},
}
local returnApproved = Policy.ValidateRequeue({ UserId = 1001 }, result, partySnapshot, incompleteLedger, { 1001, 1002 })
assert(returnApproved == false, "Requeue must wait for every party member's verified return")

local soloApproved, soloReason = Policy.ValidateRequeue({ UserId = 1003 }, result, nil, aggregate, { 1003 })
assert(soloApproved == true and soloReason == nil, "An unchanged solo Threat or Survivor may independently requeue")

local soloAsParty = Policy.ValidateRequeue({ UserId = 1003 }, result, partySnapshot, aggregate, { 1003 })
assert(soloAsParty == false, "A player cannot form a new party after match and claim continuity")

print("PartyContinuityPolicy self-test: passed")
