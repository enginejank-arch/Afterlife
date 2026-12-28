--!strict
-- AFTERLIFE | MatchPlaceCompositionFactory
-- Constructs the current Agent 1 + Agent 2 MatchPlace dependency graph.
--
-- This module intentionally accepts owner-approved gameplay/economy/combat/
-- movement/result/return configuration as a private ServerStorage binding.
-- No production policy values, DataStore identity, PlaceIds, or balance values
-- are invented here. Missing approvals fail closed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local DataStoreService = game:GetService("DataStoreService")
local TeleportService = game:GetService("TeleportService")

local ModulesFolder = script.Parent
local Modules = {
	RoleHistoryStore = require(ModulesFolder:WaitForChild("RoleHistoryStore")),
	RoleService = require(ModulesFolder:WaitForChild("RoleService")),
	MapLoader = require(ModulesFolder:WaitForChild("MapLoader")),
	MapHazardService = require(ModulesFolder:WaitForChild("MapHazardService")),
	WildfireSpreadService = require(ModulesFolder:WaitForChild("WildfireSpreadService")),
	DisasterEffectCatalog = require(ModulesFolder:WaitForChild("DisasterEffectCatalog")),
	MonsterEffectCatalog = require(ModulesFolder:WaitForChild("MonsterEffectCatalog")),
	ObjectiveService = require(ModulesFolder:WaitForChild("ObjectiveService")),
	SurvivorStateService = require(ModulesFolder:WaitForChild("SurvivorStateService")),
	SurvivorStateConfigProvider = require(ModulesFolder:WaitForChild("SurvivorStateConfigProvider")),
	CombatService = require(ModulesFolder:WaitForChild("CombatService")),
	CombatConfigProvider = require(ModulesFolder:WaitForChild("CombatConfigProvider")),
	ThreatMovementService = require(ModulesFolder:WaitForChild("ThreatMovementService")),
	ThreatAbilityCatalog = require(ModulesFolder:WaitForChild("ThreatAbilityCatalog")),
	ThreatAbilityConfigProvider = require(ModulesFolder:WaitForChild("ThreatAbilityConfigProvider")),
	ThreatAbilityTargetResolver = require(ModulesFolder:WaitForChild("ThreatAbilityTargetResolver")),
	ThreatAbilityRuntime = require(ModulesFolder:WaitForChild("ThreatAbilityRuntime")),
	ThreatService = require(ModulesFolder:WaitForChild("ThreatService")),
	MatchOutcomeCoordinator = require(ModulesFolder:WaitForChild("MatchOutcomeCoordinator")),
	MatchOutcomePolicyProvider = require(ModulesFolder:WaitForChild("MatchOutcomePolicyProvider")),
	MatchService = require(ModulesFolder:WaitForChild("MatchService")),
	DisasterControllerService = require(ModulesFolder:WaitForChild("DisasterControllerService")),
	MonsterControllerService = require(ModulesFolder:WaitForChild("MonsterControllerService")),
	ObjectiveInteractionAdapter = require(ModulesFolder:WaitForChild("ObjectiveInteractionAdapter")),
	EscapeCoordinator = require(ModulesFolder:WaitForChild("EscapeCoordinator")),
	MatchResultsStoreProvider = require(ModulesFolder:WaitForChild("MatchResultsStoreProvider")),
	MatchResultsRepository = require(ModulesFolder:WaitForChild("MatchResultsRepository")),
	MatchResultsService = require(ModulesFolder:WaitForChild("MatchResultsService")),
	MatchResultSnapshotBuilder = require(ModulesFolder:WaitForChild("MatchResultSnapshotBuilder")),
	ResultBuilder = require(ModulesFolder:WaitForChild("ResultBuilder")),
	ResultValidator = require(ModulesFolder:WaitForChild("ResultValidator")),
	ReturnFailurePolicy = require(ModulesFolder:WaitForChild("ReturnFailurePolicy")),
	RewardPolicy = require(ModulesFolder:WaitForChild("RewardPolicy")),
	RewardService = require(ModulesFolder:WaitForChild("RewardService")),
	BoundedRetryScheduler = require(ModulesFolder:WaitForChild("BoundedRetryScheduler")),
	MatchStartRetryScheduler = require(ModulesFolder:WaitForChild("MatchStartRetryScheduler")),
	ResultRetryScheduler = require(ModulesFolder:WaitForChild("ResultRetryScheduler")),
	RewardRetryScheduler = require(ModulesFolder:WaitForChild("RewardRetryScheduler")),
	ReturnRetryScheduler = require(ModulesFolder:WaitForChild("ReturnRetryScheduler")),
	ReturnDestinationPolicy = require(ModulesFolder:WaitForChild("ReturnDestinationPolicy")),
	ReturnTransferBackend = require(ModulesFolder:WaitForChild("ReturnTransferBackend")),
	ReturnToHubCoordinator = require(ModulesFolder:WaitForChild("ReturnToHubCoordinator")),
	GameplayRuntimeFactory = require(ModulesFolder:WaitForChild("GameplayRuntimeFactory")),
	GameplayRuntimeService = require(ModulesFolder:WaitForChild("GameplayRuntimeService")),
	MatchRuntimeService = require(ModulesFolder:WaitForChild("MatchRuntimeService")),
	MatchPlaceClientRuntime = require(ModulesFolder:WaitForChild("MatchPlaceClientRuntime")),
	GameplayCatalog = require(ModulesFolder:WaitForChild("GameplayCatalog")),
	MapResourceDefinitionCompiler = require(ModulesFolder:WaitForChild("MapResourceDefinitionCompiler")),
	InventoryService = require(ModulesFolder:WaitForChild("InventoryService")),
	ResourceService = require(ModulesFolder:WaitForChild("ResourceService")),
	CraftingService = require(ModulesFolder:WaitForChild("CraftingService")),
	ShelterService = require(ModulesFolder:WaitForChild("ShelterService")),
	TrustedInteractionAdapter = require(ModulesFolder:WaitForChild("TrustedInteractionAdapter")),
	MovementValidator = require(ModulesFolder:WaitForChild("MovementValidator")),
}

