--!strict
-- Ruined Season | Production lobby presentation.
-- All domain state and actions are injected; this module owns only UI instances.

local LobbyScreen = {}

local COLORS = {
	Canvas = Color3.fromRGB(11, 17, 25),
	Surface = Color3.fromRGB(20, 29, 39),
	Raised = Color3.fromRGB(29, 40, 50),
	Edge = Color3.fromRGB(65, 80, 91),
	Text = Color3.fromRGB(235, 239, 237),
	Muted = Color3.fromRGB(166, 179, 181),
	Teal = Color3.fromRGB(117, 174, 166),
	Amber = Color3.fromRGB(218, 157, 91),
	Danger = Color3.fromRGB(190, 103, 98),
}

local function make(className: string, properties: {[string]: any}, parent: Instance)
	local instance = Instance.new(className)
	for key, value in pairs(properties) do
		(instance :: any)[key] = value
	end
	instance.Parent = parent
	return instance
end

local function addCorner(instance: Instance, radius: number)
	make("UICorner", { CornerRadius = UDim.new(0, radius) }, instance)
end

local function addStroke(instance: Instance)
	make("UIStroke", { Color = COLORS.Edge, Transparency = 0.25, Thickness = 1 }, instance)
end

local function button(parent: Instance, name: string, text: string, callback: (() -> ())?, width: number?): TextButton
	local item = make("TextButton", {
		Name = name,
		Size = UDim2.new(0, width or 150, 0, 44),
		BackgroundColor3 = COLORS.Raised,
		BorderSizePixel = 0,
		AutoButtonColor = callback ~= nil,
		Active = callback ~= nil,
		Selectable = true,
		Font = Enum.Font.GothamBold,
		Text = text,
		TextColor3 = COLORS.Text,
		TextSize = 13,
	}, parent) :: TextButton
	addCorner(item, 5)
	addStroke(item)
	if callback then item.Activated:Connect(callback) end
	return item
end

local function textInput(parent: Instance, name: string, placeholder: string, width: number?): TextBox
	local item = make("TextBox", {
		Name = name,
		Size = UDim2.new(0, width or 220, 0, 42),
		BackgroundColor3 = COLORS.Raised,
		BorderSizePixel = 0,
		ClearTextOnFocus = false,
		Font = Enum.Font.Gotham,
		PlaceholderText = placeholder,
		PlaceholderColor3 = COLORS.Muted,
		Text = "",
		TextColor3 = COLORS.Text,
		TextSize = 13,
	}, parent) :: TextBox
	addCorner(item, 5)
	addStroke(item)
	return item
end

local function label(parent: Instance, name: string, text: string, height: number, color: Color3?, size: number?): TextLabel
	return make("TextLabel", {
		Name = name,
		Size = UDim2.new(1, 0, 0, height),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		Text = text,
		TextColor3 = color or COLORS.Text,
		TextSize = size or 14,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
	}, parent) :: TextLabel
end

