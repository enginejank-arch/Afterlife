--!strict
-- AFTERLIFE | MatchRuntimeService
-- Starts the match only after the durable roster is complete and every player
-- has both passed transfer admission and loaded a profile session.

local MatchRuntimeService = {}
MatchRuntimeService.__index = MatchRuntimeService

local RETRYABLE = table.freeze({
	RoleHistoryUnavailable = true,
	RoleHistoryBusy = true,
	RoleHistoryCommitFailed = true,
	PersistencePending = true,
	GameplayRuntimePending = true,
	GameplayPublicationPending = true,
	FinalizationRecoveryPending = true,
})

local function retryableRecoveryReason(reason: any): boolean
	local value = if typeof(reason) == "string" then reason else tostring(reason or "")
	return string.find(value, "Pending", 1, true) ~= nil
		or string.find(value, "Unavailable", 1, true) ~= nil
		or string.find(value, "Failed", 1, true) ~= nil
		or string.find(value, "Timeout", 1, true) ~= nil
		or string.find(value, "Temporarily", 1, true) ~= nil
end

function MatchRuntimeService.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.MatchArrivalService ~= nil, "MatchArrivalServiceRequired")
	assert(dependencies.ProfileSessionService ~= nil, "ProfileSessionServiceRequired")
	assert(dependencies.MatchService ~= nil
		and typeof(dependencies.MatchService.ResumePendingFinalization) == "function",
		"MatchServiceFinalizationRecoveryRequired")
	assert(dependencies.GameplayRuntimeService ~= nil
		and typeof(dependencies.GameplayRuntimeService.InitializeMatch) == "function"
		and typeof(dependencies.GameplayRuntimeService.DestroyMatch) == "function",
		"GameplayRuntimeServiceRequired")
	assert(dependencies.PrepareGameplay == nil or typeof(dependencies.PrepareGameplay) == "function", "PrepareGameplayInvalid")
	assert(dependencies.StartRetryScheduler ~= nil
		and typeof(dependencies.StartRetryScheduler.ScheduleStartRetry) == "function"
		and typeof(dependencies.StartRetryScheduler.GetStatus) == "function"
		and typeof(dependencies.StartRetryScheduler.CancelMatch) == "function",
		"BoundedMatchStartRetrySchedulerRequired")

	local self = setmetatable({}, MatchRuntimeService)
	self._players = dependencies.Players
	self._arrival = dependencies.MatchArrivalService
	self._profiles = dependencies.ProfileSessionService
	self._matchService = dependencies.MatchService
	self._gameplayRuntime = dependencies.GameplayRuntimeService
	self._spawn = dependencies.Spawn or task.spawn
	self._startRetry = dependencies.StartRetryScheduler
	self._rewardService = dependencies.RewardService
	self._prepareGameplay = dependencies.PrepareGameplay
	self._publicationPrepared = false
	self._publicationCleanup = nil
	self._logger = dependencies.Logger
	self._matchRecord = nil
	self._initialized = false
	self._gameplayInitialized = false
	self._finalizationRecoveryChecked = false
	self._finalizationRecoveryReason = nil
	self._started = false
	self._starting = false
	self._failed = false
	self._pendingRemovals = {}
	self._preStartRemovalUserIds = {}
	self._destroyed = false
	self._unwound = false
	self._connections = {}
	return self
end

function MatchRuntimeService:_log(eventName: string, reason: string?)
	if typeof(self._logger) == "function" then
		task.defer(function()
			pcall(self._logger, eventName, reason)
		end)
	end
end

function MatchRuntimeService:_allProfilesLoaded(): boolean
	if self._matchRecord == nil then return false end
	for _, userId in ipairs(self._matchRecord.RosterUserIds) do
		local player = self._players:GetPlayerByUserId(userId)
		if player == nil or player.Parent ~= self._players or not self._profiles:IsLoaded(player) then
			return false
		end
	end
	return true
end

function MatchRuntimeService:_rejectRoster(message: string)
	if self._matchRecord == nil then return end
	for _, userId in ipairs(self._matchRecord.RosterUserIds) do
		local player = self._players:GetPlayerByUserId(userId)
		if player ~= nil and player.Parent == self._players then
			player:Kick(message)
		end
	end
end

