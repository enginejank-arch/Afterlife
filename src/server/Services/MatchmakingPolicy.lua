--!strict
-- AFTERLIFE | MatchmakingPolicy
-- Pure, deterministic policy for OD-065 through OD-069.
-- This module does not reserve cross-server state or assign roles. The caller
-- must commit roster reservations atomically and then ask RoleService to assign.

local Policy = {}

Policy.MinimumMatchPlayers = 2
Policy.MaximumMatchPlayers = 12
Policy.MaximumPartySize = 3
Policy.FillWindowSeconds = 30

local FORBIDDEN_ROLE_FIELDS = table.freeze({
	Role = true,
	RequestedRole = true,
	RolePreference = true,
	RoleTicket = true,
	ThreatTicket = true,
	RoleOptIn = true,
	RoleOptOut = true,
})

local function isInteger(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
		and value % 1 == 0
end

local function isFiniteNumber(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
end

local function containsRoleChoice(value: any): boolean
	if typeof(value) ~= "table" then return false end
	for key in pairs(value) do
		if FORBIDDEN_ROLE_FIELDS[key] then return true end
	end
	return false
end

local function validateUserIds(userIds: any, minimum: number, maximum: number)
	if typeof(userIds) ~= "table" then return false, nil, "InvalidUserIds" end
	local count = #userIds
	if count < minimum or count > maximum then return false, nil, "InvalidGroupSize" end
	local seen = {}
	for index, userId in ipairs(userIds) do
		if not isInteger(userId) or userId <= 0 or seen[userId] then
			return false, nil, "InvalidUserIds"
		end
		seen[userId] = true
		if index > maximum then return false, nil, "InvalidGroupSize" end
	end
	for key in pairs(userIds) do
		if not isInteger(key) or key < 1 or key > count then
			return false, nil, "InvalidUserIds"
		end
	end
	return true, seen, nil
end

function Policy.ValidateQueueUnit(unit: any)
	if typeof(unit) ~= "table" then return false, "InvalidQueueUnit" end
	if containsRoleChoice(unit) then return false, "PlayerRoleChoiceProhibited" end
	if typeof(unit.UnitId) ~= "string" or unit.UnitId == "" then
		return false, "InvalidUnitId"
	end
	if not isInteger(unit.Generation) or unit.Generation < 1 then
		return false, "InvalidQueueGeneration"
	end
	if not isFiniteNumber(unit.EnqueuedAt) or unit.EnqueuedAt < 0 then
		return false, "InvalidEnqueueTime"
	end

	local isParty = unit.PartyId ~= nil
	local minimumSize = if isParty then 2 else 1
	local maximumSize = if isParty then Policy.MaximumPartySize else 1
	local idsOk, _, idsReason = validateUserIds(unit.UserIds, minimumSize, maximumSize)
	if not idsOk then return false, idsReason end
	if isParty then
		if typeof(unit.PartyId) ~= "string" or unit.PartyId == ""
			or not isInteger(unit.PartyGeneration) or unit.PartyGeneration < 1 then
			return false, "InvalidPartyIdentity"
		end
	elseif unit.PartyGeneration ~= nil then
		return false, "UnexpectedPartyGeneration"
	end
	if unit.QueueKey ~= nil and (typeof(unit.QueueKey) ~= "string" or unit.QueueKey == "") then
		return false, "InvalidQueueKey"
	end
	if unit.MapId ~= nil and (typeof(unit.MapId) ~= "string" or unit.MapId == "") then
		return false, "InvalidMapId"
	end
	return true, nil
end

function Policy.ValidateFormingMatch(match: any)
	if typeof(match) ~= "table" or match.State ~= "Forming" then
		return false, "MatchNotForming"
	end
	if typeof(match.MatchId) ~= "string" or match.MatchId == "" then
		return false, "InvalidMatchId"
	end
	if not isInteger(match.QueueGeneration) or match.QueueGeneration < 1 then
		return false, "InvalidQueueGeneration"
	end
	if not isFiniteNumber(match.CreatedAt) or match.CreatedAt < 0 then
		return false, "InvalidCreatedAt"
	end
	local idsOk, rosterSet, idsReason = validateUserIds(match.RosterUserIds, 0, Policy.MaximumMatchPlayers)
	if not idsOk then return false, idsReason end
	local eligible = match.ThreatEligibleUserIds or {}
	local eligibleOk, eligibleSet, eligibleReason = validateUserIds(eligible, 0, Policy.MaximumMatchPlayers)
	if not eligibleOk then return false, eligibleReason end
	for userId in pairs(eligibleSet) do
		if not rosterSet[userId] then return false, "ThreatCandidateNotInRoster" end
	end
	if match.ThreatUserId ~= nil then
		return false, "RolesAlreadyAssigned"
	end
	if match.BackfillOpen == true then
		return false, "ActiveBackfillNotFormingQueue"
	end
	return true, nil
end

local function isCompatible(match: any, unit: any): boolean
	if match.QueueKey ~= unit.QueueKey then return false end
	if match.MapId ~= nil and unit.MapId ~= nil and match.MapId ~= unit.MapId then
		return false
	end
	return true
end

function Policy.CanAppendUnit(match: any, unit: any)
	local matchOk, matchReason = Policy.ValidateFormingMatch(match)
	if not matchOk then return false, matchReason end
	local unitOk, unitReason = Policy.ValidateQueueUnit(unit)
	if not unitOk then return false, unitReason end
	if not isCompatible(match, unit) then return false, "IncompatibleQueue" end

	local rosterOk, rosterSet = validateUserIds(match.RosterUserIds, 0, Policy.MaximumMatchPlayers)
	if not rosterOk then return false, "InvalidRoster" end
	for _, userId in ipairs(unit.UserIds) do
		if rosterSet[userId] then return false, "UserAlreadyInMatch" end
	end

	local rosterCount = #match.RosterUserIds
	local existingEligible = match.ThreatEligibleUserIds or {}
	local nextCount = rosterCount + #unit.UserIds
	if nextCount > Policy.MaximumMatchPlayers then
		return false, "WholeUnitDoesNotFit"
	end

	-- Premade parties are Survivor-only. Until a solo participant is present,
	-- keep one match slot open so the frozen roster can contain a Threat candidate.
	local hasThreatCandidate = #existingEligible > 0 or unit.PartyId == nil
	if not hasThreatCandidate and nextCount >= Policy.MaximumMatchPlayers then
		return false, "ThreatCandidateSlotReserved"
	end
	return true, nil
end

function Policy.SelectExistingFormingMatch(matches: {any}, unit: any)
	local unitOk, unitReason = Policy.ValidateQueueUnit(unit)
	if not unitOk then return nil, unitReason end
	if typeof(matches) ~= "table" then return nil, "InvalidMatchCollection" end

	local candidates = {}
	for _, match in ipairs(matches) do
		local canAppend = Policy.CanAppendUnit(match, unit)
		if canAppend then table.insert(candidates, match) end
	end
	table.sort(candidates, function(a, b)
		if a.CreatedAt == b.CreatedAt then return a.MatchId < b.MatchId end
		return a.CreatedAt < b.CreatedAt
	end)
	if #candidates == 0 then return nil, "NoCompatibleFormingMatch" end
	return candidates[1].MatchId, nil
end

function Policy.EvaluateFill(match: any, now: number, expectedGeneration: number)
	local matchOk, matchReason = Policy.ValidateFormingMatch(match)
	if not matchOk then return "Invalid", matchReason end
	if not isFiniteNumber(now) or now < match.CreatedAt then
		return "Invalid", "InvalidServerTime"
	end
	if expectedGeneration ~= match.QueueGeneration then
		return "Stale", "QueueGenerationMismatch"
	end

	local count = #match.RosterUserIds
	local eligibleUserIds = match.ThreatEligibleUserIds or {}
	local hasThreatCandidate = #eligibleUserIds > 0
	local elapsed = now - match.CreatedAt
	local deadlineReached = elapsed >= Policy.FillWindowSeconds
	if count == Policy.MaximumMatchPlayers and hasThreatCandidate then
		return "RoleAssignmentReady", nil
	end
	if deadlineReached and count >= Policy.MinimumMatchPlayers and hasThreatCandidate then
		return "RoleAssignmentReady", nil
	end
	if deadlineReached then
		return "Invalid", if not hasThreatCandidate then "NoEligibleThreatCandidate" else "MinimumPopulationNotMet"
	end
	return "Waiting", nil
end

function Policy.SortQueueUnits(units: {any})
	if typeof(units) ~= "table" then return nil, "InvalidQueueUnits" end
	local ordered = {}
	for _, unit in ipairs(units) do
		local valid, reason = Policy.ValidateQueueUnit(unit)
		if not valid then return nil, reason end
		table.insert(ordered, unit)
	end
	table.sort(ordered, function(a, b)
		if a.EnqueuedAt == b.EnqueuedAt then return a.UnitId < b.UnitId end
		return a.EnqueuedAt < b.EnqueuedAt
	end)
	return ordered, nil
end

function Policy.GetQueueAge(unit: any, now: number)
	local valid, reason = Policy.ValidateQueueUnit(unit)
	if not valid then return nil, reason end
	if not isFiniteNumber(now) or now < unit.EnqueuedAt then return nil, "InvalidServerTime" end
	return now - unit.EnqueuedAt, nil
end

return table.freeze(Policy)
