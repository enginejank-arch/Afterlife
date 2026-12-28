--!strict
-- Deterministic tests for MatchmakingPolicy. No MemoryStore, teleport or live server calls.
local Services = game:GetService("ServerScriptService"):WaitForChild("AfterlifeServices")
local Policy = require(Services:WaitForChild("MatchmakingPolicy"))

local passed = 0
local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
	passed += 1
end

local function makeMatch(matchId: string, createdAt: number, roster: {number}, eligible: {number}?, generation: number?)
	return {
		MatchId = matchId,
		State = "Forming",
		QueueGeneration = generation or 1,
		CreatedAt = createdAt,
		QueueKey = "Public",
		MapId = "HollowForest",
		RosterUserIds = roster,
		ThreatEligibleUserIds = eligible or {},
		ThreatUserId = nil,
		BackfillOpen = false,
	}
end

local function makeSolo(userId: number, enqueuedAt: number)
	return {
		UnitId = "solo-" .. tostring(userId),
		Generation = 1,
		EnqueuedAt = enqueuedAt,
		QueueKey = "Public",
		MapId = "HollowForest",
		UserIds = {userId},
	}
end

local function makeParty(partyId: string, generation: number, userIds: {number}, enqueuedAt: number)
	return {
		UnitId = "party-" .. partyId,
		Generation = 1,
		EnqueuedAt = enqueuedAt,
		QueueKey = "Public",
		MapId = "HollowForest",
		PartyId = partyId,
		PartyGeneration = generation,
		UserIds = userIds,
	}
end

local validSolo = makeSolo(1, 100)
local ok, reason = Policy.ValidateQueueUnit(validSolo)
expect(ok, true, "solo queue unit accepted")
expect(reason, nil, "solo queue unit reason")

local validParty = makeParty("party-a", 4, {2, 3, 4}, 101)
ok, reason = Policy.ValidateQueueUnit(validParty)
expect(ok, true, "three-player party accepted")
expect(reason, nil, "party queue unit reason")

local roleChoice = makeSolo(5, 100)
roleChoice.RolePreference = "Threat"
ok, reason = Policy.ValidateQueueUnit(roleChoice)
expect(ok, false, "player role choice rejected")
expect(reason, "PlayerRoleChoiceProhibited", "player role choice reason")

local oversizedParty = makeParty("party-b", 1, {6, 7, 8, 9}, 102)
ok, reason = Policy.ValidateQueueUnit(oversizedParty)
expect(ok, false, "oversized party rejected")
expect(reason, "InvalidGroupSize", "oversized party reason")

local partyOnlyMatch = makeMatch("forming-a", 100, {10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20}, {})
ok, reason = Policy.CanAppendUnit(partyOnlyMatch, makeParty("party-c", 1, {21}, 105))
expect(ok, false, "party cannot consume reserved solo candidate slot")
expect(reason, "InvalidGroupSize", "single-player party invalid")

local partyAtTen = makeMatch("forming-b", 100, {10, 11, 12, 13, 14, 15, 16, 17, 18, 19}, {})
ok, reason = Policy.CanAppendUnit(partyAtTen, makeParty("party-d", 1, {21, 22}, 105))
expect(ok, false, "party cannot consume reserved threat candidate slot")
expect(reason, "ThreatCandidateSlotReserved", "threat candidate slot remains reserved")

local partyAtEleven = makeMatch("forming-b2", 100, {10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20}, {})
local soloCanFillReservedSlot = makeSolo(23, 106)
ok, reason = Policy.CanAppendUnit(partyAtEleven, soloCanFillReservedSlot)
expect(ok, true, "solo can occupy reserved candidate slot")
expect(reason, nil, "solo candidate reason")

local tooLargeParty = makeParty("party-e", 1, {24, 25, 26}, 106)
local almostFull = makeMatch("forming-c", 100, {1, 2, 3, 4, 5, 6, 7, 8, 9, 10}, {1})
ok, reason = Policy.CanAppendUnit(almostFull, tooLargeParty)
expect(ok, false, "whole party deferred when it does not fit")
expect(reason, "WholeUnitDoesNotFit", "whole party fit reason")

local first = makeMatch("older", 100, {1}, {1})
local second = makeMatch("newer", 110, {2}, {2})
local chosen, chooseReason = Policy.SelectExistingFormingMatch({second, first}, makeSolo(3, 120))
expect(chosen, "older", "oldest compatible Forming match wins")
expect(chooseReason, nil, "selection reason")

local incompatible = makeMatch("other-map", 90, {4}, {4})
incompatible.MapId = "ForgottenValley"
chosen, chooseReason = Policy.SelectExistingFormingMatch({incompatible}, makeSolo(5, 120))
expect(chosen, nil, "incompatible map does not match")
expect(chooseReason, "NoCompatibleFormingMatch", "no compatible match reason")

local waiting = makeMatch("waiting", 100, {1}, {1})
local fillState, fillReason = Policy.EvaluateFill(waiting, 129, 1)
expect(fillState, "Waiting", "underfilled match waits before deadline")
expect(fillReason, nil, "waiting reason")

fillState, fillReason = Policy.EvaluateFill(waiting, 130, 1)
expect(fillState, "Invalid", "one participant cannot launch at fill expiry")
expect(fillReason, "MinimumPopulationNotMet", "minimum population failure reason")

local minimumValid = makeMatch("minimum-valid", 100, {1, 2}, {1, 2})
fillState, fillReason = Policy.EvaluateFill(minimumValid, 130, 1)
expect(fillState, "RoleAssignmentReady", "valid 1v1 can start at fill expiry")
expect(fillReason, nil, "valid fill reason")

local fullValid = makeMatch("full-valid", 100, {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12}, {1})
fillState, fillReason = Policy.EvaluateFill(fullValid, 101, 1)
expect(fillState, "RoleAssignmentReady", "full valid roster can launch early")
expect(fillReason, nil, "full roster reason")

local noSolo = makeMatch("no-solo", 100, {1, 2, 3}, {})
fillState, fillReason = Policy.EvaluateFill(noSolo, 130, 1)
expect(fillState, "Invalid", "party-only roster cannot launch")
expect(fillReason, "NoEligibleThreatCandidate", "party-only reason")

fillState, fillReason = Policy.EvaluateFill(minimumValid, 130, 2)
expect(fillState, "Stale", "stale queue generation cannot launch")
expect(fillReason, "QueueGenerationMismatch", "stale queue reason")


local ordered, orderReason = Policy.SortQueueUnits({
	makeSolo(30, 120),
	makeSolo(31, 110),
	makeSolo(32, 110),
})
expect(ordered[1].UserIds[1], 31, "oldest queue unit wins tie ordering")
expect(ordered[2].UserIds[1], 32, "stable unit id breaks equal-age tie")
expect(ordered[3].UserIds[1], 30, "newer queue unit sorts last")
expect(orderReason, nil, "queue ordering reason")

print(string.format("MatchmakingPolicy tests passed: %d", passed))
