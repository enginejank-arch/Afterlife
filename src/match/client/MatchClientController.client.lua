--!strict
-- RUIN SEASON | MatchPlace client presentation bootstrap.
-- Remotes are server-created. The client never creates remotes or authoritative state.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local MatchClientState = require(script.Parent:WaitForChild("MatchClientState"))
local MatchClientSettings = require(script.Parent:WaitForChild("MatchClientSettings"))
local state = MatchClientState.new()
local settings = MatchClientSettings.GetShared()
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local Workspace = game:GetService("Workspace")
local currentParticipantRole: string? = nil
local currentMatchPhase: string? = nil

local function isGamepadPreferredInput(): boolean
	local preferred = UserInputService.PreferredInput
	return preferred == Enum.PreferredInput.Gamepad or preferred == Enum.PreferredInput.MicroGamepad
end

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

local panel = Instance.new("ScrollingFrame")
panel.Name = "MatchStatusPanel"
panel.AnchorPoint = Vector2.new(0, 0)
panel.Position = UDim2.fromOffset(18, 18)
panel.Size = UDim2.new(1, -36, 0, 340)
panel.CanvasSize = UDim2.new(0, 0, 0, 340)
panel.ScrollingDirection = Enum.ScrollingDirection.Y
panel.ScrollBarThickness = 5
panel.Active = true
local sizeConstraint = Instance.new("UISizeConstraint")
sizeConstraint.MinSize = Vector2.new(180, 180)
sizeConstraint.MaxSize = Vector2.new(320, 340)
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
title.Size = UDim2.new(1, -122, 0, 24)
title.Font = Enum.Font.GothamSemibold
title.TextSize = 16
title.TextColor3 = Color3.fromRGB(235, 239, 243)
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextTruncate = Enum.TextTruncate.AtEnd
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
detail.TextYAlignment = Enum.TextYAlignment.Top
detail.TextWrapped = true
detail.Text = "Waiting for authoritative server snapshot"
detail.Parent = panel

local conditionLabel = Instance.new("TextLabel")
conditionLabel.Name = "SurvivorState"
conditionLabel.BackgroundTransparency = 1
conditionLabel.Position = UDim2.fromOffset(14, 88)
conditionLabel.Size = UDim2.new(1, -28, 0, 16)
conditionLabel.Font = Enum.Font.GothamSemibold
conditionLabel.TextSize = 11
conditionLabel.TextColor3 = Color3.fromRGB(220, 228, 235)
conditionLabel.TextXAlignment = Enum.TextXAlignment.Left
conditionLabel.TextYAlignment = Enum.TextYAlignment.Top
conditionLabel.TextWrapped = true
conditionLabel.Text = "ROLE · WAITING FOR SERVER STATE"
conditionLabel.Parent = panel

local healthLabel = Instance.new("TextLabel")
healthLabel.Name = "ConditionValue"
healthLabel.BackgroundTransparency = 1
healthLabel.Position = UDim2.fromOffset(14, 108)
healthLabel.Size = UDim2.new(1, -28, 0, 16)
healthLabel.Font = Enum.Font.Gotham
healthLabel.TextSize = 10
healthLabel.TextColor3 = Color3.fromRGB(191, 204, 216)
healthLabel.TextXAlignment = Enum.TextXAlignment.Left
healthLabel.TextYAlignment = Enum.TextYAlignment.Top
healthLabel.TextWrapped = true
healthLabel.Text = "CONDITION · WAITING"
healthLabel.Visible = false
healthLabel.Parent = panel

local healthBar = Instance.new("Frame")
healthBar.Name = "ConditionBar"
healthBar.Position = UDim2.fromOffset(14, 129)
healthBar.Size = UDim2.new(1, -28, 0, 8)
healthBar.BackgroundColor3 = Color3.fromRGB(55, 65, 75)
healthBar.BorderSizePixel = 0
healthBar.ClipsDescendants = true
healthBar.Visible = false
healthBar.Parent = panel
local healthBarCorner = Instance.new("UICorner")
healthBarCorner.CornerRadius = UDim.new(1, 0)
healthBarCorner.Parent = healthBar

local healthFill = Instance.new("Frame")
healthFill.Name = "ConditionFill"
healthFill.Size = UDim2.new(0, 0, 1, 0)
healthFill.BackgroundColor3 = Color3.fromRGB(91, 151, 132)
healthFill.BorderSizePixel = 0
healthFill.Parent = healthBar
local healthFillCorner = Instance.new("UICorner")
healthFillCorner.CornerRadius = UDim.new(1, 0)
healthFillCorner.Parent = healthFill

local statusLabel = Instance.new("TextLabel")
statusLabel.Name = "StatusEffects"
statusLabel.BackgroundTransparency = 1
statusLabel.Position = UDim2.fromOffset(14, 143)
statusLabel.Size = UDim2.new(1, -28, 0, 16)
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 10
statusLabel.TextColor3 = Color3.fromRGB(191, 204, 216)
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextYAlignment = Enum.TextYAlignment.Top
statusLabel.TextWrapped = true
statusLabel.Text = "STATUS · WAITING"
statusLabel.Visible = false
statusLabel.Parent = panel

local objectiveLabel = Instance.new("TextButton")
objectiveLabel.Name = "ObjectiveSummary"
objectiveLabel.Selectable = true
objectiveLabel.AutoButtonColor = false
objectiveLabel.BackgroundTransparency = 1
objectiveLabel.Position = UDim2.fromOffset(14, 164)
objectiveLabel.Size = UDim2.new(1, -28, 0, 44)
objectiveLabel.Font = Enum.Font.GothamSemibold
objectiveLabel.TextSize = 10
objectiveLabel.TextColor3 = Color3.fromRGB(191, 204, 216)
objectiveLabel.TextXAlignment = Enum.TextXAlignment.Left
objectiveLabel.TextYAlignment = Enum.TextYAlignment.Center
objectiveLabel.TextWrapped = true
objectiveLabel.Text = "OBJECTIVES · WAITING FOR SERVER STATE"
objectiveLabel.Visible = false
objectiveLabel.Parent = panel

local shelterLabel = Instance.new("TextButton")
shelterLabel.Name = "ShelterSummary"
shelterLabel.Selectable = true
shelterLabel.AutoButtonColor = false
shelterLabel.BackgroundTransparency = 1
shelterLabel.Position = UDim2.fromOffset(14, 214)
shelterLabel.Size = UDim2.new(1, -28, 0, 44)
shelterLabel.Font = Enum.Font.GothamSemibold
shelterLabel.TextSize = 10
shelterLabel.TextColor3 = Color3.fromRGB(191, 204, 216)
shelterLabel.TextXAlignment = Enum.TextXAlignment.Left
shelterLabel.TextYAlignment = Enum.TextYAlignment.Center
shelterLabel.TextWrapped = true
shelterLabel.Text = "MY SHELTERS · WAITING FOR SERVER STATE"
shelterLabel.Visible = false
shelterLabel.Parent = panel

local inventoryLabel = Instance.new("TextButton")
inventoryLabel.Name = "InventorySummary"
inventoryLabel.Selectable = true
inventoryLabel.AutoButtonColor = false
inventoryLabel.BackgroundTransparency = 1
inventoryLabel.Position = UDim2.fromOffset(14, 274)
inventoryLabel.Size = UDim2.new(1, -28, 0, 58)
inventoryLabel.Font = Enum.Font.Gotham
inventoryLabel.TextSize = 10
inventoryLabel.TextColor3 = Color3.fromRGB(191, 204, 216)
inventoryLabel.TextXAlignment = Enum.TextXAlignment.Left
inventoryLabel.TextYAlignment = Enum.TextYAlignment.Top
inventoryLabel.TextWrapped = true
inventoryLabel.Text = "INVENTORY · WAITING FOR SERVER STATE"
inventoryLabel.Visible = false
inventoryLabel.Parent = panel

local settingsButton = Instance.new("TextButton")
settingsButton.Name = "AccessibilitySettingsButton"
settingsButton.AnchorPoint = Vector2.new(1, 0)
settingsButton.Position = UDim2.new(1, -10, 0, 10)
settingsButton.Size = UDim2.fromOffset(88, 44)
settingsButton.Selectable = true
settingsButton.BackgroundColor3 = Color3.fromRGB(45, 57, 70)
settingsButton.BorderSizePixel = 0
settingsButton.Font = Enum.Font.GothamSemibold
settingsButton.TextSize = 10
settingsButton.TextColor3 = Color3.fromRGB(235, 239, 243)
settingsButton.Text = "ACCESSIBILITY"
settingsButton.Parent = panel
local settingsButtonCorner = Instance.new("UICorner")
settingsButtonCorner.CornerRadius = UDim.new(0, 5)
settingsButtonCorner.Parent = settingsButton

local settingsPanel = Instance.new("ScrollingFrame")
settingsPanel.Name = "AccessibilitySettings"
settingsPanel.Position = UDim2.fromOffset(18, 18)
settingsPanel.Size = UDim2.new(1, -36, 0, 420)
settingsPanel.CanvasSize = UDim2.new(0, 0, 0, 0)
settingsPanel.AutomaticCanvasSize = Enum.AutomaticSize.Y
settingsPanel.ScrollingDirection = Enum.ScrollingDirection.Y
settingsPanel.ScrollBarThickness = 5
settingsPanel.Selectable = true
local settingsSizeConstraint = Instance.new("UISizeConstraint")
settingsSizeConstraint.MinSize = Vector2.new(180, 180)
settingsSizeConstraint.MaxSize = Vector2.new(320, 420)
settingsSizeConstraint.Parent = settingsPanel
settingsPanel.BackgroundColor3 = Color3.fromRGB(17, 24, 34)
settingsPanel.BackgroundTransparency = 0.04
settingsPanel.BorderSizePixel = 0
settingsPanel.Visible = false
settingsPanel.Active = true
settingsPanel.Parent = gui

local inventoryPanel = Instance.new("Frame")
inventoryPanel.Name = "InventoryScreen"
inventoryPanel.Position = UDim2.fromOffset(18, 18)
inventoryPanel.Size = UDim2.new(1, -36, 0, 400)
local inventorySizeConstraint = Instance.new("UISizeConstraint")
inventorySizeConstraint.MinSize = Vector2.new(180, 180)
inventorySizeConstraint.MaxSize = Vector2.new(320, 400)
inventorySizeConstraint.Parent = inventoryPanel
inventoryPanel.BackgroundColor3 = Color3.fromRGB(17, 24, 34)
inventoryPanel.BackgroundTransparency = 0.04
inventoryPanel.BorderSizePixel = 0
inventoryPanel.Visible = false
inventoryPanel.Active = true
inventoryPanel.Parent = gui
local inventoryPanelCorner = Instance.new("UICorner")
inventoryPanelCorner.CornerRadius = UDim.new(0, 8)
inventoryPanelCorner.Parent = inventoryPanel
local inventoryPanelStroke = Instance.new("UIStroke")
inventoryPanelStroke.Color = Color3.fromRGB(83, 101, 119)
inventoryPanelStroke.Parent = inventoryPanel

local inventoryHeader = Instance.new("Frame")
inventoryHeader.Name = "InventoryHeader"
inventoryHeader.BackgroundTransparency = 1
inventoryHeader.Position = UDim2.fromOffset(12, 4)
inventoryHeader.Size = UDim2.new(1, -24, 0, 48)
inventoryHeader.Parent = inventoryPanel

