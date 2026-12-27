--!strict
-- Ruined Season | Production client composition root.
-- Owns the lobby transport, snapshot store, controller, navigation and screen lifecycle.
-- ShopController remains an independent LocalScript and the only shop-panel owner.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LobbyFolder = script.Parent:WaitForChild("Lobby")
local LobbyRemoteGateway = require(LobbyFolder:WaitForChild("LobbyRemoteGateway"))
local LobbySnapshotStore = require(LobbyFolder:WaitForChild("LobbySnapshotStore"))
local LobbyController = require(LobbyFolder:WaitForChild("LobbyController"))
local LobbyNavigationController = require(LobbyFolder:WaitForChild("LobbyNavigationController"))
local ScreenRouter = require(LobbyFolder:WaitForChild("ScreenRouter"))
local ShopBridge = require(LobbyFolder:WaitForChild("ShopBridge"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gateway = LobbyRemoteGateway.new(ReplicatedStorage)
local store = LobbySnapshotStore.new()
local controller = LobbyController.new(gateway, store, player)
local navigation = LobbyNavigationController.new()
local shopBridge = ShopBridge.new(playerGui)

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "RuinedSeasonLobby"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = false
screenGui.DisplayOrder = 10
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

local router = ScreenRouter.new(screenGui, controller, navigation, shopBridge)
router:Mount()
controller:Start()

local destroyed = false
local function teardown()
	if destroyed then return end
	destroyed = true
	router:Destroy()
	controller:Destroy()
	store:Destroy()
	navigation:Destroy()
	shopBridge:Destroy()
	gateway:Destroy()
	if screenGui.Parent ~= nil then
		screenGui:Destroy()
	end
end

script.Destroying:Connect(teardown)
