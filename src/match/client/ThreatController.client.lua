--!strict
-- RUINED SEASON | Match threat-controller input surface.
-- The client renders only server-published abilities/regions and sends intent;
-- all role, phase, cooldown, region and effect validation remains server-owned.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local activeGui: ScreenGui? = nil
local statusLabel: TextLabel? = nil
local resultConnection: RBXScriptConnection? = nil
local regionList: ScrollingFrame? = nil
local refreshGeneration = 0

local function clearGui()
	if activeGui ~= nil then
		activeGui:Destroy()
		activeGui = nil
	end
	if resultConnection ~= nil then
		resultConnection:Disconnect()
		resultConnection = nil
	end
	statusLabel = nil
	regionList = nil
end

local function makeLabel(parent: Instance, name: string, text: string, height: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Size = UDim2.new(1, 0, 0, height)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Gotham
	label.Text = text
	label.TextColor3 = Color3.fromRGB(240, 240, 240)
	label.TextSize = 14
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent
	return label
end

local function makeButton(parent: Instance, name: string, text: string): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.Size = UDim2.new(1, -8, 0, 38)
	button.BackgroundColor3 = Color3.fromRGB(47, 49, 53)
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamMedium
	button.Text = text
	button.TextColor3 = Color3.fromRGB(245, 245, 245)
	button.TextSize = 14
	button.TextWrapped = true
	button.AutoButtonColor = true
	button.Selectable = true
	button.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 5)
	corner.Parent = button
	return button
end

local function makeList(parent: Instance, name: string, height: number): ScrollingFrame
	local frame = Instance.new("ScrollingFrame")
	frame.Name = name
	frame.Size = UDim2.new(1, 0, 0, height)
	frame.BackgroundColor3 = Color3.fromRGB(30, 32, 35)
	frame.BorderSizePixel = 0
	frame.ScrollBarThickness = 6
	frame.AutomaticCanvasSize = Enum.AutomaticSize.Y
	frame.CanvasSize = UDim2.new(0, 0, 0, 0)
	frame.Parent = parent
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 5)
	padding.PaddingBottom = UDim.new(0, 5)
	padding.PaddingLeft = UDim.new(0, 5)
	padding.PaddingRight = UDim.new(0, 5)
	padding.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 5)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 5)
	corner.Parent = frame
	return frame
end

local function clearList(list: ScrollingFrame)
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("GuiObject") and not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

