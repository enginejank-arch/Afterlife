--!strict
-- AFTERLIFE | MatchmakingQueueMessagingAdapter
-- Cross-server source-group lock/unlock transport. The durable repository remains
-- authoritative; MessagingService only delivers idempotent work requests.

local Adapter = {}
Adapter.__index = Adapter

local function isInteger(value: any): boolean
	return typeof(value) == "number" and value == value and value ~= math.huge
		and value ~= -math.huge and value % 1 == 0
end

local function validId(value: any): boolean
	return typeof(value) == "string" and #value > 0 and #value <= 96
		and string.match(value, "^[%w_%-]+$") ~= nil
end

local function lockTopic(jobId: string): string
	return "RS_QLOCK_" .. jobId
end

local function unlockTopic(jobId: string): string
	return "RS_QUNLOCK_" .. jobId
end

function Adapter.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.MessagingService ~= nil, "MessagingServiceRequired")
	assert(dependencies.Repository ~= nil, "RepositoryRequired")
	assert(dependencies.PartyService ~= nil, "PartyServiceRequired")
	assert(isInteger(dependencies.SourcePlaceId) and dependencies.SourcePlaceId > 0, "SourcePlaceIdRequired")
	assert(validId(dependencies.SourceJobId) and #dependencies.SourceJobId + #"RS_QLOCK_" <= 80, "SourceJobIdRequired")

	local self = setmetatable({}, Adapter)
	self._messaging = dependencies.MessagingService
	self._repository = dependencies.Repository
	self._parties = dependencies.PartyService
	self._sourcePlaceId = dependencies.SourcePlaceId
	self._sourceJobId = dependencies.SourceJobId
	self._connections = {}
	self._started = false
	self._destroyed = false
	return self
end

function Adapter:_isAvailable(): boolean
	return not self._destroyed
end

function Adapter:_handleLock(message: any)
	if not self:_isAvailable() or typeof(message) ~= "table" then return end
	local request = message.Data
	if typeof(request) ~= "table"
		or request.SourcePlaceId ~= self._sourcePlaceId
		or request.SourceJobId ~= self._sourceJobId
		or not validId(request.WorkerId)
		or not isInteger(request.Fence) or request.Fence < 1
		or not validId(request.ReservationId) or not validId(request.MatchId)
		or not validId(request.MapId) or not validId(request.GroupId)
		or not validId(request.LobbyId)
		or not isInteger(request.LobbyRevision) or request.LobbyRevision < 1
		or not isInteger(request.GroupRevision) or request.GroupRevision < 1
		or not isInteger(request.GroupGeneration) or request.GroupGeneration < 1 then
		return
	end

	task.spawn(function()
		if not self:_isAvailable() then return end
		local callOk, locked, lock = pcall(function()
			return self._parties:LockQueueGroup(
				request.GroupId,
				request.ReservationId,
				request.LobbyRevision,
				request.GroupRevision,
				request.GroupGeneration
			)
		end)
		if not callOk or locked ~= true or typeof(lock) ~= "table" then return end
		if lock.GroupId ~= request.GroupId or lock.ReservationId ~= request.ReservationId
			or lock.SourceJobId ~= self._sourceJobId
			or lock.ExpectedLobbyRevision ~= request.LobbyRevision
			or lock.ExpectedGroupRevision ~= request.GroupRevision
			or lock.GroupGeneration ~= request.GroupGeneration then
			return
		end
		pcall(function()
			self._repository:AcknowledgeGroupLock(
				request.WorkerId,
				request.Fence,
				request.ReservationId,
				request.GroupId,
				lock
			)
		end)
	end)
end

function Adapter:_handleUnlock(message: any)
	if not self:_isAvailable() or typeof(message) ~= "table" then return end
	local request = message.Data
	if typeof(request) ~= "table"
		or request.SourceJobId ~= self._sourceJobId
		or not validId(request.UnlockId) or not validId(request.ReservationId)
		or not validId(request.GroupId)
		or not isInteger(request.ExpectedLobbyRevision) or request.ExpectedLobbyRevision < 1
		or not isInteger(request.ExpectedGroupRevision) or request.ExpectedGroupRevision < 1
		or not isInteger(request.GroupGeneration) or request.GroupGeneration < 1 then
		return
	end
	local startToken = if typeof(request.StartToken) == "string" then request.StartToken else ""

	task.spawn(function()
		if not self:_isAvailable() then return end
		local callOk, released, result = pcall(function()
			return self._parties:ReleaseQueueGroup(
				request.GroupId,
				request.ReservationId,
				startToken,
				request.ExpectedLobbyRevision,
				request.ExpectedGroupRevision,
				request.GroupGeneration
			)
		end)
		if not callOk or released ~= true or typeof(result) ~= "table" then return end
		pcall(function()
			self._repository:AcknowledgeUnlock(
				self._sourceJobId,
				request.UnlockId,
				startToken,
				result.UnlockedLobbyRevision,
				result.UnlockedGroupRevision,
				result.UnlockedGroupGeneration,
				result.ShouldRequeue == true
			)
		end)
	end)
end

function Adapter:Start()
	if not self:_isAvailable() then return false, "AdapterUnavailable" end
	if self._started then return true, nil end
	local lockOk, lockConnection = pcall(function()
		return self._messaging:SubscribeAsync(lockTopic(self._sourceJobId), function(message)
			self:_handleLock(message)
		end)
	end)
	if not lockOk or lockConnection == nil then return false, "LockSubscriptionFailed" end
	self._connections.Lock = lockConnection

	local unlockOk, unlockConnection = pcall(function()
		return self._messaging:SubscribeAsync(unlockTopic(self._sourceJobId), function(message)
			self:_handleUnlock(message)
		end)
	end)
	if not unlockOk or unlockConnection == nil then
		pcall(function() lockConnection:Disconnect() end)
		table.clear(self._connections)
		return false, "UnlockSubscriptionFailed"
	end
	self._connections.Unlock = unlockConnection
	self._started = true
	return true, nil
end

function Adapter:PublishLockRequest(workerId: string, fence: number, request: any)
	if not self:_isAvailable() or not self._started then return false, "AdapterUnavailable" end
	if not validId(workerId) or not isInteger(fence) or fence < 1
		or typeof(request) ~= "table" or not validId(request.SourceJobId)
		or #request.SourceJobId + #"RS_QLOCK_" > 80
		or not isInteger(request.SourcePlaceId) or request.SourcePlaceId < 1
		or not validId(request.ReservationId) or not validId(request.MatchId)
		or not validId(request.MapId) or not validId(request.GroupId) or not validId(request.LobbyId)
		or not isInteger(request.LobbyRevision) or request.LobbyRevision < 1
		or not isInteger(request.GroupRevision) or request.GroupRevision < 1
		or not isInteger(request.GroupGeneration) or request.GroupGeneration < 1 then
		return false, "InvalidLockRequest"
	end
	local payload = table.clone(request)
	payload.WorkerId = workerId
	payload.Fence = fence
	local ok = pcall(function()
		self._messaging:PublishAsync(lockTopic(request.SourceJobId), payload)
	end)
	return ok, if ok then nil else "LockPublishFailed"
end

function Adapter:PublishUnlockRequest(request: any)
	if not self:_isAvailable() or not self._started then return false, "AdapterUnavailable" end
	if typeof(request) ~= "table" or not validId(request.SourceJobId)
		or #request.SourceJobId + #"RS_QUNLOCK_" > 80
		or not validId(request.UnlockId) or not validId(request.ReservationId)
		or not validId(request.GroupId)
		or not isInteger(request.ExpectedLobbyRevision) or request.ExpectedLobbyRevision < 1
		or not isInteger(request.ExpectedGroupRevision) or request.ExpectedGroupRevision < 1
		or not isInteger(request.GroupGeneration) or request.GroupGeneration < 1 then
		return false, "InvalidUnlockRequest"
	end
	local ok = pcall(function()
		self._messaging:PublishAsync(unlockTopic(request.SourceJobId), request)
	end)
	return ok, if ok then nil else "UnlockPublishFailed"
end

function Adapter:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	for _, connection in pairs(self._connections) do
		pcall(function() connection:Disconnect() end)
	end
	table.clear(self._connections)
	self._started = false
	return true
end

return Adapter