local Factory = {}

local function nonEmpty(value: any, maximum: number?): boolean
	return typeof(value) == "string" and #value > 0 and #value <= (maximum or 256)
end

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function positive(value: any): boolean
	return finite(value) and value > 0
end

local function validRetryPolicy(config: any): boolean
	return typeof(config) == "table" and nonEmpty(config.Version)
		and positive(config.IntervalSeconds)
		and finite(config.MaximumAttempts) and config.MaximumAttempts >= 1
		and config.MaximumAttempts % 1 == 0
end

local function validateBindings(bindings: any, config: any): (boolean, string?)
	if typeof(bindings) ~= "table" or bindings.SchemaVersion ~= 1
		or bindings.ApprovalStatus ~= "Approved" or not nonEmpty(bindings.ApprovalRecordId) then
		return false, "ApprovedMatchPlaceRuntimeBindingsRequired"
	end
	local requiredTables = {
		"RoleServiceConfig",
		"SurvivorStateConfig",
		"CombatConfigurations",
		"ThreatAbilityProfiles",
		"ThreatResourcePolicies",
		"OutcomePolicyConfig",
		"ApprovedPolicies",
		"MatchResultsStoreConfig",
		"ReturnFailurePolicyConfig",
		"RewardDefinition",
		"RetryPolicies",
		"ReturnTransferConfig",
		"GameplayRuntime",
	}
	for _, key in ipairs(requiredTables) do
		if typeof(bindings[key]) ~= "table" then return false, "RuntimeBindingMissing:" .. key end
	end
	if typeof(bindings.OperationIdFactory) ~= "function"
		or typeof(bindings.ScheduleDisconnectExpiry) ~= "function"
		or typeof(bindings.ScheduleDisconnectRecoveryRetry) ~= "function"
		or typeof(bindings.ScheduleCleanupRetry) ~= "function"
		or typeof(bindings.Fingerprint) ~= "function" then
		return false, "RuntimeBindingCallbackMissing"
	end
	if typeof(bindings.Logger) ~= "table" or typeof(bindings.Logger.Warn) ~= "function" then
		return false, "ApprovedLoggerRequired"
	end
	if not positive(bindings.RewardClaimLeaseSeconds) then
		return false, "RewardClaimLeaseConfigurationRequired"
	end
	local policies = bindings.ApprovedPolicies
	if typeof(policies.SurvivorVictoryPolicy) ~= "table"
		or typeof(policies.SurvivorVictoryPolicy.Evaluate) ~= "function"
		or not nonEmpty(policies.SurvivorVictoryPolicy.Version)
		or typeof(policies.DisconnectPolicy) ~= "table"
		or typeof(policies.DisconnectPolicy.Evaluate) ~= "function"
		or not nonEmpty(policies.DisconnectPolicy.Version) then
		return false, "ExecutableApprovedOutcomePoliciesRequired"
	end
	if string.find(string.upper(policies.SurvivorVictoryPolicy.Version), "CANDIDATE", 1, true)
		or string.find(string.upper(policies.DisconnectPolicy.Version), "CANDIDATE", 1, true) then
		return false, "CandidateOutcomePolicyCannotEnterProduction"
	end
	local outcome = bindings.OutcomePolicyConfig
	if outcome.ApprovalStatus ~= "Approved"
		or outcome.SurvivorVictoryPolicyVersion ~= policies.SurvivorVictoryPolicy.Version
		or outcome.DisconnectPolicyVersion ~= policies.DisconnectPolicy.Version then
		return false, "OutcomePolicyImplementationVersionMismatch"
	end
	for _, name in ipairs({ "MatchStart", "Result", "Reward", "Return" }) do
		if not validRetryPolicy(bindings.RetryPolicies[name]) then
			return false, "RetryPolicyMissingOrInvalid:" .. name
		end
	end
	local transfer = bindings.ReturnTransferConfig
	if transfer.LobbyPlaceId ~= config.LobbyPlaceId
		or typeof(transfer.AllowedPlaceIds) ~= "table"
		or typeof(transfer.BuildTeleportOptions) ~= "function"
		or typeof(transfer.ClassifyFailure) ~= "function" then
		return false, "ReturnTransferPolicyIncomplete"
	end
	local allowlisted = false
	for _, placeId in ipairs(transfer.AllowedPlaceIds) do
		if placeId == config.LobbyPlaceId then allowlisted = true end
	end
	if not allowlisted then return false, "LobbyDestinationNotAllowlisted" end

	-- Validate the gameplay runtime binding contract before constructing core services.
	local gameplay = bindings.GameplayRuntime
	if typeof(gameplay.GameplayCatalogApproval) ~= "table"
		or typeof(gameplay.InventoryRules) ~= "table"
		or typeof(gameplay.InitialInventories) ~= "table"
		or typeof(gameplay.ValidateResourceCollector) ~= "function"
		or typeof(gameplay.Crafting) ~= "table"
		or typeof(gameplay.Shelter) ~= "table"
		or typeof(gameplay.ResolveInteractionManifest) ~= "function"
		or typeof(gameplay.TrustedInteractionPolicy) ~= "table" then
		return false, "GameplayRuntimeBindingIncomplete"
	end
	return true, nil
