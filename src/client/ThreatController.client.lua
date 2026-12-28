--!strict
-- RUINED SEASON | Threat-only controller HUD.
-- Survivor UI/input is intentionally owned by Agent 4. This client consumes the
-- existing server-authoritative Monster and Disaster controller remotes only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

local settingsFolder = script.Parent:WaitForChild("RuinSeasonMatchClient")
local MatchClientSettings = require(settingsFolder:WaitForChild("MatchClientSettings"))
local settings = MatchClientSettings.GetShared()

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local MONSTER = {
	Snapshot = "RuinedSeasonMonsterAbilitySnapshot",
	Request = "RuinedSeasonMonsterAbilityRequest",
	Result = "RuinedSeasonMonsterAbilityResult",
	Mode = "Monster",
}
local DISASTER = {
	Snapshot = "RuinedSeasonDisasterAbilitySnapshot",
	Request = "RuinedSeasonDisasterAbilityRequest",
	Result = "RuinedSeasonDisasterAbilityResult",
	Mode = "Disaster",
}

local function make(className: string, properties: {[string]: any}, parent: Instance): Instance
	local instance = Instance.new(className)
	for key, value in pairs(properties) do
		(instance :: any)[key] = value
	end
	instance.Parent = parent
	return instance
end

local screenGui = make("ScreenGui", {
	Name = "RuinSeasonThreatHUD",
	ResetOnSpawn = false,
	IgnoreGuiInset = false,
	DisplayOrder = 40,
	Enabled = false,
}, playerGui) :: ScreenGui

local panel = make("Frame", {
	Name = "Panel",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -16, 0.5, 0),
	Size = UDim2.new(0, 350, 0, 520),
	BackgroundColor3 = Color3.fromRGB(12, 17, 24),
	BackgroundTransparency = 0.06,
	BorderSizePixel = 0,
}, screenGui) :: Frame
make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
local panelStroke = make("UIStroke", { Color = Color3.fromRGB(72, 91, 110), Transparency = 0.15, Thickness = 1 }, panel) :: UIStroke
local panelScale = make("UIScale", { Scale = 1 }, panel) :: UIScale
local panelSizeConstraint = make("UISizeConstraint", { MinSize = Vector2.new(220, 320), MaxSize = Vector2.new(350, 520) }, panel) :: UISizeConstraint
make("UIPadding", {
	PaddingTop = UDim.new(0, 12),
	PaddingBottom = UDim.new(0, 12),
	PaddingLeft = UDim.new(0, 12),
	PaddingRight = UDim.new(0, 12),
}, panel)

local header = make("TextLabel", {
	Name = "Header",
	Size = UDim2.new(1, 0, 0, 26),
	BackgroundTransparency = 1,
	Text = "THREAT CONTROL",
	TextColor3 = Color3.fromRGB(236, 241, 246),
	Font = Enum.Font.GothamBold,
	TextSize = 17,
	TextXAlignment = Enum.TextXAlignment.Left,
}, panel) :: TextLabel

local archetypeLabel = make("TextLabel", {
	Name = "Archetype",
	Position = UDim2.new(0, 0, 0, 27),
	Size = UDim2.new(1, 0, 0, 20),
	BackgroundTransparency = 1,
	Text = "Awaiting controller assignment",
	TextColor3 = Color3.fromRGB(158, 178, 196),
	Font = Enum.Font.GothamMedium,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
}, panel) :: TextLabel

local matchLabel = make("TextLabel", {
	Name = "MatchState",
	Position = UDim2.new(0, 0, 0, 51),
	Size = UDim2.new(1, 0, 0, 42),
	BackgroundColor3 = Color3.fromRGB(24, 33, 44),
	BackgroundTransparency = 0.08,
	BorderSizePixel = 0,
	Text = "PHASE: —\nTIME: —",
	TextColor3 = Color3.fromRGB(225, 233, 240),
	Font = Enum.Font.GothamMedium,
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Center,
	TextWrapped = true,
}, panel) :: TextLabel
make("UICorner", { CornerRadius = UDim.new(0, 5) }, matchLabel)
make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, matchLabel)

local objectiveLabel = make("TextLabel", {
	Name = "Objectives",
	Position = UDim2.new(0, 0, 0, 99),
	Size = UDim2.new(1, 0, 0, 76),
	BackgroundColor3 = Color3.fromRGB(18, 25, 34),
	BackgroundTransparency = 0.08,
	BorderSizePixel = 0,
	Text = "OBJECTIVES\nAwaiting match telemetry",
	TextColor3 = Color3.fromRGB(197, 210, 222),
	Font = Enum.Font.Gotham,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
	TextWrapped = true,
}, panel) :: TextLabel
make("UICorner", { CornerRadius = UDim.new(0, 5) }, objectiveLabel)
make("UIPadding", {
	PaddingTop = UDim.new(0, 7),
	PaddingLeft = UDim.new(0, 8),
	PaddingRight = UDim.new(0, 8),
}, objectiveLabel)

