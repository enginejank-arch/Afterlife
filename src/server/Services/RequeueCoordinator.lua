--!strict
-- RUINED SEASON | RequeueCoordinator
-- Explicit player-initiated requeue after verified return. Party identity/continuity
-- is validated by an injected deterministic owner policy; no party is rebuilt or split.

local Coordinator = {}
Coordinator.__index = Coordinator

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function isPositiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value and value > 0
		and value ~= math.huge and value ~= -math.huge and value % 1 == 0
end

function Coordinator.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.Repository ~= nil, "MatchResultsRepositoryRequired")
	assert(dependencies.PartyService ~= nil, "PartyServiceRequired")
	assert(dependencies.QueueAdmissionService ~= nil, "QueueAdmissionServiceRequired")
	assert(dependencies.PartyContinuityPolicy ~= nil, "PartyContinuityPolicyRequired")
	assert(nonEmpty(dependencies.PartyContinuityPolicy.Version), "PartyContinuityPolicyVersionRequired")
	assert(dependencies.PartyContinuityPolicy.Deterministic == true, "PartyContinuityPolicyMustBeDeterministic")
	assert(typeof(dependencies.PartyContinuityPolicy.ValidateRequeue) == "function", "PartyRequeueValidatorRequired")
	local self = setmetatable({
		_players = dependencies.Players,
		_repository = dependencies.Repository,
		_parties = dependencies.PartyService,
		_queueAdmission = dependencies.QueueAdmissionService,
		_policy = dependencies.PartyContinuityPolicy,
		_destroyed = false,
	}, Coordinator)
	return self
end

function Coordinator:Requeue(player: any, matchId: string, resultId: string)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if player == nil or not isPositiveInteger(player.UserId)
		or self._players:GetPlayerByUserId(player.UserId) ~= player then
		return false, nil, "InvalidPlayer"
	end
	if not nonEmpty(matchId) or not nonEmpty(resultId) then return false, nil, "InvalidResultIdentity" end

	local readStatus, aggregate, readReason = self._repository:GetResult(matchId)
	if readStatus ~= "Found" or aggregate == nil then return false, nil, readReason or readStatus end
	if aggregate.Result == nil or aggregate.Result.MatchId ~= matchId or aggregate.Result.ResultId ~= resultId then
		return false, nil, "ResultIdentityMismatch"
	end

	local participantFound = false
	for _, participant in ipairs(aggregate.Result.Participants or {}) do
		if participant.UserId == player.UserId then participantFound = true break end
	end
	if not participantFound then return false, nil, "NotMatchParticipant" end

	local partySnapshot, partyReason = self._parties:GetPartySnapshot(player)
	local groupKind = "Solo"
	local memberIds = { player.UserId }
	if partySnapshot ~= nil then
		groupKind = "Party"
		if typeof(partySnapshot) ~= "table" or partySnapshot.LeaderUserId ~= player.UserId then
			return false, nil, "PartyNotLeader"
		end
		if typeof(partySnapshot.Members) ~= "table" or #partySnapshot.Members < 2 or #partySnapshot.Members > 3 then
			return false, nil, "PartySizeInvalid"
		end
		memberIds = {}
		for _, member in ipairs(partySnapshot.Members) do
			if not isPositiveInteger(member.UserId) then return false, nil, "InvalidPartyMember" end
			table.insert(memberIds, member.UserId)
		end
	elseif partyReason ~= nil and partyReason ~= "NotInParty" then
		return false, nil, partyReason
	end

	local participants = {}
	for _, participant in ipairs(aggregate.Result.Participants) do participants[participant.UserId] = participant end
	for _, userId in ipairs(memberIds) do
		if participants[userId] == nil then return false, nil, "PartyRosterDoesNotMatchResult" end
		local returnEntry = aggregate.ReturnLedger and aggregate.ReturnLedger[tostring(userId)]
		if returnEntry == nil or returnEntry.State ~= "Completed" then return false, nil, "PartyReturnNotComplete" end
	end

	local policyOk, approved, policyReason = pcall(
		self._policy.ValidateRequeue, player, aggregate.Result, partySnapshot, aggregate, table.clone(memberIds)
	)
	if not policyOk or approved ~= true then return false, nil, policyReason or "PartyContinuityNotApproved" end

	-- QueueAdmissionService delegates to PartyService's atomic whole-group ticket
	-- and durable queue repository. Repeated clicks replay the same ticket identity.
	local queued, ticket, queueReason = self._queueAdmission:Enqueue(player)
	if not queued then return false, nil, queueReason end
	return true, ticket, queueReason
end

function Coordinator:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	return true
end

return Coordinator
