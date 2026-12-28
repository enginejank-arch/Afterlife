--!strict
-- RUINED SEASON | Threat-only controller HUD.
-- Survivor UI/input is intentionally owned by Agent 4. This client consumes the
-- existing server-authoritative Monster and Disaster controller remotes only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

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
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 16, 0.5, 0),
	Size = UDim2.new(0, 350, 0, 520),
	BackgroundColor3 = Color3.fromRGB(12, 17, 24),
	BackgroundTransparency = 0.06,
	BorderSizePixel = 0,
}, screenGui) :: Frame
make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
make("UIStroke", { Color = Color3.fromRGB(72, 91, 110), Transparency = 0.15, Thickness = 1 }, panel)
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
	Size = UDim2.new(1, 0, 0, 30),
	BackgroundColor3 = Color3.fromRGB(40, 65, 83),
	BorderSizePixel = 0,
	Text = "SELECT TARGET / REGION",
	TextColor3 = Color3.fromRGB(245, 248, 250),
	Font = Enum.Font.GothamBold,
	TextSize = 11,
	AutoButtonColor = true,
}, panel) :: TextButton
make("UICorner", { CornerRadius = UDim.new(0, 5) }, selectTargetButton)

local instructions = make("TextLabel", {
	Name = "Instructions",
	Position = UDim2.new(0, 0, 0, 305),
	Size = UDim2.new(1, 0, 0, 26),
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
	Position = UDim2.new(0, 0, 0, 334),
	Size = UDim2.new(1, 0, 1, -390),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 4,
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

local abilityButtons: {[string]: TextButton} = {}
local abilityDefinitions: {[string]: any} = {}
local activeRemote: any = nil
local currentSnapshot: any = nil
local selectedAim: Vector3? = nil
local selectingTarget = false
local lastRequestId: string? = nil
local resultConnection: RBXScriptConnection? = nil
local cameraMode: string? = nil
local disasterCameraCFrame: CFrame? = nil
local cameraKeys: {[Enum.KeyCode]: boolean} = {}

local function clearAbilities()
	for _, button in pairs(abilityButtons) do button:Destroy() end
	table.clear(abilityButtons)
	table.clear(abilityDefinitions)
end

local function getAimPosition(): Vector3?
	return selectedAim
end

local function requestAbility(ability: any)
	if activeRemote == nil or currentSnapshot == nil or currentSnapshot.Match == nil then return end
	local match = currentSnapshot.Match
	if match.IsPaused then
		statusLabel.Text = "Match paused. Ability requests are disabled."
		return
	end
	if match.Phase ~= "Active" then
		statusLabel.Text = "Abilities are available only during the Active phase."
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
	}, abilityScroll) :: TextButton
	make("UICorner", { CornerRadius = UDim.new(0, 5) }, button)
	make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 6) }, button)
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
		local canActivate = match.Phase == "Active" and not match.IsPaused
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
	cameraMode = nil
	disasterCameraCFrame = nil
end

local function initializeDisasterCamera(anchor: CFrame)
	local camera = Workspace.CurrentCamera
	if camera == nil then return false end
	if cameraMode ~= "Disaster" or disasterCameraCFrame == nil then
		disasterCameraCFrame = anchor
		cameraMode = "Disaster"
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = disasterCameraCFrame
	return true
end

local function renderSnapshot(mode: string, snapshot: any)
	currentSnapshot = snapshot
	screenGui.Enabled = true
	local match = snapshot.Match or {}
	if mode == "Disaster" then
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
		instructions.Text = "ENVIRONMENT COMMAND: select a region; WASD pans, Q/E adjusts height, wheel zooms."
		selectTargetButton.Text = selectingTarget and "TAP / CLICK A MAP REGION..." or "SELECT HAZARD REGION"
	else
		instructions.Text = "EMBODIED HUNTER: select a route point; the server validates range and line of sight."
		selectTargetButton.Text = selectingTarget and "TAP / CLICK A HUNT POINT..." or "SELECT HUNT POINT"
	end
	updateAbilities(snapshot)
end

local function invokeSnapshot(remoteSet: any)
	local remote = ReplicatedStorage:FindFirstChild(remoteSet.Snapshot)
	if remote == nil or not remote:IsA("RemoteFunction") then return nil end
	local ok, status, snapshot, reason = pcall(function()
		return remote:InvokeServer()
	end)
	if not ok or status ~= "Found" or typeof(snapshot) ~= "table" then
		return nil, reason or status
	end
	local request = ReplicatedStorage:FindFirstChild(remoteSet.Request)
	local result = ReplicatedStorage:FindFirstChild(remoteSet.Result)
	if request == nil or not request:IsA("RemoteEvent") or result == nil or not result:IsA("RemoteEvent") then
		return nil, "Threat controller remotes unavailable"
	end
	return { Snapshot = snapshot, Request = request, Result = result, Mode = remoteSet.Mode }
end

