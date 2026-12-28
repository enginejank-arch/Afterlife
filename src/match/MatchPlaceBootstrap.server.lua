--!strict
-- AFTERLIFE | MatchPlaceBootstrap
-- Composes transfer admission, profile leases, gameplay, immutable results,
-- durable rewards and per-player return in one reserved MatchPlace server.

local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Services = ServerScriptService:WaitForChild("RuinedSeason"):WaitForChild("Services")
local Config = require(Services:WaitForChild("MultiplayerConfig"))
local MapCatalog = require(Services:WaitForChild("MapCatalog"))

local MatchRecordRepositoryModule = require(Services:WaitForChild("MatchRecordRepository"))
local MatchResultsRepositoryModule = require(Services:WaitForChild("MatchResultsRepository"))
local MatchBackendModule = require(Services:WaitForChild("MatchBackend"))
local MatchArrivalServiceModule = require(Services:WaitForChild("MatchArrivalService"))
local PlayerDataServiceModule = require(Services:WaitForChild("PlayerDataService"))
local ProfileSessionServiceModule = require(Services:WaitForChild("PlayerProfileSessionService"))
local MonetizationServiceModule = require(Services:WaitForChild("MonetizationService"))
local MonetizationCatalog = require(Services:WaitForChild("MonetizationCatalog"))

local RoleHistoryStoreModule = require(Services:WaitForChild("RoleHistoryStore"))
local RoleServiceModule = require(Services:WaitForChild("RoleService"))
local MapLoaderModule = require(Services:WaitForChild("MapLoader"))
local MapHazardServiceModule = require(Services:WaitForChild("MapHazardService"))
local WildfireSpreadServiceModule = require(Services:WaitForChild("WildfireSpreadService"))
local ObjectiveServiceModule = require(Services:WaitForChild("ObjectiveService"))
local DisasterControllerServiceModule = require(Services:WaitForChild("DisasterControllerService"))
local MonsterControllerServiceModule = require(Services:WaitForChild("MonsterControllerService"))
local ObjectiveInteractionAdapterModule = require(Services:WaitForChild("ObjectiveInteractionAdapter"))
local EscapeCoordinatorModule = require(Services:WaitForChild("EscapeCoordinator"))
local MatchServiceModule = require(Services:WaitForChild("MatchService"))
local MatchRuntimeServiceModule = require(Services:WaitForChild("MatchRuntimeService"))

local RewardPolicy = require(Services:WaitForChild("RewardPolicy"))
local RewardServiceModule = require(Services:WaitForChild("RewardService"))
local MatchResultsServiceModule = require(Services:WaitForChild("MatchResultsService"))
local DisconnectPolicy = require(Services:WaitForChild("DisconnectPolicy"))
local ReturnDestinationPolicy = require(Services:WaitForChild("ReturnDestinationPolicy"))
local ReturnTransferBackendModule = require(Services:WaitForChild("ReturnTransferBackend"))
local ReturnToHubCoordinatorModule = require(Services:WaitForChild("ReturnToHubCoordinator"))
local DisasterEffectCatalog = require(Services:WaitForChild("DisasterEffectCatalog"))
local MonsterEffectCatalog = require(Services:WaitForChild("MonsterEffectCatalog"))

local validConfig, configReason = Config.Validate(Config)
if not validConfig then
	error("AFTERLIFE MatchPlace configuration blocks startup: " .. tostring(configReason))
end
if game.PlaceId ~= Config.MatchPlaceId then
	error("MatchPlaceBootstrap is running in the wrong PlaceId")
end
if game.PrivateServerId == "" or game.PrivateServerOwnerId ~= 0 then
	error("MatchPlace requires a reserved server")
end

local runtimeLock = ServerScriptService:FindFirstChild("AFTERLIFE_MATCH_RUNTIME_LOCK")
if runtimeLock ~= nil then error("AFTERLIFE MatchPlace runtime is already initialized") end
runtimeLock = Instance.new("Folder")
runtimeLock.Name = "AFTERLIFE_MATCH_RUNTIME_LOCK"
runtimeLock.Parent = ServerScriptService

local owned = {}
local function own(item: any)
	table.insert(owned, item)
	return item
end

local function scheduleRetry(_key: string, attempt: number, callback: () -> ())
	local delaySeconds = math.min(30, 2 ^ math.min(attempt, 5)) * (0.8 + math.random() * 0.4)
	task.delay(delaySeconds, callback)
	return true
