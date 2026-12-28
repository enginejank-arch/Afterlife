--!strict
-- AFTERLIFE | MatchPlaceBootstrap
-- Admits only players whose transfer is confirmed by the durable backend record.

local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")

local Services = ServerScriptService:WaitForChild("AfterlifeServices")
local Config = require(Services:WaitForChild("MultiplayerConfig"))
local MapCatalog = require(Services:WaitForChild("MapCatalog"))
local MatchPlaceReadinessGate = require(Services:WaitForChild("MatchPlaceReadinessGate"))
local MatchBackendModule = require(Services:WaitForChild("MatchBackend"))
local MatchRecordRepositoryModule = require(Services:WaitForChild("MatchRecordRepository"))
local MatchArrivalServiceModule = require(Services:WaitForChild("MatchArrivalService"))
local PlayerDataServiceModule = require(Services:WaitForChild("PlayerDataService"))
local ProfileSessionServiceModule = require(Services:WaitForChild("PlayerProfileSessionService"))
local MonetizationServiceModule = require(Services:WaitForChild("MonetizationService"))
local MonetizationCatalog = require(Services:WaitForChild("MonetizationCatalog"))
local ShutdownCoordinatorModule = require(Services:WaitForChild("ShutdownCoordinator"))
local MatchPlaceStartupCoordinatorModule = require(Services:WaitForChild("MatchPlaceStartupCoordinator"))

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

local runtimeReady, readinessReport, readinessReason = MatchPlaceReadinessGate.Validate(Services, MapCatalog)
if not runtimeReady then
	local details = table.concat(readinessReport.Blockers, ",")
	if #readinessReport.MissingModules > 0 then
		details ..= "; missing=" .. table.concat(readinessReport.MissingModules, ",")
	end
	error("MatchPlace startup blocked: " .. tostring(readinessReason) .. " [" .. details .. "]")
end

local runtimeLock = ServerScriptService:FindFirstChild("AFTERLIFE_MATCH_RUNTIME_LOCK")
if runtimeLock ~= nil then
	error("AFTERLIFE MatchPlace runtime is already initialized")
end
runtimeLock = Instance.new("Folder")
runtimeLock.Name = "AFTERLIFE_MATCH_RUNTIME_LOCK"
runtimeLock.Parent = ServerScriptService

local backend = nil
local matchRecordRepository = nil
local playerDataService = nil
local arrivalService = nil
local profileSessionService = nil
local monetizationService = nil
local matchService = nil
local matchRuntimeService = nil
local matchSnapshotPublisher = nil
local matchResultsService = nil
local rewardService = nil
local returnCoordinator = nil
local gameplayRuntimeService = nil
local startupCoordinator = nil

local function cleanup(getRemainingSeconds: (() -> number)?): (boolean, string?)
	local failures = {}
	local function destroyOwned(service: any, name: string)
		if service == nil then return end
		local ok, result, reason = pcall(function()
			if service == playerDataService then
				local remaining = if typeof(getRemainingSeconds) == "function" then getRemainingSeconds() else nil
				return service:Destroy(remaining)
			end
			return service:Destroy()
		end)
		if not ok then
			table.insert(failures, name .. ":" .. tostring(result))
		elseif result == false then
			table.insert(failures, name .. ":" .. tostring(reason or "DestroyUnconfirmed"))
		end
	end
	-- Stop the admission producer first, then unwind the per-match runtime
	-- while its publication publisher and profile dependencies are still alive.
	destroyOwned(arrivalService, "MatchArrivalService")
	destroyOwned(monetizationService, "MonetizationService")
	destroyOwned(matchRuntimeService, "MatchRuntimeService")
	destroyOwned(matchSnapshotPublisher, "MatchSnapshotPublisher")
	destroyOwned(profileSessionService, "ProfileSessionService")
	destroyOwned(gameplayRuntimeService, "GameplayRuntimeService")
	destroyOwned(matchService, "MatchService")
	destroyOwned(rewardService, "RewardService")
	destroyOwned(matchResultsService, "MatchResultsService")
	destroyOwned(returnCoordinator, "ReturnToHubCoordinator")
	destroyOwned(playerDataService, "PlayerDataService")
	destroyOwned(backend, "MatchBackend")
	destroyOwned(matchRecordRepository, "MatchRecordRepository")
	if runtimeLock.Parent ~= nil then
		local lockOk, lockResult = pcall(function() runtimeLock:Destroy() end)
		if not lockOk then table.insert(failures, "RuntimeLock:" .. tostring(lockResult)) end
	end
	return #failures == 0, if #failures == 0 then nil else table.concat(failures, ";")
