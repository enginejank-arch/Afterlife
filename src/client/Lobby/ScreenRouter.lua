--!strict
-- Ruined Season | Production lobby screen mount owner.

local LobbyScreen = require(script.Parent.Screens.LobbyScreen)

local ScreenRouter = {}
ScreenRouter.__index = ScreenRouter

function ScreenRouter.new(screenGui: ScreenGui, controller: any, navigation: any, shopBridge: any)
	assert(screenGui ~= nil, "ScreenGuiRequired")
	return setmetatable({
		_screenGui = screenGui,
		_controller = controller,
		_navigation = navigation,
		_shopBridge = shopBridge,
		_root = nil,
		_destroyed = false,
	}, ScreenRouter)
end

function ScreenRouter:Mount()
	if self._destroyed or self._root ~= nil then return false end
	self._root = LobbyScreen.Mount(
		self._screenGui,
		self._controller,
		self._navigation,
		self._shopBridge
	)
	return self._root ~= nil
end

function ScreenRouter:Unmount()
	if self._root then
		self._root:Destroy()
		self._root = nil
	end
end

function ScreenRouter:Destroy()
	if self._destroyed then return end
	self._destroyed = true
	self:Unmount()
	self._screenGui = nil
	self._controller = nil
	self._navigation = nil
	self._shopBridge = nil
end

return ScreenRouter