local inventoryTitle = Instance.new("TextLabel")
inventoryTitle.BackgroundTransparency = 1
inventoryTitle.Position = UDim2.fromOffset(2, 12)
inventoryTitle.Size = UDim2.new(1, -82, 0, 24)
inventoryTitle.Font = Enum.Font.GothamSemibold
inventoryTitle.TextSize = 14
inventoryTitle.TextColor3 = Color3.fromRGB(235, 239, 243)
inventoryTitle.TextXAlignment = Enum.TextXAlignment.Left
inventoryTitle.Text = "INVENTORY"
inventoryTitle.Parent = inventoryHeader

local inventoryCloseButton = Instance.new("TextButton")
inventoryCloseButton.Name = "CloseInventory"
inventoryCloseButton.AnchorPoint = Vector2.new(1, 0)
inventoryCloseButton.Position = UDim2.new(1, 0, 0, 2)
inventoryCloseButton.Size = UDim2.fromOffset(72, 44)
inventoryCloseButton.BackgroundColor3 = Color3.fromRGB(45, 57, 70)
inventoryCloseButton.BorderSizePixel = 0
inventoryCloseButton.Font = Enum.Font.GothamSemibold
inventoryCloseButton.TextSize = 10
inventoryCloseButton.TextColor3 = Color3.fromRGB(235, 239, 243)
inventoryCloseButton.Text = "CLOSE"
inventoryCloseButton.Selectable = true
inventoryCloseButton.Parent = inventoryHeader
local inventoryCloseCorner = Instance.new("UICorner")
inventoryCloseCorner.CornerRadius = UDim.new(0, 5)
inventoryCloseCorner.Parent = inventoryCloseButton

local inventoryCarryLabel = Instance.new("TextLabel")
inventoryCarryLabel.BackgroundTransparency = 1
inventoryCarryLabel.Position = UDim2.fromOffset(14, 56)
inventoryCarryLabel.Size = UDim2.new(1, -28, 0, 18)
inventoryCarryLabel.Font = Enum.Font.GothamSemibold
inventoryCarryLabel.TextSize = 11
inventoryCarryLabel.TextColor3 = Color3.fromRGB(191, 204, 216)
inventoryCarryLabel.TextXAlignment = Enum.TextXAlignment.Left
inventoryCarryLabel.Text = "CARRY · WAITING FOR SERVER STATE"
inventoryCarryLabel.Parent = inventoryPanel

local inventoryWeightBar = Instance.new("Frame")
inventoryWeightBar.Position = UDim2.fromOffset(14, 78)
inventoryWeightBar.Size = UDim2.new(1, -28, 0, 7)
inventoryWeightBar.BackgroundColor3 = Color3.fromRGB(55, 65, 75)
inventoryWeightBar.BorderSizePixel = 0
inventoryWeightBar.ClipsDescendants = true
inventoryWeightBar.Parent = inventoryPanel
local inventoryWeightFill = Instance.new("Frame")
inventoryWeightFill.Size = UDim2.new(0, 0, 1, 0)
inventoryWeightFill.BackgroundColor3 = Color3.fromRGB(91, 151, 132)
inventoryWeightFill.BorderSizePixel = 0
inventoryWeightFill.Parent = inventoryWeightBar

local inventoryScroll = Instance.new("ScrollingFrame")
inventoryScroll.Name = "InventoryItems"
inventoryScroll.Position = UDim2.fromOffset(12, 94)
inventoryScroll.Size = UDim2.new(1, -24, 1, -106)
inventoryScroll.BackgroundTransparency = 1
inventoryScroll.BorderSizePixel = 0
inventoryScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
inventoryScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
inventoryScroll.ScrollingDirection = Enum.ScrollingDirection.Y
inventoryScroll.ScrollBarThickness = 6
inventoryScroll.Active = true
inventoryScroll.Selectable = true
inventoryScroll.Parent = inventoryPanel

local inventoryRowsLayout = Instance.new("UIListLayout")
inventoryRowsLayout.Padding = UDim.new(0, 5)
inventoryRowsLayout.SortOrder = Enum.SortOrder.LayoutOrder
inventoryRowsLayout.Parent = inventoryScroll
local inventoryScrollPadding = Instance.new("UIPadding")
inventoryScrollPadding.PaddingTop = UDim.new(0, 4)
inventoryScrollPadding.PaddingBottom = UDim.new(0, 8)
inventoryScrollPadding.PaddingLeft = UDim.new(0, 4)
inventoryScrollPadding.PaddingRight = UDim.new(0, 4)
inventoryScrollPadding.Parent = inventoryScroll
local inventoryRows = {}
local lastInventoryRevision = nil

local objectivePanel = Instance.new("Frame")
objectivePanel.Name = "ObjectiveBoard"
objectivePanel.Position = UDim2.fromOffset(18, 18)
objectivePanel.Size = UDim2.new(1, -36, 0, 420)
local objectiveSizeConstraint = Instance.new("UISizeConstraint")
objectiveSizeConstraint.MinSize = Vector2.new(180, 180)
objectiveSizeConstraint.MaxSize = Vector2.new(320, 420)
objectiveSizeConstraint.Parent = objectivePanel
objectivePanel.BackgroundColor3 = Color3.fromRGB(17, 24, 34)
objectivePanel.BackgroundTransparency = 0.04
objectivePanel.BorderSizePixel = 0
objectivePanel.Visible = false
objectivePanel.Active = true
objectivePanel.Parent = gui
local objectivePanelCorner = Instance.new("UICorner")
objectivePanelCorner.CornerRadius = UDim.new(0, 8)
objectivePanelCorner.Parent = objectivePanel
local objectivePanelStroke = Instance.new("UIStroke")
objectivePanelStroke.Color = Color3.fromRGB(83, 101, 119)
objectivePanelStroke.Parent = objectivePanel

local objectiveHeader = Instance.new("Frame")
objectiveHeader.Name = "ObjectiveHeader"
objectiveHeader.BackgroundTransparency = 1
objectiveHeader.Position = UDim2.fromOffset(12, 4)
objectiveHeader.Size = UDim2.new(1, -24, 0, 48)
objectiveHeader.Parent = objectivePanel

local objectiveTitle = Instance.new("TextLabel")
objectiveTitle.BackgroundTransparency = 1
objectiveTitle.Position = UDim2.fromOffset(2, 2)
objectiveTitle.Size = UDim2.new(1, -82, 0, 20)
objectiveTitle.Font = Enum.Font.GothamSemibold
objectiveTitle.TextSize = 14
objectiveTitle.TextColor3 = Color3.fromRGB(235, 239, 243)
objectiveTitle.TextXAlignment = Enum.TextXAlignment.Left
objectiveTitle.Text = "OBJECTIVES"
objectiveTitle.Parent = objectiveHeader

local objectiveSubtitle = Instance.new("TextLabel")
objectiveSubtitle.BackgroundTransparency = 1
objectiveSubtitle.Position = UDim2.fromOffset(2, 24)
objectiveSubtitle.Size = UDim2.new(1, -82, 0, 14)
objectiveSubtitle.Font = Enum.Font.Gotham
objectiveSubtitle.TextSize = 8
objectiveSubtitle.TextColor3 = Color3.fromRGB(166, 181, 195)
objectiveSubtitle.TextXAlignment = Enum.TextXAlignment.Left
objectiveSubtitle.Text = "VISIBLE SURVIVOR TASKS · READ ONLY"
objectiveSubtitle.Parent = objectiveHeader

local objectiveCloseButton = Instance.new("TextButton")
objectiveCloseButton.Name = "CloseObjectives"
objectiveCloseButton.AnchorPoint = Vector2.new(1, 0)
objectiveCloseButton.Position = UDim2.new(1, 0, 0, 2)
objectiveCloseButton.Size = UDim2.fromOffset(72, 44)
objectiveCloseButton.BackgroundColor3 = Color3.fromRGB(45, 57, 70)
objectiveCloseButton.BorderSizePixel = 0
objectiveCloseButton.Font = Enum.Font.GothamSemibold
objectiveCloseButton.TextSize = 10
objectiveCloseButton.TextColor3 = Color3.fromRGB(235, 239, 243)
objectiveCloseButton.Text = "CLOSE"
objectiveCloseButton.Selectable = true
objectiveCloseButton.Parent = objectiveHeader
local objectiveCloseCorner = Instance.new("UICorner")
objectiveCloseCorner.CornerRadius = UDim.new(0, 5)
objectiveCloseCorner.Parent = objectiveCloseButton

local objectivePanelSummary = Instance.new("TextLabel")
objectivePanelSummary.BackgroundTransparency = 1
objectivePanelSummary.Position = UDim2.fromOffset(14, 56)
objectivePanelSummary.Size = UDim2.new(1, -28, 0, 18)
objectivePanelSummary.Font = Enum.Font.GothamSemibold
objectivePanelSummary.TextSize = 10
objectivePanelSummary.TextColor3 = Color3.fromRGB(191, 204, 216)
objectivePanelSummary.TextXAlignment = Enum.TextXAlignment.Left
objectivePanelSummary.Text = "WAITING FOR SERVER OBJECTIVE STATE"
objectivePanelSummary.Parent = objectivePanel

local objectiveScroll = Instance.new("ScrollingFrame")
objectiveScroll.Name = "ObjectiveItems"
objectiveScroll.Position = UDim2.fromOffset(12, 82)
objectiveScroll.Size = UDim2.new(1, -24, 1, -94)
objectiveScroll.BackgroundTransparency = 1
objectiveScroll.BorderSizePixel = 0
objectiveScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
objectiveScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
objectiveScroll.ScrollingDirection = Enum.ScrollingDirection.Y
objectiveScroll.ScrollBarThickness = 6
objectiveScroll.Active = true
objectiveScroll.Selectable = true
objectiveScroll.Parent = objectivePanel
local objectiveRowsLayout = Instance.new("UIListLayout")
objectiveRowsLayout.Padding = UDim.new(0, 8)
objectiveRowsLayout.SortOrder = Enum.SortOrder.LayoutOrder
objectiveRowsLayout.Parent = objectiveScroll
local objectiveScrollPadding = Instance.new("UIPadding")
objectiveScrollPadding.PaddingTop = UDim.new(0, 4)
objectiveScrollPadding.PaddingBottom = UDim.new(0, 8)
objectiveScrollPadding.PaddingLeft = UDim.new(0, 4)
objectiveScrollPadding.PaddingRight = UDim.new(0, 4)
objectiveScrollPadding.Parent = objectiveScroll

local objectiveRows = {}
local lastObjectiveRevision = nil

local shelterPanel = Instance.new("Frame")
shelterPanel.Name = "ShelterBoard"
shelterPanel.Position = UDim2.fromOffset(18, 18)
shelterPanel.Size = UDim2.new(1, -36, 0, 420)
local shelterSizeConstraint = Instance.new("UISizeConstraint")
shelterSizeConstraint.MinSize = Vector2.new(180, 180)
shelterSizeConstraint.MaxSize = Vector2.new(320, 420)
shelterSizeConstraint.Parent = shelterPanel
shelterPanel.BackgroundColor3 = Color3.fromRGB(17, 24, 34)
shelterPanel.BackgroundTransparency = 0.04
shelterPanel.BorderSizePixel = 0
shelterPanel.Visible = false
shelterPanel.Active = true
shelterPanel.Parent = gui
local shelterPanelCorner = Instance.new("UICorner")
shelterPanelCorner.CornerRadius = UDim.new(0, 8)
shelterPanelCorner.Parent = shelterPanel
local shelterPanelStroke = Instance.new("UIStroke")
shelterPanelStroke.Color = Color3.fromRGB(83, 101, 119)
shelterPanelStroke.Parent = shelterPanel

