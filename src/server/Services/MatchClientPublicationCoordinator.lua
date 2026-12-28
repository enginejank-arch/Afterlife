--!strict
-- AFTERLIFE | MatchClientPublicationCoordinator
-- Owns only the server-to-client projection lifecycle for one admitted match.
-- It never accepts client state, and it does not register shelter projections
-- until the map owner supplies an approved region resolver.

local Coordinator = {}
Coordinator.__index = Coordinator

local DOMAIN_ORDER = { "Match", "SurvivorState", "Combat", "Objectives", "Inventory" }

local function nonEmpty(value: any, maxLength: number): boolean
	return typeof(value) == "string" and value ~= "" and #value <= maxLength
end

local function positiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value and value > 0
		and value ~= math.huge and value ~= -math.huge and value % 1 == 0
end

local function sameRoster(left: any, right: any): boolean
	if typeof(left) ~= "table" or typeof(right) ~= "table" or #left ~= #right then return false end
	local seen = {}
	for index, userId in ipairs(left) do
		if not positiveInteger(userId) or seen[userId] or right[index] ~= userId then return false end
		seen[userId] = true
	end
	return true
end

local function isPlayerInstance(player: any): boolean
	return typeof(player) == "Instance" and player:IsA("Player")
end

local function callBoolean(target: any, methodName: string, ...: any): (boolean, string?)
	if typeof(target) ~= "table" or typeof(target[methodName]) ~= "function" then
		return false, methodName .. "Unavailable"
	end
	local args = table.pack(...)
	local ok, result, reason = pcall(function()
		return target[methodName](target, table.unpack(args, 1, args.n))
	end)
	if not ok then return false, methodName .. "Failed" end
	if result ~= true then return false, tostring(reason or result or methodName .. "Rejected") end
	return true, nil
end

function Coordinator.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil
		and typeof(dependencies.Players.GetPlayerByUserId) == "function"
		and typeof(dependencies.Players.GetPlayers) == "function", "PlayersServiceRequired")
	assert(dependencies.ProfileSessionService ~= nil
		and dependencies.ProfileSessionService.ProfileLoaded ~= nil, "ProfileSessionServiceRequired")
	assert(dependencies.Publisher ~= nil
		and typeof(dependencies.Publisher.RegisterDomain) == "function"
		and typeof(dependencies.Publisher.UnregisterDomain) == "function"
		and typeof(dependencies.Publisher.PublishAll) == "function", "LifecycleSnapshotPublisherRequired")
	assert(dependencies.SnapshotProvidersModule ~= nil
		and typeof(dependencies.SnapshotProvidersModule.new) == "function", "SnapshotProvidersModuleRequired")
	assert(dependencies.PublicationBridgeModule ~= nil
		and typeof(dependencies.PublicationBridgeModule.new) == "function", "PublicationBridgeModuleRequired")
	assert(dependencies.MatchPhaseProviderModule ~= nil
		and typeof(dependencies.MatchPhaseProviderModule.new) == "function", "MatchPhaseProviderModuleRequired")
	assert(dependencies.SurvivorStateService ~= nil, "SurvivorStateServiceRequired")
	assert(dependencies.CombatService ~= nil, "CombatServiceRequired")
	assert(dependencies.ObjectiveService ~= nil, "ObjectiveServiceRequired")
	assert(dependencies.RoleService ~= nil, "RoleServiceRequired")
	assert(nonEmpty(dependencies.MatchConfigVersion, 64), "MatchConfigVersionRequired")
	assert(dependencies.SchedulePublicationRetry == nil
		or typeof(dependencies.SchedulePublicationRetry) == "function", "PublicationRetrySchedulerInvalid")
	assert(dependencies.IsPlayer == nil or typeof(dependencies.IsPlayer) == "function", "IsPlayerInvalid")

	return setmetatable({
		_players = dependencies.Players,
		_profiles = dependencies.ProfileSessionService,
		_publisher = dependencies.Publisher,
		_providerModule = dependencies.SnapshotProvidersModule,
		_bridgeModule = dependencies.PublicationBridgeModule,
		_phaseProviderModule = dependencies.MatchPhaseProviderModule,
		_survivors = dependencies.SurvivorStateService,
		_combat = dependencies.CombatService,
		_objectives = dependencies.ObjectiveService,
		_roles = dependencies.RoleService,
		_matchConfigVersion = dependencies.MatchConfigVersion,
		_scheduleRetry = dependencies.SchedulePublicationRetry,
		_logger = dependencies.Logger,
		_isPlayer = dependencies.IsPlayer or isPlayerInstance,
		_sessions = {},
		_activeMatchId = nil,
		_destroyed = false,
	}, Coordinator)
