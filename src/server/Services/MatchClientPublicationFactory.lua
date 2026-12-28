--!strict
-- AFTERLIFE | MatchClientPublicationFactory
-- Constructs the five OD-071 remotes, safe domain publisher, lifecycle adapter
-- and per-match publication coordinator as one MatchPlace-owned service.
-- Mutation handlers are intentionally not installed here.

local Factory = {}
Factory.__index = Factory

local function requiredModule(modules: any, name: string, member: string?): boolean
	local module = modules[name]
	return module ~= nil and (member == nil or typeof(module[member]) == "function")
end

function Factory.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(typeof(dependencies.Modules) == "table", "PublicationModulesRequired")
	local modules = dependencies.Modules
	for _, name in ipairs({
		"MatchRemoteProvisioner",
		"MatchSnapshotPublisher",
		"MatchSnapshotPublisherLifecycleAdapter",
		"MatchClientPublicationCoordinator",
		"SurvivorClientSnapshotProviders",
		"SurvivorClientPublicationBridge",
		"MatchPhaseSnapshotProvider",
	}) do
		assert(requiredModule(modules, name), "PublicationModuleRequired:" .. name)
	end
	assert(typeof(modules.MatchRemoteProvisioner.GetOrCreate) == "function", "RemoteProvisionerRequired")
	assert(typeof(modules.MatchSnapshotPublisher.new) == "function", "SnapshotPublisherFactoryRequired")
	assert(typeof(modules.MatchSnapshotPublisherLifecycleAdapter.new) == "function", "PublisherLifecycleAdapterRequired")
	assert(typeof(modules.MatchClientPublicationCoordinator.new) == "function", "PublicationCoordinatorFactoryRequired")
	assert(dependencies.ReplicatedStorage ~= nil, "ReplicatedStorageRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.ProfileSessionService ~= nil, "ProfileSessionServiceRequired")
	assert(dependencies.SurvivorStateService ~= nil, "SurvivorStateServiceRequired")
	assert(dependencies.CombatService ~= nil, "CombatServiceRequired")
	assert(dependencies.ObjectiveService ~= nil, "ObjectiveServiceRequired")
	assert(dependencies.RoleService ~= nil, "RoleServiceRequired")
	assert(typeof(dependencies.ProtocolVersion) == "string" and dependencies.ProtocolVersion ~= "",
		"ProtocolVersionRequired")
	assert(typeof(dependencies.MatchConfigVersion) == "string" and dependencies.MatchConfigVersion ~= "",
		"MatchConfigVersionRequired")

	local folder, remotes, provisionReason = modules.MatchRemoteProvisioner.GetOrCreate(dependencies.ReplicatedStorage)
	if folder == nil or typeof(remotes) ~= "table"
		or remotes.MatchSnapshot == nil or remotes.MatchNotification == nil then
		return nil, provisionReason or "MatchRemoteProvisioningFailed"
	end

	local coordinator = nil
	local function getPlayerMatchContext(player: Player)
		if coordinator == nil then return nil end
		return coordinator:GetPlayerMatchContext(player)
	end

	local publisherOk, publisher = pcall(function()
		return modules.MatchSnapshotPublisher.new({
			ProtocolVersion = dependencies.ProtocolVersion,
			MatchSnapshotRemote = remotes.MatchSnapshot,
			MatchNotificationRemote = remotes.MatchNotification,
			GetPlayerMatchContext = getPlayerMatchContext,
			HttpService = dependencies.HttpService,
			Clock = dependencies.Clock,
		})
	end)
	if not publisherOk or typeof(publisher) ~= "table" then
		return nil, "MatchSnapshotPublisherConstructionFailed"
	end

	local lifecycleOk, lifecycle = pcall(function()
		return modules.MatchSnapshotPublisherLifecycleAdapter.new(publisher)
	end)
	if not lifecycleOk or typeof(lifecycle) ~= "table" then
		pcall(function() publisher:Destroy() end)
		return nil, "MatchSnapshotPublisherLifecycleConstructionFailed"
	end

	local coordinatorOk, createdCoordinator = pcall(function()
		return modules.MatchClientPublicationCoordinator.new({
			Players = dependencies.Players,
			ProfileSessionService = dependencies.ProfileSessionService,
			Publisher = lifecycle,
			SnapshotProvidersModule = modules.SurvivorClientSnapshotProviders,
			PublicationBridgeModule = modules.SurvivorClientPublicationBridge,
			MatchPhaseProviderModule = modules.MatchPhaseSnapshotProvider,
			SurvivorStateService = dependencies.SurvivorStateService,
			CombatService = dependencies.CombatService,
			ObjectiveService = dependencies.ObjectiveService,
			RoleService = dependencies.RoleService,
			MatchConfigVersion = dependencies.MatchConfigVersion,
			SchedulePublicationRetry = dependencies.SchedulePublicationRetry,
			IsPlayer = dependencies.IsPlayer,
			Logger = dependencies.Logger,
		})
	end)
	if not coordinatorOk or typeof(createdCoordinator) ~= "table" then
		pcall(function() lifecycle:Destroy() end)
		return nil, "MatchClientPublicationCoordinatorConstructionFailed"
	end
	coordinator = createdCoordinator

	return setmetatable({
		_RemoteFolder = folder,
		_Remotes = remotes,
		_Publisher = lifecycle,
		_Coordinator = coordinator,
		_Destroyed = false,
	}, Factory), nil
end

function Factory:Start()
	if self._Destroyed then return false, "ServiceUnavailable" end
	return self._Publisher:Start()
end

function Factory:GetPlayerMatchContext(player: Player)
	if self._Destroyed then return nil end
	return self._Coordinator:GetPlayerMatchContext(player)
end

function Factory:PrepareGameplay(matchRecord: any, matchService: any, gameplayRuntimeService: any)
	if self._Destroyed then return false, nil, "ServiceUnavailable" end
	return self._Coordinator:Prepare(matchRecord, matchService, gameplayRuntimeService)
end

function Factory:GetRemoteFolder()
	if self._Destroyed then return nil end
	return self._RemoteFolder
end

function Factory:Destroy()
	if self._Destroyed then return true, nil end
	-- The coordinator must unregister providers and disconnect bridges before
	-- the transport publisher is destroyed. Preserve it on any partial failure.
	local coordinatorOk, coordinatorDestroyed, coordinatorReason = pcall(function()
		return self._Coordinator:Destroy()
	end)
	if not coordinatorOk or coordinatorDestroyed == false then
		return false, tostring(coordinatorReason or coordinatorDestroyed or "PublicationCoordinatorDestroyFailed")
	end
	local publisherOk, publisherDestroyed, publisherReason = pcall(function()
		return self._Publisher:Destroy()
	end)
	if not publisherOk or publisherDestroyed == false then
		return false, tostring(publisherReason or publisherDestroyed or "SnapshotPublisherDestroyFailed")
	end
	self._Destroyed = true
	return true, nil
end

return Factory
