--!strict
-- AFTERLIFE | MatchmakingQueueWorker
-- Single-writer orchestration for the durable population-first queue.
-- DataStore repository state is authoritative. Messaging is a wake-up/transport
-- mechanism only; every pending lock/unlock is replayed from durable state.

local Worker = {}
Worker.__index = Worker

local function isInteger(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge and value % 1 == 0
end

local function validId(value: any): boolean
	return typeof(value) == "string" and #value > 0 and #value <= 96
		and string.match(value, "^[%w_%-]+$") ~= nil
end

local function copyArray(source: any)
	local result = {}
	if typeof(source) == "table" then
		for _, value in ipairs(source) do table.insert(result, value) end
	end
	return result
end

local function getRoster(selectedGroups: {any})
	local roster = {}
	local seen = {}
	local hasControllerCandidate = false
	for _, group in ipairs(selectedGroups) do
		if group.RoleEligibility == "ControllerOrSurvivor" then hasControllerCandidate = true end
		for _, member in ipairs(group.Members or {}) do
			if seen[member.UserId] then return nil, false, "DuplicateRosterUser" end
			seen[member.UserId] = true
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
	return roster, hasControllerCandidate, nil
end

local function allLocksAcknowledged(reservation: any): boolean
	if typeof(reservation.SelectedGroups) ~= "table"
		or typeof(reservation.LockAcks) ~= "table" then return false end
	for _, group in ipairs(reservation.SelectedGroups) do
		if reservation.LockAcks[group.GroupId] == nil then return false end
	end
	return #reservation.SelectedGroups > 0
end

local function projectFormingMatches(state: any, mapCatalog: any)
	local matches = {}
	for _, reservation in pairs(state.Reservations or {}) do
		if reservation.State == "Forming" and mapCatalog.IsRuntimeReady(reservation.MapId) then
			table.insert(matches, {
				MatchId = reservation.MatchId,
				State = reservation.State,
				CreatedAt = reservation.CreatedAt,
				QueueGeneration = reservation.QueueGeneration,
				MapId = reservation.MapId,
				SelectedGroups = reservation.SelectedGroups,
				ThreatUserId = nil,
				BackfillOpen = false,
				ReservationId = reservation.ReservationId,
			})
		end
	end
	return matches
end

function Worker.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Repository ~= nil, "QueueRepositoryRequired")
	assert(dependencies.Policy ~= nil, "MatchmakingPolicyRequired")
	assert(dependencies.MapCatalog ~= nil, "MapCatalogRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")
	assert(dependencies.MessagingAdapter ~= nil, "MessagingAdapterRequired")
	assert(typeof(dependencies.Config) == "table", "ConfigRequired")

	local self = setmetatable({}, Worker)
	self._repository = dependencies.Repository
	self._policy = dependencies.Policy
	self._mapCatalog = dependencies.MapCatalog
	self._http = dependencies.HttpService
	self._messaging = dependencies.MessagingAdapter
	self._config = dependencies.Config
	self._clock = dependencies.Clock or os.time
	self._logger = dependencies.Logger
	self._workerId = dependencies.WorkerId or ("QW_" .. self._http:GenerateGUID(false))
	self._leaseSeconds = dependencies.LeaseSeconds or 30
	self._pollSeconds = dependencies.PollSeconds or 2
	self._publishCooldownSeconds = dependencies.PublishCooldownSeconds or 3
	self._maximumOperationsPerCycle = dependencies.MaximumOperationsPerCycle or 24
	self._lastPublished = {}
	self._lease = nil
	self._running = false
	self._destroyed = false
	self._loopThread = nil

	assert(validId(self._workerId), "InvalidWorkerId")
	assert(isInteger(self._leaseSeconds) and self._leaseSeconds >= 10, "InvalidWorkerLease")
	assert(typeof(self._pollSeconds) == "number" and self._pollSeconds > 0, "InvalidWorkerPoll")
	assert(typeof(self._publishCooldownSeconds) == "number" and self._publishCooldownSeconds >= 1, "InvalidPublishCooldown")
	assert(isInteger(self._maximumOperationsPerCycle) and self._maximumOperationsPerCycle >= 1, "InvalidCycleBound")
	assert(typeof(self._clock) == "function", "InvalidClock")
	return self
end

function Worker:_log(eventName: string, reason: any?)
	if typeof(self._logger) == "function" then
		task.defer(function() pcall(self._logger, eventName, reason) end)
	end
end

function Worker:_isAvailable(): boolean
	return not self._destroyed
end

