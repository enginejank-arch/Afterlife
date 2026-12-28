--!strict
-- AFTERLIFE | MatchmakingQueueService
-- Cross-server worker for the durable OD-065/066/067 queue ledger.
-- DataStore-backed QueueRepository is authoritative; MessagingService is wake-up
-- transport only. Each source server locks and teleports only its own whole groups.

local QueueService = {}
QueueService.__index = QueueService

local TOPICS = table.freeze({
	Lock = "RS_Queue_Lock_v2",
	LockFailure = "RS_Queue_LockFailure_v2",
	Unlock = "RS_Queue_Unlock_v2",
	Dispatch = "RS_Queue_Dispatch_v2",
})

local WORKER_LEASE_SECONDS = 30
local WORKER_POLL_SECONDS = 2
local DISPATCH_LEASE_SECONDS = 30
local RECONCILE_INTERVAL_SECONDS = 10

local function validId(value: any): boolean
	return typeof(value) == "string" and #value > 0 and #value <= 96
		and string.match(value, "^[%w_%-]+$") ~= nil
end

local function membersContain(members: any, userId: number): boolean
	for _, member in ipairs(members or {}) do
		if member.UserId == userId then return true end
	end
	return false
end

local function cloneRoster(groups: {any}): {any}
	local roster = {}
	for _, group in ipairs(groups) do
		for _, member in ipairs(group.Members or {}) do
			table.insert(roster, {
				UserId = member.UserId,
				GroupId = group.GroupId,
				GroupKind = group.GroupKind,
				GroupGeneration = group.GroupGeneration,
				RoleEligibility = group.RoleEligibility,
				JoinOrder = member.JoinOrder,
				JoinedAt = member.JoinedAt,
			})
		end
	end
	table.sort(roster, function(a, b)
		if a.JoinOrder == b.JoinOrder then return a.UserId < b.UserId end
		return a.JoinOrder < b.JoinOrder
	end)
	return roster
end

function QueueService.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	for _, pair in ipairs({
		{ "QueueRepository", "QueueRepositoryRequired" },
		{ "PartyService", "PartyServiceRequired" },
		{ "LobbyService", "LobbyServiceRequired" },
		{ "MatchmakingPolicy", "MatchmakingPolicyRequired" },
		{ "MatchBackend", "MatchBackendRequired" },
		{ "MatchCoordinator", "MatchCoordinatorRequired" },
		{ "MessagingService", "MessagingServiceRequired" },
		{ "HttpService", "HttpServiceRequired" },
		{ "MapCatalog", "MapCatalogRequired" },
		{ "Config", "ConfigRequired" },
	}) do
		assert(dependencies[pair[1]] ~= nil, pair[2])
	end
	local jobId = dependencies.JobId or game.JobId
	if typeof(jobId) ~= "string" or jobId == "" then
		jobId = "STUDIO_" .. dependencies.HttpService:GenerateGUID(false)
	end
	local self = setmetatable({}, QueueService)
	self._queueRepository = dependencies.QueueRepository
	self._partyService = dependencies.PartyService
	self._lobbyService = dependencies.LobbyService
	self._policy = dependencies.MatchmakingPolicy
	self._matchBackend = dependencies.MatchBackend
	self._matchCoordinator = dependencies.MatchCoordinator
	self._messaging = dependencies.MessagingService
	self._http = dependencies.HttpService
	self._mapCatalog = dependencies.MapCatalog
	self._config = dependencies.Config
	self._jobId = jobId
	self._placeId = dependencies.PlaceId or game.PlaceId
	self._clock = dependencies.Clock or os.time
	self._wait = dependencies.Wait or task.wait
	self._spawn = dependencies.Spawn or task.spawn
	self._logger = dependencies.Logger
	self._subscriptions = {}
	self._started = false
	self._destroyed = false
	self._fence = nil
	self._lastReconcileAt = 0
	return self
end

function QueueService:_log(eventName: string, detail: any?)
	if typeof(self._logger) == "function" then
		task.defer(function() pcall(self._logger, "MatchmakingQueueService", eventName, detail) end)
	end
end

function QueueService:_newId(): string
	return self._http:GenerateGUID(false)
