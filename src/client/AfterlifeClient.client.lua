--!strict
-- AFTERLIFE | Client Lobby UI
-- Presentation-only client. Lobby membership, readiness, voting and launch remain server-authoritative.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("AfterlifeRemotes")
local requestRemote = remotes:WaitForChild("LobbyRequest") :: RemoteFunction
local notificationRemote = remotes:WaitForChild("LobbyNotification") :: RemoteEvent

local COLORS = {
	Background = Color3.fromRGB(9, 12, 17),
	Panel = Color3.fromRGB(17, 22, 29),
	PanelRaised = Color3.fromRGB(25, 32, 41),
	Border = Color3.fromRGB(57, 67, 78),
	Text = Color3.fromRGB(238, 239, 232),
	Muted = Color3.fromRGB(145, 155, 163),
	Amber = Color3.fromRGB(224, 157, 73),
	AmberDark = Color3.fromRGB(105, 68, 34),
	Teal = Color3.fromRGB(92, 178, 164),
	Red = Color3.fromRGB(191, 91, 79),
}

local currentLobby: any = nil
local publicLobbies: {any} = {}
local currentVote: any = nil
local busy = false
local statusText = "CONNECTING TO THE WAITING ROOM"
local screenGeneration = 0

local gui = Instance.new("ScreenGui")
gui.Name = "AfterlifeLobbyUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
gui.DisplayOrder = 20
gui.Parent = playerGui

local background = Instance.new("Frame")
background.Name = "Background"
background.Size = UDim2.fromScale(1, 1)
background.BackgroundColor3 = COLORS.Background
background.BorderSizePixel = 0
background.Parent = gui

local backgroundGradient = Instance.new("UIGradient")
backgroundGradient.Rotation = 90
backgroundGradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(19, 25, 32)),
	ColorSequenceKeypoint.new(1, COLORS.Background),
})
backgroundGradient.Parent = background

local shell = Instance.new("Frame")
shell.Name = "Shell"
shell.AnchorPoint = Vector2.new(0.5, 0.5)
shell.Position = UDim2.fromScale(0.5, 0.5)
shell.Size = UDim2.new(0.94, 0, 0.9, 0)
shell.BackgroundColor3 = COLORS.Panel
shell.BorderSizePixel = 0
shell.Parent = background
local shellConstraint = Instance.new("UISizeConstraint")
shellConstraint.MinSize = Vector2.new(300, 380)
shellConstraint.MaxSize = Vector2.new(900, 760)
shellConstraint.Parent = shell
local shellCorner = Instance.new("UICorner")
shellCorner.CornerRadius = UDim.new(0, 14)
shellCorner.Parent = shell
local shellStroke = Instance.new("UIStroke")
shellStroke.Color = COLORS.Border
shellStroke.Transparency = 0.25
shellStroke.Thickness = 1
shellStroke.Parent = shell

local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 22)
padding.PaddingBottom = UDim.new(0, 18)
padding.PaddingLeft = UDim.new(0, 22)
padding.PaddingRight = UDim.new(0, 22)
padding.Parent = shell

local mainLayout = Instance.new("UIListLayout")
mainLayout.SortOrder = Enum.SortOrder.LayoutOrder
mainLayout.Padding = UDim.new(0, 12)
mainLayout.Parent = shell

local function label(parent: Instance, text: string, size: number, color: Color3, height: number, bold: boolean?): TextLabel
	local item = Instance.new("TextLabel")
	item.BackgroundTransparency = 1
	item.Size = UDim2.new(1, 0, 0, height)
	item.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
	item.Text = text
	item.TextColor3 = color
	item.TextSize = size
	item.TextWrapped = true
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.TextYAlignment = Enum.TextYAlignment.Center
	item.Parent = parent
	return item
end

local header = Instance.new("Frame")
header.Name = "Header"
header.LayoutOrder = 1
header.Size = UDim2.new(1, 0, 0, 76)
header.BackgroundTransparency = 1
header.Parent = shell