end

local function cleanup()
	for index = #owned, 1, -1 do
		local item = owned[index]
		pcall(function() item:Destroy() end)
	end
	table.clear(owned)
	if runtimeLock.Parent ~= nil then runtimeLock:Destroy() end
end

local ok, startupError = pcall(function()
	local matchRecordRepository = own(MatchRecordRepositoryModule.new({
		DataStoreService = DataStoreService,
	}))
	local matchResultsRepository = own(MatchResultsRepositoryModule.new({
		DataStoreService = DataStoreService,
		AllowedReturnPlaceId = Config.LobbyPlaceId,
		Clock = os.time,
	}))
	local backend = own(MatchBackendModule.new({
		TeleportService = TeleportService,
		Players = Players,
		HttpService = HttpService,
		MatchRecordRepository = matchRecordRepository,
		Config = Config,
		Clock = os.time,
	}))
	local playerDataService = own(PlayerDataServiceModule.new({
		Players = Players,
		DataStoreService = DataStoreService,
		HttpService = HttpService,
		Clock = os.time,
	}))
	local arrivalService = own(MatchArrivalServiceModule.new({
		Players = Players,
		Backend = backend,
		PrivateServerId = game.PrivateServerId,
		PlaceId = game.PlaceId,
		ExpectedPlaceId = Config.MatchPlaceId,
		ExpectedSourcePlaceId = Config.LobbyPlaceId,
		ExpectedGameId = game.GameId,
		RetryAttempts = 5,
		RetryBaseDelaySeconds = 1,
	}))
	local profileSessionService = own(ProfileSessionServiceModule.new({
		Players = Players,
		PlayerDataService = playerDataService,
		Mode = "Match",
		MatchArrivalService = arrivalService,
	}))
	local profilesStarted, profileStartReason = profileSessionService:Start()
	if not profilesStarted then error("Player profile sessions failed: " .. tostring(profileStartReason)) end

	local rewardService = own(RewardServiceModule.new({
		PlayerDataService = playerDataService,
		Repository = matchResultsRepository,
		ProfileSessionService = profileSessionService,
		Players = Players,
		HttpService = HttpService,
	}))
	local rewardsStarted, rewardStartReason = rewardService:Start()
	if not rewardsStarted then error("Reward recovery service failed: " .. tostring(rewardStartReason)) end

	local returnTransferBackend = own(ReturnTransferBackendModule.new({
		TeleportService = TeleportService,
		Players = Players,
		Repository = matchResultsRepository,
		Config = Config,
	}))
	local returnCoordinator = own(ReturnToHubCoordinatorModule.new({
		Repository = matchResultsRepository,
		Players = Players,
		HttpService = HttpService,
		DestinationPolicy = ReturnDestinationPolicy,
		TransferBackend = returnTransferBackend,
		ScheduleRetry = scheduleRetry,
	}))

	local resultsService = own(MatchResultsServiceModule.new({
		Repository = matchResultsRepository,
		RewardPolicy = RewardPolicy,
		HttpService = HttpService,
		Clock = os.time,
	}))

	local roleHistoryStore = own(RoleHistoryStoreModule.new({
		DataStoreService = DataStoreService,
		Clock = os.time,
	}))
	local roleService = own(RoleServiceModule.new({
		Players = Players,
		Config = Config,
		HistoryStore = roleHistoryStore,
		Clock = os.time,
	}))
	local mapLoader = own(MapLoaderModule.new({
		ServerStorage = ServerStorage,
		Workspace = workspace,
	}))
	local mapHazardService = own(MapHazardServiceModule.new({ Clock = os.time }))
	local wildfireSpreadService = own(WildfireSpreadServiceModule.new({
		MapHazardService = mapHazardService,
		HttpService = HttpService,
		Clock = os.time,
	}))
	local objectiveService = own(ObjectiveServiceModule.new({
		Players = Players,
		MapLoader = mapLoader,
		RoleService = roleService,
		Clock = os.time,
	}))

	local matchService = own(MatchServiceModule.new({
		Players = Players,
		Config = Config,
		RoleService = roleService,
		MapLoader = mapLoader,
		MapHazardService = mapHazardService,
		WildfireSpreadService = wildfireSpreadService,
		DisasterEffectCatalog = DisasterEffectCatalog,
		MonsterEffectCatalog = MonsterEffectCatalog,
		ObjectiveService = objectiveService,
		RewardService = rewardService,
		MatchResultsService = resultsService,
		ReturnToHubCoordinator = returnCoordinator,
		DisconnectPolicy = function(matchId, userId, phase)
			return DisconnectPolicy.Resolve(matchId, userId, phase)
		end,
		Clock = os.time,
	}))

	local disasterController = own(DisasterControllerServiceModule.new({
		Players = Players,
		ReplicatedStorage = ReplicatedStorage,
		RoleService = roleService,
		MatchService = matchService,
		MapHazardService = mapHazardService,
		DisasterEffectCatalog = DisasterEffectCatalog,
		HttpService = HttpService,
		Clock = os.time,
		MonotonicClock = os.clock,
	}))
	local monsterController = own(MonsterControllerServiceModule.new({
		Players = Players,
		ReplicatedStorage = ReplicatedStorage,
		RoleService = roleService,
		MatchService = matchService,
		MapHazardService = mapHazardService,
		MonsterEffectCatalog = MonsterEffectCatalog,
		HttpService = HttpService,
		Clock = os.time,
		MonotonicClock = os.clock,
	}))
	local objectiveInteractionAdapter = own(ObjectiveInteractionAdapterModule.new({
		ObjectiveService = objectiveService,
		RoleService = roleService,
		MatchService = matchService,
		HttpService = HttpService,
		MonotonicClock = os.clock,
	}))
	local escapeCoordinator = own(EscapeCoordinatorModule.new({
		Players = Players,
		ObjectiveService = objectiveService,
		RoleService = roleService,
		MatchService = matchService,
		HttpService = HttpService,
		MonotonicClock = os.clock,
	}))

	assert(matchService:SetDisasterControllerService(disasterController))
	assert(matchService:SetMonsterControllerService(monsterController))
	assert(matchService:SetObjectiveInteractionAdapter(objectiveInteractionAdapter))
	assert(matchService:SetEscapeCoordinator(escapeCoordinator))
	local matchServiceIndex = table.find(owned, matchService)
	if matchServiceIndex ~= nil then table.remove(owned, matchServiceIndex) end
	own(matchService)

	local matchRuntimeService = own(MatchRuntimeServiceModule.new({
		Players = Players,
		MatchArrivalService = arrivalService,
		ProfileSessionService = profileSessionService,
		MatchService = matchService,
		AdmissionTimeoutSeconds = 90,
		AdmissionFailureRecorder = function(matchRecord, reasonCode)
			return backend:MarkCompositeAdmissionFailed(
				matchRecord.MatchId, game.PrivateServerId, tostring(reasonCode)
			)
		end,
		AdmissionFailureHandler = function(matchRecord, reasonCode)
			local currentRecord, readReason = backend:GetCompositeMatchRecord(
				matchRecord.MatchId, game.PrivateServerId
			)
			if currentRecord == nil then return false, readReason or "AdmissionRecordReadPending" end
			local resultStatus, aggregate, resultReason = resultsService:FinalizeAdmissionFailure(
				currentRecord, tostring(reasonCode)
			)
			if resultStatus ~= "Finalized" and resultStatus ~= "AlreadyFinalized" then
				return false, resultReason or resultStatus
			end
			local returnStarted, _, returnReason = returnCoordinator:BeginReturn(currentRecord, aggregate)
			return returnStarted, returnReason
		end,
	}))
	local runtimeStarted, runtimeStartReason = matchRuntimeService:Start()
	if not runtimeStarted then error("Match runtime failed to start: " .. tostring(runtimeStartReason)) end

	local monetizationService = own(MonetizationServiceModule.new({
		MarketplaceService = MarketplaceService,
		HttpService = HttpService,
		CatalogVersion = MonetizationCatalog.Version,
		Players = Players,
		PlayerDataService = playerDataService,
		ProfileSessionService = profileSessionService,
		ProductCatalog = MonetizationCatalog.DeveloperProducts,
		GamePassCatalog = MonetizationCatalog.GamePasses,
	}))
	local monetizationStarted, monetizationStartReason = monetizationService:Start()
	if not monetizationStarted then error("Monetization service failed: " .. tostring(monetizationStartReason)) end

	local arrivalStarted, arrivalStartReason = arrivalService:Start()
	if not arrivalStarted then error("Match arrival service failed: " .. tostring(arrivalStartReason)) end
end)

if not ok then
	cleanup()
	error(startupError)
end

game:BindToClose(cleanup)
