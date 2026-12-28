--!strict
-- RUINED SEASON | Party / solo continuity policy for verified requeue.
-- OD-070 makes role eligibility independent from party identity; complete original
-- membership and per-user verified return remain mandatory.

local Policy = {
	Version = "RS_PARTY_CONTINUITY_V2",
	Deterministic = true,
}

local function isPositiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value and value > 0
		and value ~= math.huge and value ~= -math.huge and value % 1 == 0
end

local function sortedUniqueIds(values: any): {number}?
	if typeof(values) ~= "table" then return nil end
	local keys = {}
	for key in pairs(values) do
		if not isPositiveInteger(key) then return nil end
		table.insert(keys, key)
	end
	table.sort(keys)
	if #keys ~= #values then return nil end
	for index, key in ipairs(keys) do if key ~= index then return nil end end
	local ids, seen = {}, {}
	for _, key in ipairs(keys) do
		local userId = values[key]
		if not isPositiveInteger(userId) or seen[userId] then return nil end
		seen[userId] = true
		table.insert(ids, userId)
	end
	table.sort(ids)
	return ids
end

local function sameIds(left: {number}, right: {number}): boolean
	if #left ~= #right then return false end
	for index, userId in ipairs(left) do if right[index] ~= userId then return false end end
	return true
end

function Policy.ValidateRequeue(player: any, result: any, partySnapshot: any, aggregate: any, memberIds: {number}): (boolean, string?)
	if player == nil or not isPositiveInteger(player.UserId) or typeof(result) ~= "table"
		or typeof(aggregate) ~= "table" then
		return false, "InvalidPartyContinuityContext"
	end
	local requestedIds = sortedUniqueIds(memberIds)
	if requestedIds == nil or #requestedIds < 1 or #requestedIds > 3 then
		return false, "InvalidRequeueMemberSet"
	end
	local groups = result.PartyGroups
	if typeof(groups) ~= "table" then return false, "MatchPartyGroupsMissing" end

	local expectedGroupId
	local expectedKind
	if partySnapshot == nil then
		if #requestedIds ~= 1 or requestedIds[1] ~= player.UserId then
			return false, "SoloRequeueMemberMismatch"
		end
		expectedGroupId = "SOLO_" .. tostring(player.UserId)
		expectedKind = "Solo"
	else
		if typeof(partySnapshot) ~= "table" or typeof(partySnapshot.PartyId) ~= "string"
			or partySnapshot.PartyId == "" or partySnapshot.LeaderUserId ~= player.UserId
			or not isPositiveInteger(partySnapshot.Generation) then
			return false, "InvalidCurrentPartySnapshot"
		end
		if typeof(partySnapshot.Members) ~= "table" then return false, "InvalidCurrentPartyMembers" end
		local currentIds = {}
		for _, member in ipairs(partySnapshot.Members) do
			if typeof(member) ~= "table" or not isPositiveInteger(member.UserId) then
				return false, "InvalidCurrentPartyMember"
			end
			table.insert(currentIds, member.UserId)
		end
		table.sort(currentIds)
		if #currentIds < 2 or #currentIds > 3 or not sameIds(currentIds, requestedIds) then
			return false, "CurrentPartyMembershipChanged"
		end
		expectedGroupId = partySnapshot.PartyId
		expectedKind = "Party"
	end

	local matched = nil
	for _, group in ipairs(groups) do
		if typeof(group) == "table" and group.GroupId == expectedGroupId then
			if matched ~= nil then return false, "DuplicateMatchPartyGroup" end
			matched = group
		end
	end
	if matched == nil or matched.GroupKind ~= expectedKind then return false, "MatchPartyIdentityMismatch" end
	local recordedIds = sortedUniqueIds(matched.MemberUserIds)
	if recordedIds == nil or not sameIds(recordedIds, requestedIds) then
		return false, "MatchPartyMembershipMismatch"
	end
	if expectedKind == "Party" then
		if matched.PartyId ~= partySnapshot.PartyId
			or matched.PartyGeneration ~= partySnapshot.Generation
			or matched.LeaderUserId ~= partySnapshot.LeaderUserId
			or matched.LobbyId ~= partySnapshot.LobbyId then
			return false, "MatchPartyGenerationOrLeaderMismatch"
		end
	else
		if matched.LeaderUserId ~= player.UserId then return false, "SoloLeaderMismatch" end
	end

	local participants = {}
	for _, participant in ipairs(result.Participants or {}) do
		if typeof(participant) == "table" and isPositiveInteger(participant.UserId) then
			participants[participant.UserId] = participant
		end
	end
	for _, userId in ipairs(requestedIds) do
		local participant = participants[userId]
		if participant == nil then return false, "PartyRosterDoesNotMatchResult" end
		-- OD-070: party identity is an atomic continuity boundary, not a
		-- role restriction. A returning party may include the prior Threat
		-- Controller; all members must still match the same result group and
		-- have completed their verified individual return.
		if participant.Role ~= "Threat" and participant.Role ~= "Survivor" then
			return false, "InvalidPartyContinuityRole"
		end
		local returnEntry = aggregate.ReturnLedger and aggregate.ReturnLedger[tostring(userId)]
		if returnEntry == nil or returnEntry.State ~= "Completed" then
			return false, "PartyReturnNotComplete"
		end
	end
	return true, nil
end

return table.freeze(Policy)
