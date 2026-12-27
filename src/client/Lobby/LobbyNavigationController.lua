--!strict
-- Ruined Season | Single-owner lobby navigation lifecycle.

local LobbyNavigationController = {}
LobbyNavigationController.__index = LobbyNavigationController

local DESTINATIONS = table.freeze({
	Home = true,
	Lobby = true,
})

function LobbyNavigationController.new()
	local self: any = setmetatable({
		_destination = "Home",
		_listeners = {},
		_destroyed = false,
	}, LobbyNavigationController)
	return self
end

function LobbyNavigationController:GetDestination()
	return self._destination
end

function LobbyNavigationController:Navigate(destination: string)
	if self._destroyed or DESTINATIONS[destination] ~= true then
		return false, "UnknownDestination"
	end
	if self._destination == destination then return true end
	self._destination = destination
	for listener in pairs(self._listeners) do
		task.defer(function()
			if self._listeners[listener] then listener(destination) end
		end)
	end
	return true
end

function LobbyNavigationController:Subscribe(callback: (string) -> ())
	assert(typeof(callback) == "function", "CallbackRequired")
	self._listeners[callback] = true
	callback(self._destination)
	local connected = true
	return function()
		if not connected then return end
		connected = false
		self._listeners[callback] = nil
	end
end

function LobbyNavigationController:Destroy()
	self._destroyed = true
	table.clear(self._listeners)
end

return LobbyNavigationController