local function panel(parent: Instance, name: string): Frame
	local item = make("Frame", {
		Name = name,
		Size = UDim2.new(1, -8, 0, 10),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = COLORS.Surface,
		BorderSizePixel = 0,
	}, parent) :: Frame
	addCorner(item, 8)
	addStroke(item)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 14),
		PaddingBottom = UDim.new(0, 14),
		PaddingLeft = UDim.new(0, 14),
		PaddingRight = UDim.new(0, 14),
	}, item)
	make("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	}, item)
	return item
end

local function runAsync(callback: () -> ())
	task.spawn(function()
		local ok, reason = pcall(callback)
		if not ok then
			warn("[RuinedSeasonLobby] UI action failed:", reason)
		end
	end)
end

function LobbyScreen.Mount(screenGui: ScreenGui, controller: any, navigation: any, shopBridge: any)
	local root = make("Frame", {
		Name = "ProductionLobbyRoot",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COLORS.Canvas,
		BorderSizePixel = 0,
	}, screenGui)

	local header = make("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 76),
		BackgroundColor3 = COLORS.Surface,
		BorderSizePixel = 0,
	}, root)
	local title = label(header, "Title", "RUINED SEASON", 32, COLORS.Text, 24)
	title.Position = UDim2.fromOffset(20, 8)
	title.Size = UDim2.new(1, -180, 0, 32)
	title.Font = Enum.Font.GothamBold
	local subtitle = label(header, "Subtitle", "SOCIAL LOBBY // FIELD BRIEFING", 20, COLORS.Muted, 10)
	subtitle.Position = UDim2.fromOffset(22, 43)
	subtitle.Size = UDim2.new(1, -180, 0, 18)
	local shopButton = button(header, "ShopNavigation", "SHOP", function()
		runAsync(function()
			local opened, reason = shopBridge:Open()
			if not opened then
				warn("[RuinedSeasonLobby] Shop navigation unavailable:", reason)
			end
		end)
	end, 104)
	shopButton.Position = UDim2.new(1, -124, 0, 16)

	local status = label(root, "ConnectionStatus", "Connecting…", 28, COLORS.Amber, 12)
	status.Position = UDim2.fromOffset(20, 82)
	status.Size = UDim2.new(1, -40, 0, 28)

	local scroll = make("ScrollingFrame", {
		Name = "Content",
		Position = UDim2.fromOffset(14, 116),
		Size = UDim2.new(1, -28, 1, -130),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
	}, root)
	make("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 12),
	}, scroll)
	make("UIPadding", {
		PaddingBottom = UDim.new(0, 14),
	}, scroll)

	local destroyed = false
	local unsubscribeController: (() -> ())? = nil
	local unsubscribeNavigation: (() -> ())? = nil
	local currentViewModel = controller:GetViewModel()
	local currentDestination = navigation:GetDestination()

	local function clearContent()
		for _, child in ipairs(scroll:GetChildren()) do
			if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
				child:Destroy()
			end
		end
	end

	local function renderHome(viewModel)
		local actions = panel(scroll, "LobbyActions")
		label(actions, "Heading", "FIND YOUR GROUP", 24, COLORS.Text, 16)
		label(actions, "Description", "Social staging supports 1–24 members. Match admission is a separate server-owned process.", 42, COLORS.Muted, 12)
		local row = make("Frame", {
			Name = "CreateActions",
			Size = UDim2.new(1, 0, 0, 96),
			BackgroundTransparency = 1,
		}, actions)
		local createPublic = button(row, "CreatePublic", "CREATE PUBLIC", function()
			runAsync(function() controller:CreateLobby("Public", 24) end)
		end, 150)
		createPublic.Size = UDim2.new(1, 0, 0, 44)
		createPublic.Position = UDim2.fromOffset(0, 0)
		local createPrivate = button(row, "CreatePrivate", "CREATE PRIVATE", function()
			runAsync(function() controller:CreateLobby("Private", 24) end)
		end, 150)
		createPrivate.Size = UDim2.new(1, 0, 0, 44)
		createPrivate.Position = UDim2.fromOffset(0, 50)
		button(actions, "RefreshPublic", "REFRESH PUBLIC LOBBIES", function()
			runAsync(function() controller:RefreshPublicLobbies() end)
		end, 220)
		local privateJoinRow = make("Frame", {
			Name = "PrivateJoin",
			Size = UDim2.new(1, 0, 0, 96),
			BackgroundTransparency = 1,
		}, actions)
		local privateId = textInput(privateJoinRow, "PrivateLobbyId", "Paste private lobby ID", 240)
		privateId.Size = UDim2.new(1, 0, 0, 42)
		privateId.Position = UDim2.fromOffset(0, 0)
		local joinPrivate = button(privateJoinRow, "JoinPrivate", "JOIN PRIVATE", function()
			local lobbyId = string.gsub(privateId.Text, "%s+", "")
			if lobbyId ~= "" then
				runAsync(function() controller:JoinLobby(lobbyId, true) end)
			end
		end, 140)
		joinPrivate.Position = UDim2.fromOffset(0, 50)

		local listings = panel(scroll, "PublicLobbyListings")
		label(listings, "Heading", "PUBLIC LOBBIES", 24, COLORS.Text, 16)
		if #viewModel.PublicLobbies == 0 then
			label(listings, "Empty", "No public lobbies are currently listed.", 34, COLORS.Muted, 12)
		else
			for _, lobby in ipairs(viewModel.PublicLobbies) do
				local rowPanel = make("Frame", {
					Name = "Lobby_" .. lobby.Id,
					Size = UDim2.new(1, 0, 0, 58),
					BackgroundColor3 = COLORS.Raised,
					BorderSizePixel = 0,
				}, listings)
				addCorner(rowPanel, 5)
				local memberCount = #lobby.Members
				local info = label(rowPanel, "Summary",
					string.format("%s  •  %d/%d members  •  %s", string.sub(lobby.Id, 1, 8), memberCount, lobby.Capacity, lobby.State),
					50, COLORS.Text, 12)
				info.Position = UDim2.fromOffset(10, 4)
				info.Size = UDim2.new(1, -126, 0, 50)
				local join = button(rowPanel, "Join", "JOIN", function()
					runAsync(function() controller:JoinLobby(lobby.Id, false) end)
				end, 92)
				join.Position = UDim2.new(1, -102, 0, 7)
			end
		end
	end

	local function renderLobby(viewModel)
		local snapshot = viewModel.Current
		local summary = panel(scroll, "CurrentLobby")
		label(summary, "Heading", "YOUR SOCIAL LOBBY", 24, COLORS.Text, 16)
		label(summary, "LobbyIdentity",
			string.format("ID %s  •  %s  •  %s", snapshot.Id, snapshot.Privacy, snapshot.State),
			30, COLORS.Muted, 12)
		label(summary, "Capacity",
			string.format("%d / %d members", #snapshot.Members, snapshot.Capacity),
			24, COLORS.Text, 14)
		label(summary, "MembersHeading", "MEMBERS", 20, COLORS.Muted, 11)
		for _, member in ipairs(snapshot.Members) do
			local hostText = if member.UserId == snapshot.HostUserId then "  •  HOST" else ""
			local readyText = if member.Ready then "READY" else "NOT READY"
			label(summary, "Member_" .. tostring(member.UserId),
				string.format("Player %d%s  —  %s", member.UserId, hostText, readyText),
				26, member.Ready and COLORS.Teal or COLORS.Muted, 12)
		end

		local row = make("Frame", {
			Name = "LobbyActions",
			Size = UDim2.new(1, 0, 0, 148),
			BackgroundTransparency = 1,
		}, summary)
		local readyButton = button(row, "ReadyToggle", if viewModel.OwnReady then "SET NOT READY" else "SET READY", function()
			runAsync(function() controller:SetReady(not viewModel.OwnReady) end)
		end, 150)
		readyButton.Size = UDim2.new(1, 0, 0, 42)
		readyButton.Position = UDim2.fromOffset(0, 0)
		local leaveButton = button(row, "LeaveLobby", "LEAVE LOBBY", function()
			runAsync(function() controller:LeaveLobby() end)
		end, 140)
		leaveButton.Size = UDim2.new(1, 0, 0, 42)
		leaveButton.Position = UDim2.fromOffset(0, 50)
		local syncButton = button(row, "SyncLobby", "SYNC", function()
			runAsync(function() controller:GetLobbySnapshot(snapshot.Id) end)
		end, 82)
		syncButton.Size = UDim2.new(1, 0, 0, 42)
		syncButton.Position = UDim2.fromOffset(0, 100)

		if viewModel.IsHost and snapshot.Privacy == "Private" then
			local inviteRow = make("Frame", {
				Name = "PrivateInvite",
				Size = UDim2.new(1, 0, 0, 96),
				BackgroundTransparency = 1,
			}, summary)
			local targetId = textInput(inviteRow, "InviteUserId", "Online player UserId", 220)
			targetId.Size = UDim2.new(1, 0, 0, 42)
			targetId.Position = UDim2.fromOffset(0, 0)
			local grantButton = button(inviteRow, "GrantInvite", "GRANT INVITE", function()
				local userId = tonumber(targetId.Text)
				if userId then
					runAsync(function() controller:GrantPrivateInvite(userId) end)
				end
			end, 140)
			grantButton.Position = UDim2.fromOffset(0, 50)
		end

		local destination = panel(scroll, "DestinationStatus")
		label(destination, "Heading", "FIVE-MAP PORTFOLIO", 24, COLORS.Text, 16)
		button(destination, "RefreshMapCatalog", "REFRESH DESTINATIONS", function()
			runAsync(function() controller:RefreshMapCatalog() end)
		end, 190)
		label(destination, "MapReadiness",
			if snapshot.MapId then ("Selected destination: " .. snapshot.MapId)
			else "No destination is selected. Runtime availability is supplied by the server catalog.",
			38, COLORS.Amber, 12)

		local hasReadyMap = false
		local selectedMapReady = false
		for _, map in ipairs(viewModel.MapCatalog) do
			if map.RuntimeReady then hasReadyMap = true end
			if map.MapId == snapshot.MapId and map.RuntimeReady then selectedMapReady = true end
			local mapRow = make("Frame", {
				Name = "Map_" .. map.MapId,
				Size = UDim2.new(1, 0, 0, 56),
				BackgroundColor3 = COLORS.Raised,
				BorderSizePixel = 0,
			}, destination)
			addCorner(mapRow, 5)
			local availability = if map.RuntimeReady then "RUNTIME-READY" else "NOT RUNTIME-READY"
			local info = label(mapRow, "MapInfo",
				string.format("%s  •  %s / %s  •  %s", map.DisplayName, map.Pillar, map.ThreatArchetypeId, availability),
				50, map.RuntimeReady and COLORS.Teal or COLORS.Muted, 11)
			info.Position = UDim2.fromOffset(8, 3)
			info.Size = UDim2.new(1, -112, 0, 50)
			if map.RuntimeReady then
				local voteButton = button(mapRow, "Vote", "VOTE", function()
					runAsync(function() controller:CastMapVote(map.MapId) end)
				end, 84)
				voteButton.Position = UDim2.new(1, -94, 0, 6)
			end
			if viewModel.Vote and typeof(viewModel.Vote.VoteCounts) == "table" then
				local count = viewModel.Vote.VoteCounts[map.MapId] or 0
				label(destination, "Votes_" .. map.MapId, string.format("%s votes: %d", map.DisplayName, count), 20, COLORS.Muted, 10)
			end
		end
		if #viewModel.MapCatalog == 0 then
			label(destination, "MapCatalogLoading", "Loading server map catalog…", 30, COLORS.Muted, 11)
		end
		if viewModel.IsHost and hasReadyMap then
			local voteRow = make("Frame", {
				Name = "MapVoteStart",
				Size = UDim2.new(1, 0, 0, 96),
				BackgroundTransparency = 1,
			}, destination)
			local durationInput = textInput(voteRow, "VoteDuration", "Vote duration: 5–120 seconds", 220)
			durationInput.Size = UDim2.new(1, 0, 0, 42)
			durationInput.Position = UDim2.fromOffset(0, 0)
			local startVote = button(voteRow, "StartMapVote", "START MAP VOTE", function()
				local duration = tonumber(durationInput.Text)
				if duration then runAsync(function() controller:StartMapVote(duration) end) end
			end, 180)
			startVote.Position = UDim2.fromOffset(0, 50)
		end
		if viewModel.Vote then
			label(destination, "VoteStatus",
				viewModel.Vote.Finalized and ("Vote finalized. Selected map: " .. tostring(viewModel.Vote.SelectedMapId or "none"))
					or "Map vote is active. Refresh vote state to reconcile final selection.",
				34, COLORS.Amber, 11)
			button(destination, "RefreshMapVote", "REFRESH VOTE", function()
				runAsync(function() controller:RefreshMapVote() end)
			end, 160)
		end
		if viewModel.IsHost and snapshot.MapId ~= nil and selectedMapReady then
			button(destination, "StartMatch", "START MATCH", function()
				runAsync(function() controller:StartLobby() end)
			end, 160)
		end
		label(destination, "MatchBoundary",
			"Social lobby membership is not the match roster. Match admission and launch authorization remain server-owned.",
			48, COLORS.Muted, 11)
	end

	local function render()
		if destroyed then return end
		clearContent()
		status.Text = currentViewModel.Status or "Waiting room"
		status.TextColor3 = currentViewModel.Error and COLORS.Danger or COLORS.Amber
		if currentViewModel.Current then
			navigation:Navigate("Lobby")
		else
			navigation:Navigate("Home")
		end
		currentDestination = navigation:GetDestination()
		if currentDestination == "Lobby" and currentViewModel.Current then
			renderLobby(currentViewModel)
		else
			renderHome(currentViewModel)
		end
	end

	unsubscribeController = controller:Subscribe(function(viewModel)
		currentViewModel = viewModel
		render()
	end)
	unsubscribeNavigation = navigation:Subscribe(function(destination)
		currentDestination = destination
		render()
	end)

	root.Destroying:Connect(function()
		destroyed = true
		if unsubscribeController then unsubscribeController() end
		if unsubscribeNavigation then unsubscribeNavigation() end
	end)

	return root
end

return LobbyScreen
