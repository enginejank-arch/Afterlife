--!strict
-- AFTERLIFE | MatchPlaceBootstrap
-- Admits only players whose transfer is confirmed by the durable backend record.

local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local DataStoreService = game:GetService("DataStoreService")

local Services = ServerScriptService:WaitForChild("AfterlifeServices")
local Config = require(Services:WaitForChild("MultiplayerConfig"))
local MatchBackendModule = require(Services:WaitForChild("MatchBackend"))
local MatchArrivalServiceModule = require(Services:WaitForChild("MatchArrivalService"))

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
local arrivalService = nil

local function cleanup()
	if arrivalService then pcall(function() arrivalService:Destroy() end) end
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
	local started, startReason = arrivalService:Start()
	if not started then error("Match arrival service failed: " .. tostring(startReason)) end
end)

if not ok then
	cleanup()
	error(startupError)
end

game:BindToClose(cleanup)
