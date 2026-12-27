--!strict
-- Ruined Season | Client lobby transport adapter.
-- This module knows the deployed WaitingRoomServer wire contract and nothing else.

local LobbyRemoteGateway = {}
LobbyRemoteGateway.__index = LobbyRemoteGateway

function LobbyRemoteGateway.new(replicatedStorage: ReplicatedStorage)
	assert(replicatedStorage ~= nil, "ReplicatedStorageRequired")
	local folder = replicatedStorage:WaitForChild("AfterlifeRemotes")
	local requestRemote = folder:WaitForChild("LobbyRequest") :: RemoteFunction
	local notificationRemote = folder:WaitForChild("LobbyNotification") :: RemoteEvent
	assert(requestRemote:IsA("RemoteFunction"), "LobbyRequestMustBeRemoteFunction")
	assert(notificationRemote:IsA("RemoteEvent"), "LobbyNotificationMustBeRemoteEvent")

	local self: any = setmetatable({
		_request = requestRemote,
		_notifications = notificationRemote,
		_destroyed = false,
	}, LobbyRemoteGateway)
	return self
end

function LobbyRemoteGateway:Request(action: string, fields: {[string]: any}?)
	if self._destroyed then
		return nil, "TransportClosed"
	end
	assert(typeof(action) == "string" and action ~= "", "ActionRequired")
	local request = table.clone(fields or {})
	request.Action = action

	local ok, result = pcall(function()
		return self._request:InvokeServer(request)
	end)
	if not ok then
		return nil, "TransportUnavailable"
	end
	if typeof(result) ~= "table" or typeof(result.Success) ~= "boolean" then
		return nil, "InvalidServerResponse"
	end
	return result, nil
end

function LobbyRemoteGateway:Subscribe(callback: (any) -> ())
	assert(typeof(callback) == "function", "CallbackRequired")
	if self._destroyed then
		return nil
	end
	return self._notifications.OnClientEvent:Connect(function(payload)
		if typeof(payload) == "table" then
			callback(payload)
		end
	end)
end

function LobbyRemoteGateway:Destroy()
	self._destroyed = true
end

return LobbyRemoteGateway
