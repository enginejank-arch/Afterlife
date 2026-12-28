--!strict
-- RUINED SEASON | ReturnRecoveryService
-- Completes durable return obligations when a participant later rejoins the
-- approved destination place without an active match-to-lobby teleport payload.

local Service = {}
Service.__index = Service

function Service.new(dependencies: any)
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.Repository ~= nil, "MatchResultsRepositoryRequired")
	assert(dependencies.ProfileSessionService ~= nil, "ProfileSessionServiceRequired")
	assert(dependencies.DestinationPolicy ~= nil, "ReturnDestinationPolicyRequired")
	assert(dependencies.ContinuityPolicy ~= nil, "ReturnContinuityPolicyRequired")
	assert(dependencies.Config ~= nil, "ConfigRequired")
	assert(game.PlaceId == dependencies.Config.LobbyPlaceId, "ReturnRecoveryMustRunInLobbyPlace")
	local self = setmetatable({
		_players = dependencies.Players,
		_repository = dependencies.Repository,
		_profiles = dependencies.ProfileSessionService,
		_destinationPolicy = dependencies.DestinationPolicy,
		_continuityPolicy = dependencies.ContinuityPolicy,
		_config = dependencies.Config,
		_logger = dependencies.Logger,
		_connections = {},
		_retryScheduled = {},
		_destroyed = false,
	}, Service)
	return self
end

function Service:_log(eventName: string, detail: any?)
	if typeof(self._logger) == "function" then
		task.defer(function() pcall(self._logger, "ReturnRecoveryService", eventName, detail) end)
	end
end

function Service:_scheduleRetry(player: any)
	if player == nil or self._destroyed or self._retryScheduled[player.UserId] then return end
	self._retryScheduled[player.UserId] = true
	task.delay(15 * (0.8 + math.random() * 0.4), function()
		self._retryScheduled[player.UserId] = nil
		if not self._destroyed and player.Parent == self._players then self:_recover(player) end
	end)
end

function Service:_recover(player: any)
	if self._destroyed or player == nil or player.Parent ~= self._players
		or not self._profiles:IsLoaded(player) then return end
	local joinDataOk, joinData = pcall(function() return player:GetJoinData() end)
	if not joinDataOk or typeof(joinData) ~= "table" then return end
	if joinData.SourcePlaceId == self._config.MatchPlaceId
		and typeof(joinData.TeleportData) == "table"
		and typeof(joinData.TeleportData.ReturnAttemptId) == "string" then
		-- A live verified return must be completed by ReturnArrivalService.
		return
	end
	local matches, indexReason = self._repository:GetPendingReturnMatchIds(player.UserId)
	if typeof(matches) ~= "table" then
		self:_log("ReturnIndexReadPending", tostring(indexReason))
		self:_scheduleRetry(player)
		return
	end
	for _, matchId in ipairs(matches) do
		local status, aggregate = self._repository:GetResult(matchId)
		if status ~= "Found" or aggregate == nil then continue end
		local entry = aggregate.ReturnLedger and aggregate.ReturnLedger[tostring(player.UserId)]
		if entry == nil then
			-- A user index can be published just before the aggregate's return
			-- projection commits. Re-read after a short delay instead of losing it.
			self:_scheduleRetry(player)
			continue
		end
		if entry.State == "Failed" or entry.State == "RecoveryRequired" then
			self:_log("ReturnRequiresManualRecovery", { MatchId = matchId, UserId = player.UserId })
			continue
		end
		if entry.State == "Completed" then
			self._repository:CompleteReturnAtDestination(
				matchId, player.UserId, game.PlaceId,
				if game.JobId ~= "" then game.JobId else "PUBLIC_DESTINATION"
			)
			continue
		end
		if entry.TargetDestinationPolicyVersion ~= self._destinationPolicy.Version then
			self:_log("ReturnPolicyVersionMismatch", { MatchId = matchId, UserId = player.UserId })
			continue
		end
		local context = {
			MatchId = matchId, ResultId = entry.ResultId, ReturnId = entry.ReturnId,
			UserId = player.UserId, ReturnAttemptId = entry.ReturnAttemptId,
			DestinationPlaceId = game.PlaceId, DestinationJobId = game.JobId,
			DestinationPolicyVersion = self._destinationPolicy.Version,
		}
		local ok, restored, reason = pcall(
			self._continuityPolicy.Restore, player, context, entry, aggregate
		)
		if not ok or restored ~= "Restored" then
			self:_log("ReturnContinuityRecoveryPending", tostring(reason or restored))
			self:_scheduleRetry(player)
			continue
		end
		local completed, _, completeReason = self._repository:CompleteReturnAtDestination(
			matchId, player.UserId, game.PlaceId,
			if game.JobId ~= "" then game.JobId else "PUBLIC_DESTINATION"
		)
		if completed ~= "Completed" and completed ~= "AlreadyCompleted" then
			self:_log("ReturnLedgerRecoveryPending", tostring(completeReason or completed))
			self:_scheduleRetry(player)
		end
	end
end

function Service:Start()
	if self._destroyed then return false, "ServiceUnavailable" end
	if #self._connections > 0 then return false, "AlreadyStarted" end
	table.insert(self._connections, self._profiles.ProfileLoaded.Event:Connect(function(player)
		task.spawn(function() self:_recover(player) end)
	end))
	for _, player in ipairs(self._players:GetPlayers()) do
		if self._profiles:IsLoaded(player) then task.spawn(function() self:_recover(player) end) end
	end
	return true, nil
end

function Service:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	for _, connection in ipairs(self._connections) do connection:Disconnect() end
	table.clear(self._connections)
	return true
end

return Service
