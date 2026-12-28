--!strict
-- RUINED SEASON | ReturnTransferBackend
-- Transport only. The durable return aggregate remains authoritative.

local Backend = {}
Backend.__index = Backend

local function nonEmpty(value: any): boolean return typeof(value) == "string" and value ~= "" end

function Backend:_recordFailureWithRetry(matchId: string, userId: number, attemptId: string, claimIdentity: string, failureClass: string)
	for attempt = 1, 6 do
		if self._destroyed then return false end
		local status, aggregate = self._repository:GetResult(matchId)
		if status == "Found" and aggregate ~= nil then
			local entry = aggregate.ReturnLedger and aggregate.ReturnLedger[tostring(userId)]
			if entry == nil or entry.ReturnAttemptId ~= attemptId or entry.ClaimIdentity ~= claimIdentity
				or entry.State == "Completed" or entry.State == "RetryEligible" or entry.State == "Failed" then
				return true
			end
			local recorded = self._repository:RecordReturnFailure(
				matchId, userId, attemptId, failureClass, aggregate.RecordRevision
			)
			if recorded == "RetryEligible" or recorded == "Failed" then return true end
		end
		task.wait(math.min(8, 0.5 * (2 ^ (attempt - 1))))
	end
	return false
end

function Backend.new(dependencies: any)
	assert(dependencies.TeleportService ~= nil, "TeleportServiceRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.Repository ~= nil, "MatchResultsRepositoryRequired")
	assert(dependencies.Config ~= nil, "ConfigRequired")
	local self = setmetatable({
		_teleport = dependencies.TeleportService,
		_players = dependencies.Players,
		_repository = dependencies.Repository,
		_config = dependencies.Config,
		_connections = {},
		_destroyed = false,
	}, Backend)
	local connection = self._teleport.TeleportInitFailed:Connect(function(player, _result, _message, placeId, options)
		if self._destroyed or placeId ~= self._config.LobbyPlaceId or options == nil then return end
		local ok, data = pcall(function() return options:GetTeleportData() end)
		if not ok or typeof(data) ~= "table" or not nonEmpty(data.MatchId)
			or not nonEmpty(data.ReturnAttemptId) or not nonEmpty(data.ClaimIdentity) or data.UserId ~= player.UserId then return end
		task.spawn(function()
			self:_recordFailureWithRetry(
				data.MatchId, player.UserId, data.ReturnAttemptId,
				data.ClaimIdentity, "TeleportInitFailed"
			)
		end)
	end)
	table.insert(self._connections, connection)
	return self
end

function Backend:LaunchReturn(player: any, payload: any)
	if self._destroyed then return "Pending", "ServiceUnavailable" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players
		or typeof(payload) ~= "table" or typeof(payload.Destination) ~= "table"
		or payload.Destination.Approved ~= true
		or payload.Destination.PolicyVersion == nil
		or payload.Destination.DestinationPlaceId ~= self._config.LobbyPlaceId
		or payload.UserId ~= player.UserId
		or not nonEmpty(payload.MatchId) or not nonEmpty(payload.ResultId)
		or not nonEmpty(payload.ReturnId) or not nonEmpty(payload.ReturnAttemptId)
		or not nonEmpty(payload.ClaimIdentity) then
		return "Failed", "InvalidReturnLaunch"
	end
	local options = Instance.new("TeleportOptions")
	options:SetTeleportData({
		MatchId = payload.MatchId,
		ResultId = payload.ResultId,
		ReturnId = payload.ReturnId,
		UserId = payload.UserId,
		ReturnAttemptId = payload.ReturnAttemptId,
		ClaimIdentity = payload.ClaimIdentity,
		DestinationPolicyVersion = payload.Destination.PolicyVersion,
	})
	local ok, launchError = pcall(function()
		self._teleport:TeleportAsync(payload.Destination.DestinationPlaceId, { player }, options)
	end)
	if not ok then
		local message = string.lower(tostring(launchError))
		local permanent = string.find(message, "invalid", 1, true) ~= nil
			or string.find(message, "not authorized", 1, true) ~= nil
			or string.find(message, "incompatible", 1, true) ~= nil
			or string.find(message, "players empty", 1, true) ~= nil
		local failureClass = if permanent then "PermanentTeleportFailure" else "TransientTeleportFailure"
		task.spawn(function()
			self:_recordFailureWithRetry(
				payload.MatchId, player.UserId, payload.ReturnAttemptId,
				payload.ClaimIdentity, failureClass
			)
		end)
		return "Pending", "ReturnFailureRecordPending"
	end
	return "Accepted", nil
end

function Backend:ReconcileReturnAttempt(context: any)
	if self._destroyed or typeof(context) ~= "table" then return "Pending" end
	local status, aggregate = self._repository:GetResult(context.MatchId)
	if status ~= "Found" or aggregate == nil then return "Pending" end
	local entry = aggregate.ReturnLedger and aggregate.ReturnLedger[tostring(context.UserId)]
	if entry == nil or entry.ReturnId ~= context.ReturnId
		or entry.ReturnAttemptId ~= context.ReturnAttemptId
		or entry.ClaimIdentity ~= context.ClaimIdentity then return "Pending" end
	if entry.State == "Completed" then return "Completed" end
	if entry.State == "RetryEligible" then return "RetrySafe" end
	if entry.State == "Pending" or entry.State == "Claimed" then return "NotLaunched" end
	return "LaunchUnknown"
end

function Backend:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	for _, connection in ipairs(self._connections) do connection:Disconnect() end
	table.clear(self._connections)
	return true
end

return Backend
