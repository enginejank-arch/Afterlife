--!strict
-- RUINED SEASON | MatchmakingQueueAdmissionService
-- Bridges source-server party/solo group state to the durable global queue.
-- It does not select roles, split parties, create matches, or dispatch transfers.

local Admission = {}
Admission.__index = Admission

local function isInteger(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge and value % 1 == 0
end

local function containsUser(group: any, userId: number): boolean
	if typeof(group) ~= "table" or typeof(group.Members) ~= "table" then return false end
	for _, member in ipairs(group.Members) do
		if member.UserId == userId then return true end
	end
	return false
end

local function sameMembers(a: any, b: any): boolean
	if typeof(a) ~= "table" or typeof(b) ~= "table" or #a ~= #b then return false end
	for index, member in ipairs(a) do
		local other = b[index]
		if other == nil or member.UserId ~= other.UserId
			or member.JoinOrder ~= other.JoinOrder or member.JoinedAt ~= other.JoinedAt then
			return false
		end
	end
	return true
end

function Admission.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.LobbyService ~= nil, "LobbyServiceRequired")
	assert(dependencies.PartyService ~= nil, "PartyServiceRequired")
	assert(dependencies.Repository ~= nil, "QueueRepositoryRequired")

	local self = setmetatable({}, Admission)
	self._players = dependencies.Players
	self._lobbies = dependencies.LobbyService
	self._parties = dependencies.PartyService
	self._repository = dependencies.Repository
	self._destroyed = false
	return self
end

function Admission:_isConnected(player: any): boolean
	if typeof(player) ~= "table" and typeof(player) ~= "Instance" then return false end
	if not isInteger(player.UserId) or player.UserId <= 0 then return false end
	return self._players:GetPlayerByUserId(player.UserId) == player
end

function Admission:_findQueuedTicket(player: any)
	local lobbyId = self._lobbies:GetPlayerLobbyId(player)
	if lobbyId == nil then return nil, "NotInLobby" end
	local groups, reason = self._parties:GetQueuedGroups(lobbyId)
	if groups == nil then return nil, reason or "QueueUnavailable" end
	for _, group in ipairs(groups) do
		if containsUser(group, player.UserId) then return group, nil end
	end
	return nil, nil
end

function Admission:_durableStatus(ticket: any)
	local state, reason = self._repository:Read()
	if state == nil then return nil, reason or "Pending" end

	for _, group in ipairs(state.Groups or {}) do
		if group.GroupId == ticket.GroupId then
			if group.GroupGeneration == ticket.GroupGeneration
				and group.GroupRevision == ticket.GroupRevision
				and group.LobbyRevision == ticket.LobbyRevision
				and group.MapId == ticket.MapId
				and sameMembers(group.Members, ticket.Members) then
				return "Queued", nil
			end
			return "Conflict", nil
		end
	end

	for _, reservation in pairs(state.Reservations or {}) do
		if reservation.State == "Reserving" or reservation.State == "Committed" then
			for _, group in ipairs(reservation.SelectedGroups or {}) do
				if group.GroupId == ticket.GroupId then return "Reserved", nil end
			end
		end
	end
	return "Missing", nil
end

function Admission:Enqueue(player: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if not self:_isConnected(player) then return false, nil, "InvalidPlayer" end

	local ticket, findReason = self:_findQueuedTicket(player)
	if findReason ~= nil then return false, nil, findReason end
	if ticket == nil then
		local queued, createdTicket, queueReason = self._parties:QueueGroup(player)
		if not queued then
			if queueReason ~= "AlreadyQueued" then return false, nil, queueReason end
			ticket, findReason = self:_findQueuedTicket(player)
			if ticket == nil then return false, nil, findReason or queueReason end
		else
			ticket = createdTicket
		end
	end
	if typeof(ticket) ~= "table" or typeof(ticket.GroupId) ~= "string" then
		return false, nil, "InvalidQueueGroup"
	end

	local persisted, _, persistReason = self._repository:EnqueueGroup(ticket)
	if persisted then return true, ticket, nil end
	if persistReason == "Pending" then
		-- UpdateAsync may have committed despite an unknown result. Keep the
		-- same source ticket and let a retry replay the identical identity.
		return true, ticket, "QueuePersistencePending"
	end

	local status, readReason = self:_durableStatus(ticket)
	if status == "Queued" then return true, ticket, nil end
	if status == "Reserved" then return true, ticket, "QueueAlreadyReserved" end
	if status == nil then return true, ticket, "QueuePersistencePending" end
	if status == "Conflict" then return false, nil, "QueueConflict" end

	-- The durable store authoritatively confirms this ticket is absent.
	-- Only then undo the source-server queued state.
	local rolledBack, _, rollbackReason = self._parties:UnqueueGroup(player)
	if not rolledBack and rollbackReason ~= "NotQueued" then
		return true, ticket, "QueuePersistencePending"
	end
	return false, nil, "QueueCapacityReached"
end

function Admission:Cancel(player: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if not self:_isConnected(player) then return false, nil, "InvalidPlayer" end

	local ticket, findReason = self:_findQueuedTicket(player)
	if findReason ~= nil then return false, nil, findReason end
	if ticket == nil then return false, nil, "NotQueued" end

	if ticket.GroupKind == "Party" then
		local party, partyReason = self._parties:GetPartySnapshot(player)
		if party == nil then return false, nil, partyReason or "PartyNotFound" end
		if party.LeaderUserId ~= player.UserId then return false, nil, "PartyNotLeader" end
	end

	local removed, removeReason = self._repository:RemoveQueuedGroup(ticket.GroupId, ticket.LobbyRevision)
	if removed then
		local unqueued, snapshot, unqueueReason = self._parties:UnqueueGroup(player)
		if unqueued or unqueueReason == "NotQueued" then
			return true, snapshot or { GroupId = ticket.GroupId, Queued = false }, nil
		end
		-- Durable cancellation is complete; source cleanup can be retried.
		return true, { GroupId = ticket.GroupId, Queued = false }, "QueuePersistencePending"
	end
	if removeReason == "Pending" then
		return true, ticket, "QueuePersistencePending"
	end

	local status, readReason = self:_durableStatus(ticket)
	if status == "Reserved" then return false, nil, "QueueAlreadyReserved" end
	if status == "Queued" then return false, nil, "QueueCancelPending" end
	if status == "Conflict" then return false, nil, "QueueConflict" end
	if status == nil then return true, ticket, "QueuePersistencePending" end

	local unqueued, snapshot, unqueueReason = self._parties:UnqueueGroup(player)
	if unqueued or unqueueReason == "NotQueued" then
		return true, snapshot or { GroupId = ticket.GroupId, Queued = false }, nil
	end
	return true, ticket, "QueuePersistencePending"
end

function Admission:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	return true
end

return Admission
