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
	if dependencies.DispatchConsumerReady ~= nil then
		assert(typeof(dependencies.DispatchConsumerReady) == "function", "InvalidDispatchConsumerReadiness")
	end

	local self = setmetatable({}, Admission)
	self._players = dependencies.Players
	self._lobbies = dependencies.LobbyService
	self._parties = dependencies.PartyService
	self._repository = dependencies.Repository
	self._dispatchConsumerReady = dependencies.DispatchConsumerReady or function() return false, "MatchmakingDispatchUnavailable" end
	self._knownTickets = {}
	self._inFlight = {}
	self._pendingInvalidations = {}
	self._destroyed = false
	local partyChanged = self._parties.PartyChanged
	if partyChanged ~= nil and partyChanged.Event ~= nil then
		self._partyConnection = partyChanged.Event:Connect(function(changeType, lobbyId, lobbySnapshot, partySnapshot, groupId, queueStatus)
			self:_handlePartyChanged(changeType, lobbyId, partySnapshot, groupId, queueStatus)
		end)
	end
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

function Admission:_removeInvalidatedTicket(groupId: string, ticket: any)
	task.spawn(function()
		if self._destroyed then return end
		local removed, removeReason = self._repository:RemoveQueuedGroup(ticket.GroupId, ticket.LobbyRevision)
		if removed then
			self._knownTickets[groupId] = nil
			return
		end
		if removeReason == "Pending" then return end
		local durableStatus = self:_durableStatus(ticket)
		if durableStatus == "Missing" then
			self._knownTickets[groupId] = nil
		elseif durableStatus == "Queued" then
			local retried = self._repository:RemoveQueuedGroup(ticket.GroupId, ticket.LobbyRevision)
			if retried then self._knownTickets[groupId] = nil end
		end
	end)
end

function Admission:_handlePartyChanged(changeType: string, lobbyId: string, partySnapshot: any?, groupId: string?, queueStatus: string?)
	local resolvedGroupId = groupId or (if partySnapshot then partySnapshot.PartyId else nil)
	if resolvedGroupId == nil then return end
	local status = if partySnapshot then partySnapshot.QueueStatus else queueStatus
	-- A reserved/invalidated group is owned by the reservation unlock/recovery
	-- protocol. Only unreserved local invalidation removes the durable queue item.
	if status == "Queued" or status == "Reserved" or status == "Invalidated" then return end
	local ticket = self._knownTickets[resolvedGroupId]
	if ticket == nil then return end
	if self._inFlight[resolvedGroupId] then
		self._pendingInvalidations[resolvedGroupId] = ticket
		return
	end
	self:_removeInvalidatedTicket(resolvedGroupId, ticket)
end

function Admission:Enqueue(player: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if not self:_isConnected(player) then return false, nil, "InvalidPlayer" end
	local readyOk, dispatchReady, readinessReason = pcall(self._dispatchConsumerReady)
	if not readyOk or dispatchReady ~= true then
		return false, nil, tostring(readinessReason or dispatchReady or "MatchmakingDispatchUnavailable")
	end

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
	self._knownTickets[ticket.GroupId] = ticket
	self._inFlight[ticket.GroupId] = true

	local persisted, _, persistReason = self._repository:EnqueueGroup(ticket)
	self._inFlight[ticket.GroupId] = nil
	local invalidatedTicket = self._pendingInvalidations[ticket.GroupId]
	self._pendingInvalidations[ticket.GroupId] = nil
	if invalidatedTicket ~= nil then
		local removed, removeReason = self._repository:RemoveQueuedGroup(ticket.GroupId, ticket.LobbyRevision)
		if removed then
			self._knownTickets[ticket.GroupId] = nil
			return false, nil, "QueueInvalidated"
		end
		local status = self:_durableStatus(ticket)
		if status == "Reserved" then return true, ticket, "QueueAlreadyReserved" end
		if status == "Missing" then
			self._knownTickets[ticket.GroupId] = nil
			return false, nil, "QueueInvalidated"
		end
		if status == "Conflict" then return false, nil, "QueueConflict" end
		return true, ticket, "QueuePersistencePending"
	end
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
	self._knownTickets[ticket.GroupId] = nil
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
			self._knownTickets[ticket.GroupId] = nil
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
		self._knownTickets[ticket.GroupId] = nil
		return true, snapshot or { GroupId = ticket.GroupId, Queued = false }, nil
	end
	return true, ticket, "QueuePersistencePending"
end

function Admission:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	if self._partyConnection then self._partyConnection:Disconnect() end
	self._partyConnection = nil
	table.clear(self._knownTickets)
	table.clear(self._inFlight)
	table.clear(self._pendingInvalidations)
	return true
end

return Admission