end

local shutdownCoordinator = nil
local ok, startupError = pcall(function()
	shutdownCoordinator = ShutdownCoordinatorModule.new({
		BindToClose = function(callback) game:BindToClose(callback) end,
		DrainBudgetSeconds = Config.ShutdownDrainBudgetSeconds,
		Clock = os.clock,
	})
	local drainRegistered, drainReason = shutdownCoordinator:RegisterDrain("MatchPlaceOwnedServices", 100, function(getRemainingSeconds)
		return cleanup(getRemainingSeconds)
	end)
	if not drainRegistered then error("MatchPlace shutdown drain registration failed: " .. tostring(drainReason)) end
	local shutdownStarted, shutdownReason = shutdownCoordinator:Start()
	if not shutdownStarted then error("MatchPlace shutdown coordinator failed to start: " .. tostring(shutdownReason)) end

	matchRecordRepository = MatchRecordRepositoryModule.new({ DataStoreService = DataStoreService })
	backend = MatchBackendModule.new({
		TeleportService = TeleportService,
		Players = Players,
		HttpService = HttpService,
		MatchRecordRepository = matchRecordRepository,
		Config = Config,
		Clock = os.time,
	})
	playerDataService = PlayerDataServiceModule.new({
		Players = Players,
		DataStoreService = DataStoreService,
		HttpService = HttpService,
		Clock = os.time,
		ShutdownDrainBudgetSeconds = Config.ShutdownDrainBudgetSeconds,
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
	monetizationService = MonetizationServiceModule.new({
		MarketplaceService = MarketplaceService,
		HttpService = HttpService,
		CatalogVersion = MonetizationCatalog.Version,
		Players = Players,
		PlayerDataService = playerDataService,
		ProfileSessionService = profileSessionService,
		ProductCatalog = MonetizationCatalog.DeveloperProducts,
		GamePassCatalog = MonetizationCatalog.GamePasses,
	})
	startupCoordinator = MatchPlaceStartupCoordinatorModule.new({
		Services = {
			MatchService = matchService,
			MatchRuntimeService = matchRuntimeService,
			MatchSnapshotPublisher = matchSnapshotPublisher,
			MatchResultsService = matchResultsService,
			RewardService = rewardService,
			ReturnToHubCoordinator = returnCoordinator,
			GameplayRuntimeService = gameplayRuntimeService,
			ProfileSessionService = profileSessionService,
			MonetizationService = monetizationService,
			MatchArrivalService = arrivalService,
		},
		AdmissionProducerName = "MatchArrivalService",
		RequiredServiceNames = {
			"MatchService",
			"MatchRuntimeService",
			"MatchSnapshotPublisher",
			"MatchResultsService",
			"RewardService",
			"ReturnToHubCoordinator",
			"GameplayRuntimeService",
		},
		-- All consumers subscribe before MatchArrivalService can emit RosterCompleted.
		StartOrder = {
			"ProfileSessionService",
			"MatchRuntimeService",
			"MatchSnapshotPublisher",
			"MonetizationService",
			"MatchArrivalService",
		},
	})
	local started, startReason = startupCoordinator:Start()
	if not started then
		error("MatchPlace composition/startup blocked: " .. tostring(startReason))
	end
end)

if not ok then
	local cleanupOk, cleanupReason = cleanup()
	if not cleanupOk then warn("MatchPlace startup cleanup incomplete: " .. tostring(cleanupReason)) end
	error(startupError)
end