end

function Coordinator:_log(eventName: string, reason: string?)
	if typeof(self._logger) == "function" then
		pcall(self._logger, eventName, reason)
	end
end

function Coordinator:_readSnapshot(matchService: any, matchRecord: any)
	local ok, snapshot, reason = pcall(function()
		return matchService:GetMatchSnapshot()
	end)
	if not ok or typeof(snapshot) ~= "table" then
		return nil, reason or "AuthoritativeMatchSnapshotUnavailable"
	end
	if snapshot.MatchId ~= matchRecord.MatchId
		or snapshot.MapId ~= matchRecord.MapId
		or not nonEmpty(snapshot.MapVersion, 64)
		or snapshot.RosterRevision ~= matchRecord.RosterRevision
		or not positiveInteger(snapshot.PhaseRevision)
		or not sameRoster(snapshot.RosterUserIds, matchRecord.RosterUserIds) then
		return nil, "AuthoritativeMatchPublicationIdentityMismatch"
	end
	return snapshot, nil
end

function Coordinator:_contextFor(session: any, player: any)
	if self._destroyed or session.Destroyed or not self._isPlayer(player)
		or player.Parent ~= self._players then
		return nil
	end
	local snapshot = self:_readSnapshot(session.MatchService, session.MatchRecord)
	if snapshot == nil then return nil end
	local admitted = false
	for _, userId in ipairs(session.MatchRecord.RosterUserIds) do
		if userId == player.UserId then admitted = true break end
	end
	if not admitted then return nil end
	return {
		UserId = player.UserId,
		MatchId = snapshot.MatchId,
		MapId = snapshot.MapId,
		MapVersion = snapshot.MapVersion,
		MatchConfigVersion = self._matchConfigVersion,
		Phase = snapshot.Phase,
		PhaseRevision = snapshot.PhaseRevision,
	}
end

function Coordinator:GetPlayerMatchContext(player: any)
	if self._activeMatchId == nil then return nil end
	local session = self._sessions[self._activeMatchId]
	if session == nil then return nil end
	return self:_contextFor(session, player)
end

function Coordinator:_playersForMatch(session: any): {any}
	local players = {}
	for _, userId in ipairs(session.MatchRecord.RosterUserIds) do
		local player = self._players:GetPlayerByUserId(userId)
		if player ~= nil and player.Parent == self._players then
			table.insert(players, player)
		end
	end
	return players
end

function Coordinator:_publishPlayer(session: any, player: any): (boolean, string?)
	if session.Destroyed or session.Bridge == nil then return false, "PublicationBridgeUnavailable" end
	local ok, published, _, reason = pcall(function()
		return session.Bridge:PublishAll(player)
	end)
	if not ok or published ~= true then
		return false, tostring(reason or published or "SnapshotPublishFailed")
	end
	return true, nil
end

function Coordinator:_publishAll(session: any): (boolean, string?)
	local failures = {}
	local players = self:_playersForMatch(session)
	if #players == 0 then return false, "NoAdmittedPlayersAvailableForPublication" end
	for _, player in ipairs(players) do
		local published, reason = self:_publishPlayer(session, player)
		if not published then
			table.insert(failures, tostring(player.UserId) .. ":" .. tostring(reason))
		end
	end
	if #failures > 0 then return false, table.concat(failures, ";") end
	return true, nil
end