function Worker:_ensureLease()
	local now = self._clock()
	if self._lease == nil then
		local acquired, lease, reason = self._repository:AcquireWorkerLease(self._workerId, self._leaseSeconds)
		if not acquired or typeof(lease) ~= "table" then return false, reason or "LeaseHeld" end
		self._lease = lease
		return true, nil
	end

	if self._lease.LeaseUntil - now <= math.floor(self._leaseSeconds / 2) then
		local renewed, reason = self._repository:RenewWorkerLease(
			self._workerId, self._lease.Fence, self._leaseSeconds
		)
		if not renewed then
			self._lease = nil
			return false, reason or "WorkerFenceRejected"
		end
		self._lease.LeaseUntil = now + self._leaseSeconds
	end
	return true, nil
end

function Worker:_publishOnce(key: string, now: number, callback: () -> (boolean, string?))
	local last = self._lastPublished[key]
	if last ~= nil and now - last < self._publishCooldownSeconds then return false end
	local ok, published, reason = pcall(callback)
	if ok and published then
		self._lastPublished[key] = now
		return true
	end
	self:_log("QueueMessagePublishPending", reason or "PublishFailed")
	return false
end

function Worker:_publishPendingUnlocks(now: number)
	local pending, reason = self._repository:GetPendingUnlocks()
	if pending == nil then self:_log("QueueUnlockReadPending", reason); return end
	for _, item in ipairs(pending) do
		local key = "unlock:" .. item.UnlockId
		self:_publishOnce(key, now, function()
			return self._messaging:PublishUnlockRequest(item)
		end)
	end
end

function Worker:_publishPendingLocks(now: number)
	if self._lease == nil then return end
	local requests, reason = self._repository:GetPendingLockRequests(self._workerId, self._lease.Fence)
	if requests == nil then self:_log("QueueLockReadPending", reason); return end
	for _, request in ipairs(requests) do
		local key = "lock:" .. request.ReservationId .. ":" .. request.GroupId
		self:_publishOnce(key, now, function()
			return self._messaging:PublishLockRequest(self._workerId, self._lease.Fence, request)
		end)
	end
end

function Worker:_abortExpiredReservation(reservationId: string, reasonCode: string)
	if self._lease == nil then return end
	local aborted, _, reason = self._repository:AbortReservation(
		self._workerId, self._lease.Fence, reservationId, reasonCode
	)
	if not aborted and reason ~= nil then self:_log("QueueReservationAbortPending", reason) end
end

function Worker:_advanceReservations(now: number)
	if self._lease == nil then return end
	local state, readReason = self._repository:Read()
	if state == nil then self:_log("QueueStateReadPending", readReason); return end

	for reservationId, reservation in pairs(state.Reservations or {}) do
		if reservation.State == "Reserving" then
			if allLocksAcknowledged(reservation) then
				local opened, _, reason = self._repository:OpenFormingReservation(
					self._workerId, self._lease.Fence, reservationId
				)
				if not opened then self:_log("QueueFormingOpenPending", reason) end
			elseif now >= reservation.CreatedAt + self._config.MatchmakingFillSeconds then
				self:_abortExpiredReservation(reservationId, "SourceLockDeadlineExpired")
			end
		end
	end

	state, readReason = self._repository:Read()
	if state == nil then self:_log("QueueStateReadPending", readReason); return end

	for reservationId, reservation in pairs(state.Reservations or {}) do
		if reservation.State == "Forming" then
			local roster, hasControllerCandidate, rosterReason = getRoster(reservation.SelectedGroups)
			if roster == nil then
				self:_abortExpiredReservation(reservationId, rosterReason or "InvalidFormingRoster")
				continue
			end
			local rosterSize = #roster
			local full = rosterSize == self._config.MaximumPlayers
			local expired = now >= reservation.CreatedAt + self._config.MatchmakingFillSeconds
			if full or expired then
				if rosterSize < self._config.MinimumPlayers then
					self:_abortExpiredReservation(reservationId, "MinimumPopulationNotMet")
				elseif not hasControllerCandidate then
					self:_abortExpiredReservation(reservationId, "NoEligibleThreatCandidate")
				elseif not allLocksAcknowledged(reservation) then
					self:_abortExpiredReservation(reservationId, "SourceLockDeadlineExpired")
				else
					local committed, _, reason = self._repository:CommitReservation(
						self._workerId, self._lease.Fence, reservationId, roster
					)
					if not committed then self:_log("QueueReservationCommitPending", reason) end
				end
			end
		end
	end
end

