--!strict
-- AFTERLIFE | MatchPlaceBootstrap
-- Admits only players whose transfer is confirmed by the durable backend record.

local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Services = ServerScriptService:WaitForChild("AfterlifeServices")
local Config = require(Services:WaitForChild("MultiplayerConfig"))
local MatchBackendModule = require(Services:WaitForChild("MatchBackend"))
local MatchArrivalServiceModule = require(Services:WaitForChild("MatchArrivalService"))
local PlayerDataServiceModule = require(Services:WaitForChild("PlayerDataService"))
local ProfileSessionServiceModule = require(Services:WaitForChild("PlayerProfileSessionService"))
local MonetizationServiceModule = require(Services:WaitForChild("MonetizationService"))
local MonetizationCatalog = require(Services:WaitForChild("MonetizationCatalog"))
local MapLoaderModule = require(Services:WaitForChild("MapLoader"))
local MapHazardServiceModule = require(Services:WaitForChild("MapHazardService"))
local DisasterControllerServiceModule = require(Services:WaitForChild("DisasterControllerService"))
local WildfireSpreadServiceModule = require(Services:WaitForChild("WildfireSpreadService"))
local MonsterControllerServiceModule = require(Services:WaitForChild("MonsterControllerService"))
local MonsterEffectCatalog = require(Services:WaitForChild("MonsterEffectCatalog"))
local ObjectiveInteractionAdapterModule = require(Services:WaitForChild("ObjectiveInteractionAdapter"))
local EscapeCoordinatorModule = require(Services:WaitForChild("EscapeCoordinator"))
local DisasterEffectCatalog = require(Services:WaitForChild("DisasterEffectCatalog"))
local RoleHistoryStoreModule = require(Services:WaitForChild("RoleHistoryStore"))
local RoleServiceModule = require(Services:WaitForChild("RoleService"))
local ObjectiveServiceModule = require(Services:WaitForChild("ObjectiveService"))
local RewardServiceModule = require(Services:WaitForChild("RewardService"))
local MatchServiceModule = require(Services:WaitForChild("MatchService"))
local MatchRuntimeServiceModule = require(Services:WaitForChild("MatchRuntimeService"))

local rewardPolicyScript = Services:FindFirstChild("RewardPolicy")
local disconnectPolicyScript = Services:FindFirstChild("DisconnectPolicy")
if rewardPolicyScript == nil or not rewardPolicyScript:IsA("ModuleScript") then
	error("AFTERLIFE MatchPlace requires an approved RewardPolicy ModuleScript")
end
if disconnectPolicyScript == nil or not disconnectPolicyScript:IsA("ModuleScript") then
	error("AFTERLIFE MatchPlace requires an approved DisconnectPolicy ModuleScript")
end
local RewardPolicy = require(rewardPolicyScript)
local DisconnectPolicy = require(disconnectPolicyScript)
if typeof(RewardPolicy) ~= "table" or typeof(RewardPolicy.CalculateMatchReward) ~= "function" then
	error("AFTERLIFE RewardPolicy must expose CalculateMatchReward")
end
if typeof(DisconnectPolicy) ~= "function" then
	error("AFTERLIFE DisconnectPolicy must return a function")
end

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
if runtimeLock ~= nil then
	error("AFTERLIFE MatchPlace runtime is already initialized")
end
runtimeLock = Instance.new("Folder")
runtimeLock.Name = "AFTERLIFE_MATCH_RUNTIME_LOCK"
runtimeLock.Parent = ServerScriptService

local backend = nil
local playerDataService = nil
local arrivalService = nil
local profileSessionService = nil
local monetizationService = nil
local roleHistoryStore = nil
local mapLoader = nil
local mapHazardService = nil
local wildfireSpreadService = nil
local roleService = nil
local objectiveService = nil
local rewardService = nil
local matchService = nil
local objectiveInteractionAdapter = nil
local escapeCoordinator = nil
local disasterControllerService = nil
local monsterControllerService = nil
local matchRuntimeService = nil