local shelterHeader = Instance.new("Frame")
shelterHeader.Name = "ShelterHeader"
shelterHeader.BackgroundTransparency = 1
shelterHeader.Position = UDim2.fromOffset(12, 4)
shelterHeader.Size = UDim2.new(1, -24, 0, 48)
shelterHeader.Parent = shelterPanel

local shelterTitle = Instance.new("TextLabel")
shelterTitle.BackgroundTransparency = 1
shelterTitle.Position = UDim2.fromOffset(2, 2)
shelterTitle.Size = UDim2.new(1, -82, 0, 20)
shelterTitle.Font = Enum.Font.GothamSemibold
shelterTitle.TextSize = 14
shelterTitle.TextColor3 = Color3.fromRGB(235, 239, 243)
shelterTitle.TextXAlignment = Enum.TextXAlignment.Left
shelterTitle.Text = "MY SHELTERS"
shelterTitle.Parent = shelterHeader

local shelterSubtitle = Instance.new("TextLabel")
shelterSubtitle.BackgroundTransparency = 1
shelterSubtitle.Position = UDim2.fromOffset(2, 24)
shelterSubtitle.Size = UDim2.new(1, -82, 0, 14)
shelterSubtitle.Font = Enum.Font.Gotham
shelterSubtitle.TextSize = 8
shelterSubtitle.TextColor3 = Color3.fromRGB(166, 181, 195)
shelterSubtitle.TextXAlignment = Enum.TextXAlignment.Left
shelterSubtitle.Text = "YOUR STRUCTURES · READ ONLY"
shelterSubtitle.Parent = shelterHeader

local shelterCloseButton = Instance.new("TextButton")
shelterCloseButton.Name = "CloseShelters"
shelterCloseButton.AnchorPoint = Vector2.new(1, 0)
shelterCloseButton.Position = UDim2.new(1, 0, 0, 2)
shelterCloseButton.Size = UDim2.fromOffset(72, 44)
shelterCloseButton.BackgroundColor3 = Color3.fromRGB(45, 57, 70)
shelterCloseButton.BorderSizePixel = 0
shelterCloseButton.Font = Enum.Font.GothamSemibold
shelterCloseButton.TextSize = 10
shelterCloseButton.TextColor3 = Color3.fromRGB(235, 239, 243)
shelterCloseButton.Text = "CLOSE"
shelterCloseButton.Selectable = true
shelterCloseButton.Parent = shelterHeader
local shelterCloseCorner = Instance.new("UICorner")
shelterCloseCorner.CornerRadius = UDim.new(0, 5)
shelterCloseCorner.Parent = shelterCloseButton

local shelterPanelSummary = Instance.new("TextLabel")
shelterPanelSummary.BackgroundTransparency = 1
shelterPanelSummary.Position = UDim2.fromOffset(14, 56)
shelterPanelSummary.Size = UDim2.new(1, -28, 0, 18)
shelterPanelSummary.Font = Enum.Font.GothamSemibold
shelterPanelSummary.TextSize = 10
shelterPanelSummary.TextColor3 = Color3.fromRGB(191, 204, 216)
shelterPanelSummary.TextXAlignment = Enum.TextXAlignment.Left
shelterPanelSummary.Text = "WAITING FOR SERVER SHELTER STATE"
shelterPanelSummary.Parent = shelterPanel

local shelterScroll = Instance.new("ScrollingFrame")
shelterScroll.Name = "ShelterItems"
shelterScroll.Position = UDim2.fromOffset(12, 82)
shelterScroll.Size = UDim2.new(1, -24, 1, -94)
shelterScroll.BackgroundTransparency = 1
shelterScroll.BorderSizePixel = 0
shelterScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
shelterScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
shelterScroll.ScrollingDirection = Enum.ScrollingDirection.Y
shelterScroll.ScrollBarThickness = 6
shelterScroll.Active = true
shelterScroll.Selectable = true
shelterScroll.Parent = shelterPanel
local shelterRowsLayout = Instance.new("UIListLayout")
shelterRowsLayout.Padding = UDim.new(0, 8)
shelterRowsLayout.SortOrder = Enum.SortOrder.LayoutOrder
shelterRowsLayout.Parent = shelterScroll
local shelterScrollPadding = Instance.new("UIPadding")
shelterScrollPadding.PaddingTop = UDim.new(0, 4)
shelterScrollPadding.PaddingBottom = UDim.new(0, 8)
shelterScrollPadding.PaddingLeft = UDim.new(0, 4)
shelterScrollPadding.PaddingRight = UDim.new(0, 4)
shelterScrollPadding.Parent = shelterScroll

local shelterRows = {}
local lastShelterRevision = nil

local roleReveal = Instance.new("Frame")
roleReveal.Name = "RoleReveal"
roleReveal.Size = UDim2.fromScale(1, 1)
roleReveal.BackgroundColor3 = Color3.fromRGB(5, 9, 15)
roleReveal.BackgroundTransparency = 0.2
roleReveal.BorderSizePixel = 0
roleReveal.Visible = false
roleReveal.Active = true
roleReveal.ZIndex = 50
roleReveal.Parent = gui

local roleRevealCard = Instance.new("Frame")
roleRevealCard.Name = "RoleCard"
roleRevealCard.AnchorPoint = Vector2.new(0.5, 0.5)
roleRevealCard.Position = UDim2.fromScale(0.5, 0.5)
roleRevealCard.Size = UDim2.new(1, -48, 0, 230)
local roleRevealConstraint = Instance.new("UISizeConstraint")
roleRevealConstraint.MinSize = Vector2.new(220, 230)
roleRevealConstraint.MaxSize = Vector2.new(360, 230)
roleRevealConstraint.Parent = roleRevealCard
roleRevealCard.BackgroundColor3 = Color3.fromRGB(17, 24, 34)
roleRevealCard.BackgroundTransparency = 0.02
roleRevealCard.BorderSizePixel = 0
roleRevealCard.ZIndex = 51
roleRevealCard.Parent = roleReveal
local roleRevealCorner = Instance.new("UICorner")
roleRevealCorner.CornerRadius = UDim.new(0, 10)
roleRevealCorner.Parent = roleRevealCard
local roleRevealStroke = Instance.new("UIStroke")
roleRevealStroke.Color = Color3.fromRGB(83, 101, 119)
roleRevealStroke.Parent = roleRevealCard

local roleRevealTitle = Instance.new("TextLabel")
roleRevealTitle.BackgroundTransparency = 1
roleRevealTitle.Position = UDim2.fromOffset(12, 20)
roleRevealTitle.Size = UDim2.new(1, -24, 0, 20)
roleRevealTitle.Font = Enum.Font.GothamSemibold
roleRevealTitle.TextSize = 12
roleRevealTitle.TextColor3 = Color3.fromRGB(191, 204, 216)
roleRevealTitle.TextXAlignment = Enum.TextXAlignment.Center
roleRevealTitle.Text = "ROLE ASSIGNED"
roleRevealTitle.ZIndex = 52
roleRevealTitle.Parent = roleRevealCard

local roleRevealRole = Instance.new("TextLabel")
roleRevealRole.BackgroundTransparency = 1
roleRevealRole.Position = UDim2.fromOffset(12, 52)
roleRevealRole.Size = UDim2.new(1, -24, 0, 58)
roleRevealRole.Font = Enum.Font.GothamBlack
roleRevealRole.TextSize = 32
roleRevealRole.TextColor3 = Color3.fromRGB(245, 248, 250)
roleRevealRole.TextXAlignment = Enum.TextXAlignment.Center
roleRevealRole.TextYAlignment = Enum.TextYAlignment.Center
roleRevealRole.Text = "SURVIVOR"
roleRevealRole.ZIndex = 52
roleRevealRole.Parent = roleRevealCard

local roleRevealMap = Instance.new("TextLabel")
roleRevealMap.BackgroundTransparency = 1
roleRevealMap.Position = UDim2.fromOffset(12, 112)
roleRevealMap.Size = UDim2.new(1, -24, 0, 20)
roleRevealMap.Font = Enum.Font.Gotham
roleRevealMap.TextSize = 11
roleRevealMap.TextColor3 = Color3.fromRGB(166, 181, 195)
roleRevealMap.TextXAlignment = Enum.TextXAlignment.Center
roleRevealMap.Text = "MAP · WAITING"
roleRevealMap.ZIndex = 52
roleRevealMap.Parent = roleRevealCard

local roleRevealContinue = Instance.new("TextButton")
roleRevealContinue.Name = "Continue"
roleRevealContinue.AnchorPoint = Vector2.new(0.5, 0)
roleRevealContinue.Position = UDim2.new(0.5, 0, 0, 150)
roleRevealContinue.Size = UDim2.fromOffset(160, 44)
roleRevealContinue.BackgroundColor3 = Color3.fromRGB(45, 57, 70)
roleRevealContinue.BorderSizePixel = 0
roleRevealContinue.Font = Enum.Font.GothamSemibold
roleRevealContinue.TextSize = 11
roleRevealContinue.TextColor3 = Color3.fromRGB(245, 248, 250)
roleRevealContinue.Text = "CONTINUE"
roleRevealContinue.Selectable = true
roleRevealContinue.ZIndex = 52
roleRevealContinue.Parent = roleRevealCard
local roleRevealContinueCorner = Instance.new("UICorner")
roleRevealContinueCorner.CornerRadius = UDim.new(0, 6)
roleRevealContinueCorner.Parent = roleRevealContinue

local roleRevealHint = Instance.new("TextLabel")
roleRevealHint.BackgroundTransparency = 1
roleRevealHint.Position = UDim2.fromOffset(12, 202)
roleRevealHint.Size = UDim2.new(1, -24, 0, 14)
roleRevealHint.Font = Enum.Font.Gotham
roleRevealHint.TextSize = 8
roleRevealHint.TextColor3 = Color3.fromRGB(166, 181, 195)
roleRevealHint.TextXAlignment = Enum.TextXAlignment.Center
roleRevealHint.Text = "SERVER ASSIGNED · NO ROLE SELECTION"
roleRevealHint.ZIndex = 52
roleRevealHint.Parent = roleRevealCard

local roleRevealShown = false
local roleRevealGeneration = 0

local settingsCorner = Instance.new("UICorner")
settingsCorner.CornerRadius = UDim.new(0, 8)
settingsCorner.Parent = settingsPanel
local settingsStroke = Instance.new("UIStroke")
settingsStroke.Color = Color3.fromRGB(83, 101, 119)
settingsStroke.Parent = settingsPanel

local settingsHeader = Instance.new("Frame")
settingsHeader.Name = "SettingsHeader"
settingsHeader.LayoutOrder = 0
settingsHeader.Size = UDim2.new(1, 0, 0, 40)
settingsHeader.BackgroundTransparency = 1
settingsHeader.Parent = settingsPanel