function Coordinator:_scheduleRetry(session: any, reason: string)
	if self._scheduleRetry == nil then
		self:_log("MatchSnapshotPublicationPending", reason)
		return false, "PublicationRetrySchedulerUnavailable"
	end
	if session.RetryScheduled then return true, nil end
	session.RetryAttempts += 1
	local ok, scheduled, scheduleReason = pcall(
		self._scheduleRetry,
		session.MatchRecord.MatchId,
		session.RetryAttempts,
		function()
			if self._destroyed or session.Destroyed then return end
			session.RetryScheduled = false
			local current = self:_readSnapshot(session.MatchService, session.MatchRecord)
			if current == nil then
				self:_scheduleRetry(session, "AuthoritativeSnapshotUnavailable")
				return
			end
			local published, publishReason = self:_publishAll(session)
			if not published then
				session.LastFailure = publishReason or "SnapshotPublicationPending"
				self:_scheduleRetry(session, session.LastFailure)
				return
			end
			session.LastFailure = nil
			session.LastPublishedPhaseRevision = current.PhaseRevision
			self:_log("MatchSnapshotPublicationRecovered", nil)
		end
	)
	if not ok or scheduled ~= true then
		return false, tostring(scheduleReason or scheduled or "PublicationRetryRejected")
	end
	session.RetryScheduled = true
	return true, nil
end

function Coordinator:_cleanupSession(session: any): (boolean, string?)
	if session.Destroyed then return true, nil end
	local failures = {}

	for index = #session.Connections, 1, -1 do
		local connection = session.Connections[index]
		local ok = pcall(function() connection:Disconnect() end)
		if not ok then
			table.insert(failures, "ConnectionDisconnectFailed")
		else
			table.remove(session.Connections, index)
		end
	end
	if #failures > 0 then return false, table.concat(failures, ";") end

	if session.Bridge ~= nil and not session.BridgeDestroyed then
		local ok, destroyed = pcall(function() return session.Bridge:Destroy() end)
		if not ok or destroyed == false then
			table.insert(failures, "PublicationBridgeDestroyFailed")
		else
			session.BridgeDestroyed = true
			session.Bridge = nil
		end
	end
	if #failures > 0 then return false, table.concat(failures, ";") end

	for index = #session.RegisteredDomains, 1, -1 do
		local entry = session.RegisteredDomains[index]
		local ok, removed, reason = pcall(function()
			return self._publisher:UnregisterDomain(entry.Name, entry.Provider)
		end)
		if not ok or removed ~= true then
			table.insert(failures, entry.Name .. ":" .. tostring(reason or removed or "UnregisterFailed"))
		else
			table.remove(session.RegisteredDomains, index)
		end
	end
	if #failures > 0 then return false, table.concat(failures, ";") end

	for _, provider in ipairs({ session.Providers and session.Providers.Objectives, session.MatchProvider }) do
		if provider ~= nil and typeof(provider.Destroy) == "function"
			and session.DestroyedProviders[provider] ~= true then
			local ok, destroyed = pcall(function() return provider:Destroy() end)
			if not ok or destroyed == false then
				table.insert(failures, "SnapshotProviderDestroyFailed")
			else
				session.DestroyedProviders[provider] = true
			end
		end
	end
	if #failures > 0 then return false, table.concat(failures, ";") end

	session.Destroyed = true
	self._sessions[session.MatchRecord.MatchId] = nil
	if self._activeMatchId == session.MatchRecord.MatchId then self._activeMatchId = nil end
	return true, nil
end

function Coordinator:_cleanupFunction(session: any)
	return function()
		return self:_cleanupSession(session)
	end
end

