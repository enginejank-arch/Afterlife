--!strict
-- Immutable result candidate builder/validator tests.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Builder = require(Services:WaitForChild("ResultBuilder"))
local Validator = require(Services:WaitForChild("ResultValidator"))

local record = {
	MatchId = "match-result-01",
	MapId = "HollowForest",
	ThreatArchetypeId = "WARDEN",
	RosterRevision = 4,
	LobbyId = "lobby-01",
}

local function makeParticipants(survivorCount: number, threatCount: number?)
	local participants = {}
	local threats = threatCount or 1
	for index = 1, threats do
		table.insert(participants, { UserId = 1000 + index, Role = "Threat" })
	end
	for index = 1, survivorCount do
		table.insert(participants, { UserId = 2000 + index, Role = "Survivor" })
	end
	return participants
end

local function makeResult(participants: any)
	local partyGroups = {}
	for _, participant in ipairs(participants) do
		table.insert(partyGroups, {
			GroupId = "SOLO_" .. tostring(participant.UserId),
			GroupKind = "Solo",
			LobbyId = record.LobbyId,
			LeaderUserId = participant.UserId,
			MemberUserIds = { participant.UserId },
		})
	end
	record.PartyGroups = partyGroups
	return {
		MatchId = record.MatchId,
		ResultId = "match-result-01:result:1",
		ResultFingerprint = "result-fingerprint-v1",
		ResultDefinitionVersion = "rs-result-v1",
		ResultRevision = 1,
		RosterRevision = record.RosterRevision,
		Outcome = "SurvivorVictory",
		MapId = record.MapId,
		ThreatArchetypeId = record.ThreatArchetypeId,
		Participants = participants,
		PartyGroups = partyGroups,
		Summary = { ObjectivesCompleted = 3, Escapes = 1 },
	}
end

local sourceResult = makeResult(makeParticipants(1))
local candidate = Builder.BuildCandidate(record, "SurvivorVictory", { Result = sourceResult })
assert(candidate ~= sourceResult, "Builder must return an independent copy")
assert(table.isfrozen(candidate) and table.isfrozen(candidate.Participants), "Result candidate must be deeply frozen")
local valid, validReason = Validator.ValidateCandidate(candidate, record, "SurvivorVictory")
assert(valid == true and validReason == nil, "Valid 1v1 result rejected")
sourceResult.Summary.ObjectivesCompleted = 99
assert(candidate.Summary.ObjectivesCompleted == 3, "Candidate must not retain mutable source references")

local fullRoster = makeResult(makeParticipants(11))
local fullValid, fullReason = Validator.ValidateCandidate(fullRoster, record, "SurvivorVictory")
assert(fullValid == true and fullReason == nil, "Approved 1 Threat + 11 Survivor roster rejected")

local noSurvivors = makeResult(makeParticipants(0))
local noSurvivorsValid = Validator.ValidateCandidate(noSurvivors, record, "SurvivorVictory")
assert(noSurvivorsValid == false, "Threat-only roster must be rejected")

local twoThreats = makeResult(makeParticipants(1, 2))
local twoThreatsValid = Validator.ValidateCandidate(twoThreats, record, "SurvivorVictory")
assert(twoThreatsValid == false, "Multiple Threat Controllers must be rejected")

local tooManySurvivors = makeResult(makeParticipants(12))
local tooManyValid = Validator.ValidateCandidate(tooManySurvivors, record, "SurvivorVictory")
assert(tooManyValid == false, "More than eleven Survivors must be rejected")

local duplicateParticipants = makeResult({
	{ UserId = 1001, Role = "Threat" },
	{ UserId = 1001, Role = "Survivor" },
})
local duplicateValid = Validator.ValidateCandidate(duplicateParticipants, record, "SurvivorVictory")
assert(duplicateValid == false, "Duplicate UserIds must be rejected")

local sparseParticipants = makeResult({
	[1] = { UserId = 1001, Role = "Threat" },
	[3] = { UserId = 2001, Role = "Survivor" },
})
local sparseValid = Validator.ValidateCandidate(sparseParticipants, record, "SurvivorVictory")
assert(sparseValid == false, "Sparse participant arrays must be rejected")

local mismatch = makeResult(makeParticipants(1))
mismatch.MapId = "ForgottenValley"
local mismatchValid = Validator.ValidateCandidate(mismatch, record, "SurvivorVictory")
assert(mismatchValid == false, "Map identity mismatch must be rejected")

local badOutcome = makeResult(makeParticipants(1))
local outcomeValid = Validator.ValidateCandidate(badOutcome, record, "ThreatVictory")
assert(outcomeValid == false, "Outcome mismatch must be rejected")