end

local function destroyOwned(owned: {any}): (boolean, string?)
	local failures = {}
	for index = #owned, 1, -1 do
		local entry = owned[index]
		local service = entry.Service
		if service ~= nil and typeof(service.Destroy) == "function" then
			local ok, result, reason = pcall(function() return service:Destroy() end)
			if not ok or result == false then
				table.insert(failures, entry.Name .. ":" .. tostring(reason or result))
			end
		end
	end
	if #failures > 0 then return false, table.concat(failures, ";") end
	return true, nil
end

local function own(owned: {any}, name: string, service: any)
	assert(service ~= nil, "CannotOwnNilService:" .. name)
	table.insert(owned, { Name = name, Service = service })
	return service
end

local function lifecycleAdapter(name: string, service: any, startedValue: any?)
	local adapter = {
		_service = service,
		_started = false,
		_destroyed = false,
	}
	function adapter:Start()
		if self._destroyed then return false, "ServiceUnavailable" end
		if self._started then return false, "AlreadyStarted" end
		local ok, status, _, reason = pcall(function()
			return self._service:Start()
		end)
		local started = if startedValue ~= nil then status == startedValue
			else status == true or status == "Started" or status == "AlreadyStarted"
		if not ok or not started then
			return false, tostring(reason or status or (name .. "StartFailed"))
		end
		self._started = true
		return true, nil
	end
	function adapter:Destroy()
		if self._destroyed then return true, nil end
		local ok, result, reason = pcall(function() return self._service:Destroy() end)
		if not ok or result == false then
			return false, tostring(reason or result or (name .. "DestroyUnconfirmed"))
		end
		self._destroyed = true
		self._started = false
		return true, nil
	end
	return adapter