local function cleanup()
	-- Stop event producers before destroying the services they can call.
	if matchRuntimeService then pcall(function() matchRuntimeService:Destroy() end) end
	if matchService then pcall(function() matchService:Destroy() end) end
	if escapeCoordinator then pcall(function() escapeCoordinator:Destroy() end) end
	if objectiveInteractionAdapter then pcall(function() objectiveInteractionAdapter:Destroy() end) end
	if disasterControllerService then pcall(function() disasterControllerService:Destroy() end) end
	if monsterControllerService then pcall(function() monsterControllerService:Destroy() end) end
	if rewardService then pcall(function() rewardService:Destroy() end) end
	if objectiveService then pcall(function() objectiveService:Destroy() end) end
	if roleService then pcall(function() roleService:Destroy() end) end
	if wildfireSpreadService then pcall(function() wildfireSpreadService:Destroy() end) end
	if mapHazardService then pcall(function() mapHazardService:Destroy() end) end
	if mapLoader then pcall(function() mapLoader:Destroy() end) end
	if roleHistoryStore then pcall(function() roleHistoryStore:Destroy() end) end
	if monetizationService then pcall(function() monetizationService:Destroy() end) end
	if profileSessionService then pcall(function() profileSessionService:Destroy() end) end
	if arrivalService then pcall(function() arrivalService:Destroy() end) end
	if playerDataService then pcall(function() playerDataService:Destroy() end) end
	if backend then pcall(function() backend:Destroy() end) end
	if runtimeLock.Parent ~= nil then runtimeLock:Destroy() end
end

