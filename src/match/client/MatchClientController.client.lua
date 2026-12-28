--!strict
-- RUIN SEASON | MatchPlace client presentation bootstrap.
-- Remotes are server-created. The client never creates remotes or authoritative state.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local MatchClientState = require(script.Parent:WaitForChild("MatchClientState"))
local state = MatchClientState.new()

local REMOTE_NAMES = table.freeze({
	MatchSnapshot = "MatchSnapshot",
	MatchNotification = "MatchNotification",
	MatchStatusResponse = "MatchStatusResponse",
})

local gui = Instance.new("ScreenGui")
gui.Name = "RuinSeasonMatchHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.DisplayOrder = 20
gui.Parent = playerGui

local panel = Instance.new("Frame")
panel.Name = "MatchStatusPanel"
panel.AnchorPoint = Vector2.new(0, 0)
panel.Position = UDim2.fromOffset(18, 18)
panel.Size = UDim2.new(1, -36, 0, 88)
local sizeConstraint = Instance.new("UISizeConstraint")
sizeConstraint.MinSize = Vector2.new(200, 88)
sizeConstraint.MaxSize = Vector2.new(320, 88)
sizeConstraint.Parent = panel
panel.BackgroundColor3 = Color3.fromRGB(17, 24, 34)
panel.BackgroundTransparency = 0.12
panel.BorderSizePixel = 0
panel.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = panel

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(83, 101, 119)
stroke.Transparency = 0.25
stroke.Thickness = 1
stroke.Parent = panel

local title = Instance.new("TextLabel")
title.Name = "MapTitle"
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(14, 10)
title.Size = UDim2.new(1, -28, 0, 24)
title.Font = Enum.Font.GothamSemibold
title.TextSize = 16
title.TextColor3 = Color3.fromRGB(235, 239, 243)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "RUIN SEASON"
title.Parent = panel

local phase = Instance.new("TextLabel")
phase.Name = "MatchPhase"
phase.BackgroundTransparency = 1
phase.Position = UDim2.fromOffset(14, 39)
phase.Size = UDim2.new(1, -28, 0, 22)
phase.Font = Enum.Font.Gotham
phase.TextSize = 13
phase.TextColor3 = Color3.fromRGB(191, 204, 216)
phase.TextXAlignment = Enum.TextXAlignment.Left
phase.Text = "Connecting to match..."
phase.Parent = panel

local detail = Instance.new("TextLabel")
detail.Name = "MatchDetail"
detail.BackgroundTransparency = 1
detail.Position = UDim2.fromOffset(14, 62)
detail.Size = UDim2.new(1, -28, 0, 16)
detail.Font = Enum.Font.Gotham
detail.TextSize = 11
detail.TextColor3 = Color3.fromRGB(159, 176, 192)
detail.TextXAlignment = Enum.TextXAlignment.Left
detail.Text = "Waiting for authoritative server snapshot"
detail.Parent = panel

local function render()
	local view = state:GetView()
	if view.MatchId == nil then return end
	title.Text = string.upper(string.gsub(view.MapId or "MATCH", "([%l])([%u])", "%1 %2"))
	phase.Text = view.Phase or "Match state unavailable"
	local matchDomain = state:GetDomainSnapshot("Match")
	local payload = if matchDomain ~= nil then matchDomain.Payload else nil
	local ownRole = if typeof(payload) == "table" then payload.OwnRole else nil
	local roleLabel = if typeof(ownRole) == "string" then "Role " .. ownRole else "Role pending"
	detail.Text = string.format("Phase %d  |  %s  |  Map %s",
		view.PhaseRevision, roleLabel, view.MapVersion or "—")
end

local function bindRemote(remote: Instance)
	if not remote:IsA("RemoteEvent") then return end
	if remote.Name == REMOTE_NAMES.MatchSnapshot then
		remote.OnClientEvent:Connect(function(envelope)
			local accepted = state:ApplySnapshot(envelope)
			if accepted then render() end
		end)
	elseif remote.Name == REMOTE_NAMES.MatchNotification then
		remote.OnClientEvent:Connect(function(envelope)
			local accepted = state:ApplyNotification(envelope)
			if accepted then
				local view = state:GetView()
				detail.Text = string.format("%s updated · revision %d",
					view.LastNotification.DomainType, view.LastNotification.DomainRevision)
			end
		end)
	elseif remote.Name == REMOTE_NAMES.MatchStatusResponse then
		remote.OnClientEvent:Connect(function(envelope)
			state:ApplyResponse(envelope)
		end)
	end
end

local function scan(instance: Instance)
	if instance.Name == "MatchSnapshot"
		or instance.Name == "MatchNotification"
		or instance.Name == "MatchStatusResponse" then
		bindRemote(instance)
	end
end

for _, descendant in ipairs(ReplicatedStorage:GetDescendants()) do scan(descendant) end
ReplicatedStorage.DescendantAdded:Connect(scan)

-- No client-created remotes, no speculative domain payloads, and no local mutation
-- of health, inventory, objective progress, escape, role, reward or match outcome.