local hazardLabel = make("TextLabel", {
	Name = "HazardForecast",
	Position = UDim2.new(0, 0, 0, 181),
	Size = UDim2.new(1, 0, 0, 58),
	BackgroundColor3 = Color3.fromRGB(18, 25, 34),
	BackgroundTransparency = 0.08,
	BorderSizePixel = 0,
	Text = "HAZARD FORECAST\\nNo active warnings or hazards.",
	TextColor3 = Color3.fromRGB(207, 190, 154),
	Font = Enum.Font.Gotham,
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
	TextWrapped = true,
}, panel) :: TextLabel
make("UICorner", { CornerRadius = UDim.new(0, 5) }, hazardLabel)
make("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, hazardLabel)

local resourceLabel = make("TextLabel", {
	Name = "Resources",
	Position = UDim2.new(0, 0, 0, 245),
	Size = UDim2.new(1, 0, 0, 22),
	BackgroundTransparency = 1,
	Text = "RESOURCE: —",
	TextColor3 = Color3.fromRGB(224, 194, 132),
	Font = Enum.Font.GothamBold,
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Left,
}, panel) :: TextLabel

local selectTargetButton = make("TextButton", {
	Name = "SelectTarget",
	Position = UDim2.new(0, 0, 0, 271),
	Size = UDim2.new(1, 0, 0, 44),
	BackgroundColor3 = Color3.fromRGB(40, 65, 83),
	BorderSizePixel = 0,
	Text = "SELECT TARGET / REGION",
	TextColor3 = Color3.fromRGB(245, 248, 250),
	Font = Enum.Font.GothamBold,
	TextSize = 11,
	AutoButtonColor = true,
	Selectable = true,
}, panel) :: TextButton
make("UICorner", { CornerRadius = UDim.new(0, 5) }, selectTargetButton)

local instructions = make("TextLabel", {
	Name = "Instructions",
	Position = UDim2.new(0, 0, 0, 319),
	Size = UDim2.new(1, 0, 0, 50),
	BackgroundTransparency = 1,
	Text = "Select a visible map point; the server validates the target.",
	TextColor3 = Color3.fromRGB(147, 166, 184),
	Font = Enum.Font.Gotham,
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextWrapped = true,
}, panel) :: TextLabel

local abilityScroll = make("ScrollingFrame", {
	Name = "Abilities",
	Position = UDim2.new(0, 0, 0, 373),
	Size = UDim2.new(1, 0, 1, -429),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 4,
	Active = true,
	Selectable = true,
	ScrollBarImageColor3 = Color3.fromRGB(93, 115, 136),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
}, panel) :: ScrollingFrame
local abilityLayout = make("UIListLayout", {
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, abilityScroll) :: UIListLayout

local statusLabel = make("TextLabel", {
	Name = "Status",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 0, 1, 0),
	Size = UDim2.new(1, 0, 0, 44),
	BackgroundColor3 = Color3.fromRGB(20, 29, 39),
	BackgroundTransparency = 0.04,
	BorderSizePixel = 0,
	Text = "Controller input is server validated.",
	TextColor3 = Color3.fromRGB(178, 195, 210),
	Font = Enum.Font.Gotham,
	TextSize = 10,
	TextWrapped = true,
}, panel) :: TextLabel
make("UICorner", { CornerRadius = UDim.new(0, 5) }, statusLabel)
make("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7) }, statusLabel)

local targetPrompt = make("TextLabel", {
	Name = "TargetPrompt",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 12),
	Size = UDim2.new(1, -24, 0, 56),
	BackgroundColor3 = Color3.fromRGB(8, 12, 18),
	BackgroundTransparency = 0.04,
	BorderSizePixel = 0,
	Text = "SELECT A TARGET",
	TextColor3 = Color3.fromRGB(255, 255, 255),
	Font = Enum.Font.GothamBold,
	TextSize = 12,
	TextWrapped = true,
	Visible = false,
}, screenGui) :: TextLabel
make("UICorner", { CornerRadius = UDim.new(0, 6) }, targetPrompt)
local cancelTargetButton = make("TextButton", {
	Name = "CancelTargetSelection",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -18),
	Size = UDim2.new(0, 160, 0, 44),
	BackgroundColor3 = Color3.fromRGB(38, 54, 70),
	BackgroundTransparency = 0,
	BorderSizePixel = 0,
	Text = "CANCEL TARGET",
	TextColor3 = Color3.fromRGB(255, 255, 255),
	Font = Enum.Font.GothamBold,
	TextSize = 12,
	Selectable = true,
	Visible = false,
}, screenGui) :: TextButton
make("UICorner", { CornerRadius = UDim.new(0, 6) }, cancelTargetButton)

local abilityButtons: {[string]: TextButton} = {}
local lastSelectableButton: GuiObject = selectTargetButton
local abilityDefinitions: {[string]: any} = {}
local activeRemote: any = nil
local currentSnapshot: any = nil
local showingUnavailable = false
local selectedAim: Vector3? = nil
local selectingTarget = false
local survivorHud: ScreenGui? = nil
local survivorHudPreviousEnabled = true
local survivorHudSuppressed = false

local linkedSettingsButton: GuiButton? = nil
local originalSettingsNextDown: GuiObject? = nil

local function updateSettingsFocusLink(shouldLink: boolean)
	if shouldLink then
		if linkedSettingsButton ~= nil then return end
		local matchHud = playerGui:FindFirstChild("RuinSeasonMatchHUD")
		local candidate = matchHud and matchHud:FindFirstChild("AccessibilitySettingsButton", true)
		if candidate ~= nil and candidate:IsA("GuiButton") then
			linkedSettingsButton = candidate
			originalSettingsNextDown = candidate.NextSelectionDown
			candidate.NextSelectionDown = selectTargetButton
			selectTargetButton.NextSelectionUp = candidate
			cancelTargetButton.NextSelectionUp = candidate
		end
	else
		if linkedSettingsButton ~= nil then
			if linkedSettingsButton.NextSelectionDown == selectTargetButton then
				linkedSettingsButton.NextSelectionDown = originalSettingsNextDown
			end
			if selectTargetButton.NextSelectionUp == linkedSettingsButton then
				selectTargetButton.NextSelectionUp = nil
			end
			if cancelTargetButton.NextSelectionUp == linkedSettingsButton then
				cancelTargetButton.NextSelectionUp = nil
			end
		end
		linkedSettingsButton = nil
		originalSettingsNextDown = nil
	end