local function refresh()
	local monster = invokeSnapshot(MONSTER)
	local disaster = nil
	if monster == nil then disaster = invokeSnapshot(DISASTER) end
	local selected = monster or disaster
	if selected == nil then
		activeRemote = nil
		currentSnapshot = nil
		restorePlayerCamera()
		screenGui.Enabled = false
		clearAbilities()
		return
	end
	if activeRemote == nil or activeRemote.Mode ~= selected.Mode then
		if resultConnection ~= nil then resultConnection:Disconnect() end
		activeRemote = selected
		clearAbilities()
		resultConnection = activeRemote.Result.OnClientEvent:Connect(function(result)
			if typeof(result) ~= "table" then return end
			if result.RequestId ~= nil and lastRequestId ~= nil and result.RequestId ~= lastRequestId then return end
			local requestSnapshot = result.Snapshot
			local detail = if typeof(requestSnapshot) == "table"
				then tostring(requestSnapshot.State or requestSnapshot.Stage or requestSnapshot.Status or "") else ""
			local intelSnapshot = typeof(requestSnapshot) == "table" and requestSnapshot.EffectSnapshot or nil
			local intelHints = typeof(intelSnapshot) == "table" and intelSnapshot.Hints or nil
			if typeof(intelHints) == "table" and #intelHints > 0 then
				local labels = {}
				for _, hint in ipairs(intelHints) do
					table.insert(labels, tostring(hint.RegionId) .. ": " .. tostring(hint.ActivityLevel))
				end
				statusLabel.Text = "COARSE INTEL — " .. table.concat(labels, "; ")
			else
				statusLabel.Text = tostring(result.Status or "UNKNOWN")
					.. (detail ~= "" and (" / " .. detail) or "")
					.. ": " .. tostring(result.Reason or "No additional detail")
			end
			task.defer(refresh)
		end)
	end
	renderSnapshot(selected.Mode, selected.Snapshot)
end

UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode ~= Enum.KeyCode.Unknown then cameraKeys[input.KeyCode] = nil end
end)

UserInputService.InputChanged:Connect(function(input, processed)
	if cameraMode ~= "Disaster" or disasterCameraCFrame == nil then return end
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		local zoom = math.clamp(input.Position.Z, -1, 1)
		disasterCameraCFrame += disasterCameraCFrame.LookVector * zoom * 18
		local camera = Workspace.CurrentCamera
		if camera ~= nil then camera.CFrame = disasterCameraCFrame end
	end
end)

RunService.RenderStepped:Connect(function(deltaTime)
	if cameraMode ~= "Disaster" or disasterCameraCFrame == nil then return end
	local horizontal = (cameraKeys[Enum.KeyCode.D] and 1 or 0) - (cameraKeys[Enum.KeyCode.A] and 1 or 0)
	local forwardInput = (cameraKeys[Enum.KeyCode.S] and 1 or 0) - (cameraKeys[Enum.KeyCode.W] and 1 or 0)
	local vertical = (cameraKeys[Enum.KeyCode.E] and 1 or 0) - (cameraKeys[Enum.KeyCode.Q] and 1 or 0)
	if horizontal == 0 and forwardInput == 0 and vertical == 0 then return end
	local forward = Vector3.new(disasterCameraCFrame.LookVector.X, 0, disasterCameraCFrame.LookVector.Z)
	if forward.Magnitude < 0.001 then forward = Vector3.new(0, 0, -1) else forward = forward.Unit end
	local right = Vector3.new(disasterCameraCFrame.RightVector.X, 0, disasterCameraCFrame.RightVector.Z)
	if right.Magnitude < 0.001 then right = Vector3.new(1, 0, 0) else right = right.Unit end
	local displacement = (right * horizontal + forward * forwardInput + Vector3.yAxis * vertical) * (40 * deltaTime)
	local position = disasterCameraCFrame.Position + displacement
	disasterCameraCFrame = CFrame.lookAt(position, position + disasterCameraCFrame.LookVector, Vector3.yAxis)
	local camera = Workspace.CurrentCamera
	if camera ~= nil then camera.CFrame = disasterCameraCFrame end
end)

selectTargetButton.Activated:Connect(function()
	selectingTarget = true
	statusLabel.Text = "Choose a visible world point or region. The server will validate it."
	selectTargetButton.Text = "TAP / CLICK A MAP POINT..."
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if cameraMode == "Disaster" and input.KeyCode ~= Enum.KeyCode.Unknown then
		cameraKeys[input.KeyCode] = true
	end
	if not selectingTarget or processed then return end
	if input.UserInputType ~= Enum.UserInputType.MouseButton1
		and input.UserInputType ~= Enum.UserInputType.Touch then return end
	local position = input.Position
	local guiObjects = GuiService:GetGuiObjectsAtPosition(position.X, position.Y)
	for _, object in ipairs(guiObjects) do
		if object:IsDescendantOf(screenGui) then return end
	end
	local camera = Workspace.CurrentCamera
	if camera == nil then return end
	local ray = camera:ScreenPointToRay(position.X, position.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if player.Character then { player.Character } else {}
	local result = Workspace:Raycast(ray.Origin, ray.Direction * 2048, params)
	if result == nil then
		statusLabel.Text = "No visible map surface at that point. Select another location."
		return
	end
	selectedAim = result.Position
	selectingTarget = false
	statusLabel.Text = string.format("Target point selected: %.0f, %.0f, %.0f", selectedAim.X, selectedAim.Y, selectedAim.Z)
	if currentSnapshot ~= nil and activeRemote ~= nil then renderSnapshot(activeRemote.Mode, currentSnapshot) end
end)

task.spawn(function()
	while screenGui.Parent ~= nil do
		refresh()
		task.wait(1)
	end
end)