end

function QueueService:_publish(topic: string, payload: any): boolean
	local ok, reason = pcall(function() self._messaging:PublishAsync(topic, payload) end)
	if not ok then self:_log("MessagePublishFailed", { Topic = topic, Reason = tostring(reason) }) end
	return ok
end

function QueueService:_subscribe(topic: string): boolean
	local ok, subscription = pcall(function()
		return self._messaging:SubscribeAsync(topic, function(message)
			self._spawn(function()
				local handled, reason = pcall(function() self:_handleMessage(topic, message.Data) end)
				if not handled then self:_log("MessageHandlerFailed", { Topic = topic, Reason = tostring(reason) }) end
			end)
		end)
	end)
	if not ok or subscription == nil then
		self:_log("MessageSubscribeFailed", { Topic = topic, Reason = tostring(subscription) })
		return false
	end
	table.insert(self._subscriptions, subscription)
	return true
end

function QueueService:Start()
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._started then return false, "AlreadyStarted" end
	for _, topic in pairs(TOPICS) do
		if not self:_subscribe(topic) then
			for _, subscription in ipairs(self._subscriptions) do pcall(function() subscription:Disconnect() end) end
			table.clear(self._subscriptions)
			return false, "MessagingUnavailable"
		end
	end
	self._started = true
	self._spawn(function()
		while self._started and not self._destroyed do
			local ok, reason = pcall(function() self:RunWorkerOnce() end)
			if not ok then self:_log("WorkerIterationFailed", tostring(reason)) end
			self._wait(WORKER_POLL_SECONDS)
		end
	end)
	return true, nil
end

function QueueService:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	self._started = false
	for _, subscription in ipairs(self._subscriptions) do
		pcall(function() subscription:Disconnect() end)
	end
	table.clear(self._subscriptions)
	self._fence = nil
	return true
end