end

local function setSurvivorHudSuppressed(suppressed: boolean)
	if suppressed then
		if survivorHudSuppressed then return end
		local candidate = playerGui:FindFirstChild("RuinSeasonMatchHUD")
		if candidate ~= nil and candidate:IsA("ScreenGui") then
			survivorHud = candidate
			survivorHudPreviousEnabled = candidate.Enabled
			candidate.Enabled = false
			survivorHudSuppressed = true
		end
	elseif survivorHudSuppressed then
		if survivorHud ~= nil and survivorHud.Parent ~= nil then
			survivorHud.Enabled = survivorHudPreviousEnabled
		end
		survivorHud = nil
		survivorHudSuppressed = false
	end
end

playerGui.ChildAdded:Connect(function(child)
	if selectingTarget and child.Name == "RuinSeasonMatchHUD" and child:IsA("ScreenGui") then
		survivorHud = child
		survivorHudPreviousEnabled = child.Enabled
		child.Enabled = false
		survivorHudSuppressed = true
	end
end)
local lastRequestId: string? = nil
local resultConnection: RBXScriptConnection? = nil
local cameraMode: string? = nil
local disasterCameraAnchorPart: BasePart? = nil

local baseTextSizes: {[Instance]: number} = setmetatable({}, { __mode = "k" })
local baseTextColors: {[Instance]: Color3} = setmetatable({}, { __mode = "k" })
local baseBackgroundColors: {[Instance]: Color3} = setmetatable({}, { __mode = "k" })
local baseBackgroundTransparency: {[Instance]: number} = setmetatable({}, { __mode = "k" })

local THREAT_REASON_MESSAGES = {
	AbilityOnCooldown = "ABILITY RECHARGING.",
	InsufficientThreatResource = "NOT ENOUGH THREAT RESOURCE.",
	MatchPaused = "MATCH PAUSED. ABILITIES ARE DISABLED.",
	AbilityPhaseNotAllowed = "ABILITY UNAVAILABLE IN THIS MATCH PHASE.",
	AbilityNotAvailableOnMap = "ABILITY NOT AVAILABLE ON THIS MAP.",
	ThreatTargetNotInActiveMap = "TARGET MUST BE IN THE CURRENT MAP.",
	ThreatTargetRoleMismatch = "THAT TARGET CANNOT BE SELECTED.",
	ThreatTargetSetInvalid = "TARGET NOT AVAILABLE.",
	InvalidClientAimHint = "CHOOSE A VALID TARGET POINT.",
	ThreatRoleRequired = "THREAT CONTROLS ARE UNAVAILABLE.",
	PlayerIsNotActiveThreat = "THREAT CONTROLS ARE UNAVAILABLE.",
	AbilityValidationPending = "ABILITY REQUEST IS BEING VALIDATED.",
	TelegraphStartPending = "ABILITY TELEGRAPH IS PREPARING.",
	EffectCommitPending = "ABILITY EFFECT IS PENDING CONFIRMATION.",
	EffectCommitOutcomeUnknown = "ABILITY RESULT IS NOT YET CONFIRMED.",
	ThreatCombatEffectOutcomeUncertain = "ABILITY RESULT IS NOT YET CONFIRMED.",
	EffectCommitRejected = "ABILITY EFFECT COULD NOT BE COMPLETED.",
	ThreatTargetResolutionUnavailable = "TARGET VALIDATION IS TEMPORARILY UNAVAILABLE.",
	ThreatOperationIdUnavailableOrCollision = "REQUEST COULD NOT BE SAFELY SUBMITTED.",
	AbilityRequestPayloadConflict = "REQUEST CONFLICT. WAIT FOR SERVER STATE.",
	StaleThreatPhaseRevision = "MATCH PHASE CHANGED. TRY AGAIN.",
	ThreatAbilityCatalogNotProductionReady = "THREAT ABILITIES ARE TEMPORARILY UNAVAILABLE.",
	ThreatRuntimeNotReady = "THREAT ABILITIES ARE TEMPORARILY UNAVAILABLE.",
	ThreatRuntimeSnapshotUnavailable = "THREAT STATE IS TEMPORARILY UNAVAILABLE.",
	RoleValidationUnavailable = "ROLE STATE IS TEMPORARILY UNAVAILABLE.",
}

local function formatThreatResult(status: any, reason: any): string
	if status == "Succeeded" or status == "AlreadyApplied" then return "ABILITY CONFIRMED." end
	if typeof(reason) == "string" and THREAT_REASON_MESSAGES[reason] ~= nil then
		return THREAT_REASON_MESSAGES[reason]
	end
	if status == "Pending" then return "ABILITY PENDING · WAITING FOR SERVER CONFIRMATION." end
	if status == "Rejected" then return "ABILITY NOT AVAILABLE. CHECK THE TARGET AND TRY AGAIN." end
	if status == "Unavailable" then return "THREAT CONTROLS TEMPORARILY UNAVAILABLE." end
	if status == "Conflict" then return "REQUEST COULD NOT BE RECONCILED. WAIT FOR SERVER STATE." end
	if status == "NotFound" then return "ABILITY REQUEST IS NO LONGER AVAILABLE." end
	return "ABILITY STATUS UNKNOWN. WAIT FOR SERVER UPDATE."