end

local Composition = {}
Composition.__index = Composition

function Composition:Destroy(): (boolean, string?)
	if self._destroyed then return true, nil end
	local ok, reason = destroyOwned(self._owned)
	if not ok then return false, reason end
	self._destroyed = true
	return true, nil
end

function Factory.Create(dependencies: any)
	if typeof(dependencies) ~= "table" then return nil, "DependenciesRequired" end
	local bindings = dependencies.Bindings
	local config = dependencies.Config
	if typeof(config) ~= "table" then return nil, "MultiplayerConfigRequired" end
	local bindingsOk, bindingsReason = validateBindings(bindings, config)
	if not bindingsOk then return nil, bindingsReason end
	local required = {
		"Players", "ReplicatedStorage", "ServerStorage", "Workspace", "RunService",
		"HttpService", "DataStoreService", "TeleportService", "PlayerDataService",
		"ProfileSessionService", "MatchArrivalService", "MonetizationService",
	}
	for _, key in ipairs(required) do
		if dependencies[key] == nil then return nil, "CompositionDependencyMissing:" .. key end
	end
	if dependencies.RunService:IsServer() ~= true then return nil, "ServerOnly" end

	local owned = {}
	local ok, result = pcall(function()
		local b = bindings

		local roleHistoryStore = own(owned, "RoleHistoryStore",
			Modules.RoleHistoryStore.new({ DataStoreService = dependencies.DataStoreService, Clock = os.time }))
		local roleService = own(owned, "RoleService", Modules.RoleService.new({
			Players = dependencies.Players,
			Config = b.RoleServiceConfig,
			HistoryStore = roleHistoryStore,
			Clock = os.time,
		}))
		local mapLoader = own(owned, "MapLoader", Modules.MapLoader.new({
			ServerStorage = dependencies.ServerStorage,
			Workspace = dependencies.Workspace,
		}))
		local hazards = own(owned, "MapHazardService", Modules.MapHazardService.new({ Clock = os.time }))
		local wildfire = own(owned, "WildfireSpreadService", Modules.WildfireSpreadService.new({
			MapHazardService = hazards,
			HttpService = dependencies.HttpService,
			Clock = os.time,
		}))
		local objectives = own(owned, "ObjectiveService", Modules.ObjectiveService.new({
			Players = dependencies.Players,
			MapLoader = mapLoader,
			RoleService = roleService,
			Clock = os.time,
		}))
		local survivorState = own(owned, "SurvivorStateService", Modules.SurvivorStateService.new({
			Now = os.clock,
			RejoinValidator = b.SurvivorStateConfig.RejoinValidator,
		}))
		local survivorStateConfig = own(owned, "SurvivorStateConfigProvider",
			Modules.SurvivorStateConfigProvider.new(b.SurvivorStateConfig))
		local combat = own(owned, "CombatService", Modules.CombatService.new({ Now = os.clock }))
		local combatConfig = own(owned, "CombatConfigProvider",
			Modules.CombatConfigProvider.new(b.CombatConfigurations))
		local threatMovement = own(owned, "ThreatMovementService", Modules.ThreatMovementService.new({
			Players = dependencies.Players,
			RoleService = roleService,
			Now = os.clock,
		}))
		local threatConfig = own(owned, "ThreatAbilityConfigProvider", Modules.ThreatAbilityConfigProvider.new({
			Profiles = b.ThreatAbilityProfiles,
			ResourcePolicies = b.ThreatResourcePolicies,
		}))
		local threatTargetResolver = own(owned, "ThreatAbilityTargetResolver", Modules.ThreatAbilityTargetResolver.new({
			Players = dependencies.Players,
			Workspace = dependencies.Workspace,
			RoleService = roleService,
		}))
		local threatAbilityRuntime = own(owned, "ThreatAbilityRuntime", Modules.ThreatAbilityRuntime.new({
			Players = dependencies.Players,
			RoleService = roleService,
			MapHazardService = hazards,
			CombatService = combat,
			MovementService = threatMovement,
			AbilityConfigProvider = threatConfig,
			TargetResolver = threatTargetResolver,
			Now = os.clock,
			Clock = os.time,
		}))
		local threatService = own(owned, "ThreatService", Modules.ThreatService.new({
			Players = dependencies.Players,
			RoleService = roleService,
			AbilityCatalog = Modules.ThreatAbilityCatalog,
			AbilityRuntime = threatAbilityRuntime,
			Now = os.clock,
			OperationIdFactory = b.OperationIdFactory,
		}))

		local outcomePolicyProvider = own(owned, "MatchOutcomePolicyProvider",
			Modules.MatchOutcomePolicyProvider.new(b.OutcomePolicyConfig))
		local outcomeCoordinator = own(owned, "MatchOutcomeCoordinator", Modules.MatchOutcomeCoordinator.new({
			SurvivorStateService = survivorState,
			ObjectiveService = objectives,
			SurvivorVictoryPolicy = b.ApprovedPolicies.SurvivorVictoryPolicy,
			DisconnectPolicy = b.ApprovedPolicies.DisconnectPolicy,
			PolicyProvider = outcomePolicyProvider,
			Now = os.clock,
			OperationIdFactory = b.OperationIdFactory,
		}))

		local resultsStoreProvider = own(owned, "MatchResultsStoreProvider",
			Modules.MatchResultsStoreProvider.new({
				DataStoreService = dependencies.DataStoreService,
				Config = b.MatchResultsStoreConfig,
			}))
		local storeOpened, storeReason = resultsStoreProvider:Open()
		if storeOpened ~= true then error("MatchResultsStoreOpenFailed:" .. tostring(storeReason)) end
		local repositoryDependencies, repositoryReason = resultsStoreProvider:GetRepositoryDependencies()
		if typeof(repositoryDependencies) ~= "table" then
			error("MatchResultsRepositoryDependenciesUnavailable:" .. tostring(repositoryReason))
		end
		local returnFailureEvaluator, returnFailureReason =
			Modules.ReturnFailurePolicy.CreateEvaluator(b.ReturnFailurePolicyConfig)
		if typeof(returnFailureEvaluator) ~= "function" then
			error("ReturnFailurePolicyUnavailable:" .. tostring(returnFailureReason))
		end
		repositoryDependencies.ReturnFailurePolicy = returnFailureEvaluator
		repositoryDependencies.Clock = os.time
		local resultsRepository = own(owned, "MatchResultsRepository",
			Modules.MatchResultsRepository.new(repositoryDependencies))

		local rewardPolicy = own(owned, "RewardPolicy", Modules.RewardPolicy.new({
			Config = b.RewardDefinition,
			Fingerprint = b.Fingerprint,
		}))
		local rewardReady, rewardReason = rewardPolicy:GetReadiness()
		if rewardReady ~= true then error("RewardPolicyNotReady:" .. tostring(rewardReason)) end
		local resultService = own(owned, "MatchResultsService", Modules.MatchResultsService.new({
			Repository = resultsRepository,
			BuildCandidate = Modules.ResultBuilder.BuildCandidate,
			ValidateCandidate = Modules.ResultValidator.ValidateCandidate,
			RewardPolicy = rewardPolicy,
			OperationIdFactory = b.OperationIdFactory,
		}))

		local rewardRetry = own(owned, "RewardRetryScheduler", Modules.RewardRetryScheduler.new({
			Config = b.RetryPolicies.Reward,
		}))
		local rewardService = own(owned, "RewardService", Modules.RewardService.new({
			Repository = resultsRepository,
			PlayerDataService = dependencies.PlayerDataService,
			Players = dependencies.Players,
			HttpService = dependencies.HttpService,
			RewardRetryScheduler = rewardRetry,
			ClaimLeaseSeconds = b.RewardClaimLeaseSeconds,
			Clock = os.time,
		}))

		local returnRetry = own(owned, "ReturnRetryScheduler", Modules.ReturnRetryScheduler.new({
			Config = b.RetryPolicies.Return,
		}))
		local destinationPolicy = own(owned, "ReturnDestinationPolicy",
			Modules.ReturnDestinationPolicy.new(config))
		local transferConfig = table.clone(b.ReturnTransferConfig)
		transferConfig.LobbyPlaceId = config.LobbyPlaceId
		local transferBackend = own(owned, "ReturnTransferBackend", Modules.ReturnTransferBackend.new({
			TeleportService = dependencies.TeleportService,
			Players = dependencies.Players,
			HttpService = dependencies.HttpService,
			Config = transferConfig,
			Clock = os.time,
			Logger = b.Logger,
		}))
		local transferBackendLifecycle = own(owned, "ReturnTransferBackendLifecycle",
			lifecycleAdapter("ReturnTransferBackend", transferBackend, "Started"))
		local returnCoordinator = own(owned, "ReturnToHubCoordinator", Modules.ReturnToHubCoordinator.new({
			Repository = resultsRepository,
			Players = dependencies.Players,
			HttpService = dependencies.HttpService,
			DestinationPolicy = destinationPolicy,
			TransferBackend = transferBackend,
			ScheduleRetry = returnRetry:GetCallback(),
		}))

		local resultRetry = own(owned, "ResultRetryScheduler", Modules.ResultRetryScheduler.new({
			Config = b.RetryPolicies.Result,
		}))
		local matchService = own(owned, "MatchService", Modules.MatchService.new({
			Players = dependencies.Players,
			Config = config,
			RoleService = roleService,
			MapLoader = mapLoader,
			MapHazardService = hazards,
			WildfireSpreadService = wildfire,
			DisasterEffectCatalog = Modules.DisasterEffectCatalog,
			MonsterEffectCatalog = Modules.MonsterEffectCatalog,
			ObjectiveService = objectives,
			RewardService = rewardService,
			MatchResultsService = resultService,
			ReturnToHubCoordinator = returnCoordinator,
			SurvivorStateService = survivorState,
			CombatService = combat,
			ThreatService = threatService,
			MatchOutcomeCoordinator = outcomeCoordinator,
			SurvivorStateConfigProvider = survivorStateConfig,
			CombatConfigProvider = combatConfig,
			ResultSnapshotBuilder = Modules.MatchResultSnapshotBuilder,
			OperationIdFactory = b.OperationIdFactory,
			ScheduleDisconnectExpiry = b.ScheduleDisconnectExpiry,
			ScheduleDisconnectRecoveryRetry = b.ScheduleDisconnectRecoveryRetry,
			ScheduleCleanupRetry = b.ScheduleCleanupRetry,
			ScheduleResultRetry = resultRetry:GetCallback(),
			Clock = os.time,
		}))

		local disasterController = own(owned, "DisasterControllerService", Modules.DisasterControllerService.new({
			Players = dependencies.Players,
			ReplicatedStorage = dependencies.ReplicatedStorage,
			RoleService = roleService,
			MatchService = matchService,
			MapHazardService = hazards,
			DisasterEffectCatalog = Modules.DisasterEffectCatalog,
			HttpService = dependencies.HttpService,
			Clock = os.time,
			MonotonicClock = os.clock,
		}))
		local monsterController = own(owned, "MonsterControllerService", Modules.MonsterControllerService.new({
			Players = dependencies.Players,
			ReplicatedStorage = dependencies.ReplicatedStorage,
			RoleService = roleService,
			MatchService = matchService,
			MapHazardService = hazards,
			MonsterEffectCatalog = Modules.MonsterEffectCatalog,
			HttpService = dependencies.HttpService,
			Clock = os.time,
			MonotonicClock = os.clock,
		}))
		local objectiveInteractions = own(owned, "ObjectiveInteractionAdapter", Modules.ObjectiveInteractionAdapter.new({
			Players = dependencies.Players,
			Workspace = dependencies.Workspace,
			ObjectiveService = objectives,
			RoleService = roleService,
			MatchService = matchService,
			HttpService = dependencies.HttpService,
			MonotonicClock = os.clock,
		}))
		local escapeCoordinator = own(owned, "EscapeCoordinator", Modules.EscapeCoordinator.new({
			Players = dependencies.Players,
			ObjectiveService = objectives,
			SurvivorStateService = survivorState,
			RoleService = roleService,
			MatchService = matchService,
			HttpService = dependencies.HttpService,
			MonotonicClock = os.clock,
		}))
		local function requireSet(okValue: any, reason: any, label: string)
			if okValue ~= true then error(label .. ":" .. tostring(reason or okValue)) end
		end
		local setOk, setReason = matchService:SetDisasterControllerService(disasterController)
		requireSet(setOk, setReason, "DisasterControllerBinding")
		setOk, setReason = matchService:SetMonsterControllerService(monsterController)
		requireSet(setOk, setReason, "MonsterControllerBinding")
		setOk, setReason = matchService:SetObjectiveInteractionAdapter(objectiveInteractions)
		requireSet(setOk, setReason, "ObjectiveInteractionBinding")
		setOk, setReason = matchService:SetEscapeCoordinator(escapeCoordinator)
		requireSet(setOk, setReason, "EscapeCoordinatorBinding")

		local controllerRuntime = {
			_started = false,
			_destroyed = false,
		}
		function controllerRuntime:Start()
			if self._destroyed then return false, "ServiceUnavailable" end
			if self._started then return false, "AlreadyStarted" end
			local disasterStarted, disasterReason = disasterController:Start()
			if disasterStarted ~= true then return false, disasterReason or "DisasterControllerStartFailed" end
			local monsterStarted, monsterReason = monsterController:Start()
			if monsterStarted ~= true then
				disasterController:Destroy()
				return false, monsterReason or "MonsterControllerStartFailed"
			end
			self._started = true
			return true, nil
		end
		function controllerRuntime:Destroy()
			if self._destroyed then return true, nil end
			local failures = {}
			for _, controller in ipairs({ monsterController, disasterController }) do
				local okDestroy, resultDestroy, reasonDestroy = pcall(function() return controller:Destroy() end)
				if not okDestroy or resultDestroy == false then
					table.insert(failures, tostring(reasonDestroy or resultDestroy))
				end
			end
			if #failures > 0 then return false, table.concat(failures, ";") end
			self._destroyed = true
			return true, nil
		end
		own(owned, "MatchThreatControllers", controllerRuntime)

		local matchStartRetry = own(owned, "MatchStartRetryScheduler", Modules.MatchStartRetryScheduler.new({
			Config = b.RetryPolicies.MatchStart,
		}))
		local gameplayBindings = b.GameplayRuntime
		local gameplayFactory = own(owned, "GameplayRuntimeFactory", Modules.GameplayRuntimeFactory.new({
			Modules = {
				GameplayCatalog = Modules.GameplayCatalog,
				MapResourceDefinitionCompiler = Modules.MapResourceDefinitionCompiler,
				InventoryService = Modules.InventoryService,
				ResourceService = Modules.ResourceService,
				CraftingService = Modules.CraftingService,
				ShelterService = Modules.ShelterService,
				TrustedInteractionAdapter = Modules.TrustedInteractionAdapter,
				MovementValidator = Modules.MovementValidator,
			},
			BindingsProvider = function()
				return "Ready", gameplayBindings, nil
			end,
			Players = dependencies.Players,
			Workspace = dependencies.Workspace,
			RunService = dependencies.RunService,
			MatchService = matchService,
			MapLoader = mapLoader,
			RoleService = roleService,
			MapHazardService = hazards,
			ObjectiveService = objectives,
			HttpService = dependencies.HttpService,
			Clock = os.clock,
			Logger = b.Logger,
		}))
		local gameplayRuntime = own(owned, "GameplayRuntimeService", Modules.GameplayRuntimeService.new({
			CreateRuntime = function(matchRecord, currentMatchService, snapshot)
				return gameplayFactory:CreateRuntime(matchRecord, currentMatchService, snapshot)
			end,
		}))

		local matchRuntime = own(owned, "MatchRuntimeService", Modules.MatchRuntimeService.new({
			Players = dependencies.Players,
			MatchArrivalService = dependencies.MatchArrivalService,
			ProfileSessionService = dependencies.ProfileSessionService,
			MatchService = matchService,
			GameplayRuntimeService = gameplayRuntime,
			StartRetryScheduler = matchStartRetry,
			RewardService = rewardService,
			Logger = b.Logger,
		}))
		local clientRuntime = own(owned, "MatchPlaceClientRuntime", Modules.MatchPlaceClientRuntime.new({
			Players = dependencies.Players,
			ReplicatedStorage = dependencies.ReplicatedStorage,
			HttpService = dependencies.HttpService,
			MatchService = matchService,
			MatchArrivalService = dependencies.MatchArrivalService,
			MatchConfigVersion = config.MatchConfigVersion,
			ProtocolVersion = b.ClientProtocolVersion,
			Clock = os.time,
		}))

		return {
			Services = {
				MatchService = matchService,
				MatchRuntimeService = matchRuntime,
				MatchSnapshotPublisher = clientRuntime,
				MatchResultsService = resultService,
				RewardService = rewardService,
				ReturnToHubCoordinator = returnCoordinator,
				GameplayRuntimeService = gameplayRuntime,
				MatchThreatControllers = controllerRuntime,
				ReturnTransferBackend = transferBackendLifecycle,
			},
			Owned = owned,
			Ready = true,
			ApprovalRecordId = b.ApprovalRecordId,
		}
	end)

	if not ok or typeof(result) ~= "table" then
		local cleanupOk, cleanupReason = destroyOwned(owned)
		local reason = tostring(result)
		if not cleanupOk then reason ..= ":PartialCleanup:" .. tostring(cleanupReason) end
		return nil, "MatchPlaceCompositionFailed:" .. reason
	end

	return setmetatable({
		Services = result.Services,
		_owned = result.Owned,
		Ready = result.Ready,
		ApprovalRecordId = result.ApprovalRecordId,
		_destroyed = false,
	}, Composition), nil
end

return Factory