local mismatchedPartyResult = makeResult(makeParticipants(1))
local expectedGroups = table.clone(record.PartyGroups)
for index, group in ipairs(expectedGroups) do expectedGroups[index] = table.clone(group) end
record.PartyGroups = expectedGroups
mismatchedPartyResult.PartyGroups[1].GroupId = "SOLO_9999"
local partyMismatchValid = Validator.ValidateCandidate(mismatchedPartyResult, record, "SurvivorVictory")
assert(partyMismatchValid == false, "Result must preserve exact match-time party groups")

-- OD-070: group identity remains atomic, while role assignment is independent.
-- Any one party member may be the sole Threat; the remaining members are Survivors.
local partyValidResult = makeResult(makeParticipants(2))
local partySnapshot = {
	{
		GroupId = "SOLO_1001",
		GroupKind = "Solo",
		LobbyId = record.LobbyId,
		LeaderUserId = 1001,
		MemberUserIds = { 1001 },
	},
	{
		GroupId = "PARTY_2001",
		GroupKind = "Party",
		PartyId = "PARTY_2001",
		LobbyId = record.LobbyId,
		LeaderUserId = 2001,
		PartyGeneration = 1,
		PartyRevision = 3,
		MemberUserIds = { 2001, 2002 },
	},
}
record.PartyGroups = partySnapshot
partyValidResult.PartyGroups = table.clone(partySnapshot)
partyValidResult.PartyGroups[1] = table.clone(partySnapshot[1])
partyValidResult.PartyGroups[2] = table.clone(partySnapshot[2])
local validPartyStatus, validPartyReason = Validator.ValidateCandidate(partyValidResult, record, "SurvivorVictory")
assert(validPartyStatus == true and validPartyReason == nil, "Intact Survivor-only premade party must be accepted")

local threatInPartyResult = makeResult(makeParticipants(2))
local threatPartySnapshot = {
	{
		GroupId = "PARTY_1001",
		GroupKind = "Party",
		PartyId = "PARTY_1001",
		LobbyId = record.LobbyId,
		LeaderUserId = 1001,
		PartyGeneration = 2,
		PartyRevision = 1,
		MemberUserIds = { 1001, 2001 },
	},
	{
		GroupId = "SOLO_2002",
		GroupKind = "Solo",
		LobbyId = record.LobbyId,
		LeaderUserId = 2002,
		MemberUserIds = { 2002 },
	},
}
record.PartyGroups = threatPartySnapshot
threatInPartyResult.PartyGroups = table.clone(threatPartySnapshot)
threatInPartyResult.PartyGroups[1] = table.clone(threatPartySnapshot[1])
threatInPartyResult.PartyGroups[2] = table.clone(threatPartySnapshot[2])
local threatPartyStatus, threatPartyReason = Validator.ValidateCandidate(threatInPartyResult, record, "SurvivorVictory")
assert(threatPartyStatus == true and threatPartyReason == nil,
	"OD-070 must allow exactly one Threat Controller inside an intact premade party")


local twoPlayerThreatPartyResult = makeResult({
	{ UserId = 1001, Role = "Threat" },
	{ UserId = 2001, Role = "Survivor" },
})
local twoPlayerThreatPartyGroups = {
	{
		GroupId = "PARTY_1001",
		GroupKind = "Party",
		PartyId = "PARTY_1001",
		LobbyId = record.LobbyId,
		LeaderUserId = 1001,
		PartyGeneration = 3,
		PartyRevision = 2,
		MemberUserIds = { 1001, 2001 },
	},
}
record.PartyGroups = twoPlayerThreatPartyGroups
twoPlayerThreatPartyResult.PartyGroups = table.clone(twoPlayerThreatPartyGroups)
twoPlayerThreatPartyResult.PartyGroups[1] = table.clone(twoPlayerThreatPartyGroups[1])
local twoPlayerThreatPartyValid, twoPlayerThreatPartyReason =
	Validator.ValidateCandidate(twoPlayerThreatPartyResult, record, "SurvivorVictory")
assert(twoPlayerThreatPartyValid == true and twoPlayerThreatPartyReason == nil,
	"OD-070 permits a two-member premade party to form the minimum 1v1 roster with one Threat and one Survivor")


local cycle = {}
cycle.Self = cycle
local cyclicResult = makeResult(makeParticipants(1))
cyclicResult.Extra = cycle
local built, buildReason = pcall(function()
	return Builder.BuildCandidate(record, "SurvivorVictory", { Result = cyclicResult })
end)
assert(built == false and string.find(tostring(buildReason), "CyclicResultSnapshot", 1, true) ~= nil, "Cyclic result data must be rejected")

local badBuilderOutcome = pcall(function()
	return Builder.BuildCandidate(record, "ThreatVictory", { Result = sourceResult })
end)
assert(badBuilderOutcome == false, "Builder must reject mismatched outcome")

print("ResultBuilderValidator self-test: passed")