function Coordinator:_createSession(matchRecord: any, matchService: any, gameplayRuntimeService: any)
	if self._destroyed then return nil, "ServiceUnavailable" end
	local function abort(session: any, reason: string)
		local cleaned, cleanupReason = self:_cleanupSession(session)
		if cleaned then return nil, reason end
		return session, reason .. ";CleanupPending:" .. tostring(cleanupReason)
	end
	if self._activeMatchId ~= nil and self._activeMatchId ~= matchRecord.MatchId then
		return nil, "ReservedServerPublicationAlreadyOwned"
	end
	local snapshot, snapshotReason = self:_readSnapshot(matchService, matchRecord)
	if snapshot == nil then return nil, snapshotReason end

	local inventoryService, inventoryReason = gameplayRuntimeService:GetService(matchRecord.MatchId, "InventoryService")
	if inventoryService == nil then return nil, inventoryReason or "PerMatchInventoryServiceUnavailable" end

	local providerOk, providers = pcall(function()
		return self._providerModule.new({
			SurvivorStateService = self._survivors,
			CombatService = self._combat,
			ObjectiveService = self._objectives,
			RoleService = self._roles,
			InventoryService = inventoryService,
			MatchId = matchRecord.MatchId,
			IsPlayer = self._isPlayer,
		})
	end)
	if not providerOk or typeof(providers) ~= "table" then
		return nil, "SafeSnapshotProvidersUnavailable"
	end

	local matchProviderOk, matchProvider = pcall(function()
		return self._phaseProviderModule.new({
			MatchService = matchService,
			MatchId = matchRecord.MatchId,
			MapId = snapshot.MapId,
			MapVersion = snapshot.MapVersion,
			RosterRevision = snapshot.RosterRevision,
			IsPlayer = self._isPlayer,
		})
	end)
	if not matchProviderOk or typeof(matchProvider) ~= "table" then
		if providers.Objectives and typeof(providers.Objectives.Destroy) == "function" then
			pcall(function() providers.Objectives:Destroy() end)
		end
		return nil, "MatchPhaseSnapshotProviderUnavailable"
	end

	local session = {
		MatchRecord = matchRecord,
		MatchService = matchService,
		GameplayRuntimeService = gameplayRuntimeService,
		InventoryService = inventoryService,
		Providers = providers,
		MatchProvider = matchProvider,
		RegisteredDomains = {},
		Connections = {},
		Bridge = nil,
		BridgeDestroyed = false,
		DestroyedProviders = {},
		RetryAttempts = 0,
		RetryScheduled = false,
		LastPublishedPhaseRevision = 0,
		LastFailure = nil,
		Destroyed = false,
	}
	self._sessions[matchRecord.MatchId] = session
	self._activeMatchId = matchRecord.MatchId

	local domains = {
		{ Name = "Match", Provider = matchProvider },
		{ Name = "SurvivorState", Provider = providers.SurvivorState },
		{ Name = "Combat", Provider = providers.Combat },
		{ Name = "Objectives", Provider = providers.Objectives },
		{ Name = "Inventory", Provider = providers.Inventory },
	}
	for _, entry in ipairs(domains) do
		if typeof(entry.Provider) ~= "table" or typeof(entry.Provider.GetSafeSnapshot) ~= "function" then
			return abort(session, "RequiredSnapshotProviderMissing:" .. entry.Name)
		end
		local ok, registered, reason = pcall(function()
			return self._publisher:RegisterDomain(entry.Name, entry.Provider)
		end)
		if not ok or registered ~= true then
			return abort(session, "SnapshotDomainRegistrationFailed:" .. entry.Name .. ":" .. tostring(reason or registered))
		end
		table.insert(session.RegisteredDomains, entry)
	end

	local contextForPlayer = function(player)
		return self:_contextFor(session, player)
	end
	local playersForMatch = function(matchId)
		if matchId ~= session.MatchRecord.MatchId then return {} end
		return self:_playersForMatch(session)
	end
	local bridgeOk, bridge = pcall(function()
		return self._bridgeModule.new({
			Publisher = self._publisher,
			InventoryService = inventoryService,
			ObjectiveService = self._objectives,
			SurvivorStateService = self._survivors,
			CombatService = self._combat,
			GetPlayerMatchContext = contextForPlayer,
			GetPlayersForMatch = playersForMatch,
			MatchId = matchRecord.MatchId,
			IsPlayer = self._isPlayer,
		})
	end)
	if not bridgeOk or typeof(bridge) ~= "table" then
		return abort(session, "PublicationBridgeUnavailable")
	end
	session.Bridge = bridge

	local phaseChanged = matchService.PhaseChanged
	-- MatchService owns a BindableEvent in production. Test doubles may provide
	-- its Event signal directly; normalize both at the composition boundary.
	if typeof(phaseChanged) == "table" and phaseChanged.Event ~= nil then
		phaseChanged = phaseChanged.Event
	end
	if phaseChanged == nil or typeof(phaseChanged.Connect) ~= "function" then
		return abort(session, "MatchPhaseSignalRequired")
	end
	table.insert(session.Connections, phaseChanged:Connect(function(_phaseName, eventSnapshot)
		if self._destroyed or session.Destroyed or typeof(eventSnapshot) ~= "table"
			or eventSnapshot.MatchId ~= matchRecord.MatchId then return end
		task.defer(function()
			if self._destroyed or session.Destroyed then return end
			local current = self:_readSnapshot(matchService, matchRecord)
			if current == nil or current.PhaseRevision <= session.LastPublishedPhaseRevision then return end
			local published, publishReason = self:_publishAll(session)
			if published then
				session.LastPublishedPhaseRevision = current.PhaseRevision
				session.LastFailure = nil
			else
				session.LastFailure = publishReason or "PhaseSnapshotPublicationPending"
				self:_scheduleRetry(session, session.LastFailure)
			end
		end)
	end))

	local profileLoaded = self._profiles.ProfileLoaded
	-- Production ProfileSessionService exposes a BindableEvent; tests and
	-- injected adapters may supply its signal directly.
	if typeof(profileLoaded) == "table" and profileLoaded.Event ~= nil then
		profileLoaded = profileLoaded.Event
	end
	if profileLoaded == nil or typeof(profileLoaded.Connect) ~= "function" then
		return abort(session, "ProfileLoadedSignalRequired")
	end
	table.insert(session.Connections, profileLoaded:Connect(function(player)
		if self._destroyed or session.Destroyed or not self._isPlayer(player) then return end
		local published, publishReason = self:_publishPlayer(session, player)
		if not published then
			session.LastFailure = publishReason or "ReconnectSnapshotPublicationPending"
			self:_scheduleRetry(session, session.LastFailure)
		end
	end))

	return session, nil