end

local function formatMovementStatus(status: any): string
	if status == "Succeeded" or status == "AlreadyApplied" then return "CONFIRMED" end
	if status == "Pending" then return "PENDING" end
	if status == "Rejected" then return "NOT COMPLETED" end
	if status == "Unavailable" then return "TEMPORARILY UNAVAILABLE" end
	if status == "Conflict" then return "NEEDS RECONCILIATION" end
	return "STATUS UNKNOWN"
end

local function isTerminalPhase(phase: any): boolean
	return phase == "Results" or phase == "Returning" or phase == "Closed"
end

local function isGamepadPreferred(): boolean
	local preferred = UserInputService.PreferredInput
	return preferred == Enum.PreferredInput.Gamepad or preferred == Enum.PreferredInput.MicroGamepad
end

local function getEffectiveTextScale(): number
	-- Roblox applies GuiService.PreferredTextSize in its text-rendering pipeline.
	-- Only multiply by the in-experience session preference here to avoid double scaling.
	return settings:Get("TextScale")
end
local function applyTextPreferences()
	local highContrast = settings:Get("HighContrast")
	local preferredTransparency = GuiService.PreferredTransparency
	for _, descendant in ipairs(screenGui:GetDescendants()) do
		if descendant:IsA("TextLabel") or descendant:IsA("TextButton") or descendant:IsA("TextBox") then
			if baseTextSizes[descendant] == nil then
				baseTextSizes[descendant] = descendant.TextSize
				baseTextColors[descendant] = descendant.TextColor3
			end
			descendant.TextSize = math.max(10, math.floor(baseTextSizes[descendant] * getEffectiveTextScale()))
			descendant.TextColor3 = if highContrast then Color3.fromRGB(255, 255, 255) else baseTextColors[descendant]
		end
		if descendant:IsA("GuiObject") and descendant.BackgroundTransparency < 1 then
			if baseBackgroundColors[descendant] == nil then
				baseBackgroundColors[descendant] = descendant.BackgroundColor3
				baseBackgroundTransparency[descendant] = descendant.BackgroundTransparency
			end
			descendant.BackgroundColor3 = if highContrast then Color3.fromRGB(0, 0, 0) else baseBackgroundColors[descendant]
			descendant.BackgroundTransparency = (if highContrast then 0 else baseBackgroundTransparency[descendant]) * preferredTransparency
		end
	end
	panelStroke.Color = if highContrast then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(72, 91, 110)
	panelStroke.Transparency = if highContrast then 0 else 0.15 * preferredTransparency
end

local function getInputHint(): string
	local preferred = UserInputService.PreferredInput
	if preferred == Enum.PreferredInput.Touch then
		return "TOUCH: tap SELECT TARGET, then tap a visible world point."
	elseif isGamepadPreferred() then
		return "GAMEPAD: focus SELECT TARGET, press A, then press A again to aim at screen center."
	end
	return "KEYBOARD / MOUSE: click SELECT TARGET, then click a point or press ENTER for center aim."
end

local function getTargetingHint(): string
	local preferred = UserInputService.PreferredInput
	if preferred == Enum.PreferredInput.Touch then
		return "TOUCH: tap a visible world point. Tap CANCEL TARGET to abort."
	elseif isGamepadPreferred() then
		return "GAMEPAD: press A to aim at screen center. Press B to cancel."
	end
	return "KEYBOARD / MOUSE: click a point or press ENTER for center aim. ESC cancels."
end

local function updateInputHint()
	if currentSnapshot == nil then return end
	if selectingTarget then
		targetPrompt.Text = "TARGETING · " .. getTargetingHint()
	end
	local mode = if activeRemote ~= nil then activeRemote.Mode else tostring(currentSnapshot.Mode or "Monster")
	if mode == "Disaster" then
		instructions.Text = "ENVIRONMENT COMMAND: select a region. " .. getInputHint()
	else
		instructions.Text = "EMBODIED HUNTER: select a route point. " .. getInputHint()
	end
end

local function focusThreatHud()
	if not screenGui.Enabled or not isGamepadPreferred() then return end
	if showingUnavailable or (currentSnapshot ~= nil and isTerminalPhase(currentSnapshot.Phase)) then
		GuiService.SelectedObject = if linkedSettingsButton ~= nil then linkedSettingsButton else nil
		return
	end
	if selectingTarget then
		local selected = GuiService.SelectedObject
		if selected == nil or not selected:IsDescendantOf(screenGui) then
			GuiService.SelectedObject = cancelTargetButton
		end
		return
	end
	local selected = GuiService.SelectedObject
	if selected == nil or not selected:IsDescendantOf(screenGui) then
		GuiService.SelectedObject = selectTargetButton
	end
end

local function updateResponsiveScale()
	local camera = Workspace.CurrentCamera
	if camera == nil then return end
	local viewport = camera.ViewportSize
	local widthScale = (viewport.X - 24) / 350
	local baseHeight = if showingUnavailable or (currentSnapshot ~= nil and isTerminalPhase(currentSnapshot.Phase)) then 200 else 520
	local heightScale = (viewport.Y - 24) / baseHeight
	panelScale.Scale = math.clamp(math.min(1, widthScale, heightScale), 0.6, 1)
end

local function bindViewport(camera: Camera?)
	if camera == nil then return end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveScale)
	updateResponsiveScale()