function MatchRuntimeService:_unwindMatch()
	if self._unwound then return true end
	local failures = {}
	-- Domain bridges/providers may depend on per-match services owned by the
	-- GameplayRuntimeFactory. Tear them down before destroying that runtime.
	if self._publicationCleanup ~= nil then
		local cleanupOk, cleaned, cleanupReason = pcall(self._publicationCleanup)
		if not cleanupOk or cleaned ~= true then
			table.insert(failures, "GameplayPublication:" .. tostring(cleanupReason or cleaned or "CleanupUnconfirmed"))
			return false, table.concat(failures, ";")
		end
		self._publicationCleanup = nil
		self._publicationPrepared = false
	end
	if self._matchRecord ~= nil then
		local gameplayOk, gameplayDestroyed, gameplayReason = pcall(function()
			return self._gameplayRuntime:DestroyMatch(self._matchRecord.MatchId)
		end)
		if not gameplayOk or gameplayDestroyed == false then
			table.insert(failures, "GameplayRuntime:" .. tostring(gameplayReason or gameplayDestroyed))
		end
	end
	if typeof(self._matchService.Destroy) == "function" then
		local matchOk, matchDestroyed, matchReason = pcall(function()
			return self._matchService:Destroy()
		end)
		if not matchOk or matchDestroyed == false then
			table.insert(failures, "MatchService:" .. tostring(matchReason or matchDestroyed))
		end
	end
	if #failures > 0 then return false, table.concat(failures, ";") end
	self._unwound = true
	self._gameplayInitialized = false
	self._initialized = false
	return true, nil
end

function MatchRuntimeService:_tryStart()
	if self._destroyed or self._failed or self._started or self._starting or self._matchRecord == nil then return end
	if next(self._preStartRemovalUserIds) ~= nil then
		self._failed = true
		self:_log("MatchAdmissionAborted", "RosterMemberLeftBeforeInitialization")
		self:_rejectRoster("A player left before the match could start. Please return to the lobby.")
		return
	end
	if not self:_allProfilesLoaded() then return end
	self._starting = true

	self._spawn(function()
		local success = false
		local resolvedDuringAdmission = false
		local reason = nil
		if not self._initialized then
			local ok, initialized, _, initializeReason = pcall(function()
				return self._matchService:InitializeMatch(self._matchRecord)
			end)
			if not ok then
				reason = "MatchInitializationFailed"
			elseif not initialized then
				reason = initializeReason or "MatchInitializationFailed"
			else
				self._initialized = true
			end
		end

		if self._initialized and not self._gameplayInitialized then
			local gameplayOk, gameplayReady, _, gameplayReason = pcall(function()
				return self._gameplayRuntime:InitializeMatch(self._matchRecord, self._matchService)
			end)
			if not gameplayOk then
				reason = "GameplayRuntimeInitializationFailed"
			elseif gameplayReady ~= true then
				reason = gameplayReason or "GameplayRuntimeInitializationFailed"
			else
				self._gameplayInitialized = true
			end
		end

		-- The exact core and auxiliary per-match graph must exist before the
		-- result-intent recovery can pause/reconcile every domain. This runs
		-- before publication and, critically, before MatchService:StartMatch.
		if self._initialized and self._gameplayInitialized
			and not self._finalizationRecoveryChecked and reason == nil then
			local recoveryCallOk, recovered, recoveryReason = pcall(function()
				return self._matchService:ResumePendingFinalization()
			end)
			if not recoveryCallOk then
				self._finalizationRecoveryReason = "FinalizationRecoveryCallFailed"
				reason = "FinalizationRecoveryPending"
			elseif recovered == true then
				self._finalizationRecoveryChecked = true
				self._finalizationRecoveryReason = nil
			else
				self._finalizationRecoveryReason = tostring(recoveryReason or "FinalizationRecoveryBlocked")
				reason = if retryableRecoveryReason(recoveryReason)
					then "FinalizationRecoveryPending"
					else "FinalizationRecoveryBlocked"
			end
		end

		if self._initialized then
			-- Prepare client-safe domain providers only after the per-match factory
			-- has created its owned services, and before MatchService starts phases.
			if reason == nil and self._gameplayInitialized
				and self._prepareGameplay ~= nil and not self._publicationPrepared then
				local prepareOk, prepared, cleanup, prepareReason = pcall(
					self._prepareGameplay,
					self._matchRecord,
					self._matchService,
					self._gameplayRuntime
				)
				-- A failed partial publication setup may still return a cleanup
				-- callback. Retain it before scheduling retry or terminal unwind.
				if typeof(cleanup) == "function" then
					self._publicationCleanup = cleanup
				end
				if not prepareOk then
					reason = "GameplayPublicationPreparationFailed"
				elseif prepared ~= true then
					reason = prepareReason or "GameplayPublicationNotReady"
				elseif typeof(cleanup) ~= "function" then
					reason = "GameplayPublicationCleanupRequired"
				else
					self._publicationPrepared = true
				end
			end

			-- PlayerRemoving can fire while InitializeMatch is yielding. Reconcile
			-- those departures before StartMatch so no admitted participant is
			-- silently omitted from the authoritative match lifecycle.
			if reason == nil then
				for userId, removedPlayer in pairs(self._pendingRemovals) do
					local removeOk, handled, removeReason = pcall(function()
						return self._matchService:HandlePlayerRemoving(removedPlayer)
					end)
					if not removeOk or handled ~= true then
						reason = removeReason or "ParticipantRemovalReconciliationFailed"
						break
					end
					self._pendingRemovals[userId] = nil
				end
			end

			if reason == nil then
				local phaseOk, phase = pcall(function()
					return self._matchService:GetPhase()
				end)
				if not phaseOk or typeof(phase) ~= "string" then
					reason = "MatchPhaseUnavailableAfterAdmission"
				elseif phase == "Lobby" then
					local startOk, started, _, startReason = pcall(function()
						return self._matchService:StartMatch()
					end)
					if startOk and started then
						success = true
					else
						reason = startReason or "MatchStartFailed"
					end
				elseif phase == "Results" or phase == "Returning" or phase == "Closed" then
					-- A departure during initialization may legitimately resolve the
					-- match before its active phase. Do not attempt an invalid start.
					success = true
					resolvedDuringAdmission = true
				else
					reason = "UnexpectedMatchPhaseAfterAdmission:" .. phase
				end
			end
		end

		self._starting = false
		if success then
			self._started = true
			pcall(function() self._startRetry:CancelMatch(self._matchRecord.MatchId) end)
			if not resolvedDuringAdmission then self:_log("MatchStarted", nil) end
		elseif RETRYABLE[reason] then
			local matchId = self._matchRecord.MatchId
			local statusOk, retryStatus = pcall(function()
				return self._startRetry:GetStatus(matchId)
			end)
			local attempt = if statusOk and typeof(retryStatus) == "table"
				then (retryStatus.LastAttempt or 0) + 1 else nil
			local scheduleOk, scheduled, scheduleReason = false, false, nil
			if attempt ~= nil then
				scheduleOk, scheduled, scheduleReason = pcall(function()
					return self._startRetry:ScheduleStartRetry(matchId, attempt, function()
						self:_tryStart()
					end)
				end)
			end
			if scheduleOk and scheduled == true then
				self:_log("MatchStartPending", reason)
			else
				self._failed = true
				self:_log("MatchStartRetryExhausted", scheduleReason or "RetrySchedulerUnavailable")
				self:_rejectRoster("The match could not be initialized. Please return to the lobby.")
				local unwound, unwindReason = self:_unwindMatch()
				if not unwound then self:_log("MatchStartUnwindFailed", unwindReason) end
			end
		else
			self._failed = true
			self:_log("MatchStartRejected", reason)
			self:_rejectRoster("The match could not be initialized.")
			local unwound, unwindReason = self:_unwindMatch()
			if not unwound then self:_log("MatchStartUnwindFailed", unwindReason) end
		end
	end)