local settingsTitle = Instance.new("TextLabel")
settingsTitle.BackgroundTransparency = 1
settingsTitle.Position = UDim2.fromOffset(2, 2)
settingsTitle.Size = UDim2.new(1, -82, 0, 20)
settingsTitle.Font = Enum.Font.GothamSemibold
settingsTitle.TextSize = 14
settingsTitle.TextColor3 = Color3.fromRGB(235, 239, 243)
settingsTitle.TextXAlignment = Enum.TextXAlignment.Left
settingsTitle.Text = "PREFERENCES"
settingsTitle.Parent = settingsHeader

local settingsSubtitle = Instance.new("TextLabel")
settingsSubtitle.BackgroundTransparency = 1
settingsSubtitle.Position = UDim2.fromOffset(2, 24)
settingsSubtitle.Size = UDim2.new(1, -82, 0, 14)
settingsSubtitle.Font = Enum.Font.Gotham
settingsSubtitle.TextSize = 8
settingsSubtitle.TextColor3 = Color3.fromRGB(166, 181, 195)
settingsSubtitle.TextXAlignment = Enum.TextXAlignment.Left
settingsSubtitle.Text = "SESSION ONLY · NOT SAVED"
settingsSubtitle.Parent = settingsHeader

local settingsCloseButton = Instance.new("TextButton")
settingsCloseButton.Name = "CloseSettings"
settingsCloseButton.AnchorPoint = Vector2.new(1, 0)
settingsCloseButton.Position = UDim2.new(1, 0, 0, 4)
settingsCloseButton.Size = UDim2.fromOffset(72, 32)
settingsCloseButton.BackgroundColor3 = Color3.fromRGB(45, 57, 70)
settingsCloseButton.BorderSizePixel = 0
settingsCloseButton.Font = Enum.Font.GothamSemibold
settingsCloseButton.TextSize = 10
settingsCloseButton.TextColor3 = Color3.fromRGB(235, 239, 243)
settingsCloseButton.Text = "CLOSE"
settingsCloseButton.Selectable = true
settingsCloseButton.Parent = settingsHeader
local settingsCloseCorner = Instance.new("UICorner")
settingsCloseCorner.CornerRadius = UDim.new(0, 5)
settingsCloseCorner.Parent = settingsCloseButton

local settingsList = Instance.new("UIListLayout")
settingsList.Padding = UDim.new(0, 5)
settingsList.SortOrder = Enum.SortOrder.LayoutOrder
settingsList.Parent = settingsPanel

local settingsPadding = Instance.new("UIPadding")
settingsPadding.PaddingTop = UDim.new(0, 8)
settingsPadding.PaddingBottom = UDim.new(0, 10)
settingsPadding.PaddingLeft = UDim.new(0, 12)
settingsPadding.PaddingRight = UDim.new(0, 12)
settingsPadding.Parent = settingsPanel

local settingButtons = {}
local settingRows = {
	{ Key = "TextScale", Label = "Text size" },
	{ Key = "HighContrast", Label = "High contrast" },
	{ Key = "ReducedMotion", Label = "Reduced motion" },
	{ Key = "LowEffects", Label = "Low UI effects" },
	{ Key = "MusicVolume", Label = "Music volume" },
	{ Key = "SFXVolume", Label = "Effects volume" },
}
local captionAvailability = Instance.new("TextLabel")
captionAvailability.Name = "CaptionAvailability"
captionAvailability.LayoutOrder = 7
captionAvailability.Size = UDim2.new(1, 0, 0, 34)
captionAvailability.BackgroundTransparency = 1
captionAvailability.Font = Enum.Font.Gotham
captionAvailability.TextSize = 9
captionAvailability.TextColor3 = Color3.fromRGB(166, 181, 195)
captionAvailability.TextXAlignment = Enum.TextXAlignment.Left
captionAvailability.TextWrapped = true
captionAvailability.Text = "CAPTIONS · UNAVAILABLE UNTIL AN APPROVED CUE PROVIDER IS CONNECTED"
captionAvailability.Parent = settingsPanel

local function audioGroupAvailable(key: string): boolean
	local groupName = if key == "MusicVolume" then "Music" elseif key == "SFXVolume" then "SFX" else nil
	if groupName == nil then return true end
	local group = SoundService:FindFirstChild(groupName)
	return group ~= nil and group:IsA("SoundGroup")
end

local function settingLabel(key: string, label: string): string
	local value = settings:Get(key)
	if (key == "MusicVolume" or key == "SFXVolume") and not audioGroupAvailable(key) then
		return label .. "  ·  UNAVAILABLE"
	end
	if key == "TextScale" or key == "MusicVolume" or key == "SFXVolume" then
		return string.format("%s  ·  %d%%", label, math.floor(value * 100 + 0.5))
	end
	return string.format("%s  ·  %s", label, if value then "ON" else "OFF")
end
for index, row in ipairs(settingRows) do
	local button = Instance.new("TextButton")
	button.Name = row.Key
	button.LayoutOrder = index
	button.Size = UDim2.new(1, 0, 0, 44)
	button.Selectable = true
	button.BackgroundColor3 = Color3.fromRGB(36, 47, 60)
	button.BorderSizePixel = 0
	button.Font = Enum.Font.Gotham
	button.TextSize = 12
	button.TextColor3 = Color3.fromRGB(235, 239, 243)
	button.TextXAlignment = Enum.TextXAlignment.Left
	button.Text = "  " .. settingLabel(row.Key, row.Label)
	button.Parent = settingsPanel
	local rowCorner = Instance.new("UICorner")
	rowCorner.CornerRadius = UDim.new(0, 5)
	rowCorner.Parent = button
	button.Activated:Connect(function()
		if (row.Key == "MusicVolume" or row.Key == "SFXVolume") and not audioGroupAvailable(row.Key) then return end
		if row.Key == "TextScale" then
			settings:CycleTextScale()
		elseif row.Key == "MusicVolume" or row.Key == "SFXVolume" then
			settings:CycleVolume(row.Key)
		else
			settings:Set(row.Key, not settings:Get(row.Key))
		end
	end)
	settingButtons[row.Key] = { Button = button, Label = row.Label }
end

local previousSelection = settingsCloseButton
for _, row in ipairs(settingRows) do
	local currentButton = settingButtons[row.Key].Button
	previousSelection.NextSelectionDown = currentButton
	currentButton.NextSelectionUp = previousSelection
	previousSelection = currentButton
end
previousSelection.NextSelectionDown = settingsCloseButton
settingsCloseButton.NextSelectionUp = previousSelection

settingsButton.Activated:Connect(function()
	settingsPanel.Visible = not settingsPanel.Visible
	panel.Visible = not settingsPanel.Visible
	if settingsPanel.Visible and isGamepadPreferredInput() then
		GuiService.SelectedObject = settingButtons.TextScale.Button
	elseif not settingsPanel.Visible then
		GuiService.SelectedObject = settingsButton
	end
end)

local function hideRoleReveal()
	roleRevealGeneration += 1
	roleReveal.Visible = false
	if GuiService.SelectedObject == roleRevealContinue
		and isGamepadPreferredInput() then
		if settingsPanel.Visible then
			GuiService.SelectedObject = settingsCloseButton
		elseif shelterPanel.Visible then
			GuiService.SelectedObject = shelterCloseButton
		elseif objectivePanel.Visible then
			GuiService.SelectedObject = objectiveCloseButton
		elseif inventoryPanel.Visible then
			GuiService.SelectedObject = inventoryCloseButton
		else
			GuiService.SelectedObject = if inventoryLabel.Visible then inventoryLabel else settingsButton
		end
	end
end