end

Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	bindViewport(Workspace.CurrentCamera)
end)
bindViewport(Workspace.CurrentCamera)

screenGui.DescendantAdded:Connect(function()
	task.defer(applyTextPreferences)
end)
settings:GetChangedSignal():Connect(applyTextPreferences)
GuiService:GetPropertyChangedSignal("PreferredTextSize"):Connect(applyTextPreferences)
GuiService:GetPropertyChangedSignal("PreferredTransparency"):Connect(applyTextPreferences)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
	updateInputHint()
	focusThreatHud()
end)


local function clearAbilities()
	local selected = GuiService.SelectedObject
	if selected ~= nil and selected:IsDescendantOf(abilityScroll) then GuiService.SelectedObject = selectTargetButton end
	for _, button in pairs(abilityButtons) do button:Destroy() end
	table.clear(abilityButtons)
	table.clear(abilityDefinitions)
	lastSelectableButton = selectTargetButton
	selectTargetButton.NextSelectionDown = nil
end

local function getAimPosition(): Vector3?
	return selectedAim
end

local function abilityAllowsPhase(ability: any, phase: string): boolean
	local allowlist = ability.ActivationPhaseAllowlist
	if typeof(allowlist) ~= "table" then return false end
	for _, allowedPhase in ipairs(allowlist) do
		if allowedPhase == phase then return true end
	end
	return false
end

local function requestAbility(ability: any)
	if activeRemote == nil or currentSnapshot == nil or currentSnapshot.Match == nil then return end
	local match = currentSnapshot.Match
	if match.IsPaused then
		statusLabel.Text = "Match paused. Ability requests are disabled."
		return
	end
	if not abilityAllowsPhase(ability, match.Phase) then
		statusLabel.Text = "This ability is unavailable in the current match phase."
		return
	end
	local targetingMode = ability.TargetingMode
	local aimHint = nil
	if targetingMode ~= "Self" then
		aimHint = getAimPosition()
	end
	if targetingMode ~= "Self" and targetingMode ~= "Sector" and aimHint == nil then
		statusLabel.Text = "Select a target point or region before activating this ability."
		return
	end
	local requestId = HttpService:GenerateGUID(false)
	lastRequestId = requestId
	statusLabel.Text = "Submitting " .. tostring(ability.DisplayName or ability.AbilityId) .. "..."
	activeRemote.Request:FireServer(ability.AbilityId, aimHint, requestId)
end

local function createAbilityButton(ability: any, order: number)
	local abilityId = ability.AbilityId
	local button = make("TextButton", {
		Name = "Ability_" .. abilityId,
		Size = UDim2.new(1, -4, 0, 58),
		BackgroundColor3 = Color3.fromRGB(30, 43, 57),
		BorderSizePixel = 0,
		Text = tostring(ability.DisplayName or abilityId) .. "\n" .. tostring(ability.Description or ""),
		TextColor3 = Color3.fromRGB(232, 239, 245),
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = order,
		AutoButtonColor = true,
		Selectable = true,
	}, abilityScroll) :: TextButton
	make("UICorner", { CornerRadius = UDim.new(0, 5) }, button)
	make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 6) }, button)
	lastSelectableButton.NextSelectionDown = button
	button.NextSelectionUp = lastSelectableButton
	lastSelectableButton = button
	button.Activated:Connect(function()
		requestAbility(abilityDefinitions[abilityId] or ability)
	end)
	abilityButtons[abilityId] = button
	abilityDefinitions[abilityId] = ability
end

local function updateAbilities(snapshot: any)
	local abilities = snapshot.Abilities or {}
	local changed = false
	if #abilities ~= #abilityButtons then
		changed = true
	else
		for _, ability in ipairs(abilities) do
			if abilityButtons[ability.AbilityId] == nil then changed = true break end
		end
	end
	if changed then
		clearAbilities()
		for index, ability in ipairs(abilities) do createAbilityButton(ability, index) end
	end

	local runtime = snapshot.Runtime or {}
	local cooldowns = runtime.Cooldowns or {}
	local pending = {}
	for _, operation in ipairs(runtime.PendingOperations or {}) do pending[operation.AbilityId] = operation end
	local match = snapshot.Match or {}
	for abilityId, button in pairs(abilityButtons) do
		local ability = abilityDefinitions[abilityId]
		local cooldown = cooldowns[abilityId] or 0
		local pendingOperation = pending[abilityId]
		local label = tostring(ability.DisplayName or abilityId)
		if pendingOperation ~= nil then
			label ..= "\nSTATUS: " .. tostring(pendingOperation.State)
		elseif cooldown > 0 then
			label ..= string.format("\nCOOLDOWN: %.1fs", cooldown)
		else
			label ..= "\n" .. tostring(ability.Description or "")
		end
		button.Text = label
		local canActivate = abilityAllowsPhase(ability, match.Phase) and not match.IsPaused
			and cooldown <= 0 and pendingOperation == nil
		button.Active = canActivate
		button.AutoButtonColor = canActivate
		button.BackgroundColor3 = if canActivate
			then Color3.fromRGB(30, 43, 57) else Color3.fromRGB(24, 31, 40)
		button.TextTransparency = if canActivate then 0 else 0.25
	end
end

local function restorePlayerCamera()
	if cameraMode ~= "Disaster" then return end
	local camera = Workspace.CurrentCamera
	if camera ~= nil then
		camera.CameraType = Enum.CameraType.Custom
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid ~= nil then camera.CameraSubject = humanoid end
	end
	if disasterCameraAnchorPart ~= nil then
		disasterCameraAnchorPart:Destroy()
		disasterCameraAnchorPart = nil
	end
	cameraMode = nil