function Worker:_appendQueuedGroups(now: number)
	if self._lease == nil then return end
	for _ = 1, self._maximumOperationsPerCycle do
		local state, readReason = self._repository:Read()
		if state == nil then self:_log("QueueStateReadPending", readReason); return end
		local groups = state.Groups or {}
		if #groups == 0 then return end
		local matches = projectFormingMatches(state, self._mapCatalog)
		if #matches == 0 then return end
		local found, selected, reason = self._policy.SelectExistingFormingMatch(
			matches, groups, now, self._config
		)
		if not found or typeof(selected) ~= "table" then
			if reason ~= "NoCompatibleFormingMatch" then self:_log("FormingMatchSelectionFailed", reason) end
			return
		end
		local match = nil
		for _, candidate in ipairs(matches) do
			if candidate.MatchId == selected.MatchId then match = candidate; break end
		end
		if match == nil then return end
		local appended, _, appendReason = self._repository:AppendReservationGroups(
			self._workerId,
			self._lease.Fence,
			match.ReservationId,
			match.QueueGeneration,
			{ selected.GroupId }
		)
		if not appended then
			if appendReason ~= "FormingAppendConflict" then self:_log("FormingAppendPending", appendReason) end
			return
		end
	end
end

function Worker:_startNewReservations(now: number)
	if self._lease == nil then return end
	local state, readReason = self._repository:Read()
	if state == nil then self:_log("QueueStateReadPending", readReason); return end

	local ids = self._mapCatalog.GetIds()
	for _, mapId in ipairs(ids) do
		if self._mapCatalog.IsRuntimeReady(mapId) then
			local reservationInFlight = false
			for _, reservation in pairs(state.Reservations or {}) do
				if reservation.MapId == mapId
					and (reservation.State == "Reserving" or reservation.State == "Forming") then
					reservationInFlight = true
					break
				end
			end
			if not reservationInFlight then
				local groups = {}
				for _, group in ipairs(state.Groups or {}) do
					if group.MapId == mapId then table.insert(groups, group) end
				end
				if #groups > 0 then
					local valid, plan, reason = self._policy.BuildRoster(groups, mapId, now, self._config)
					if valid and typeof(plan) == "table" and plan.RosterSize >= self._config.MinimumPlayers
						and #plan.SelectedGroups > 0 then
						local groupIds = {}
						for _, group in ipairs(plan.SelectedGroups) do table.insert(groupIds, group.GroupId) end
						local begun, _, beginReason = self._repository:BeginReservation(
							self._workerId,
							self._lease.Fence,
							{
								ReservationId = "QR_" .. self._http:GenerateGUID(false),
								MatchId = "M_" .. self._http:GenerateGUID(false),
								MapId = mapId,
								GroupIds = groupIds,
							}
						)
						if not begun then self:_log("QueueReservationBeginPending", beginReason) end
						state = self._repository:Read() or state
					elseif not valid and reason ~= "InvalidMatchmakingInput" then
						self:_log("QueueRosterBuildRejected", reason)
					end
				end
			end
		end
	end
end

function Worker:RunOnce()
	if not self:_isAvailable() then return false, "WorkerUnavailable" end
	local acquired, leaseReason = self:_ensureLease()
	if not acquired then return false, leaseReason end

	local now = self._clock()
	self:_publishPendingUnlocks(now)
	self:_appendQueuedGroups(now)
	self:_advanceReservations(now)
	self:_startNewReservations(now)
	self:_publishPendingLocks(now)
	self:_publishPendingUnlocks(now)
	return true, nil
end

function Worker:_runLoop()
	while self._running and self:_isAvailable() do
		local ok, success, reason = pcall(function() return self:RunOnce() end)
		if not ok then
			self:_log("QueueWorkerCycleFailed", success)
		elseif not success and reason ~= "LeaseHeld" and reason ~= "WorkerFenceRejected" then
			self:_log("QueueWorkerLeasePending", reason)
		end
		task.wait(self._pollSeconds)
	end
	self._loopThread = nil
end

function Worker:Start()
	if not self:_isAvailable() then return false, "WorkerUnavailable" end
	if self._running then return true, nil end
	self._running = true
	self._loopThread = task.spawn(function() self:_runLoop() end)
	return true, nil
end

function Worker:Stop()
	if not self._running then return true end
	self._running = false
	return true
end

function Worker:Destroy()
	if self._destroyed then return true end
	self._running = false
	self._destroyed = true
	self._lease = nil
	table.clear(self._lastPublished)
	return true
end

return table.freeze(Worker)
