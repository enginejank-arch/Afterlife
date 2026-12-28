--!strict
-- AFTERLIFE | WaitingRoomBootstrap
-- Owns exactly one instance of each Waiting Room service.

local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local CollectionService = game:GetService("CollectionService")

local Services = script.Parent:WaitForChild("Services")
local Config = require(Services:WaitForChild("MultiplayerConfig"))
local LobbyServiceModule = require(Services:WaitForChild("LobbyService"))
local PartyServiceModule = require(Services:WaitForChild("PartyService"))
local MatchmakingQueueRepositoryModule = require(Services:WaitForChild("MatchmakingQueueRepository"))
local MatchmakingQueueAdmissionServiceModule = require(Services:WaitForChild("MatchmakingQueueAdmissionService"))
local MapCatalog = require(Services:WaitForChild("MapCatalog"))
local MapVoteServiceModule = require(Services:WaitForChild("MapVoteService"))
local PlayerDataServiceModule = require(Services:WaitForChild("PlayerDataService"))
local ProfileSessionServiceModule = require(Services:WaitForChild("PlayerProfileSessionService"))
local MonetizationServiceModule = require(Services:WaitForChild("MonetizationService"))
local MonetizationCatalog = require(Services:WaitForChild("MonetizationCatalog"))
local CosmeticCatalog = require(Services:WaitForChild("CosmeticCatalog"))
local CatalogPublicationValidator = require(Services:WaitForChild("CatalogPublicationValidator"))
local ShopServiceModule = require(Services:WaitForChild("ShopService"))
local JunctionShopAreaServiceModule = require(Services:WaitForChild("JunctionShopAreaService"))
local MatchBackendModule = require(Services:WaitForChild("MatchBackend"))
local MatchRecordRepositoryModule = require(Services:WaitForChild("MatchRecordRepository"))
local MatchCoordinatorModule = require(Services:WaitForChild("MatchCoordinator"))
local WaitingRoomServerModule = require(Services:WaitForChild("WaitingRoomServer"))
local ShutdownCoordinatorModule = require(Services:WaitForChild("ShutdownCoordinator"))
local OwnedServiceCleanupModule = require(Services:WaitForChild("OwnedServiceCleanup"))

local runtimeLock = ServerScriptService:FindFirstChild("AFTERLIFE_RUNTIME_LOCK")
if runtimeLock ~= nil then
	error("AFTERLIFE runtime is already initialized")
end
runtimeLock = Instance.new("Folder")
runtimeLock.Name = "AFTERLIFE_RUNTIME_LOCK"
runtimeLock.Parent = ServerScriptService

local owned = {}
local lobbyService = nil
local playerDataService = nil
local shutdownCoordinator = nil