end

local function initializeDisasterCamera(anchor: CFrame)
	local camera = Workspace.CurrentCamera
	if camera == nil then return false end
	if cameraMode ~= "Disaster" or disasterCameraAnchorPart == nil then
		local anchorPart = Instance.new("Part")
		anchorPart.Name = "RuinSeasonDisasterCameraAnchor"
		anchorPart.Size = Vector3.new(1, 1, 1)
		anchorPart.CFrame = anchor
		anchorPart.Anchored = true
		anchorPart.CanCollide = false
		anchorPart.CanQuery = false
		anchorPart.CanTouch = false
		anchorPart.Transparency = 1
		anchorPart.Parent = Workspace
		disasterCameraAnchorPart = anchorPart
		cameraMode = "Disaster"
	end
	camera.CameraType = Enum.CameraType.Custom
	camera.CameraSubject = disasterCameraAnchorPart
	return true
end

local function renderSnapshot(mode: string, snapshot: any)
	showingUnavailable = false
	currentSnapshot = snapshot
	screenGui.Enabled = true
	local match = snapshot.Match or {}
	local terminal = isTerminalPhase(match.Phase or snapshot.Phase)
	panel.Visible = not selectingTarget
	if terminal then
		if selectingTarget then
			selectingTarget = false
			setSurvivorHudSuppressed(false)
			panel.Visible = true
		end
		targetPrompt.Visible = false
		cancelTargetButton.Visible = false
		panel.Size = UDim2.new(0, 350, 0, 200)
		panelSizeConstraint.MinSize = Vector2.new(220, 180)
		header.Text = "MATCH STATUS"
		archetypeLabel.Visible = false
		objectiveLabel.Visible = false
		hazardLabel.Visible = false
		resourceLabel.Visible = false
		selectTargetButton.Visible = false
		instructions.Visible = false
		abilityScroll.Visible = false
		clearAbilities()
		GuiService.SelectedObject = nil
		statusLabel.Text = if match.Phase == "Results" or snapshot.Phase == "Results"
			then "RESULTS PENDING · REWARD STATUS UNAVAILABLE."
			elseif match.Phase == "Returning" or snapshot.Phase == "Returning"
			then "RETURNING · WAITING FOR HUB HANDOFF."
			else "MATCH CLOSED · WAITING FOR SESSION CLEANUP."
	else
		panel.Size = UDim2.new(0, 350, 0, 520)
		panelSizeConstraint.MinSize = Vector2.new(220, 320)
		header.Text = "THREAT CONTROL"
		archetypeLabel.Visible = true
		objectiveLabel.Visible = true
		hazardLabel.Visible = true
		resourceLabel.Visible = true
		selectTargetButton.Visible = true
		instructions.Visible = true
		abilityScroll.Visible = true
	end
	updateResponsiveScale()
	if terminal then
		restorePlayerCamera()
	elseif mode == "Disaster" then
		if typeof(match.ControllerAnchorCFrame) == "CFrame" then
			if not initializeDisasterCamera(match.ControllerAnchorCFrame) then
				statusLabel.Text = "Disaster camera is unavailable; controller anchor could not be loaded."
			end
		else
			restorePlayerCamera()
			statusLabel.Text = "Disaster controller anchor is missing from this map manifest."
		end
	else
		restorePlayerCamera()
	end
	local archetype = tostring(match.ThreatArchetypeId or snapshot.ThreatRole or "THREAT")
	local controllerMode = tostring(match.ControllerMode or snapshot.ControllerMode or mode)
	archetypeLabel.Text = archetype .. "  /  " .. controllerMode
	local remaining = match.RemainingSeconds
	local timeText = if typeof(remaining) == "number" then string.format("%.0fs", remaining) else "—"
	matchLabel.Text = "PHASE: " .. tostring(match.Phase or snapshot.Phase or "—")
		.. "     TIME: " .. timeText
		.. "\nSURVIVORS ACTIVE: " .. tostring(match.ActiveSurvivorCount or 0)
		.. "     ESCAPED: " .. tostring(match.EscapedCount or 0)
		.. "     EXTRACTION: " .. (match.ExtractionReady and "READY" or "NOT READY")
	if match.IsPaused then matchLabel.Text ..= "\nMATCH PAUSED" end

	local objectiveLines = { "OBJECTIVE PRESSURE" }
	for _, objective in ipairs(match.Objectives or {}) do
		local progress = objective.Progress
		local required = objective.RequiredProgress
		local progressText = if typeof(progress) == "number" and typeof(required) == "number"
			then string.format("  %.0f / %.0f", progress, required) else ""
		table.insert(objectiveLines, tostring(objective.ObjectiveId) .. "  " .. tostring(objective.State) .. progressText)
	end
	if #objectiveLines == 1 then table.insert(objectiveLines, "No objective telemetry available.") end
	objectiveLabel.Text = table.concat(objectiveLines, "\n")

	local hazardLines = { if mode == "Disaster" then "ENVIRONMENT FORECAST" else "MAP HAZARDS" }
	for _, hazard in ipairs(match.Hazards or {}) do
		local remainingText = if typeof(hazard.RemainingSeconds) == "number"
			then string.format(" %.0fs", hazard.RemainingSeconds) else ""
		table.insert(hazardLines, tostring(hazard.RegionId) .. "  "
			.. tostring(hazard.HazardType or hazard.EffectDefinitionId or "HAZARD")
			.. "  " .. tostring(hazard.State) .. remainingText)
	end
	if #hazardLines == 1 then table.insert(hazardLines, "No active warnings or hazards.") end
	hazardLabel.Text = table.concat(hazardLines, "\n")

	local resource = snapshot.Runtime and snapshot.Runtime.Resource
	if resource ~= nil then
		resourceLabel.Text = string.format("RESOURCE: %.1f / %.1f", resource.Balance or 0, resource.MaximumBalance or 0)
	else
		resourceLabel.Text = "RESOURCE: —"
	end
	if mode == "Disaster" then
		instructions.Text = "ENVIRONMENT COMMAND: select a region. " .. getInputHint()
		selectTargetButton.Text = selectingTarget and "SELECTING TARGET..." or "SELECT HAZARD REGION"
	else
		instructions.Text = "EMBODIED HUNTER: select a route point. " .. getInputHint()
		selectTargetButton.Text = selectingTarget and "SELECTING TARGET..." or "SELECT HUNT POINT"
	end
	if not terminal then updateAbilities(snapshot) end
	updateInputHint()
	focusThreatHud()