local function showRoleReveal(role: string, mapId: string?)
	if roleRevealShown then return end
	roleRevealShown = true
	roleRevealRole.Text = string.upper(role)
	local mapName = if typeof(mapId) == "string"
		then string.gsub(mapId, "([%l])([%u])", "%1 %2") else "MATCH"
	roleRevealMap.Text = "MAP · " .. string.upper(mapName)
	local reducedMotion = settings:Get("ReducedMotion") or settings:Get("LowEffects") or GuiService.ReducedMotionEnabled
	roleReveal.BackgroundTransparency = if reducedMotion then 0.2 * GuiService.PreferredTransparency else 1
	roleRevealCard.BackgroundTransparency = if reducedMotion then 0.02 * GuiService.PreferredTransparency else 1
	roleRevealTitle.TextTransparency = if reducedMotion then 0 else 1
	roleRevealRole.TextTransparency = if reducedMotion then 0 else 1
	roleRevealMap.TextTransparency = if reducedMotion then 0 else 1
	roleRevealHint.TextTransparency = if reducedMotion then 0 else 1
	roleRevealContinue.TextTransparency = if reducedMotion then 0 else 1
	roleReveal.Visible = true
	if not reducedMotion then
		TweenService:Create(roleReveal, TweenInfo.new(0.2), { BackgroundTransparency = 0.2 }):Play()
		TweenService:Create(roleRevealCard, TweenInfo.new(0.2), { BackgroundTransparency = 0.02 }):Play()
		for _, label in ipairs({ roleRevealTitle, roleRevealRole, roleRevealMap, roleRevealHint, roleRevealContinue }) do
			TweenService:Create(label, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()
		end
	end
	if isGamepadPreferredInput() then
		GuiService.SelectedObject = roleRevealContinue
	end
	roleRevealGeneration += 1
	local generation = roleRevealGeneration
	task.delay(3.5, function()
		if roleRevealGeneration == generation then hideRoleReveal() end
	end)
end

roleRevealContinue.Activated:Connect(hideRoleReveal)

local function closeSettings()
	settingsPanel.Visible = false
	panel.Visible = true
	if isGamepadPreferredInput() then
		GuiService.SelectedObject = settingsButton
	end
end

local function closeInventory()
	inventoryPanel.Visible = false
	panel.Visible = true
	if isGamepadPreferredInput() then
		GuiService.SelectedObject = inventoryLabel
	end
end

settingsCloseButton.Activated:Connect(closeSettings)

inventoryLabel.Activated:Connect(function()
	if not inventoryLabel.Visible then return end
	panel.Visible = false
	settingsPanel.Visible = false
	inventoryPanel.Visible = true
	if isGamepadPreferredInput() then
		GuiService.SelectedObject = inventoryCloseButton
	end
end)

inventoryCloseButton.Activated:Connect(closeInventory)
inventoryCloseButton.NextSelectionDown = inventoryScroll
inventoryScroll.NextSelectionUp = inventoryCloseButton



local function closeObjectives()
	objectivePanel.Visible = false
	panel.Visible = true
	if isGamepadPreferredInput() then
		GuiService.SelectedObject = if objectiveLabel.Visible then objectiveLabel else settingsButton
	end
end

local function closeShelters()
	shelterPanel.Visible = false
	panel.Visible = true
	if isGamepadPreferredInput() then
		GuiService.SelectedObject = if shelterLabel.Visible then shelterLabel else settingsButton
	end
end

objectiveLabel.Activated:Connect(function()
	if not objectiveLabel.Visible then return end
	panel.Visible = false
	settingsPanel.Visible = false
	inventoryPanel.Visible = false
	objectivePanel.Visible = true
	if isGamepadPreferredInput() then
		GuiService.SelectedObject = objectiveCloseButton
	end
end)
objectiveCloseButton.Activated:Connect(closeObjectives)
objectiveCloseButton.NextSelectionDown = objectiveScroll
objectiveScroll.NextSelectionUp = objectiveCloseButton

shelterLabel.Activated:Connect(function()
	if not shelterLabel.Visible then return end
	panel.Visible = false
	settingsPanel.Visible = false
	inventoryPanel.Visible = false
	objectivePanel.Visible = false
	shelterPanel.Visible = true
	if isGamepadPreferredInput() then
		GuiService.SelectedObject = shelterCloseButton
	end
end)
shelterCloseButton.Activated:Connect(closeShelters)
shelterCloseButton.NextSelectionDown = shelterScroll
shelterScroll.NextSelectionUp = shelterCloseButton

UserInputService.InputBegan:Connect(function(input)
	if roleReveal.Visible and (
		input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.Space
		or input.KeyCode == Enum.KeyCode.ButtonA or input.KeyCode == Enum.KeyCode.Escape
		or input.KeyCode == Enum.KeyCode.ButtonB
	) then
		hideRoleReveal()
		return
	end
	if input.KeyCode ~= Enum.KeyCode.Escape and input.KeyCode ~= Enum.KeyCode.ButtonB then return end
	if shelterPanel.Visible then
		closeShelters()
	elseif objectivePanel.Visible then
		closeObjectives()
	elseif inventoryPanel.Visible then
		closeInventory()
	elseif settingsPanel.Visible then
		closeSettings()
	end
end)

local function getEffectiveTextScale(): number
	-- Roblox applies GuiService.PreferredTextSize in its text-rendering pipeline.
	-- Only multiply by the in-experience session preference here to avoid double scaling.
	return settings:Get("TextScale")
end
local function clearObjectiveRows()
	for _, row in ipairs(objectiveRows) do row.Frame:Destroy() end
	table.clear(objectiveRows)
end

local function addObjectiveRow(objective: any, order: number)
	local highContrast = settings:Get("HighContrast")
	local scale = getEffectiveTextScale()
	local frame = Instance.new("Frame")
	frame.Name = "ObjectiveRow"
	frame.LayoutOrder = order
	frame.Size = UDim2.new(1, -8, 0, 108)
	frame.BackgroundColor3 = if highContrast then Color3.fromRGB(32, 32, 32) else Color3.fromRGB(36, 47, 60)
	frame.BackgroundTransparency = 0.06
	frame.BorderSizePixel = 0
	frame.Parent = objectiveScroll
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = if highContrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(83, 101, 119)
	stroke.Transparency = 0.45
	stroke.Parent = frame

	local titleLabel = Instance.new("TextLabel")
	titleLabel.BackgroundTransparency = 1
	titleLabel.Position = UDim2.fromOffset(10, 7)
	titleLabel.Size = UDim2.new(1, -128, 0, 20)
	titleLabel.Font = Enum.Font.GothamSemibold
	titleLabel.TextSize = math.floor(12 * scale)
	titleLabel.TextColor3 = if highContrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(235, 239, 243)
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
	titleLabel.Text = objective.Name
	titleLabel.Parent = frame

	local stateLabel = Instance.new("TextLabel")
	stateLabel.BackgroundTransparency = 1
	stateLabel.AnchorPoint = Vector2.new(1, 0)
	stateLabel.Position = UDim2.new(1, -10, 0, 8)
	stateLabel.Size = UDim2.fromOffset(96, 18)
	stateLabel.Font = Enum.Font.GothamSemibold
	stateLabel.TextSize = math.floor(9 * scale)
	stateLabel.TextColor3 = if highContrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(166, 204, 190)
	stateLabel.TextXAlignment = Enum.TextXAlignment.Right
	stateLabel.Text = string.upper(string.gsub(objective.State, "([%l])([%u])", "%1 %2"))
	stateLabel.Parent = frame

	local descriptionLabel = Instance.new("TextLabel")
	descriptionLabel.BackgroundTransparency = 1
	descriptionLabel.Position = UDim2.fromOffset(10, 29)
	descriptionLabel.Size = UDim2.new(1, -20, 0, 30)
	descriptionLabel.Font = Enum.Font.Gotham
	descriptionLabel.TextSize = math.floor(10 * scale)
	descriptionLabel.TextColor3 = if highContrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(191, 204, 216)
	descriptionLabel.TextXAlignment = Enum.TextXAlignment.Left
	descriptionLabel.TextYAlignment = Enum.TextYAlignment.Top
	descriptionLabel.TextWrapped = true
	descriptionLabel.TextTruncate = Enum.TextTruncate.AtEnd
	descriptionLabel.Text = objective.Description
	descriptionLabel.Parent = frame

	local progressLabel = Instance.new("TextLabel")
	progressLabel.BackgroundTransparency = 1
	progressLabel.Position = UDim2.fromOffset(10, 62)
	progressLabel.Size = UDim2.new(1, -20, 0, 16)
	progressLabel.Font = Enum.Font.Gotham
	progressLabel.TextSize = math.floor(9 * scale)
	progressLabel.TextColor3 = if highContrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(166, 181, 195)
	progressLabel.TextXAlignment = Enum.TextXAlignment.Left
	local requirementText = if objective.RequiredPlayers == 1
		then "1 SURVIVOR REQUIRED"
		else string.format("%d SURVIVORS REQUIRED", objective.RequiredPlayers)
	progressLabel.Text = string.format("%.0f / %.0f · %s",
		objective.CurrentProgress, objective.RequiredProgress, requirementText)
	progressLabel.Parent = frame

	local progressBar = Instance.new("Frame")
	progressBar.Position = UDim2.fromOffset(10, 84)
	progressBar.Size = UDim2.new(1, -20, 0, 8)
	progressBar.BackgroundColor3 = Color3.fromRGB(55, 65, 75)
	progressBar.BorderSizePixel = 0
	progressBar.ClipsDescendants = true
	progressBar.Parent = frame
	local fill = Instance.new("Frame")
	local ratio = if objective.State == "Completed" then 1
		else math.clamp(objective.CurrentProgress / objective.RequiredProgress, 0, 1)
	fill.Size = UDim2.new(ratio, 0, 1, 0)
	fill.BackgroundColor3 = if highContrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(91, 151, 132)
	fill.BorderSizePixel = 0
	fill.Parent = progressBar
	table.insert(objectiveRows, {
		Frame = frame,
		Stroke = stroke,
		Title = titleLabel,
		State = stateLabel,
		Description = descriptionLabel,
		Progress = progressLabel,
		Fill = fill,
	})
end

local function clearShelterRows()
	for _, row in ipairs(shelterRows) do row.Frame:Destroy() end
	table.clear(shelterRows)
end

local function addShelterRow(structure: any, order: number)
	local highContrast = settings:Get("HighContrast")
	local scale = settings:Get("TextScale")
	local frame = Instance.new("Frame")
	frame.Name = "ShelterRow"
	frame.LayoutOrder = order
	frame.Size = UDim2.new(1, -8, 0, 92)
	frame.BackgroundColor3 = if highContrast then Color3.fromRGB(32, 32, 32) else Color3.fromRGB(36, 47, 60)
	frame.BackgroundTransparency = 0.06
	frame.BorderSizePixel = 0
	frame.Parent = shelterScroll
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = if highContrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(83, 101, 119)
	stroke.Transparency = 0.45
	stroke.Parent = frame

	local titleLabel = Instance.new("TextLabel")
	titleLabel.BackgroundTransparency = 1
	titleLabel.Position = UDim2.fromOffset(10, 7)
	titleLabel.Size = UDim2.new(1, -112, 0, 20)
	titleLabel.Font = Enum.Font.GothamSemibold
	titleLabel.TextSize = math.floor(12 * scale)
	titleLabel.TextColor3 = if highContrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(235, 239, 243)
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
	titleLabel.Text = string.upper(string.gsub(structure.BuildableId, "_", " "))
	titleLabel.Parent = frame

	local regionLabel = Instance.new("TextLabel")
	regionLabel.BackgroundTransparency = 1
	regionLabel.AnchorPoint = Vector2.new(1, 0)
	regionLabel.Position = UDim2.new(1, -10, 0, 8)
	regionLabel.Size = UDim2.fromOffset(96, 18)
	regionLabel.Font = Enum.Font.GothamSemibold
	regionLabel.TextSize = math.floor(9 * scale)
	regionLabel.TextColor3 = if highContrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(166, 181, 195)
	regionLabel.TextXAlignment = Enum.TextXAlignment.Right
	regionLabel.TextTruncate = Enum.TextTruncate.AtEnd
	regionLabel.Text = string.upper(string.gsub(structure.RegionId, "_", " "))
	regionLabel.Parent = frame

	local stateLabel = Instance.new("TextLabel")
	stateLabel.BackgroundTransparency = 1
	stateLabel.Position = UDim2.fromOffset(10, 30)
	stateLabel.Size = UDim2.new(1, -20, 0, 16)
	stateLabel.Font = Enum.Font.GothamSemibold
	stateLabel.TextSize = math.floor(9 * scale)
	stateLabel.TextColor3 = if highContrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(166, 204, 190)
	stateLabel.TextXAlignment = Enum.TextXAlignment.Left
	stateLabel.Text = string.upper(structure.State)
	stateLabel.Parent = frame

	local healthLabel = Instance.new("TextLabel")
	healthLabel.BackgroundTransparency = 1
	healthLabel.Position = UDim2.fromOffset(10, 48)
	healthLabel.Size = UDim2.new(1, -20, 0, 14)
	healthLabel.Font = Enum.Font.Gotham
	healthLabel.TextSize = math.floor(9 * scale)
	healthLabel.TextColor3 = if highContrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(191, 204, 216)
	healthLabel.TextXAlignment = Enum.TextXAlignment.Left
	healthLabel.Text = string.format("%.0f / %.0f HEALTH", structure.Health, structure.MaximumHealth)
	healthLabel.Parent = frame

	local progressBar = Instance.new("Frame")
	progressBar.Position = UDim2.fromOffset(10, 70)
	progressBar.Size = UDim2.new(1, -20, 0, 8)
	progressBar.BackgroundColor3 = Color3.fromRGB(55, 65, 75)
	progressBar.BorderSizePixel = 0
	progressBar.ClipsDescendants = true
	progressBar.Parent = frame
	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(math.clamp(structure.Health / structure.MaximumHealth, 0, 1), 0, 1, 0)
	fill.BackgroundColor3 = if highContrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(91, 151, 132)
	fill.BorderSizePixel = 0
	fill.Parent = progressBar
	table.insert(shelterRows, {
		Frame = frame,
		Stroke = stroke,
		Title = titleLabel,
		Region = regionLabel,
		State = stateLabel,
		Health = healthLabel,
		Fill = fill,
	})
end

local function clearInventoryRows()
	for _, row in ipairs(inventoryRows) do row:Destroy() end
	table.clear(inventoryRows)
end

local function addInventoryRow(textValue: string, order: number)
	local row = Instance.new("TextLabel")
	row.Name = "InventoryItem"
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -8, 0, 34)
	row.BackgroundColor3 = if settings:Get("HighContrast")
		then Color3.fromRGB(32, 32, 32) else Color3.fromRGB(36, 47, 60)
	row.BackgroundTransparency = 0.08
	row.BorderSizePixel = 0
	row.Font = Enum.Font.Gotham
	row.TextSize = math.floor(12 * getEffectiveTextScale())
	row.TextColor3 = if settings:Get("HighContrast")
		then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(220, 228, 235)
	row.TextXAlignment = Enum.TextXAlignment.Left
	row.TextTruncate = Enum.TextTruncate.AtEnd
	row.Text = "  " .. textValue
	row.Parent = inventoryScroll
	local rowCorner = Instance.new("UICorner")
	rowCorner.CornerRadius = UDim.new(0, 5)
	rowCorner.Parent = row
	table.insert(inventoryRows, row)
