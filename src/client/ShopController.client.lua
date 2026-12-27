--!strict
-- Ruined Season | The Junction shop client.
-- Presentation and purchase prompts only; ownership/equip authority remains on the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("AfterlifeRemotes")
local shopRequest = remotes:WaitForChild("ShopRequest") :: RemoteFunction
local shopOpen = remotes:WaitForChild("ShopOpen") :: RemoteEvent

local COLORS = {
	Panel = Color3.fromRGB(27, 29, 30),
	PanelRaised = Color3.fromRGB(39, 42, 43),
	Text = Color3.fromRGB(232, 229, 219),
	Muted = Color3.fromRGB(160, 162, 157),
	Accent = Color3.fromRGB(191, 157, 104),
}

local screen = Instance.new("ScreenGui")
screen.Name = "AfterlifeShop"
screen.ResetOnSpawn = false
screen.DisplayOrder = 30
screen.IgnoreGuiInset = false
screen.Parent = player:WaitForChild("PlayerGui")

local openButton = Instance.new("TextButton")
openButton.Name = "OpenShop"
openButton.Size = UDim2.fromOffset(116, 42)
openButton.Position = UDim2.new(1, -132, 1, -64)
openButton.BackgroundColor3 = COLORS.PanelRaised
openButton.TextColor3 = COLORS.Text
openButton.Text = "SHOP"
openButton.TextSize = 16
openButton.Font = Enum.Font.GothamBold
openButton.AutoButtonColor = true
openButton.Parent = screen
Instance.new("UICorner", openButton).CornerRadius = UDim.new(0, 6)

local panel = Instance.new("Frame")
panel.Name = "ShopPanel"
panel.Size = UDim2.new(0.94, 0, 0.82, 0)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.BackgroundColor3 = COLORS.Panel
panel.Visible = false
panel.Parent = screen
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 8)
local sizeConstraint = Instance.new("UISizeConstraint")
sizeConstraint.MinSize = Vector2.new(320, 300)
sizeConstraint.MaxSize = Vector2.new(900, 620)
sizeConstraint.Parent = panel

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 58)
header.BackgroundTransparency = 1
header.Parent = panel

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(20, 0)
title.Size = UDim2.new(0.65, 0, 1, 0)
title.Font = Enum.Font.GothamBold
title.Text = "THE OUTFITTER  /  EXCHANGE"
title.TextColor3 = COLORS.Text
title.TextSize = 18
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = header

local closeButton = Instance.new("TextButton")
closeButton.Size = UDim2.fromOffset(42, 36)
closeButton.Position = UDim2.new(1, -52, 0, 11)
closeButton.BackgroundColor3 = COLORS.PanelRaised
closeButton.TextColor3 = COLORS.Text
closeButton.Text = "X"
closeButton.Font = Enum.Font.GothamBold
closeButton.TextSize = 16
closeButton.Parent = header
Instance.new("UICorner", closeButton).CornerRadius = UDim.new(0, 5)

local shopButton = Instance.new("TextButton")
shopButton.Size = UDim2.fromOffset(154, 36)
shopButton.Position = UDim2.new(1, -218, 0, 11)
shopButton.BackgroundColor3 = COLORS.Accent
shopButton.TextColor3 = Color3.fromRGB(25, 25, 24)
shopButton.Text = "ROBUX SHOP"
shopButton.Font = Enum.Font.GothamBold
shopButton.TextSize = 13
shopButton.Parent = header
Instance.new("UICorner", shopButton).CornerRadius = UDim.new(0, 5)

local body = Instance.new("Frame")
body.Position = UDim2.fromOffset(14, 62)
body.Size = UDim2.new(1, -28, 1, -76)
body.BackgroundTransparency = 1
body.Parent = panel

local categories = Instance.new("ScrollingFrame")
categories.Size = UDim2.new(0, 112, 1, 0)
categories.BackgroundColor3 = COLORS.PanelRaised
categories.BorderSizePixel = 0
categories.ScrollBarThickness = 4
categories.CanvasSize = UDim2.new()
categories.AutomaticCanvasSize = Enum.AutomaticSize.Y
categories.Parent = body
Instance.new("UICorner", categories).CornerRadius = UDim.new(0, 5)
local categoryLayout = Instance.new("UIListLayout")
categoryLayout.Padding = UDim.new(0, 5)
categoryLayout.SortOrder = Enum.SortOrder.LayoutOrder
categoryLayout.Parent = categories
local categoryPadding = Instance.new("UIPadding")
categoryPadding.PaddingTop = UDim.new(0, 8)
categoryPadding.PaddingLeft = UDim.new(0, 7)
categoryPadding.PaddingRight = UDim.new(0, 7)
categoryPadding.Parent = categories