end

function Coordinator:Prepare(matchRecord: any, matchService: any, gameplayRuntimeService: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if typeof(matchRecord) ~= "table" or not nonEmpty(matchRecord.MatchId, 128)
		or not nonEmpty(matchRecord.MapId, 64) or not positiveInteger(matchRecord.RosterRevision)
		or typeof(matchRecord.RosterUserIds) ~= "table"
		or typeof(matchService) ~= "table" or typeof(matchService.GetMatchSnapshot) ~= "function"
		or typeof(gameplayRuntimeService) ~= "table" or typeof(gameplayRuntimeService.GetService) ~= "function" then
		return false, nil, "InvalidPublicationPreparationContext"
	end

	local session = self._sessions[matchRecord.MatchId]
	if session == nil then
		local sessionReason
		session, sessionReason = self:_createSession(matchRecord, matchService, gameplayRuntimeService)
		if session == nil then return false, nil, sessionReason or "PublicationSessionUnavailable" end
		if sessionReason ~= nil then
			return false, self:_cleanupFunction(session), sessionReason
		end
	elseif session.MatchService ~= matchService or session.GameplayRuntimeService ~= gameplayRuntimeService then
		return false, nil, "PublicationSessionOwnerMismatch"
	end

	local published, reason = self:_publishAll(session)
	if not published then
		session.LastFailure = reason or "InitialSnapshotPublicationPending"
		-- MatchRuntimeService supplies its own bounded match-start retry. Keep
		-- this session and return its cleanup callback so retries do not duplicate
		-- domain registrations or event subscriptions.
		return false, self:_cleanupFunction(session), "GameplayPublicationPending"
	end
	local snapshot = self:_readSnapshot(matchService, matchRecord)
	if snapshot == nil then
		return false, self:_cleanupFunction(session), "GameplayPublicationPending"
	end
	session.LastPublishedPhaseRevision = snapshot.PhaseRevision
	session.LastFailure = nil
	return true, self:_cleanupFunction(session), nil
end

function Coordinator:Destroy()
	if self._destroyed then
		local remaining = {}
		for matchId, session in pairs(self._sessions) do
			local cleaned, reason = self:_cleanupSession(session)
			if not cleaned then table.insert(remaining, matchId .. ":" .. tostring(reason)) end
		end
		return #remaining == 0, if #remaining == 0 then nil else table.concat(remaining, ";")
	end
	self._destroyed = true
	local failures = {}
	for matchId, session in pairs(self._sessions) do
		local cleaned, reason = self:_cleanupSession(session)
		if not cleaned then table.insert(failures, matchId .. ":" .. tostring(reason)) end
	end
	return #failures == 0, if #failures == 0 then nil else table.concat(failures, ";")
end

return Coordinator