end

local function layoutSummaryLabels()
	local width = math.max(1, panel.AbsoluteSize.X - 28)
	local y = 62
	local function place(label: GuiObject, minHeight: number, maxHeight: number, gap: number)
		if not label.Visible then return end
		local text = if label:IsA("TextLabel") or label:IsA("TextButton") then label.Text else ""
		local textSize = if label:IsA("TextLabel") or label:IsA("TextButton") then label.TextSize else 10
		local font = if label:IsA("TextLabel") or label:IsA("TextButton") then label.Font else Enum.Font.Gotham
		local bounds = TextService:GetTextSize(text, textSize, font, Vector2.new(width, math.huge))
		local height = math.clamp(math.ceil(bounds.Y) + 4, minHeight, maxHeight)
		label.Position = UDim2.fromOffset(14, y)
		label.Size = UDim2.new(1, -28, 0, height)
		y += height + gap
	end

	place(detail, 16, 52, 4)
	place(conditionLabel, 16, 36, 4)
	place(healthLabel, 16, 36, 3)
	if healthBar.Visible then
		healthBar.Position = UDim2.fromOffset(14, y)
		y += 12
	end
	place(statusLabel, 16, 44, 4)
	place(objectiveLabel, 44, 84, 4)
	place(shelterLabel, 44, 84, 4)
	place(inventoryLabel, 58, 104, 4)

	local contentHeight = math.max(90, y + 8)
	panel.CanvasSize = UDim2.new(0, 0, 0, contentHeight)
	if currentParticipantRole == nil or currentParticipantRole == "Threat" or currentMatchPhase == "Results" or currentMatchPhase == "Returning" or currentMatchPhase == "Closed" then
		local compactHeight = math.clamp(contentHeight, 90, 180)
		panel.Size = UDim2.new(1, -36, 0, compactHeight)
		sizeConstraint.MinSize = Vector2.new(180, 90)
	else
		local camera = Workspace.CurrentCamera
		local availableHeight = if camera ~= nil then math.max(180, camera.ViewportSize.Y - 36) else 304
		panel.Size = UDim2.new(1, -36, 0, math.min(340, availableHeight))
		sizeConstraint.MinSize = Vector2.new(180, 180)
	end
	local maxCanvasPosition = math.max(0, contentHeight - panel.AbsoluteSize.Y)
	panel.CanvasPosition = Vector2.new(panel.CanvasPosition.X, math.clamp(panel.CanvasPosition.Y, 0, maxCanvasPosition))
end

local function updateResponsiveLayout()
	local camera = Workspace.CurrentCamera
	if camera == nil then return end
	local availableHeight = math.max(180, camera.ViewportSize.Y - 36)
	panel.Size = UDim2.new(1, -36, 0, math.min(340, availableHeight))
	settingsPanel.Size = UDim2.new(1, -36, 0, math.min(420, availableHeight))
	inventoryPanel.Size = UDim2.new(1, -36, 0, math.min(400, availableHeight))
	objectivePanel.Size = UDim2.new(1, -36, 0, math.min(420, availableHeight))
	shelterPanel.Size = UDim2.new(1, -36, 0, math.min(420, availableHeight))
	layoutSummaryLabels()
end

local function bindViewport(camera: Camera?)
	if camera == nil then return end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveLayout)
	updateResponsiveLayout()
end

Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	bindViewport(Workspace.CurrentCamera)
end)
bindViewport(Workspace.CurrentCamera)

local function applyAudioSettings()
	local musicGroup = SoundService:FindFirstChild("Music")
	if musicGroup ~= nil and musicGroup:IsA("SoundGroup") then
		musicGroup.Volume = settings:Get("MusicVolume")
	end
	local effectsGroup = SoundService:FindFirstChild("SFX")
	if effectsGroup ~= nil and effectsGroup:IsA("SoundGroup") then
		effectsGroup.Volume = settings:Get("SFXVolume")
	end
end

local function refreshSettings()
	local contrast = settings:Get("HighContrast")
	local preferredTransparency = GuiService.PreferredTransparency
	panel.BackgroundTransparency = (if contrast then 0 else 0.12) * preferredTransparency
	settingsPanel.BackgroundTransparency = (if contrast then 0 else 0.04) * preferredTransparency
	inventoryPanel.BackgroundTransparency = (if contrast then 0 else 0.04) * preferredTransparency
	objectivePanel.BackgroundTransparency = (if contrast then 0 else 0.04) * preferredTransparency
	shelterPanel.BackgroundTransparency = (if contrast then 0 else 0.04) * preferredTransparency
	panel.BackgroundColor3 = if contrast then Color3.fromRGB(0, 0, 0) else Color3.fromRGB(17, 24, 34)
	settingsPanel.BackgroundColor3 = if contrast then Color3.fromRGB(0, 0, 0) else Color3.fromRGB(17, 24, 34)
	inventoryPanel.BackgroundColor3 = if contrast then Color3.fromRGB(0, 0, 0) else Color3.fromRGB(17, 24, 34)
	inventoryPanelStroke.Color = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(83, 101, 119)
	objectivePanel.BackgroundColor3 = if contrast then Color3.fromRGB(0, 0, 0) else Color3.fromRGB(17, 24, 34)
	objectivePanelStroke.Color = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(83, 101, 119)
	shelterPanel.BackgroundColor3 = if contrast then Color3.fromRGB(0, 0, 0) else Color3.fromRGB(17, 24, 34)
	shelterPanelStroke.Color = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(83, 101, 119)
	shelterTitle.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(235, 239, 243)
	shelterSubtitle.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(166, 181, 195)
	shelterPanelSummary.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(191, 204, 216)
	shelterLabel.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(191, 204, 216)
	for _, row in ipairs(shelterRows) do
		row.Frame.BackgroundColor3 = if contrast then Color3.fromRGB(32, 32, 32) else Color3.fromRGB(36, 47, 60)
		row.Stroke.Color = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(83, 101, 119)
		row.Title.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(235, 239, 243)
		row.Region.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(166, 181, 195)
		row.State.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(166, 204, 190)
		row.Health.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(191, 204, 216)
		row.Fill.BackgroundColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(91, 151, 132)
	end
	objectiveTitle.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(235, 239, 243)
	objectiveSubtitle.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(166, 181, 195)
	objectivePanelSummary.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(191, 204, 216)
	objectiveLabel.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(191, 204, 216)
	for _, row in ipairs(objectiveRows) do
		row.Frame.BackgroundColor3 = if contrast then Color3.fromRGB(32, 32, 32) else Color3.fromRGB(36, 47, 60)
		row.Stroke.Color = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(83, 101, 119)
		row.Title.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(235, 239, 243)
		row.State.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(166, 204, 190)
		row.Description.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(191, 204, 216)
		row.Progress.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(166, 181, 195)
		row.Fill.BackgroundColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(91, 151, 132)
	end
	roleRevealCard.BackgroundColor3 = if contrast then Color3.fromRGB(0, 0, 0) else Color3.fromRGB(17, 24, 34)
	roleRevealStroke.Color = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(83, 101, 119)
	roleRevealTitle.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(191, 204, 216)
	roleRevealRole.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(245, 248, 250)
	roleRevealMap.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(166, 181, 195)
	roleRevealHint.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(166, 181, 195)
	inventoryCarryLabel.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(191, 204, 216)
	inventoryWeightFill.BackgroundColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(91, 151, 132)
	for _, row in ipairs(inventoryRows) do
		row.BackgroundColor3 = if contrast then Color3.fromRGB(32, 32, 32) else Color3.fromRGB(36, 47, 60)
		row.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(220, 228, 235)
	end
	healthFill.BackgroundColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(91, 151, 132)
	inventoryLabel.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(191, 204, 216)
	local scale = settings:Get("TextScale")
	title.TextSize = math.floor(16 * scale)
	phase.TextSize = math.floor(13 * scale)
	settingsTitle.TextSize = math.floor(14 * scale)
	objectiveTitle.TextSize = math.floor(14 * scale)
	objectiveSubtitle.TextSize = math.floor(8 * scale)
	objectivePanelSummary.TextSize = math.floor(10 * scale)
	objectiveCloseButton.TextSize = math.floor(10 * scale)
	objectiveLabel.TextSize = math.floor(10 * scale)
	shelterTitle.TextSize = math.floor(14 * scale)
	shelterSubtitle.TextSize = math.floor(8 * scale)
	shelterPanelSummary.TextSize = math.floor(10 * scale)
	shelterCloseButton.TextSize = math.floor(10 * scale)
	shelterLabel.TextSize = math.floor(10 * scale)
	settingsSubtitle.TextSize = math.floor(8 * scale)
	captionAvailability.TextSize = math.floor(9 * scale)
	captionAvailability.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(166, 181, 195)
	settingsSubtitle.TextColor3 = if contrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(166, 181, 195)
	roleRevealTitle.TextSize = math.floor(12 * scale)
	roleRevealRole.TextSize = math.floor(32 * scale)
	roleRevealMap.TextSize = math.floor(11 * scale)
	roleRevealHint.TextSize = math.floor(8 * scale)
	roleRevealContinue.TextSize = math.floor(11 * scale)
	settingsCloseButton.TextSize = math.floor(10 * scale)
	inventoryTitle.TextSize = math.floor(14 * scale)
	inventoryCloseButton.TextSize = math.floor(10 * scale)
	inventoryCarryLabel.TextSize = math.floor(11 * scale)
	inventoryLabel.TextSize = math.floor(10 * scale)
	settingsButton.TextSize = math.floor(10 * scale)
	detail.TextSize = math.floor(11 * scale)
	conditionLabel.TextSize = math.floor(11 * scale)
	healthLabel.TextSize = math.floor(10 * scale)
	statusLabel.TextSize = math.floor(10 * scale)
	for _, row in ipairs(inventoryRows) do row.TextSize = math.floor(12 * scale) end
	for _, row in ipairs(objectiveRows) do
		row.Title.TextSize = math.floor(12 * scale)
		row.State.TextSize = math.floor(9 * scale)
		row.Description.TextSize = math.floor(10 * scale)
		row.Progress.TextSize = math.floor(9 * scale)
	end
	for _, row in ipairs(shelterRows) do
		row.Title.TextSize = math.floor(12 * scale)
		row.Region.TextSize = math.floor(9 * scale)
		row.State.TextSize = math.floor(9 * scale)
		row.Health.TextSize = math.floor(9 * scale)
	end
	for key, item in pairs(settingButtons) do
		item.Button.Text = "  " .. settingLabel(key, item.Label)
		item.Button.TextSize = math.floor(12 * scale)
		local available = audioGroupAvailable(key)
		item.Button.Active = available
		item.Button.AutoButtonColor = available
	end
	applyAudioSettings()
	layoutSummaryLabels()