local content = Instance.new("ScrollingFrame")
content.Position = UDim2.new(0, 122, 0, 0)
content.Size = UDim2.new(1, -122, 1, 0)
content.BackgroundTransparency = 1
content.BorderSizePixel = 0
content.ScrollBarThickness = 5
content.CanvasSize = UDim2.new()
content.AutomaticCanvasSize = Enum.AutomaticSize.Y
content.Parent = body
local contentLayout = Instance.new("UIListLayout")
contentLayout.Padding = UDim.new(0, 8)
contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
contentLayout.Parent = content
local contentPadding = Instance.new("UIPadding")
contentPadding.PaddingBottom = UDim.new(0, 10)
contentPadding.PaddingRight = UDim.new(0, 8)
contentPadding.Parent = content

local function updateLayout()
	local camera = workspace.CurrentCamera
	local viewportWidth = camera and camera.ViewportSize.X or 800
	local compact = viewportWidth < 560
	local categoryWidth = compact and 104 or 148
	local contentOffset = categoryWidth + 10
	categories.Size = UDim2.new(0, categoryWidth, 1, 0)
	content.Position = UDim2.new(0, contentOffset, 0, 0)
	content.Size = UDim2.new(1, -contentOffset, 1, 0)
	panel.Size = UDim2.new(compact and 0.96 or 0.86, 0, compact and 0.82 or 0.78, 0)
end
updateLayout()
if workspace.CurrentCamera ~= nil then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateLayout)
end

local statusLabel = Instance.new("TextLabel")
statusLabel.Position = UDim2.new(0, 14, 1, -24)
statusLabel.Size = UDim2.new(1, -28, 0, 18)
statusLabel.BackgroundTransparency = 1
statusLabel.TextColor3 = COLORS.Muted
statusLabel.TextSize = 11
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.Text = "Optional cosmetic items. No gameplay advantages are sold."
statusLabel.Parent = panel

local snapshot: any = nil
local selectedCategory = "Featured"
local busy = false

local function invoke(request: any)
	local ok, result = pcall(function()
		return shopRequest:InvokeServer(request)
	end)
	if not ok or typeof(result) ~= "table" then
		return nil, "ShopUnavailable"
	end
	if result.Success ~= true then
		return nil, result.Reason or "RequestFailed"
	end
	return result.Snapshot, nil
end

local function clearChildren(container: Instance, keep: { [Instance]: boolean })
	for _, child in ipairs(container:GetChildren()) do
		if keep[child] ~= true then child:Destroy() end
	end
end

local function addMessage(message: string)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -8, 0, 70)
	label.BackgroundColor3 = COLORS.PanelRaised
	label.TextColor3 = COLORS.Muted
	label.TextWrapped = true
	label.TextSize = 14
	label.Font = Enum.Font.Gotham
	label.Text = message
	label.Parent = content
	Instance.new("UICorner", label).CornerRadius = UDim.new(0, 5)
end