local eyebrow = label(header, "AFTERLIFE  /  SURVIVAL NETWORK", 10, COLORS.Amber, 18, true)
eyebrow.Position = UDim2.fromOffset(0, 0)
local title = label(header, "THE WAITING ROOM", 25, COLORS.Text, 34, true)
title.Position = UDim2.fromOffset(0, 20)
local subtitle = label(header, "GATHER YOUR CREW. CHOOSE YOUR GROUND.", 10, COLORS.Muted, 18, true)
subtitle.Position = UDim2.fromOffset(1, 55)

local status = label(shell, statusText, 11, COLORS.Amber, 28, true)
status.Name = "Status"
status.LayoutOrder = 2

local content = Instance.new("ScrollingFrame")
content.Name = "Content"
content.LayoutOrder = 3
content.Size = UDim2.new(1, 0, 1, -168)
content.BackgroundTransparency = 1
content.BorderSizePixel = 0
content.ScrollBarThickness = 3
content.CanvasSize = UDim2.new(0, 0, 0, 0)
content.AutomaticCanvasSize = Enum.AutomaticSize.Y
content.Parent = shell
local contentLayout = Instance.new("UIListLayout")
contentLayout.Padding = UDim.new(0, 10)
contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
contentLayout.Parent = content

local function clearContent()
	for _, child in ipairs(content:GetChildren()) do
		if child ~= contentLayout then child:Destroy() end
	end
end

local function setStatus(message: string, color: Color3?)
	statusText = message
	status.Text = message
	status.TextColor3 = color or COLORS.Amber
end

local function makeButton(parent: Instance, text: string, callback: () -> (), accent: boolean?): TextButton
	local button = Instance.new("TextButton")
	button.AutoButtonColor = false
	button.Size = UDim2.new(1, 0, 0, 42)
	button.BackgroundColor3 = if accent then COLORS.AmberDark else COLORS.PanelRaised
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.Text = text
	button.TextColor3 = if accent then COLORS.Text else COLORS.Muted
	button.TextSize = 12
	button.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 7)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.Color = if accent then COLORS.Amber else COLORS.Border
	stroke.Transparency = 0.35
	stroke.Parent = button
	button.MouseEnter:Connect(function()
		TweenService:Create(button, TweenInfo.new(0.12), {BackgroundColor3 = if accent then COLORS.Amber else COLORS.Border}):Play()
	end)
	button.MouseLeave:Connect(function()
		TweenService:Create(button, TweenInfo.new(0.12), {BackgroundColor3 = if accent then COLORS.AmberDark else COLORS.PanelRaised}):Play()
	end)
	button.Activated:Connect(callback)
	return button
end

local function invoke(action: string, fields: {[string]: any}?): (boolean, any, string?)
	local request = fields or {}
	request.Action = action
	local ok, result = pcall(function()
		return requestRemote:InvokeServer(request)
	end)
	if not ok or typeof(result) ~= "table" then
		return false, nil, "ConnectionFailed"
	end
	return result.Success == true, result.Snapshot, result.Reason
end

local function memberCount(snapshot: any): number
	return if typeof(snapshot.Members) == "table" then #snapshot.Members else 0
end

local renderBrowser: () -> ()