end
settings:GetChangedSignal():Connect(refreshSettings)
GuiService:GetPropertyChangedSignal("PreferredTextSize"):Connect(refreshSettings)
GuiService:GetPropertyChangedSignal("PreferredTransparency"):Connect(refreshSettings)
GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(function()
	if roleReveal.Visible and GuiService.ReducedMotionEnabled then
		roleReveal.BackgroundTransparency = 0.2 * GuiService.PreferredTransparency
		roleRevealCard.BackgroundTransparency = 0.02 * GuiService.PreferredTransparency
	end
end)
SoundService.ChildAdded:Connect(function(child)
	if child.Name == "Music" or child.Name == "SFX" then
		applyAudioSettings()
		refreshSettings()
	end
end)
SoundService.ChildRemoved:Connect(function(child)
	if child.Name == "Music" or child.Name == "SFX" then refreshSettings() end
end)
refreshSettings()

local NOTIFICATION_DOMAIN_LABELS = {
	Match = "MATCH STATUS UPDATED",
	SurvivorState = "SURVIVOR STATUS UPDATED",
	Combat = "COMBAT STATUS UPDATED",
	Objectives = "OBJECTIVE STATUS UPDATED",
	Inventory = "INVENTORY STATUS UPDATED",
	Shelter = "SHELTER STATUS UPDATED",
	Threat = "THREAT STATUS UPDATED",
}

local function formatNotificationDomain(domainType: any): string
	if typeof(domainType) == "string" then
		return NOTIFICATION_DOMAIN_LABELS[domainType] or "MATCH STATUS UPDATED"
	end
	return "MATCH STATUS UPDATED"
end

local function formatMatchResponseStatus(response: any): string
	local status = response.Status
	local message = if status == "Accepted" or status == "Succeeded" or status == "AlreadyApplied"
		then "MATCH STATUS RECEIVED"
		elseif status == "Pending" then "MATCH STATUS PENDING · WAITING FOR SERVER"
		elseif status == "Rejected" then "MATCH RECOVERY REQUEST NOT ACCEPTED"
		elseif status == "Conflict" then "MATCH STATE CHANGED · WAIT FOR UPDATE"
		elseif status == "Unavailable" then "MATCH RECOVERY TEMPORARILY UNAVAILABLE"
		else "MATCH STATUS UNKNOWN"
	if response.RetryHint == true and status ~= "Accepted" and status ~= "Succeeded" and status ~= "AlreadyApplied" then
		message ..= " · REJOIN IF STUCK"
	end
	return message
end

local function inputLabel(): string
	local preferred = UserInputService.PreferredInput
	if preferred == Enum.PreferredInput.Touch then return "TOUCH" end
	if preferred == Enum.PreferredInput.Gamepad then return "GAMEPAD" end
	if preferred == Enum.PreferredInput.MicroGamepad then return "LIMITED GAMEPAD" end
	return "KEYBOARD / MOUSE"
end

local remoteStatus = "CONNECTION UNAVAILABLE"
local boundRemotes = {}

local function isFiniteNumber(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function render()
	local view = state:GetView()
	currentMatchPhase = view.Phase
	if view.MatchId == nil then
		currentParticipantRole = nil
		screenGui:SetAttribute("OwnRole", nil)
		title.Text = "MATCH"
		phase.Text = "WAITING FOR SERVER STATE"
		detail.Text = string.format("%s  |  %s", inputLabel(), remoteStatus)
		conditionLabel.Visible = true
		conditionLabel.Text = "PARTICIPANT · WAITING FOR SERVER STATE"
		if remoteStatus == "CONNECTION UNAVAILABLE" or remoteStatus == "CONNECTION INCOMPLETE" then
			conditionLabel.Text = "REJOIN IF STUCK"
		end
		healthLabel.Visible = false
		healthBar.Visible = false
		statusLabel.Visible = false
		objectiveLabel.Visible = false
		shelterLabel.Visible = false
		inventoryLabel.Visible = false
		objectivePanel.Visible = false
		shelterPanel.Visible = false
		inventoryPanel.Visible = false
		roleReveal.Visible = false
		healthFill.Size = UDim2.new(0, 0, 1, 0)
		clearInventoryRows()
		lastInventoryRevision = nil
		layoutSummaryLabels()
		return
	end
	if remoteStatus ~= "CONNECTION UNAVAILABLE" and remoteStatus ~= "CONNECTION INCOMPLETE" then
		remoteStatus = "MATCH SNAPSHOT RECEIVED · OTHER DOMAINS SYNC INDEPENDENTLY"
	end
	title.Text = string.upper(string.gsub(view.MapId or "MATCH", "([%l])([%u])", "%1 %2"))
	phase.Text = view.Phase or "Match state unavailable"
	detail.Text = string.format("%s  |  %s", inputLabel(), remoteStatus)

	local matchSnapshot = state:GetDomainSnapshot("Match")
	local matchPayload = matchSnapshot and matchSnapshot.Payload
	local survivorSnapshot = state:GetDomainSnapshot("SurvivorState")
	local survivorPayload = survivorSnapshot and survivorSnapshot.Payload
	local projectedRole = if typeof(matchPayload) == "table" then matchPayload.OwnRole else nil
	local participantRole = if typeof(projectedRole) == "string" then projectedRole
		elseif typeof(survivorPayload) == "table" and typeof(survivorPayload.Role) == "string"
		then survivorPayload.Role else nil
	currentParticipantRole = participantRole
	screenGui:SetAttribute("OwnRole", participantRole)
	local isSurvivor = participantRole == "Survivor"
	if participantRole == "Threat" then
		panel.Size = UDim2.new(1, -36, 0, 90)
		panel.CanvasSize = UDim2.new(0, 0, 0, 90)
		sizeConstraint.MinSize = Vector2.new(180, 90)
	else
		panel.Size = UDim2.new(1, -36, 0, 340)
		panel.CanvasSize = UDim2.new(0, 0, 0, 340)
		sizeConstraint.MinSize = Vector2.new(180, 180)
	end
	local participationState = if typeof(survivorPayload) == "table"
		then survivorPayload.ParticipationState else nil
	local isObjectivePhase = view.Phase == "Preparation" or view.Phase == "Active"
		or view.Phase == "Escalation" or view.Phase == "FinalObjective"
	local isSurvivorInPlay = isSurvivor and isObjectivePhase and (
		participationState == "Active" or participationState == "Revived" or participationState == "Downed"
	)
	if participantRole ~= nil then showRoleReveal(participantRole, view.MapId) end
	if not isSurvivorInPlay and objectivePanel.Visible then
		objectivePanel.Visible = false
		panel.Visible = true
		if isGamepadPreferredInput() then
			GuiService.SelectedObject = settingsButton
		end
	end
	if not isSurvivorInPlay and inventoryPanel.Visible then
		inventoryPanel.Visible = false
		panel.Visible = true
		if isGamepadPreferredInput() then
			GuiService.SelectedObject = settingsButton
		end
	end
	conditionLabel.Visible = participantRole == nil or isSurvivor
		or view.Phase == "Results" or view.Phase == "Returning" or view.Phase == "Closed"
	healthLabel.Visible = isSurvivorInPlay
	healthBar.Visible = isSurvivorInPlay
	statusLabel.Visible = isSurvivorInPlay
	inventoryLabel.Visible = isSurvivorInPlay
	if view.Phase == "Results" then
		conditionLabel.Text = "RESULTS · PENDING"
		detail.Text = "REWARD STATUS UNAVAILABLE"
	elseif view.Phase == "Returning" then
		conditionLabel.Text = "RETURNING · PENDING"
		detail.Text = "WAITING FOR HUB HANDOFF"
	elseif view.Phase == "Closed" then
		conditionLabel.Text = "MATCH CLOSED"
		detail.Text = "SESSION CLEANUP PENDING"
	elseif participantRole == nil then
		conditionLabel.Text = "PARTICIPANT · WAITING FOR SERVER STATE"
	elseif isSurvivor and typeof(participationState) == "string" then
		conditionLabel.Text = "SURVIVOR · " .. string.upper(participationState)
	elseif isSurvivor then
		conditionLabel.Text = "SURVIVOR · STATE SYNCING"
	else
		conditionLabel.Visible = false
	end
	if remoteStatus == "CONNECTION UNAVAILABLE" or remoteStatus == "CONNECTION INCOMPLETE" then
		conditionLabel.Text = "REJOIN IF STUCK"
	end

	local combatSnapshot = state:GetDomainSnapshot("Combat")
	local combatPayload = combatSnapshot and combatSnapshot.Payload
	local participantStateRevision = if typeof(survivorPayload) == "table"
		then survivorPayload.StateRevision else nil
	local participantPhaseRevision = if typeof(survivorPayload) == "table"
		then survivorPayload.PhaseRevision else nil
	local combatStateInSync = typeof(combatPayload) == "table"
		and combatPayload.ParticipantStateRevision == participantStateRevision
		and combatPayload.ParticipantPhaseRevision == participantPhaseRevision
		and combatPayload.PhaseRevision == view.PhaseRevision
	if combatStateInSync
		and isFiniteNumber(combatPayload.Health)
		and isFiniteNumber(combatPayload.MaxHealth)
		and combatPayload.MaxHealth > 0 then
		local health = math.clamp(combatPayload.Health, 0, combatPayload.MaxHealth)
		local ratio = health / combatPayload.MaxHealth
		healthLabel.Text = string.format("CONDITION · %d / %d",
			math.floor(health + 0.5), math.floor(combatPayload.MaxHealth + 0.5))
		healthFill.Size = UDim2.new(ratio, 0, 1, 0)
		if settings:Get("HighContrast") then
			healthFill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		elseif ratio <= 0.25 then
			healthFill.BackgroundColor3 = Color3.fromRGB(174, 83, 76)
		elseif ratio <= 0.5 then
			healthFill.BackgroundColor3 = Color3.fromRGB(190, 143, 76)
		else
			healthFill.BackgroundColor3 = Color3.fromRGB(91, 151, 132)
		end
		local statusParts = {}
		if typeof(combatPayload.StatusEffects) == "table" then
			for _, effect in ipairs(combatPayload.StatusEffects) do
				if typeof(effect) == "table" and typeof(effect.StatusId) == "string" then
					local remaining = if isFiniteNumber(effect.RemainingSeconds)
						then math.max(0, math.ceil(effect.RemainingSeconds)) else 0
					table.insert(statusParts, string.format("%s %ds", effect.StatusId, remaining))
				end
			end
		end
		statusLabel.Text = if #statusParts > 0 then "STATUS · " .. table.concat(statusParts, ", ") else "STATUS · CLEAR"
	else
		local hasCombatSnapshot = typeof(combatPayload) == "table"
		healthLabel.Text = if hasCombatSnapshot then "CONDITION · SYNCING" else "CONDITION · WAITING FOR SERVER STATE"
		statusLabel.Text = if hasCombatSnapshot then "STATUS · SYNCING" else "STATUS · WAITING"
		healthFill.Size = UDim2.new(0, 0, 1, 0)
	end

	local objectiveSnapshot = state:GetDomainSnapshot("Objectives")
	local objectivePayload = objectiveSnapshot and objectiveSnapshot.Payload
	objectiveLabel.Visible = isSurvivorInPlay and isObjectivePhase
	if isSurvivorInPlay and isObjectivePhase and typeof(objectivePayload) == "table" and objectivePayload.Eligible == true
		and typeof(objectivePayload.Objectives) == "table" then
		local activeCount = if isFiniteNumber(objectivePayload.ActiveCount)
			and objectivePayload.ActiveCount >= 0 and objectivePayload.ActiveCount % 1 == 0
			then objectivePayload.ActiveCount else 0
		local completedCount = if isFiniteNumber(objectivePayload.CompletedCount)
			and objectivePayload.CompletedCount >= 0 and objectivePayload.CompletedCount % 1 == 0
			then objectivePayload.CompletedCount else 0
		local failedCount = if isFiniteNumber(objectivePayload.FailedCount)
			and objectivePayload.FailedCount >= 0 and objectivePayload.FailedCount % 1 == 0
			then objectivePayload.FailedCount else 0
		objectiveLabel.Text = string.format(
			"OBJECTIVES · %d ACTIVE · %d COMPLETE\n%d FAILED · SELECT TO VIEW",
			activeCount, completedCount, failedCount
		)
		objectivePanelSummary.Text = string.format(
			"%d ACTIVE · %d COMPLETE · %d FAILED",
			activeCount, completedCount, failedCount
		)
		if #objectivePayload.Objectives == 0 then
			objectivePanelSummary.Text = objectivePanelSummary.Text .. " · NO VISIBLE TASKS"
		end
		if lastObjectiveRevision ~= objectiveSnapshot.DomainRevision then
			clearObjectiveRows()
			for index, objective in ipairs(objectivePayload.Objectives) do
				if typeof(objective) == "table"
					and typeof(objective.Name) == "string"
					and typeof(objective.Description) == "string"
					and typeof(objective.State) == "string"
					and isFiniteNumber(objective.CurrentProgress)
					and isFiniteNumber(objective.RequiredProgress)
					and objective.RequiredProgress > 0
					and objective.CurrentProgress >= 0
					and objective.CurrentProgress <= objective.RequiredProgress
					and isFiniteNumber(objective.RequiredPlayers)
					and objective.RequiredPlayers > 0
					and objective.RequiredPlayers % 1 == 0
					and (objective.State == "Available" or objective.State == "InProgress"
						or objective.State == "Completed" or objective.State == "Failed") then
					addObjectiveRow(objective, index)
				end
			end
			lastObjectiveRevision = objectiveSnapshot.DomainRevision
		end
	elseif isSurvivorInPlay and isObjectivePhase then
		objectiveLabel.Text = "OBJECTIVES · WAITING FOR SERVER STATE\nSELECT WHEN READY"
		objectivePanelSummary.Text = "WAITING FOR SERVER OBJECTIVE STATE"
		if lastObjectiveRevision ~= nil then
			clearObjectiveRows()
			lastObjectiveRevision = nil
		end
	else
		objectiveLabel.Visible = false
		if objectivePanel.Visible then closeObjectives() end
	end

	local shelterSnapshot = state:GetDomainSnapshot("Shelters")
	local shelterPayload = shelterSnapshot and shelterSnapshot.Payload
	shelterLabel.Visible = isSurvivorInPlay
	if isSurvivorInPlay and typeof(shelterPayload) == "table" and shelterPayload.Eligible == true
		and typeof(shelterPayload.Structures) == "table" then
		local activeCount = if isFiniteNumber(shelterPayload.ActiveCount)
			and shelterPayload.ActiveCount >= 0 and shelterPayload.ActiveCount % 1 == 0
			then shelterPayload.ActiveCount else 0
		local damagedCount = if isFiniteNumber(shelterPayload.DamagedCount)
			and shelterPayload.DamagedCount >= 0 and shelterPayload.DamagedCount % 1 == 0
			then shelterPayload.DamagedCount else 0
		local destroyedCount = if isFiniteNumber(shelterPayload.DestroyedCount)
			and shelterPayload.DestroyedCount >= 0 and shelterPayload.DestroyedCount % 1 == 0
			then shelterPayload.DestroyedCount else 0
		shelterLabel.Text = string.format(
			"MY SHELTERS · %d ACTIVE · %d DAMAGED\n%d DESTROYED · SELECT TO VIEW",
			activeCount, damagedCount, destroyedCount
		)
		shelterPanelSummary.Text = string.format(
			"%d ACTIVE · %d DAMAGED · %d DESTROYED",
			activeCount, damagedCount, destroyedCount
		)
		if #shelterPayload.Structures == 0 then
			shelterPanelSummary.Text = shelterPanelSummary.Text .. " · NO OWNED STRUCTURES"
		end
		if lastShelterRevision ~= shelterSnapshot.DomainRevision then
			clearShelterRows()
			for index, structure in ipairs(shelterPayload.Structures) do
				if typeof(structure) == "table"
					and typeof(structure.BuildableId) == "string"
					and typeof(structure.RegionId) == "string"
					and isFiniteNumber(structure.Health)
					and isFiniteNumber(structure.MaximumHealth)
					and structure.MaximumHealth > 0
					and structure.Health >= 0 and structure.Health <= structure.MaximumHealth
					and isFiniteNumber(structure.Revision)
					and structure.Revision > 0 and structure.Revision % 1 == 0
					and (structure.State == "Active" or structure.State == "Damaged"
						or structure.State == "Destroyed") then
					addShelterRow(structure, index)
				end
			end
			lastShelterRevision = shelterSnapshot.DomainRevision
		end
	elseif isSurvivorInPlay then
		shelterLabel.Text = "MY SHELTERS · WAITING FOR SERVER STATE\nSELECT WHEN READY"
		shelterPanelSummary.Text = "WAITING FOR SERVER SHELTER STATE"
		if lastShelterRevision ~= nil then
			clearShelterRows()
			lastShelterRevision = nil
		end
	else
		shelterLabel.Visible = false
		if shelterPanel.Visible then closeShelters() end
	end

	local inventorySnapshot = state:GetDomainSnapshot("Inventory")
	local inventoryPayload = inventorySnapshot and inventorySnapshot.Payload
	if typeof(inventoryPayload) == "table" and typeof(inventoryPayload.Items) == "table"
		and isFiniteNumber(inventoryPayload.CurrentWeight) and isFiniteNumber(inventoryPayload.MaxWeight)
		and inventoryPayload.MaxWeight > 0 then
		local itemCount = #inventoryPayload.Items
		local carryLine = string.format("INVENTORY · CARRY %.1f / %.1f",
			inventoryPayload.CurrentWeight, inventoryPayload.MaxWeight)
		inventoryLabel.Text = carryLine .. string.format("\n%d STACKS · SELECT TO VIEW", itemCount)
		inventoryCarryLabel.Text = string.format("CARRY WEIGHT · %.1f / %.1f · READ ONLY",
			inventoryPayload.CurrentWeight, inventoryPayload.MaxWeight)
		inventoryWeightFill.Size = UDim2.new(
			math.clamp(inventoryPayload.CurrentWeight / inventoryPayload.MaxWeight, 0, 1), 0, 1, 0
		)
		if lastInventoryRevision ~= inventorySnapshot.DomainRevision then
			clearInventoryRows()
			if itemCount == 0 then
				addInventoryRow("No items carried", 1)
			else
				for index, item in ipairs(inventoryPayload.Items) do
					if typeof(item) == "table" and typeof(item.ItemId) == "string"
						and isFiniteNumber(item.Quantity) then
						addInventoryRow(string.format("%s   × %d",
							item.ItemId, math.floor(item.Quantity)), index)
					end
				end
			end
			lastInventoryRevision = inventorySnapshot.DomainRevision
		end
	else
		inventoryLabel.Text = "INVENTORY · WAITING FOR SERVER STATE\nSELECT WHEN READY"
		inventoryCarryLabel.Text = "CARRY WEIGHT · WAITING FOR SERVER STATE"
		inventoryWeightFill.Size = UDim2.new(0, 0, 1, 0)
		if lastInventoryRevision ~= nil then
			clearInventoryRows()
			lastInventoryRevision = nil
		end
	end
	layoutSummaryLabels()
end

UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
	if roleReveal.Visible and isGamepadPreferredInput()
		and GuiService.SelectedObject == nil then
		GuiService.SelectedObject = roleRevealContinue
	end
	if objectivePanel.Visible and isGamepadPreferredInput()
		and GuiService.SelectedObject == nil then
		GuiService.SelectedObject = objectiveCloseButton
	end
	if shelterPanel.Visible and isGamepadPreferredInput()
		and GuiService.SelectedObject == nil then
		GuiService.SelectedObject = shelterCloseButton
	end
	if settingsPanel.Visible and isGamepadPreferredInput()
		and GuiService.SelectedObject == nil then
		GuiService.SelectedObject = settingButtons.TextScale.Button
	end
	render()
end)

