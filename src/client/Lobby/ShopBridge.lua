--!strict
-- Ruined Season | Lobby-to-shop presentation bridge.
-- ShopController remains the sole owner of the shop panel and shop state.

local ShopBridge = {}
ShopBridge.__index = ShopBridge

function ShopBridge.new(playerGui: PlayerGui)
	assert(playerGui ~= nil, "PlayerGuiRequired")
	local self: any = setmetatable({ _playerGui = playerGui, _destroyed = false }, ShopBridge)
end

function ShopBridge:Open(): (boolean, string?)
	local playerGui = self._playerGui
	if self._destroyed or playerGui == nil then
		return false, "PlayerGuiUnavailable"
	end

	local shopGui = playerGui:FindFirstChild("AfterlifeShop")
	if shopGui == nil then
		shopGui = playerGui:WaitForChild("AfterlifeShop", 5)
	end
	if shopGui == nil then
		return false, "ShopUnavailable"
	end

	local request = shopGui:FindFirstChild("OpenShopRequest")
	if request == nil then
		request = shopGui:WaitForChild("OpenShopRequest", 3)
	end
	if request == nil or not request:IsA("BindableEvent") then
		return false, "ShopBridgeUnavailable"
	end

	request:Fire()
	return true, nil
end

function ShopBridge:Destroy()
	self._destroyed = true
end

return ShopBridge