end

function MatchRuntimeService:Start()
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._started or #self._connections > 0 then return false, "AlreadyStarted" end

	table.insert(self._connections, self._arrival.RosterCompleted.Event:Connect(function(matchRecord)
		if self._matchRecord ~= nil and self._matchRecord.MatchId ~= matchRecord.MatchId then
			self:_log("UnexpectedSecondMatch", "MatchPlace accepts one match per reserved server")
			return
		end
		self._matchRecord = matchRecord
		self:_tryStart()
	end))
	table.insert(self._connections, self._profiles.ProfileLoaded.Event:Connect(function(player)
		if self._rewardService ~= nil then
			local rewardOk, rewardStatus, _, rewardReason = pcall(function()
				return self._rewardService:OnProfileLoaded(player)
			end)
			if not rewardOk or rewardStatus == "Unavailable" then
				self:_log("RewardReconciliationPending", rewardReason or rewardStatus or "RewardServiceUnavailable")
			end
		end
		self:_tryStart()
	end))
	table.insert(self._connections, self._players.PlayerRemoving:Connect(function(player)
		if self._destroyed or player == nil then return end
		if self._starting and (not self._initialized or not self._gameplayInitialized) then
			self._pendingRemovals[player.UserId] = player
		elseif self._initialized then
			local ok, handled, reason = pcall(function()
				return self._matchService:HandlePlayerRemoving(player)
			end)
			if not ok or handled ~= true then
				self:_log("ParticipantRemovalReconciliationFailed", reason or "MatchServiceCallFailed")
			end
		else
			self._preStartRemovalUserIds[player.UserId] = true
			self:_tryStart()
		end
	end))
	return true, nil
end

function MatchRuntimeService:Destroy()
	if not self._destroyed then
		self._destroyed = true
		for _, connection in ipairs(self._connections) do
			connection:Disconnect()
		end
		table.clear(self._connections)
		if self._matchRecord ~= nil then
			pcall(function() self._startRetry:CancelMatch(self._matchRecord.MatchId) end)
		end
	end
	local unwound, unwindReason = self:_unwindMatch()
	if not unwound then
		self:_log("MatchRuntimeDestroyUnwindFailed", unwindReason)
		return false, unwindReason
	end
	table.clear(self._pendingRemovals)
	table.clear(self._preStartRemovalUserIds)
	return true, nil
end

return MatchRuntimeService