end

local function invokeSnapshot(remoteSet: any)
	local remote = ReplicatedStorage:FindFirstChild(remoteSet.Snapshot)
	if remote == nil or not remote:IsA("RemoteFunction") then return nil, "RemoteUnavailable" end
	local ok, status, snapshot, reason = pcall(function()
		return remote:InvokeServer()
	end)
	if not ok then return nil, "Unavailable", "SnapshotRequestFailed" end
	if status == "NotFound" then return nil, "NotFound", reason end
	if status ~= "Found" or typeof(snapshot) ~= "table" then
		return nil, status or "Unavailable", reason or "SnapshotUnavailable"
	end
	local request = ReplicatedStorage:FindFirstChild(remoteSet.Request)
	local result = ReplicatedStorage:FindFirstChild(remoteSet.Result)
	if request == nil or not request:IsA("RemoteEvent") or result == nil or not result:IsA("RemoteEvent") then
		return nil, "RemoteUnavailable", "ThreatControllerRemotesMissing"
	end
	return { Snapshot = snapshot, Request = request, Result = result, Mode = remoteSet.Mode }, "Found", nil
end

local function refresh()
	local matchHud = playerGui:FindFirstChild("RuinSeasonMatchHUD")
	if matchHud == nil or matchHud:GetAttribute("OwnRole") ~= "Threat" then
		updateSettingsFocusLink(false)
		activeRemote = nil
		currentSnapshot = nil
		showingUnavailable = false
		selectingTarget = false
		setSurvivorHudSuppressed(false)
		restorePlayerCamera()
		if GuiService.SelectedObject ~= nil and GuiService.SelectedObject:IsDescendantOf(screenGui) then
			GuiService.SelectedObject = nil
		end
		screenGui.Enabled = false
		clearAbilities()
		return
	end
	local settingsPanel = matchHud:FindFirstChild("AccessibilitySettings", true)
	if settingsPanel ~= nil and settingsPanel:IsA("GuiObject") and settingsPanel.Visible then
		if GuiService.SelectedObject ~= nil and GuiService.SelectedObject:IsDescendantOf(screenGui) then
			GuiService.SelectedObject = nil
		end
		screenGui.Enabled = false
		return
	end
	updateSettingsFocusLink(true)
	local monster, monsterStatus = invokeSnapshot(MONSTER)
	local disaster, disasterStatus = nil, nil
	if monster == nil then disaster, disasterStatus = invokeSnapshot(DISASTER) end
	local selected = monster or disaster
	if selected == nil then
		local providerUnavailable = monsterStatus == "Unavailable" or monsterStatus == "Rejected" or monsterStatus == "RemoteUnavailable"
			or disasterStatus == "Unavailable" or disasterStatus == "Rejected" or disasterStatus == "RemoteUnavailable"
		if providerUnavailable then
			activeRemote = nil
			currentSnapshot = nil
			selectingTarget = false
			setSurvivorHudSuppressed(false)
			restorePlayerCamera()
			showingUnavailable = true
			screenGui.Enabled = true
			panel.Visible = true
			panel.Size = UDim2.new(0, 350, 0, 200)
			panelSizeConstraint.MinSize = Vector2.new(220, 180)
			header.Text = "THREAT INTERFACE"
			matchLabel.Text = "THREAT STATE UNAVAILABLE\nWAITING FOR SERVER STATE"
			archetypeLabel.Visible = false
			objectiveLabel.Visible = false
			hazardLabel.Visible = false
			resourceLabel.Visible = false
			selectTargetButton.Visible = false
			instructions.Visible = false
			abilityScroll.Visible = false
			targetPrompt.Visible = false
			cancelTargetButton.Visible = false
			clearAbilities()
			statusLabel.Text = "THREAT CONTROLS UNAVAILABLE · REJOIN IF THIS PERSISTS."
			updateResponsiveScale()
			focusThreatHud()
			return
		end
		activeRemote = nil
		currentSnapshot = nil
		showingUnavailable = false
		selectingTarget = false
		setSurvivorHudSuppressed(false)
		panel.Visible = true
		targetPrompt.Visible = false
		cancelTargetButton.Visible = false
		if GuiService.SelectedObject ~= nil and GuiService.SelectedObject:IsDescendantOf(screenGui) then
			GuiService.SelectedObject = nil
		end
		restorePlayerCamera()
		screenGui.Enabled = false
		clearAbilities()
		return
	end
	showingUnavailable = false
	if activeRemote == nil or activeRemote.Mode ~= selected.Mode then
		if resultConnection ~= nil then resultConnection:Disconnect() end
		activeRemote = selected
		clearAbilities()
		resultConnection = activeRemote.Result.OnClientEvent:Connect(function(result)
			if typeof(result) ~= "table" then return end
			if result.RequestId ~= nil and lastRequestId ~= nil and result.RequestId ~= lastRequestId then return end
			local requestSnapshot = result.Snapshot
			local intelSnapshot = typeof(requestSnapshot) == "table" and requestSnapshot.EffectSnapshot or nil
			local movementSnapshot = typeof(intelSnapshot) == "table" and intelSnapshot.Movement or nil
			local intelHints = typeof(intelSnapshot) == "table" and intelSnapshot.Hints or nil
			if typeof(movementSnapshot) == "table" then
				local movementStatus = result.Status or requestSnapshot.Status
				statusLabel.Text = "MOVEMENT RESULT · " .. tostring(movementSnapshot.Mode or "MOVE")
					.. " · " .. formatMovementStatus(movementStatus)
			elseif typeof(intelHints) == "table" and #intelHints > 0 then
				local labels = {}
				for _, hint in ipairs(intelHints) do
					table.insert(labels, tostring(hint.RegionId) .. ": " .. tostring(hint.ActivityLevel))
				end
				statusLabel.Text = "COARSE INTEL — " .. table.concat(labels, "; ")
			else
				statusLabel.Text = formatThreatResult(
					result.Status or (typeof(requestSnapshot) == "table" and requestSnapshot.Status),
					result.Reason or (typeof(requestSnapshot) == "table" and requestSnapshot.Reason)
				)
			end
			task.defer(refresh)
		end)
	end
	renderSnapshot(selected.Mode, selected.Snapshot)
	focusThreatHud()