function QueueService:QueueGroup(player: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	local queued, ticket, queueReason = self._partyService:QueueGroup(player)
	if not queued or typeof(ticket) ~= "table" then return false, nil, queueReason or "QueueRejected" end
	local enqueued, saved, enqueueReason = self._queueRepository:EnqueueGroup(ticket)
	if not enqueued then
		local rolledBack, _, rollbackReason = self._partyService:UnqueueGroup(player)
		if not rolledBack then self:_log("QueueRollbackFailed", tostring(rollbackReason)) end
		return false, nil, enqueueReason or "QueuePersistencePending"
	end
	return true, saved, nil
end

function QueueService:UnqueueGroup(player: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	local lobbyId = self._lobbyService:GetPlayerLobbyId(player)
	if lobbyId == nil then return false, nil, "NotInLobby" end
	local groups, groupReason = self._partyService:GetQueuedGroups(lobbyId)
	if typeof(groups) ~= "table" then return false, nil, groupReason or "QueueReadPending" end
	local selected = nil
	for _, group in ipairs(groups) do
		if membersContain(group.Members, player.UserId) then selected = group break end
	end
	if selected == nil then return false, nil, "NotQueued" end
	-- Remove the durable ticket first. If this CAS fails, PartyService remains
	-- queued and the client can retry without creating split-brain state.
	local removed, removeReason = self._queueRepository:RemoveQueuedGroup(selected.GroupId, selected.LobbyRevision)
	if not removed then return false, nil, removeReason or "QueuePersistencePending" end
	local unqueued, result, unqueueReason = self._partyService:UnqueueGroup(player)
	if not unqueued then
		-- Restore the original immutable ticket only if the source group is still
		-- queued. Active reservations reject this enqueue automatically.
		local restored, _, restoreReason = self._queueRepository:EnqueueGroup(selected)
		if not restored then self:_log("UnqueueRestoreFailed", tostring(restoreReason)) end
		return false, nil, unqueueReason or "UnqueueRejected"
	end
	return true, result, nil
end

function QueueService:_handleMessage(topic: string, data: any)
	if typeof(data) ~= "table" then return end
	if topic == TOPICS.Lock then
		if data.LockRequest ~= nil then self:_handleLockRequest(data) end
	elseif topic == TOPICS.LockFailure then
		self:_handleLockFailure(data)
	elseif topic == TOPICS.Unlock then
		if data.Unlock ~= nil then self:_handleUnlock(data) end
	elseif topic == TOPICS.Dispatch then
		if data.OutboxId ~= nil then self:_handleDispatch(data) end
	end
end

function QueueService:_handleLockRequest(message: any)
	local request = message.LockRequest
	if typeof(request) ~= "table"
		or request.SourceJobId ~= self._jobId or request.SourcePlaceId ~= self._placeId then return false end
	if typeof(message.WorkerId) ~= "string" or typeof(message.Fence) ~= "number" then return false end
	local locked, lock, reason = self._partyService:LockQueueGroup(
		request.GroupId, request.ReservationId, request.LobbyRevision,
		request.GroupRevision, request.GroupGeneration
	)
	if not locked or typeof(lock) ~= "table" then
		self:_publish(TOPICS.LockFailure, {
			WorkerId = message.WorkerId, Fence = message.Fence,
			ReservationId = request.ReservationId, GroupId = request.GroupId,
			SourceJobId = self._jobId, Reason = reason or "GroupLockFailed",
		})
		return false
	end
	lock.SourcePlaceId = self._placeId
	local acknowledged, ackReason = self._queueRepository:AcknowledgeGroupLock(
		message.WorkerId, message.Fence, request.ReservationId, request.GroupId, lock
	)
	if not acknowledged then self:_log("GroupLockAcknowledgementDeferred", tostring(ackReason)) end
	return acknowledged
end

function QueueService:_handleLockFailure(message: any)
	if message.WorkerId ~= self._jobId or message.Fence ~= self._fence
		or not validId(message.ReservationId) then return false end
	local aborted, _, reason = self._queueRepository:AbortReservation(
		self._jobId, self._fence, message.ReservationId, tostring(message.Reason or "GroupLockFailed")
	)
	if not aborted then self:_log("ReservationAbortDeferred", tostring(reason)) end
	return aborted
end

function QueueService:_handleUnlock(message: any)
	local item = message.Unlock
	if typeof(item) ~= "table" or item.SourceJobId ~= self._jobId
		or (item.SourcePlaceId ~= nil and item.SourcePlaceId ~= self._placeId) then return false end
	local released, result, reason = self._partyService:ReleaseQueueGroup(
		item.GroupId, item.ReservationId, item.StartToken or "",
		item.ExpectedLobbyRevision, item.ExpectedGroupRevision, item.GroupGeneration
	)
	if not released or typeof(result) ~= "table" then
		self:_log("PartyGroupUnlockDeferred", tostring(reason))
		return false
	end
	local acknowledged, ackReason = self._queueRepository:AcknowledgeUnlock(
		self._jobId, item.UnlockId, item.StartToken or "",
		result.UnlockedLobbyRevision, result.UnlockedGroupRevision,
		result.UnlockedGroupGeneration, result.ShouldRequeue == true
	)
	if not acknowledged then self:_log("UnlockAcknowledgementDeferred", tostring(ackReason)) end
	return acknowledged
end

function QueueService:_handleDispatch(message: any)
	if not validId(message.WorkerId) or typeof(message.Fence) ~= "number"
		or not validId(message.OutboxId) or not validId(message.AttemptId) then return false end
	local claimed, item = self._queueRepository:ClaimDispatch(
		message.WorkerId, message.Fence, message.OutboxId, message.AttemptId, DISPATCH_LEASE_SECONDS
	)
	if not claimed or item == nil then return false end
	if item.SourceJobId ~= self._jobId or item.SourcePlaceId ~= self._placeId then return false end
	local launched, transferId = self._matchCoordinator:BeginCompositeTransfer(item.MatchId, item)
	if not launched then
		self:_log("CompositeGroupDispatchDeferred", { MatchId = item.MatchId, GroupId = item.GroupId, Reason = tostring(transferId) })
		return false
	end
	if not validId(transferId) then
		self:_log("CompositeTransferIdMissing", { MatchId = item.MatchId, GroupId = item.GroupId })
		return false
	end
	local acknowledged, ackReason = self._queueRepository:AcknowledgeDispatch(
		self._jobId, item.OutboxId, message.AttemptId, transferId
	)
	if not acknowledged then self:_log("DispatchAcknowledgementDeferred", tostring(ackReason)) end
	return acknowledged
end

function QueueService:_allocateQueuedGroups()
	local queued, reason = self._queueRepository:GetQueuedGroups()
	if typeof(queued) ~= "table" then
		if reason ~= nil then self:_log("QueueReadFailed", tostring(reason)) end
		return
	end
	for _, mapId in ipairs(self._mapCatalog.GetIds()) do
		local ok, plan, planReason = self._policy.BuildRoster(
			queued, mapId, self._clock(), self._config
		)
		if not ok then
			self:_log("AllocationPolicyRejected", tostring(planReason))
			continue
		end
		if plan.Launch == true and #plan.SelectedGroups > 0 then
			local groupIds = {}
			for _, group in ipairs(plan.SelectedGroups) do table.insert(groupIds, group.GroupId) end
			local reservationId, matchId = self:_newId(), self:_newId()
			local begun, _, beginReason = self._queueRepository:BeginReservation(
				self._jobId, self._fence, {
					ReservationId = reservationId, MatchId = matchId,
					MapId = mapId, GroupIds = groupIds,
				}
			)
			if not begun and beginReason ~= "ReservationConflict" then
				self:_log("ReservationBeginDeferred", tostring(beginReason))
			end
		end
	end
end

function QueueService:_processPendingLockRequests()
	local requests, reason = self._queueRepository:GetPendingLockRequests(self._jobId, self._fence)
	if typeof(requests) ~= "table" then
		if reason ~= nil then self:_log("LockRequestReadFailed", tostring(reason)) end
		return
	end
	for _, request in ipairs(requests) do
		local message = { WorkerId = self._jobId, Fence = self._fence, LockRequest = request }
		if request.SourceJobId == self._jobId and request.SourcePlaceId == self._placeId then
			self:_handleLockRequest(message)
		else
			self:_publish(TOPICS.Lock, message)
		end
	end
end

function QueueService:_processReadyReservations()
	local state, readReason = self._queueRepository:Read()
	if state == nil then
		if readReason ~= nil then self:_log("ReservationReadFailed", tostring(readReason)) end
		return
	end
	for _, reservation in pairs(state.Reservations or {}) do
		if reservation.State ~= "Reserving" then continue end
		local groups, allLocked = {}, true
		for _, group in ipairs(reservation.SelectedGroups or {}) do
			local ack = reservation.LockAcks and reservation.LockAcks[group.GroupId]
			if ack == nil then allLocked = false break end
			table.insert(groups, {
				GroupId = group.GroupId, GroupKind = group.GroupKind,
				GroupGeneration = group.GroupGeneration, RoleEligibility = group.RoleEligibility,
				LobbyId = group.LobbyId, ExpectedLobbyRevision = ack.ExpectedLobbyRevision,
				LockedLobbyRevision = ack.LockedLobbyRevision,
				ExpectedGroupRevision = ack.ExpectedGroupRevision, LockedGroupRevision = ack.LockedGroupRevision,
				StartToken = ack.StartToken, SourcePlaceId = group.SourcePlaceId,
				SourceJobId = ack.SourceJobId, Members = ack.Members,
			})
		end
		if not allLocked or #groups ~= #(reservation.SelectedGroups or {}) then continue end
		local prepared, composite, prepareReason = self._matchBackend:PrepareCompositeMatch(
			reservation.MatchId, {
				ReservationId = reservation.ReservationId,
				MapId = reservation.MapId,
				MatchConfigVersion = self._config.MatchConfigVersion,
				Groups = groups,
			}
		)
		if not prepared or composite == nil then
			if prepareReason == "MapNotRuntimeReady" or prepareReason == "InvalidMapId"
				or prepareReason == "InvalidRoster" or prepareReason == "InvalidGroups"
				or prepareReason == "InvalidSourceGroup" or prepareReason == "InvalidGroupMembers"
				or prepareReason == "InvalidPartySize" or prepareReason == "InvalidSoloGroup" then
				self._queueRepository:AbortReservation(self._jobId, self._fence, reservation.ReservationId, prepareReason)
			else
				self:_log("CompositePrepareDeferred", tostring(prepareReason))
			end
			continue
		end
		local roster = cloneRoster(reservation.SelectedGroups)
		local committed, _, commitReason = self._queueRepository:CommitReservation(
			self._jobId, self._fence, reservation.ReservationId, roster
		)
		if not committed then
			local latest = self._queueRepository:Read()
			local current = latest and latest.Reservations and latest.Reservations[reservation.ReservationId]
			if current == nil or current.State ~= "Committed" then
				self:_log("CompositeReservationCommitDeferred", tostring(commitReason))
			end
		end
	end
end

function QueueService:_processPendingUnlocks()
	local unlocks, reason = self._queueRepository:GetPendingUnlocks()
	if typeof(unlocks) ~= "table" then
		if reason ~= nil then self:_log("UnlockReadFailed", tostring(reason)) end
		return
	end
	for _, item in ipairs(unlocks) do
		local message = { Unlock = item }
		if item.SourceJobId == self._jobId and (item.SourcePlaceId == nil or item.SourcePlaceId == self._placeId) then
			self:_handleUnlock(message)
		else
			self:_publish(TOPICS.Unlock, message)
		end
	end
end

function QueueService:_processPendingDispatches()
	local dispatches, reason = self._queueRepository:GetPendingDispatches(self._jobId, self._fence)
	if typeof(dispatches) ~= "table" then
		if reason ~= nil then self:_log("DispatchReadFailed", tostring(reason)) end
		return
	end
	for _, item in ipairs(dispatches) do
		local message = {
			WorkerId = self._jobId, Fence = self._fence,
			OutboxId = item.OutboxId, AttemptId = self:_newId(),
		}
		if item.SourceJobId == self._jobId and item.SourcePlaceId == self._placeId then
			self:_handleDispatch(message)
		else
			self:_publish(TOPICS.Dispatch, message)
		end
	end
end

function QueueService:_reconcileCommittedReservations()
	local now = self._clock()
	if now - self._lastReconcileAt < RECONCILE_INTERVAL_SECONDS then return end
	self._lastReconcileAt = now
	local state = self._queueRepository:Read()
	if state == nil then return end
	for reservationId, reservation in pairs(state.Reservations or {}) do
		if reservation.State == "Committed" or reservation.State == "Dispatched" then
			local status, summary, reason = self._matchBackend:ReconcileCompositeTransfer(reservation.MatchId)
			if status == "Completed" and summary ~= nil then
				local completed, completeReason = self._queueRepository:CompleteReservation(
					self._jobId, self._fence, reservationId, summary.RecordRevision
				)
				if not completed then self:_log("ReservationCompletionDeferred", tostring(completeReason)) end
			elseif status == "Invalid" then
				self:_log("CompositeTransferInvalid", { MatchId = reservation.MatchId, Reason = tostring(reason) })
			elseif status == "Pending" or status == "PartiallyArrived" then
				if reason ~= nil then self:_log("CompositeTransferReconcileDeferred", tostring(reason)) end
			end
		end
	end
end

function QueueService:RunWorkerOnce()
	if self._destroyed then return false, "ServiceUnavailable" end
	local acquired, lease, leaseReason = self._queueRepository:AcquireWorkerLease(
		self._jobId, WORKER_LEASE_SECONDS
	)
	if not acquired or typeof(lease) ~= "table" then
		self._fence = nil
		return false, leaseReason or "LeaseHeld"
	end
	self._fence = lease.Fence
	local renewed, renewReason = self._queueRepository:RenewWorkerLease(
		self._jobId, self._fence, WORKER_LEASE_SECONDS
	)
	if not renewed then
		self._fence = nil
		return false, renewReason or "WorkerFenceRejected"
	end
	self:_allocateQueuedGroups()
	self:_processPendingLockRequests()
	self:_processReadyReservations()
	self:_processPendingUnlocks()
	self:_processPendingDispatches()
	self:_reconcileCommittedReservations()
	return true, nil
end

return table.freeze(QueueService)