local function renderLobby()
	screenGeneration += 1
	local generation = screenGeneration
	clearContent()

	if currentLobby == nil then return end
	local snapshot = currentLobby
	local isHost = snapshot.HostUserId == player.UserId
	local members = snapshot.Members or {}

	local rosterTitle = label(content, "YOUR CREW     /     " .. tostring(memberCount(snapshot)) .. " OF " .. tostring(snapshot.Capacity), 12, COLORS.Text, 26, true)
	rosterTitle.LayoutOrder = 1

	local roster = Instance.new("ScrollingFrame")
	roster.Name = "Roster"
	roster.LayoutOrder = 2
	roster.Size = UDim2.new(1, 0, 0, math.min(190, math.max(82, #members * 48)))
	roster.BackgroundColor3 = COLORS.Background
	roster.BorderSizePixel = 0
	roster.ScrollBarThickness = 3
	roster.CanvasSize = UDim2.fromOffset(0, #members * 48)
	roster.Parent = content
	local rosterCorner = Instance.new("UICorner")
	rosterCorner.CornerRadius = UDim.new(0, 8)
	rosterCorner.Parent = roster
	local rosterPadding = Instance.new("UIPadding")
	rosterPadding.PaddingLeft = UDim.new(0, 12)
	rosterPadding.PaddingRight = UDim.new(0, 12)
	rosterPadding.PaddingTop = UDim.new(0, 7)
	rosterPadding.Parent = roster
	local rosterLayout = Instance.new("UIListLayout")
	rosterLayout.Padding = UDim.new(0, 4)
	rosterLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rosterLayout.Parent = roster

	for index, member in ipairs(members) do
		local row = Instance.new("Frame")
		row.LayoutOrder = index
		row.Size = UDim2.new(1, 0, 0, 40)
		row.BackgroundTransparency = 1
		row.Parent = roster
		local isReady = member.Ready == true
		local memberLabel = label(row, (member.UserId == snapshot.HostUserId and "HOST  /  " or "CREW  /  ") .. "PLAYER " .. tostring(member.UserId), 11, COLORS.Text, 36, true)
		memberLabel.Size = UDim2.new(0.72, 0, 1, 0)
		local readyLabel = label(row, if isReady then "READY" else "NOT READY", 9, if isReady then COLORS.Teal else COLORS.Muted, 36, true)
		readyLabel.Size = UDim2.new(0.28, 0, 1, 0)
		readyLabel.Position = UDim2.new(0.72, 0, 0, 0)
		readyLabel.TextXAlignment = Enum.TextXAlignment.Right
	end

	local mapTitle = label(content, "GROUND     /     " .. (snapshot.MapId or "UNSELECTED"), 11, COLORS.Amber, 24, true)
	mapTitle.LayoutOrder = 3

	if currentVote ~= nil and currentVote.Finalized ~= true then
		local voteInfo = label(content, "MAP VOTE ACTIVE   •   VALLEY " .. tostring(currentVote.VoteCounts.ForgottenValley) .. "   /   FOREST " .. tostring(currentVote.VoteCounts.HollowForest), 10, COLORS.Muted, 28, true)
		voteInfo.LayoutOrder = 4
	end

	local actions = Instance.new("Frame")
	actions.Name = "Actions"
	actions.LayoutOrder = 5
	actions.Size = UDim2.new(1, 0, 0, 340)
	actions.BackgroundTransparency = 1
	actions.Parent = content
	local actionLayout = Instance.new("UIListLayout")
	actionLayout.Padding = UDim.new(0, 7)
	actionLayout.SortOrder = Enum.SortOrder.LayoutOrder
	actionLayout.Parent = actions

	makeButton(actions, if members[1] and members[1].UserId == player.UserId and members[1].Ready then "READY  ✓" else "TOGGLE READY", function()
		if busy then return end
		busy = true
		local ok, updated, reason = invoke("SetReady", {Ready = not (function()
			for _, member in ipairs(members) do
				if member.UserId == player.UserId then return member.Ready == true end
			end
			return false
		end)()})
		busy = false
		if ok and updated then currentLobby = updated; renderLobby() else setStatus(tostring(reason or "READY UPDATE FAILED"), COLORS.Red) end
	end, true)

	if isHost then
		makeButton(actions, "OPEN MAP VOTE  /  30 SEC", function()
			if busy then return end
			busy = true
			local ok, vote, reason = invoke("StartMapVote", {VoteDurationSeconds = 30})
			busy = false
			if ok then currentVote = vote; setStatus("MAP VOTE OPEN. CREW, CAST YOUR CHOICE."); renderLobby()
			else setStatus(tostring(reason or "VOTE COULD NOT START"), COLORS.Red) end
		end)
	end

	if currentVote ~= nil and currentVote.Finalized ~= true then
		makeButton(actions, "VOTE  /  FORGOTTEN VALLEY", function()
			if busy then return end
			busy = true
			local ok, vote, reason = invoke("CastMapVote", {MapId = "ForgottenValley"})
			busy = false
			if ok then currentVote = vote; setStatus("VOTE RECEIVED."); renderLobby() else setStatus(tostring(reason or "VOTE FAILED"), COLORS.Red) end
		end)
		makeButton(actions, "VOTE  /  HOLLOW FOREST", function()
			if busy then return end
			busy = true
			local ok, vote, reason = invoke("CastMapVote", {MapId = "HollowForest"})
			busy = false
			if ok then currentVote = vote; setStatus("VOTE RECEIVED."); renderLobby() else setStatus(tostring(reason or "VOTE FAILED"), COLORS.Red) end
		end)
	end

	if isHost then
		makeButton(actions, "REFRESH VOTE RESULT", function()
			local ok, vote, reason = invoke("GetMapVote")
			if ok then
				currentVote = vote
				if vote.Finalized and vote.SelectedMapId then
					setStatus("GROUND SELECTED. " .. string.upper(vote.SelectedMapId))
				else
					setStatus("VOTE SNAPSHOT UPDATED.")
				end
				renderLobby()
			else
				setStatus(tostring(reason or "VOTE NOT READY"), COLORS.Red)
			end
		end)
		makeButton(actions, "BEGIN MATCH", function()
			if busy then return end
			if snapshot.MapId == nil then setStatus("SELECT A GROUND BEFORE STARTING.", COLORS.Red); return end
			busy = true
			setStatus("START REQUEST SENT. WAITING FOR SERVER CONFIRMATION.")
			local ok, updated, reason = invoke("StartLobby")
			busy = false
			if ok then
				setStatus(if reason == "TransferPending" then "TRANSFER PENDING. KEEP THIS WINDOW OPEN." else "START ACCEPTED. WAITING FOR TRANSFER.")
			else
				setStatus(tostring(reason or "START REJECTED"), COLORS.Red)
				if updated then currentLobby = updated end
			end
		end, true)
	end

	makeButton(actions, "LEAVE CREW", function()
		if busy then return end
		busy = true
		local ok, _, reason = invoke("LeaveLobby")
		busy = false
		if ok then currentLobby = nil; currentVote = nil; renderBrowser()
		else setStatus(tostring(reason or "COULD NOT LEAVE"), COLORS.Red) end
	end)
end

renderBrowser = function()
	screenGeneration += 1
	local generation = screenGeneration
	clearContent()
	currentLobby = nil
	currentVote = nil

	local heading = label(content, "AVAILABLE LOBBIES", 12, COLORS.Text, 26, true)
	heading.LayoutOrder = 1

	local createRow = Instance.new("Frame")
	createRow.LayoutOrder = 2
	createRow.Size = UDim2.new(1, 0, 0, 48)
	createRow.BackgroundTransparency = 1
	createRow.Parent = content
	local createButton = makeButton(createRow, "CREATE CREW  /  PUBLIC  /  10 SLOTS", function()
		if busy then return end
		busy = true
		setStatus("CREATING YOUR CREW...")
		local ok, snapshot, reason = invoke("CreateLobby", {Settings = {Capacity = 10, Privacy = "Public"}})
		busy = false
		if ok and snapshot then currentLobby = snapshot; setStatus("CREW CREATED. WAITING FOR YOUR TEAM."); renderLobby()
		else setStatus(tostring(reason or "COULD NOT CREATE CREW"), COLORS.Red) end
	end, true)
	createButton.Size = UDim2.new(1, 0, 1, 0)

	makeButton(content, "REFRESH LOBBY LIST", function()
		if busy then return end
		busy = true
		local ok, snapshots, reason = invoke("GetPublicLobbies")
		busy = false
		if ok and typeof(snapshots) == "table" then
			publicLobbies = snapshots
			setStatus(tostring(#publicLobbies) .. " OPEN CREWS FOUND.")
			renderBrowser()
		else
			setStatus(tostring(reason or "LOBBY LIST UNAVAILABLE"), COLORS.Red)
		end
	end)

	local listTitle = label(content, "OPEN CREWS     /     " .. tostring(#publicLobbies), 10, COLORS.Muted, 22, true)
	listTitle.LayoutOrder = 4
	local list = Instance.new("ScrollingFrame")
	list.Name = "LobbyList"
	list.LayoutOrder = 5
	list.Size = UDim2.new(1, 0, 1, -115)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 3
	list.CanvasSize = UDim2.fromOffset(0, #publicLobbies * 78)
	list.Parent = content
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	for index, lobby in ipairs(publicLobbies) do
		local card = Instance.new("Frame")
		card.LayoutOrder = index
		card.Size = UDim2.new(1, -6, 0, 70)
		card.BackgroundColor3 = COLORS.PanelRaised
		card.BorderSizePixel = 0
		card.Parent = list
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = card
		local details = label(card, tostring(memberCount(lobby)) .. " / " .. tostring(lobby.Capacity) .. " PLAYERS     •     " .. string.upper(lobby.MapId or "MAP UNSELECTED"), 10, COLORS.Muted, 24, true)
		details.Position = UDim2.fromOffset(12, 6)
		details.Size = UDim2.new(0.64, -12, 0, 24)
		local idLabel = label(card, "CREW  /  " .. string.sub(tostring(lobby.Id), 1, 8), 11, COLORS.Text, 24, true)
		idLabel.Position = UDim2.fromOffset(12, 32)
		idLabel.Size = UDim2.new(0.64, -12, 0, 24)
		local join = makeButton(card, "JOIN", function()
			if busy then return end
			busy = true
			local ok, snapshot, reason = invoke("JoinLobby", {LobbyId = lobby.Id})
			busy = false
			if ok and snapshot then currentLobby = snapshot; setStatus("YOU JOINED THE CREW."); renderLobby()
			else setStatus(tostring(reason or "JOIN FAILED"), COLORS.Red) end
		end, true)
		join.AnchorPoint = Vector2.new(1, 0.5)
		join.Position = UDim2.new(1, -10, 0.5, 0)
		join.Size = UDim2.new(0.28, 0, 0, 38)
	end

	if #publicLobbies == 0 then
		local empty = label(list, "NO OPEN CREWS YET. CREATE ONE OR CHECK BACK SOON.", 11, COLORS.Muted, 58, false)
		empty.LayoutOrder = 1
	end
end

notificationRemote.OnClientEvent:Connect(function(notification)
	if typeof(notification) ~= "table" or typeof(notification.Snapshot) ~= "table" then return end
	local incoming = notification.Snapshot
	if currentLobby == nil or incoming.Id ~= currentLobby.Id then return end
	if typeof(incoming.Revision) ~= "number" or incoming.Revision <= (currentLobby.Revision or 0) then return end
	currentLobby = incoming
	if screenGeneration > 0 then
		setStatus("CREW UPDATED  /  REVISION " .. tostring(incoming.Revision), COLORS.Teal)
		renderLobby()
	end
end)

renderBrowser()
task.spawn(function()
	local ok, snapshots, reason = invoke("GetPublicLobbies")
	if ok and typeof(snapshots) == "table" then
		publicLobbies = snapshots
		setStatus("WAITING ROOM READY.")
		renderBrowser()
	else
		setStatus(tostring(reason or "WAITING ROOM UNAVAILABLE"), COLORS.Red)
	end
end)