end


local function cancelTargetSelection()
	if not selectingTarget then return end
	selectingTarget = false
	setSurvivorHudSuppressed(false)
	panel.Visible = true
	targetPrompt.Visible = false
	cancelTargetButton.Visible = false
	selectTargetButton.Text = "SELECT TARGET / REGION"
	statusLabel.Text = "Target selection cancelled."
	if isGamepadPreferred() then GuiService.SelectedObject = selectTargetButton end
	updateInputHint()
end

selectTargetButton.Activated:Connect(function()
	if selectingTarget then
		cancelTargetSelection()
		return
	end
	selectingTarget = true
	setSurvivorHudSuppressed(true)
	panel.Visible = false
	targetPrompt.Visible = true
	cancelTargetButton.Visible = true
	statusLabel.Text = "Choose a visible world point or region. The server will validate it."
	selectTargetButton.Text = "SELECTING TARGET..."
	if isGamepadPreferred() or UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
		GuiService.SelectedObject = nil
	end
	updateInputHint()
end)

cancelTargetButton.Activated:Connect(cancelTargetSelection)

UserInputService.InputBegan:Connect(function(input, processed)
	if selectingTarget then
		if (input.UserInputType == Enum.UserInputType.Gamepad1 and input.KeyCode == Enum.KeyCode.ButtonB)
			or (input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.Escape) then
			cancelTargetSelection()
			return
		end
	end
	if not selectingTarget or processed then return end
	local position: Vector2? = nil
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		position = Vector2.new(input.Position.X, input.Position.Y)
	elseif isGamepadPreferred() and input.UserInputType == Enum.UserInputType.Gamepad1 and input.KeyCode == Enum.KeyCode.ButtonA then
		local camera = Workspace.CurrentCamera
		if camera ~= nil then position = Vector2.new(camera.ViewportSize.X * 0.75, camera.ViewportSize.Y * 0.5) end
	elseif input.UserInputType == Enum.UserInputType.Keyboard
		and (input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.Space) then
		local camera = Workspace.CurrentCamera
		if camera ~= nil then position = Vector2.new(camera.ViewportSize.X * 0.75, camera.ViewportSize.Y * 0.5) end
	end
	if position == nil then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		local guiObjects = GuiService:GetGuiObjectsAtPosition(position.X, position.Y)
		if #guiObjects > 0 then return end
	end
	local camera = Workspace.CurrentCamera
	if camera == nil then return end
	local ray = camera:ScreenPointToRay(position.X, position.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if player.Character then { player.Character } else {}
	local result = Workspace:Raycast(ray.Origin, ray.Direction * 2048, params)
	if result == nil then
		targetPrompt.Text = "NO VISIBLE MAP SURFACE. " .. getTargetingHint()
		return
	end
	selectedAim = result.Position
	selectingTarget = false
	setSurvivorHudSuppressed(false)
	panel.Visible = true
	targetPrompt.Visible = false
	cancelTargetButton.Visible = false
	selectTargetButton.Text = "SELECT TARGET / REGION"
	if isGamepadPreferred() then GuiService.SelectedObject = selectTargetButton end
	statusLabel.Text = string.format("Target point selected: %.0f, %.0f, %.0f", selectedAim.X, selectedAim.Y, selectedAim.Z)
	if currentSnapshot ~= nil and activeRemote ~= nil then renderSnapshot(activeRemote.Mode, currentSnapshot) end
end)

applyTextPreferences()
updateResponsiveScale()

task.spawn(function()
	while screenGui.Parent ~= nil do
		refresh()
		task.wait(1)
	end
end)