local ok, startupError = pcall(function()
	backend = MatchBackendModule.new({
		TeleportService = TeleportService,
		Players = Players,
		HttpService = HttpService,
		DataStoreService = DataStoreService,
		Config = Config,
		Clock = os.time,
	})
	playerDataService = PlayerDataServiceModule.new({
		Players = Players,
		DataStoreService = DataStoreService,
		Clock = os.time,
	})
	arrivalService = MatchArrivalServiceModule.new({
		Players = Players,
		Backend = backend,
		PrivateServerId = game.PrivateServerId,
		PlaceId = game.PlaceId,
		ExpectedPlaceId = Config.MatchPlaceId,
		ExpectedSourcePlaceId = Config.LobbyPlaceId,
		ExpectedGameId = game.GameId,
		RetryAttempts = 5,
		RetryBaseDelaySeconds = 1,
	})
	profileSessionService = ProfileSessionServiceModule.new({
		Players = Players,
		PlayerDataService = playerDataService,
		Mode = "Match",
		MatchArrivalService = arrivalService,
	})
	local profilesStarted, profileStartReason = profileSessionService:Start()
	if not profilesStarted then error("Player profile sessions failed: " .. tostring(profileStartReason)) end

	monetizationService = MonetizationServiceModule.new({
		MarketplaceService = MarketplaceService,
		Players = Players,
		PlayerDataService = playerDataService,
		ProfileSessionService = profileSessionService,
		ProductCatalog = MonetizationCatalog.DeveloperProducts,
		GamePassCatalog = MonetizationCatalog.GamePasses,
	})
	local monetizationStarted, monetizationStartReason = monetizationService:Start()
	if not monetizationStarted then error("Monetization service failed: " .. tostring(monetizationStartReason)) end

	-- Construct the gameplay dependency graph before opening player admission.
	roleHistoryStore = RoleHistoryStoreModule.new({
		DataStoreService = DataStoreService,
		Clock = os.time,
	})
	mapLoader = MapLoaderModule.new({
		ServerStorage = ServerStorage,
		Workspace = Workspace,
		TemplateFolderName = "AfterlifeMaps",
	})
	mapHazardService = MapHazardServiceModule.new({
		Clock = os.time,
	})
	wildfireSpreadService = WildfireSpreadServiceModule.new({
		MapHazardService = mapHazardService,
		HttpService = HttpService,
		Clock = os.time,
	})
	roleService = RoleServiceModule.new({
		Players = Players,
		Config = Config,
		HistoryStore = roleHistoryStore,
		Clock = os.time,
	})
	objectiveService = ObjectiveServiceModule.new({
		Players = Players,
		MapLoader = mapLoader,
		RoleService = roleService,
		Clock = os.time,
	})
	rewardService = RewardServiceModule.new({
		PlayerDataService = playerDataService,
		RewardPolicy = RewardPolicy,
	})
	matchService = MatchServiceModule.new({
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
		DisconnectPolicy = DisconnectPolicy,
		Clock = os.time,
	})
	objectiveInteractionAdapter = ObjectiveInteractionAdapterModule.new({
		ObjectiveService = objectiveService,
		RoleService = roleService,
		MatchService = matchService,
		HttpService = HttpService,
		MonotonicClock = os.clock,
	})
	local interactionsAttached, interactionsAttachReason = matchService:SetObjectiveInteractionAdapter(objectiveInteractionAdapter)
	if not interactionsAttached then error("Objective interaction adapter attachment failed: " .. tostring(interactionsAttachReason)) end
	escapeCoordinator = EscapeCoordinatorModule.new({
		Players = Players,
		ObjectiveService = objectiveService,
		RoleService = roleService,
		MatchService = matchService,
		HttpService = HttpService,
		MonotonicClock = os.clock,
	})
	local escapeAttached, escapeAttachReason = matchService:SetEscapeCoordinator(escapeCoordinator)
	if not escapeAttached then error("Escape coordinator attachment failed: " .. tostring(escapeAttachReason)) end

	disasterControllerService = DisasterControllerServiceModule.new({
		Players = Players,
		ReplicatedStorage = ReplicatedStorage,
		RoleService = roleService,
		MatchService = matchService,
		MapHazardService = mapHazardService,
		DisasterEffectCatalog = DisasterEffectCatalog,
		HttpService = HttpService,
		Clock = os.time,
		MonotonicClock = os.clock,
	})
	local controllerAttached, controllerAttachReason = matchService:SetDisasterControllerService(disasterControllerService)
	if not controllerAttached then error("Disaster controller attachment failed: " .. tostring(controllerAttachReason)) end
	local controllerStarted, controllerStartReason = disasterControllerService:Start()
	if not controllerStarted then error("Disaster controller service failed: " .. tostring(controllerStartReason)) end

	monsterControllerService = MonsterControllerServiceModule.new({
		Players = Players,
		ReplicatedStorage = ReplicatedStorage,
		RoleService = roleService,
		MatchService = matchService,
		MapHazardService = mapHazardService,
		MonsterEffectCatalog = MonsterEffectCatalog,
		HttpService = HttpService,
		Clock = os.time,
		MonotonicClock = os.clock,
	})
	local monsterAttached, monsterAttachReason = matchService:SetMonsterControllerService(monsterControllerService)
	if not monsterAttached then error("Monster controller attachment failed: " .. tostring(monsterAttachReason)) end
	local monsterStarted, monsterStartReason = monsterControllerService:Start()
	if not monsterStarted then error("Monster controller service failed: " .. tostring(monsterStartReason)) end

	matchRuntimeService = MatchRuntimeServiceModule.new({
		Players = Players,
		MatchArrivalService = arrivalService,
		ProfileSessionService = profileSessionService,
		MatchService = matchService,
	})
	local runtimeStarted, runtimeStartReason = matchRuntimeService:Start()
	if not runtimeStarted then error("Match runtime service failed: " .. tostring(runtimeStartReason)) end

	-- Arrival starts last: roster events cannot fire before all consumers exist.
	local started, startReason = arrivalService:Start()
	if not started then error("Match arrival service failed: " .. tostring(startReason)) end
end)

if not ok then
	cleanup()
	error(startupError)
end

game:BindToClose(cleanup)
