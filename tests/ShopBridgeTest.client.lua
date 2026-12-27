--!strict
-- Client-side ShopBridge contract test. Uses a local mock BindableEvent with the exact
-- ShopController-owned name; the bridge must fire it and must not create a panel.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local ShopBridge = require(ReplicatedStorage:WaitForChild("RuinedSeasonLobbyClient"):WaitForChild("ShopBridge"))

local existing = playerGui:FindFirstChild("AfterlifeShop")
if existing then existing:Destroy() end

local shopGui = Instance.new("ScreenGui")
shopGui.Name = "AfterlifeShop"
shopGui.Parent = playerGui
local openRequest = Instance.new("BindableEvent")
openRequest.Name = "OpenShopRequest"
openRequest.Parent = shopGui

local opened = false
local connection = openRequest.Event:Connect(function()
	opened = true
end)

local bridge = ShopBridge.new(playerGui)
local success, reason = bridge:Open()
if success ~= true then
	error("ShopBridge failed to fire the existing event: " .. tostring(reason))
end
task.wait()
if not opened then
	error("ShopBridge did not fire OpenShopRequest")
end

local shopGuiCount = 0
for _, child in ipairs(playerGui:GetChildren()) do
	if child.Name == "AfterlifeShop" then shopGuiCount += 1 end
end
if shopGuiCount ~= 1 then
	error("ShopBridge created or duplicated the shop panel")
end

bridge:Destroy()
connection:Disconnect()
shopGui:Destroy()
print("ShopBridge client self-test: passed")