local function showCatalog(catalog: any, controllerMode: string)
	clearGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "AfterlifeThreatController"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 30
	gui.Parent = playerGui
	activeGui = gui

	local panel = Instance.new("Frame")
	panel.Name = "ControllerPanel"
	panel.AnchorPoint = Vector2.new(1, 0)
	panel.Position = UDim2.new(1, -12, 0, 64)
	panel.Size = UDim2.fromOffset(330, 450)
	panel.BackgroundColor3 = Color3.fromRGB(20, 22, 25)
	panel.BorderSizePixel = 0
	panel.Parent = gui
	local panelCorner = Instance.new("UICorner")
	panelCorner.CornerRadius = UDim.new(0, 8)
	panelCorner.Parent = panel
	local panelPadding = Instance.new("UIPadding")
	panelPadding.PaddingTop = UDim.new(0, 10)
	panelPadding.PaddingBottom = UDim.new(0, 10)
	panelPadding.PaddingLeft = UDim.new(0, 10)
	panelPadding.PaddingRight = UDim.new(0, 10)
	panelPadding.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 7)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel

	makeLabel(panel, "Heading", controllerMode == "EnvironmentController"
		and ("DISASTER CONTROL  |  " .. tostring(catalog.MapId))
		or ("THREAT CONTROL  |  " .. tostring(catalog.MapId)), 30)
	statusLabel = makeLabel(panel, "Status", "Select an ability, then choose an allowed region.", 38)
	local abilityHeading = makeLabel(panel, "AbilityHeading", "ABILITIES", 20)
	abilityHeading.Font = Enum.Font.GothamBold
	local abilityList = makeList(panel, "AbilityList", 135)
	local regionHeading = makeLabel(panel, "RegionHeading", "TARGET REGION", 20)
	regionHeading.Font = Enum.Font.GothamBold
	regionList = makeList(panel, "RegionList", 135)

	local requestEventName = if controllerMode == "EnvironmentController"
		then "AfterlifeDisasterAbilityRequest"
		else "AfterlifeMonsterAbilityRequest"
	local resultEventName = if controllerMode == "EnvironmentController"
		then "AfterlifeDisasterAbilityResult"
		else "AfterlifeMonsterAbilityResult"
	local requestEvent = ReplicatedStorage:WaitForChild(requestEventName) :: RemoteEvent
	local resultEvent = ReplicatedStorage:WaitForChild(resultEventName) :: RemoteEvent

	local selectedAbility: any = nil
	for index, ability in ipairs(catalog.Abilities) do
		local button = makeButton(abilityList, "Ability_" .. tostring(index),
			ability.AbilityId .. "  |  CD " .. tostring(ability.CooldownSeconds) .. "s")
		button.LayoutOrder = index
		button.Activated:Connect(function()
			selectedAbility = ability
			if regionList == nil then return end
			clearList(regionList)
			if statusLabel ~= nil then
				statusLabel.Text = "Selected " .. ability.AbilityId .. ". Choose a valid region."
			end
			for regionIndex, regionId in ipairs(ability.AllowedRegions) do
				local regionButton = makeButton(regionList, "Region_" .. tostring(regionIndex), regionId)
				regionButton.LayoutOrder = regionIndex
				regionButton.Activated:Connect(function()
					if selectedAbility == nil then return end
					local requestId = HttpService:GenerateGUID(false)
					requestEvent:FireServer(selectedAbility.AbilityId, regionId, requestId)
					if statusLabel ~= nil then
						statusLabel.Text = "Requested " .. selectedAbility.AbilityId .. " in " .. regionId .. ". Waiting for server confirmation."
					end
				end)
			end
		end)
	end

	resultConnection = resultEvent.OnClientEvent:Connect(function(result)
		if statusLabel == nil or typeof(result) ~= "table" then return end
		if result.Status == "Accepted" then
			statusLabel.Text = "Accepted: " .. tostring(result.AbilityId) .. " in " .. tostring(result.RegionId) .. "."
		elseif result.Status == "Rejected" then
			statusLabel.Text = "Rejected: " .. tostring(result.Reason)
		else
			statusLabel.Text = "Controller response received."
		end
	end)
end

local function refresh()
	refreshGeneration += 1
	local generation = refreshGeneration
	task.spawn(function()
		if player:GetAttribute("AfterlifeRole") ~= "Threat" then
			clearGui()
			return
		end
		local controllerMode = player:GetAttribute("AfterlifeControllerMode")
		for _ = 1, 12 do
			if generation ~= refreshGeneration then return end
			if typeof(controllerMode) == "string" then break end
			task.wait(0.25)
			controllerMode = player:GetAttribute("AfterlifeControllerMode")
		end
		if controllerMode ~= "EmbodiedMonster" and controllerMode ~= "EnvironmentController" then
			clearGui()
			return
		end
		local functionName = if controllerMode == "EnvironmentController"
			then "AfterlifeDisasterCatalogRequest"
			else "AfterlifeMonsterCatalogRequest"
		local catalogFunction = ReplicatedStorage:WaitForChild(functionName, 10)
		if catalogFunction == nil or not catalogFunction:IsA("RemoteFunction") then
			clearGui()
			return
		end
		for _ = 1, 10 do
			if generation ~= refreshGeneration then return end
			local ok, catalog = pcall(function()
				return catalogFunction:InvokeServer()
			end)
			if ok and typeof(catalog) == "table" and catalog.Status == "Ready" then
				showCatalog(catalog, controllerMode)
				return
			end
			task.wait(0.5)
		end
		clearGui()
	end)
end

player:GetAttributeChangedSignal("AfterlifeRole"):Connect(refresh)
player:GetAttributeChangedSignal("AfterlifeControllerMode"):Connect(refresh)
refresh()