local function bindRemote(remote: Instance)
	if boundRemotes[remote] or not remote:IsA("RemoteEvent") then return end
	if remote.Name ~= REMOTE_NAMES.MatchSnapshot
		and remote.Name ~= REMOTE_NAMES.MatchNotification
		and remote.Name ~= REMOTE_NAMES.MatchStatusResponse then return end
	boundRemotes[remote] = true
	if remote.Name == REMOTE_NAMES.MatchSnapshot then
		remote.OnClientEvent:Connect(function(envelope)
			local accepted = state:ApplySnapshot(envelope)
			if accepted then render() end
		end)
	elseif remote.Name == REMOTE_NAMES.MatchNotification then
		remote.OnClientEvent:Connect(function(envelope)
			local accepted = state:ApplyNotification(envelope)
			if accepted then
				render()
				local view = state:GetView()
				remoteStatus = formatNotificationDomain(view.LastNotification.DomainType)
				detail.Text = string.format("%s  |  %s", inputLabel(), remoteStatus)
				layoutSummaryLabels()
			end
		end)
	elseif remote.Name == REMOTE_NAMES.MatchStatusResponse then
		remote.OnClientEvent:Connect(function(envelope)
			local accepted = state:ApplyResponse(envelope)
			if accepted then
				local response = state:GetView().LastResponse
				if response ~= nil then
					remoteStatus = formatMatchResponseStatus(response)
					detail.Text = string.format("%s  |  %s", inputLabel(), remoteStatus)
					layoutSummaryLabels()
				end
			end
		end)
	end
end

local function refreshRemoteStatus(folder: Instance)
	local function isRemote(name: string): boolean
		local candidate = folder:FindFirstChild(name)
		return candidate ~= nil and candidate:IsA("RemoteEvent")
	end
	if isRemote(REMOTE_NAMES.MatchSnapshot)
		and isRemote(REMOTE_NAMES.MatchNotification)
		and isRemote(REMOTE_NAMES.MatchStatusResponse) then
		remoteStatus = "MATCH READY · WAITING FOR SERVER STATE"
	else
		remoteStatus = "CONNECTION INCOMPLETE"
	end
	render()
end

local function bindRemoteFolder(folder: Instance)
	if not folder:IsA("Folder") or folder.Name ~= "RuinedSeasonRemotes" then return end
	for _, child in ipairs(folder:GetChildren()) do bindRemote(child) end
	folder.ChildAdded:Connect(function(child)
		bindRemote(child)
		refreshRemoteStatus(folder)
	end)
	refreshRemoteStatus(folder)
end

local remoteFolder = ReplicatedStorage:FindFirstChild("RuinedSeasonRemotes")
if remoteFolder ~= nil then bindRemoteFolder(remoteFolder) end
ReplicatedStorage.ChildAdded:Connect(function(child)
	if child.Name == "RuinedSeasonRemotes" then bindRemoteFolder(child) end
end)

-- No client-created remotes, no speculative domain payloads, and no local mutation
-- of health, inventory, objective progress, escape, role, reward or match outcome.