local function renderItems()
	clearChildren(content, { [contentLayout] = true, [contentPadding] = true })
	if snapshot == nil then
		addMessage("The shop catalogue is temporarily unavailable. Please try again.")
		return
	end

	local visibleItems = {}
	local knownOwned = {}
	for _, item in ipairs(snapshot.Items or {}) do
		if item.Owned == true then knownOwned[item.CosmeticId] = true end
		local include = selectedCategory == "Owned"
			and item.Owned == true
			or selectedCategory == "Featured"
			and item.Status == "Active"
			or item.Category == selectedCategory
		if include then table.insert(visibleItems, item) end
	end
	if selectedCategory == "Owned" then
		for cosmeticId in pairs(snapshot.OwnedCosmetics or {}) do
			if knownOwned[cosmeticId] ~= true then
				table.insert(visibleItems, {
					CosmeticId = cosmeticId,
					DisplayName = "Previously owned cosmetic",
					Description = "This owned item is not currently in the public catalog.",
					Status = "OWNED",
					Owned = true,
					Equipped = false,
				})
			end
		end
	end

	if #visibleItems == 0 then
		if selectedCategory == "Owned" then
			addMessage("Your owned cosmetics will appear here. Items remain available in your inventory when the storefront is offline.")
		else
			addMessage("No items are published in this section yet. Approved cosmetic releases will appear here.")
		end
		return
	end

	for _, item in ipairs(visibleItems) do
		local card = Instance.new("Frame")
		card.Size = UDim2.new(1, -8, 0, 104)
		card.BackgroundColor3 = COLORS.PanelRaised
		card.Parent = content
		Instance.new("UICorner", card).CornerRadius = UDim.new(0, 5)

		local name = Instance.new("TextLabel")
		name.Position = UDim2.fromOffset(12, 8)
		name.Size = UDim2.new(1, -150, 0, 24)
		name.BackgroundTransparency = 1
		name.TextColor3 = COLORS.Text
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.Font = Enum.Font.GothamBold
		name.TextSize = 15
		name.Text = item.DisplayName
		name.Parent = card

		local description = Instance.new("TextLabel")
		description.Position = UDim2.fromOffset(12, 34)
		description.Size = UDim2.new(1, -150, 0, 42)
		description.BackgroundTransparency = 1
		description.TextColor3 = COLORS.Muted
		description.TextXAlignment = Enum.TextXAlignment.Left
		description.TextYAlignment = Enum.TextYAlignment.Top
		description.TextWrapped = true
		description.Font = Enum.Font.Gotham
		description.TextSize = 12
		description.Text = item.Description
		description.Parent = card

		local state = Instance.new("TextLabel")
		state.Position = UDim2.new(1, -126, 0, 12)
		state.Size = UDim2.fromOffset(112, 22)
		state.BackgroundTransparency = 1
		state.TextColor3 = item.Owned and COLORS.Accent or COLORS.Muted
		state.Font = Enum.Font.GothamBold
		state.TextSize = 11
		local availabilityLabels = {
			ForSale = "FOR SALE",
			Earnable = "EARNABLE",
			Owned = "OWNED",
		}
		state.Text = item.Equipped and "EQUIPPED"
			or availabilityLabels[item.Availability] or string.upper(item.Status)
		state.Parent = card

		if item.Owned and item.EquipSlot then
			local action = Instance.new("TextButton")
			action.Position = UDim2.new(1, -126, 0, 54)
			action.Size = UDim2.fromOffset(112, 32)
			action.BackgroundColor3 = COLORS.Accent
			action.TextColor3 = Color3.fromRGB(25, 25, 24)
			action.Text = item.Equipped and "UNEQUIP" or "EQUIP"
			action.Font = Enum.Font.GothamBold
			action.TextSize = 11
			action.Active = not busy and item.EquipSlot ~= nil
			action.AutoButtonColor = action.Active
			action.Parent = card
			action.Activated:Connect(function()
				if busy or item.EquipSlot == nil then return end
				busy = true
				local request = if item.Equipped
					then { Action = "UnequipCosmetic", Slot = item.EquipSlot }
					else { Action = "EquipCosmetic", CosmeticId = item.CosmeticId }
				local nextSnapshot, reason = invoke(request)
				if nextSnapshot then snapshot = nextSnapshot end
				statusLabel.Text = reason or "Cosmetic loadout updated."
				busy = false
				renderItems()
			end)
		end
	end
end

local function renderCategories()
	clearChildren(categories, { [categoryLayout] = true, [categoryPadding] = true })
	for index, category in ipairs(snapshot and snapshot.Categories or {}) do
		local button = Instance.new("TextButton")
		button.LayoutOrder = index
		button.Size = UDim2.new(1, -2, 0, 38)
		button.BackgroundColor3 = category.Id == selectedCategory and COLORS.Accent or COLORS.Panel
		button.TextColor3 = category.Id == selectedCategory and Color3.fromRGB(25, 25, 24) or COLORS.Text
		button.Text = category.DisplayName
		button.TextSize = 12
		button.Font = Enum.Font.GothamBold
		button.Parent = categories
		Instance.new("UICorner", button).CornerRadius = UDim.new(0, 4)
		button.Activated:Connect(function()
			selectedCategory = category.Id
			renderCategories()
			renderItems()
		end)
	end
end

local function refresh()
	local nextSnapshot, reason = invoke({ Action = "GetSnapshot" })
	if nextSnapshot == nil then
		snapshot = nil
		statusLabel.Text = reason or "Shop unavailable."
		shopButton.Active = false
		shopButton.Text = "UNAVAILABLE"
	else
		snapshot = nextSnapshot
		shopButton.Active = snapshot.HasLiveProducts == true
		shopButton.AutoButtonColor = shopButton.Active
		shopButton.Text = shopButton.Active and "ROBUX SHOP" or "COMING SOON"
		statusLabel.Text = "Optional cosmetics only. No gameplay advantages are sold."
	end
	renderCategories()
	renderItems()
end

local function openShopPanel()
	panel.Visible = true
	refresh()
end

openButton.Activated:Connect(function()
	if panel.Visible then
		panel.Visible = false
	else
		openShopPanel()
	end
end)
closeButton.Activated:Connect(function()
	panel.Visible = false
end)
shopOpen.OnClientEvent:Connect(openShopPanel)
shopButton.Activated:Connect(function()
	if snapshot == nil or snapshot.HasLiveProducts ~= true then return end
	-- Native Roblox purchase surface; current prices and prompts remain platform-owned.
	MarketplaceService:OpenShop(player)
end)

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(purchasingPlayer, _passId, wasPurchased)
	if purchasingPlayer == player and wasPurchased then
		task.delay(1, function()
			if panel.Visible then refresh() end
		end)
	end
end)