local ownedCleanup = OwnedServiceCleanupModule.new({
	Steps = {
		{
			Name = "WaitingRoomOwnedServices",
			GetService = function() return owned end,
			ClearService = function() table.clear(owned) end,
			Destroy = function(services, getRemainingSeconds)
				-- The array is already in dependency-construction order. Destroy
				-- from the leaves upward and stop on the first uncertain teardown.
				-- Removed entries are confirmed destroyed; the failed owner and
				-- its dependencies remain for the next shutdown retry.
				while #services > 0 do
					local item = services[#services]
					local ok, result, reason = pcall(function()
						if item == lobbyService then return item:Destroy(true) end
						if item == playerDataService then
							local remaining = if typeof(getRemainingSeconds) == "function" then getRemainingSeconds() else nil
							return item:Destroy(remaining)
						end
						return item:Destroy()
					end)
					if not ok or result == false then
						return false, tostring(if ok then reason or result or "ServiceDestroyUnconfirmed" else result)
					end
					table.remove(services, #services)
				end
				return true, nil
			end,
		},
	},
	OnComplete = function()
		if runtimeLock.Parent ~= nil then
			local ok, reason = pcall(function() runtimeLock:Destroy() end)
			if not ok then return false, tostring(reason) end
		end
		return true, nil
	end,
})

local function cleanup(getRemainingSeconds: (() -> number)?): (boolean, string?)
	return ownedCleanup:Destroy(getRemainingSeconds)
end

local ok, startupError = pcall(function()
	local validConfig, configReason = Config.Validate(Config)
	if not validConfig then
		error("AFTERLIFE configuration blocks startup: " .. tostring(configReason))
	end
	shutdownCoordinator = ShutdownCoordinatorModule.new({
		BindToClose = function(callback) game:BindToClose(callback) end,
		DrainBudgetSeconds = Config.ShutdownDrainBudgetSeconds,
		Clock = os.clock,
	})
	local drainRegistered, drainReason = shutdownCoordinator:RegisterDrain("WaitingRoomOwnedServices", 100, function(getRemainingSeconds)
		return cleanup(getRemainingSeconds)
	end)
	if not drainRegistered then error("Shutdown drain registration failed: " .. tostring(drainReason)) end
	local shutdownStarted, shutdownReason = shutdownCoordinator:Start()
	if not shutdownStarted then error("Shutdown coordinator failed to start: " .. tostring(shutdownReason)) end
	if game.PlaceId ~= Config.LobbyPlaceId then
		error("WaitingRoomBootstrap is running in the wrong PlaceId")
	end

	local validCatalog, catalogReason = CatalogPublicationValidator.Validate(
		CosmeticCatalog,
		MonetizationCatalog.GamePasses
	)
	if not validCatalog then
		error("Cosmetic catalog blocks startup: " .. tostring(catalogReason))
	end

	lobbyService = LobbyServiceModule.new({
		Players = Players,
		HttpService = HttpService,
		Clock = os.clock,
		WallClock = os.time,
		InviteTtlSeconds = Config.InviteTtlSeconds,
		ReadinessPolicy = Config.ReadinessPolicy,
	})
	table.insert(owned, lobbyService)

	local partyService = PartyServiceModule.new({
		Players = Players,
		LobbyService = lobbyService,
		HttpService = HttpService,
		MapCatalog = MapCatalog,
		SourcePlaceId = game.PlaceId,
		SourceJobId = if game.JobId ~= "" then game.JobId else HttpService:GenerateGUID(false),
		InviteTtlSeconds = Config.InviteTtlSeconds,
		WallClock = os.time,
	})
	table.insert(owned, partyService)

	local queueRepository = MatchmakingQueueRepositoryModule.new({
		DataStoreService = DataStoreService,
		Config = Config,
		Clock = os.time,
		IsMapRuntimeReady = MapCatalog.IsRuntimeReady,
	})
	table.insert(owned, queueRepository)

	local queueAdmissionService = MatchmakingQueueAdmissionServiceModule.new({
		Players = Players,
		LobbyService = lobbyService,
		PartyService = partyService,
		Repository = queueRepository,
		-- Durable reservations are implemented, but the outbox consumer that creates
		-- a validated cross-lobby transfer is not. Never admit tickets that cannot
		-- progress to a real match; direct lobby start remains separate.
		DispatchConsumerReady = function() return false, "MatchmakingDispatchConsumerUnavailable" end,
	})
	table.insert(owned, queueAdmissionService)

	local mapVoteService = MapVoteServiceModule.new({
		Players = Players,
		LobbyService = lobbyService,
		Clock = os.clock,
	})
	table.insert(owned, mapVoteService)

	playerDataService = PlayerDataServiceModule.new({
		Players = Players,
		DataStoreService = DataStoreService,
		HttpService = HttpService,
		Clock = os.time,
		ShutdownDrainBudgetSeconds = Config.ShutdownDrainBudgetSeconds,
	})
	table.insert(owned, playerDataService)

	local profileSessionService = ProfileSessionServiceModule.new({
		Players = Players,
		PlayerDataService = playerDataService,
		Mode = "Lobby",
	})
	table.insert(owned, profileSessionService)
	local profilesStarted, profileStartReason = profileSessionService:Start()
	if not profilesStarted then error("Player profile sessions failed: " .. tostring(profileStartReason)) end

	local monetizationService = MonetizationServiceModule.new({
		MarketplaceService = MarketplaceService,
		HttpService = HttpService,
		CatalogVersion = MonetizationCatalog.Version,
		Players = Players,
		PlayerDataService = playerDataService,
		ProfileSessionService = profileSessionService,
		ProductCatalog = MonetizationCatalog.DeveloperProducts,
		GamePassCatalog = MonetizationCatalog.GamePasses,
	})
	table.insert(owned, monetizationService)
	local monetizationStarted, monetizationStartReason = monetizationService:Start()
	if not monetizationStarted then error("Monetization service failed: " .. tostring(monetizationStartReason)) end

	local shopService = ShopServiceModule.new({
		Players = Players,
		ReplicatedStorage = ReplicatedStorage,
		CollectionService = CollectionService,
		PlayerDataService = playerDataService,
		ProfileSessionService = profileSessionService,
		MonetizationService = monetizationService,
		GamePassCatalog = MonetizationCatalog.GamePasses,
		CommerceEnabled = MonetizationCatalog.CommerceEnabled,
		CosmeticCatalog = CosmeticCatalog,
		Clock = os.clock,
	})
	table.insert(owned, shopService)
	local shopStarted, shopStartReason = shopService:Start()
	if not shopStarted then error("Shop service failed: " .. tostring(shopStartReason)) end

	-- Start ShopService first so its tag listener binds the generated counter immediately.
	local shopAreaService = JunctionShopAreaServiceModule.new({
		Workspace = workspace,
		CollectionService = CollectionService,
	})
	table.insert(owned, shopAreaService)
	local shopAreaStarted, shopAreaStartReason = shopAreaService:Start()
	if not shopAreaStarted then error("Junction shop area failed: " .. tostring(shopAreaStartReason)) end

	local matchRecordRepository = MatchRecordRepositoryModule.new({ DataStoreService = DataStoreService })
	table.insert(owned, matchRecordRepository)
	local backend = MatchBackendModule.new({
		TeleportService = TeleportService,
		Players = Players,
		HttpService = HttpService,
		MatchRecordRepository = matchRecordRepository,
		Config = Config,
		Clock = os.time,
	})
	table.insert(owned, backend)

	local coordinator = MatchCoordinatorModule.new({
		Players = Players,
		LobbyService = lobbyService,
		PartyService = partyService,
		Backend = backend,
		Config = Config,
	})
	table.insert(owned, coordinator)

	local adapter = WaitingRoomServerModule.new({
		Players = Players,
		ReplicatedStorage = ReplicatedStorage,
		LobbyService = lobbyService,
		PartyService = partyService,
		QueueAdmissionService = queueAdmissionService,
		MatchCoordinator = coordinator,
		MapVoteService = mapVoteService,
		ProfileSessionService = profileSessionService,
		Config = Config,
		Clock = os.clock,
	})
	table.insert(owned, adapter)

	local started, startReason = adapter:Start()
	if not started then
		error("WaitingRoomServer failed to start: " .. tostring(startReason))
	end
end)

if not ok then
	local cleanupOk, cleanupReason = cleanup()
	if not cleanupOk then warn("WaitingRoomBootstrap startup cleanup incomplete: " .. tostring(cleanupReason)) end
	error(startupError)
end
