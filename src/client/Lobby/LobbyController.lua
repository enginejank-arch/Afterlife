--!strict
-- Ruined Season | Lobby application controller.
-- Requests map only to actions implemented by WaitingRoomServer.

local LobbyController = {}
LobbyController.__index = LobbyController

local SUPPORTED_ACTIONS = table.freeze({
	GetMyLobby = true,
	GetMapCatalog = true,
	CreateLobby = true,
	JoinLobby = true,
	JoinPrivateLobby = true,
	LeaveLobby = true,
	UpdateLobbySettings = true,
	SetReady = true,
	GrantPrivateInvite = true,
	StartMapVote = true,
	CastMapVote = true,
	GetMapVote = true,
	GetPublicLobbies = true,
	GetLobbySnapshot = true,
	StartLobby = true,
	CancelStart = true,
})

function LobbyController.new(gateway: any, store: any, localPlayer: Player)
	assert(gateway ~= nil and store ~= nil and localPlayer ~= nil, "DependenciesRequired")
	local self: any = setmetatable({
		_gateway = gateway,
		_store = store,
		_player = localPlayer,
		_connections = {},
		_listeners = {},
		_busyAction = nil,
		_status = "Connecting to the waiting room…",
		_error = nil,
		_voteSnapshot = nil,
		_mapCatalog = {},
		_storeUnsubscribe = nil,
		_started = false,
		_destroyed = false,
	}, LobbyController)
	return self
end

function LobbyController:GetViewModel()
	local state = self._store:GetState()
	local current = state.Current
	local ownReady = false
	local isHost = false
	if current then
		isHost = current.HostUserId == self._player.UserId
		for _, member in ipairs(current.Members) do
			if member.UserId == self._player.UserId then
				ownReady = member.Ready
				break
			end
		end
	end
	return {
		Current = current,
		PublicLobbies = state.PublicLobbies,
		OwnReady = ownReady,
		IsHost = isHost,
		BusyAction = self._busyAction,
		Status = self._status,
		Error = self._error,
		Vote = self._voteSnapshot,
		MapCatalog = table.clone(self._mapCatalog),
	}
end

function LobbyController:_emit()
	local viewModel = self:GetViewModel()
	for listener in pairs(self._listeners) do
		task.defer(function()
			if self._listeners[listener] then
				listener(viewModel)
			end
		end)
	end
end

function LobbyController:Subscribe(callback: (any) -> ())
	assert(typeof(callback) == "function", "CallbackRequired")
	self._listeners[callback] = true
	callback(self:GetViewModel())
	local connected = true
	return function()
		if not connected then return end
		connected = false
		self._listeners[callback] = nil
	end
end

function LobbyController:_setStatus(status: string, reason: string?)
	self._status = status
	self._error = reason
	self:_emit()
end

function LobbyController:_request(action: string, fields: {[string]: any}?)
	if self._destroyed then return false, "ControllerDestroyed" end
	if SUPPORTED_ACTIONS[action] ~= true then
		return false, "UnsupportedAction"
	end
	if self._busyAction ~= nil then
		return false, "RequestInProgress"
	end

	self._busyAction = action
	self._status = "Requesting " .. action .. "…"
	self._error = nil
	self:_emit()

	local response, transportReason = self._gateway:Request(action, fields)
	self._busyAction = nil
	if response == nil then
		self:_setStatus("Waiting-room connection unavailable. Last confirmed state is retained.", transportReason)
		return false, transportReason
	end
	if response.Success ~= true then
		local reason = if typeof(response.Reason) == "string" then response.Reason else "RequestRejected"
		self:_setStatus("The server rejected " .. action .. ".", reason)
		return false, reason
	end

	if action == "GetPublicLobbies" then
		local accepted, listReason = self._store:SetPublicLobbies(response.Snapshot)
		if not accepted then
			self:_setStatus("Public lobby response could not be validated.", listReason)
			return false, listReason
		end
	elseif action == "GetMapCatalog" then
		if typeof(response.Snapshot) ~= "table" then
			self:_setStatus("Map catalog response could not be validated.", "InvalidMapCatalog")
			return false, "InvalidMapCatalog"
		end
		local safeCatalog: {any} = {}
		for _, entry in ipairs(response.Snapshot) do
			if typeof(entry) ~= "table"
				or typeof(entry.MapId) ~= "string"
				or typeof(entry.DisplayName) ~= "string"
				or typeof(entry.Pillar) ~= "string"
				or typeof(entry.ThreatArchetypeId) ~= "string"
				or typeof(entry.ControllerMode) ~= "string"
				or typeof(entry.RuntimeReady) ~= "boolean" then
				self:_setStatus("Map catalog response could not be validated.", "InvalidMapCatalog")
				return false, "InvalidMapCatalog"
			end
			table.insert(safeCatalog, {
				MapId = entry.MapId,
				DisplayName = entry.DisplayName,
				Pillar = entry.Pillar,
				ThreatArchetypeId = entry.ThreatArchetypeId,
				ControllerMode = entry.ControllerMode,
				RuntimeReady = entry.RuntimeReady,
			})
		end
		table.sort(safeCatalog, function(a, b) return a.MapId < b.MapId end)
		self._mapCatalog = safeCatalog
		self:_emit()
	elseif action == "GetMyLobby" and response.Snapshot == nil then
		self._store:ClearCurrent()
		self._voteSnapshot = nil
	elseif action == "LeaveLobby" then
		local current = self._store:GetState().Current
		self._store:ClearCurrent(current and current.Id or nil)
		self._voteSnapshot = nil
	elseif typeof(response.Snapshot) == "table" and typeof(response.Snapshot.Id) == "string" then
		local previous = self._store:GetState().Current
		local identityWillChange = previous ~= nil and previous.Id ~= response.Snapshot.Id
		if identityWillChange then self._voteSnapshot = nil end
		local allowIdentityChange = action == "CreateLobby"
			or action == "JoinLobby"
			or action == "JoinPrivateLobby"
			or action == "GetLobbySnapshot"
			or action == "GetMyLobby"
		local accepted, snapshotReason = self._store:Apply(response.Snapshot, allowIdentityChange)
		if not accepted and snapshotReason ~= "StaleRevision" then
			self:_setStatus("Server response did not match the active lobby session.", snapshotReason)
			return false, snapshotReason
		end
	end

	if action == "StartMapVote" or action == "CastMapVote" or action == "GetMapVote" then
		self._voteSnapshot = response.Snapshot
		-- FinalizeVote commits the winner to LobbyService.MapId. The vote response
		-- is a separate snapshot, so refresh the authoritative lobby snapshot before
		-- enabling Start Match; otherwise the UI can keep rendering MapId=nil.
		if action == "GetMapVote"
			and typeof(response.Snapshot) == "table"
			and response.Snapshot.Finalized == true
			and typeof(response.Snapshot.SelectedMapId) == "string" then
			local selectedMapReady = false
			for _, entry in ipairs(self._mapCatalog) do
				if entry.MapId == response.Snapshot.SelectedMapId and entry.RuntimeReady then
					selectedMapReady = true
					break
				end
			end
			local current = self._store:GetState().Current
			local lobbyId = current and current.Id or nil
			if selectedMapReady and typeof(lobbyId) == "string" then
				task.defer(function()
					if not self._destroyed then
						self:GetLobbySnapshot(lobbyId)
					end
				end)
			end
		end
	end
	local successStatus = action .. " completed on the server."
	if typeof(response.Reason) == "string" then
		successStatus = action .. " accepted; server status: " .. response.Reason
	end
	self:_setStatus(successStatus, nil)
	return true, response.Snapshot
end

function LobbyController:Start()
	if self._started or self._destroyed then return end
	self._started = true
	self._storeUnsubscribe = self._store:Subscribe(function()
		self:_emit()
	end)
	local connection = self._gateway:Subscribe(function(notification)
		if typeof(notification.Snapshot) == "table" then
			-- Notifications are accepted only for the already-active lobby identity.
			self._store:Apply(notification.Snapshot, false, true)
		end
	end)
	if connection then table.insert(self._connections, connection) end
	self:_setStatus("Connected. Refresh public lobbies or create a social lobby.", nil)
	task.defer(function()
		self:RefreshMyLobby()
		if self._destroyed then return end
		self:RefreshPublicLobbies()
		if self._destroyed then return end
		self:RefreshMapCatalog()
	end)
end

function LobbyController:RefreshMyLobby()
	return self:_request("GetMyLobby", nil)
end

function LobbyController:RefreshMapCatalog()
	return self:_request("GetMapCatalog", nil)
end

function LobbyController:RefreshPublicLobbies()
	return self:_request("GetPublicLobbies", nil)
end

function LobbyController:CreateLobby(privacy: string, capacity: number)
	if privacy ~= "Public" and privacy ~= "Private" then
		return false, "InvalidPrivacy"
	end
	if typeof(capacity) ~= "number" or capacity % 1 ~= 0 or capacity < 1 or capacity > 24 then
		return false, "InvalidCapacity"
	end
	return self:_request("CreateLobby", {
		Settings = { Privacy = privacy, Capacity = capacity },
	})
end

function LobbyController:JoinLobby(lobbyId: string, private: boolean?)
	if typeof(lobbyId) ~= "string" or lobbyId == "" or #lobbyId > 48 then
		return false, "InvalidLobbyId"
	end
	return self:_request(if private == true then "JoinPrivateLobby" else "JoinLobby", {
		LobbyId = lobbyId,
	})
end

function LobbyController:LeaveLobby()
	return self:_request("LeaveLobby", nil)
end

function LobbyController:SetReady(ready: boolean)
	if typeof(ready) ~= "boolean" then return false, "InvalidReadyState" end
	return self:_request("SetReady", { Ready = ready })
end

function LobbyController:UpdateLobbySettings(privacy: string, capacity: number)
	if privacy ~= "Public" and privacy ~= "Private" then return false, "InvalidPrivacy" end
	if typeof(capacity) ~= "number" or capacity % 1 ~= 0 or capacity < 1 or capacity > 24 then
		return false, "InvalidCapacity"
	end
	return self:_request("UpdateLobbySettings", {
		Settings = { Privacy = privacy, Capacity = capacity },
	})
end

function LobbyController:GrantPrivateInvite(targetUserId: number)
	if typeof(targetUserId) ~= "number" or targetUserId % 1 ~= 0 or targetUserId <= 0 then
		return false, "InvalidTargetPlayer"
	end
	return self:_request("GrantPrivateInvite", { TargetUserId = targetUserId })
end

function LobbyController:StartMapVote(durationSeconds: number)
	if typeof(durationSeconds) ~= "number" or durationSeconds % 1 ~= 0
		or durationSeconds < 5 or durationSeconds > 120 then
		return false, "InvalidVoteDuration"
	end
	local hasReadyMap = false
	for _, entry in ipairs(self._mapCatalog) do
		if entry.RuntimeReady then hasReadyMap = true break end
	end
	if not hasReadyMap then return false, "MapNotRuntimeReady" end
	return self:_request("StartMapVote", { VoteDurationSeconds = durationSeconds })
end

function LobbyController:CastMapVote(mapId: string)
	if typeof(mapId) ~= "string" or mapId == "" then return false, "InvalidMapId" end
	local isReady = false
	for _, entry in ipairs(self._mapCatalog) do
		if entry.MapId == mapId then
			isReady = entry.RuntimeReady
			break
		end
	end
	if not isReady then return false, "MapNotRuntimeReady" end
	return self:_request("CastMapVote", { MapId = mapId })
end

function LobbyController:RefreshMapVote()
	return self:_request("GetMapVote", nil)
end

function LobbyController:GetLobbySnapshot(lobbyId: string)
	if typeof(lobbyId) ~= "string" or lobbyId == "" then return false, "InvalidLobbyId" end
	return self:_request("GetLobbySnapshot", { LobbyId = lobbyId })
end

-- Launch requires the server-published readiness snapshot; WaitingRoomServer and
-- LobbyService independently revalidate the map and all start authorization.
function LobbyController:StartLobby()
	local current = self._store:GetState().Current
	if current == nil or current.MapId == nil then return false, "MapSelectionRequired" end
	local isReady = false
	for _, entry in ipairs(self._mapCatalog) do
		if entry.MapId == current.MapId then
			isReady = entry.RuntimeReady
			break
		end
	end
	if not isReady then return false, "MapNotRuntimeReady" end
	return self:_request("StartLobby", nil)
end

function LobbyController:CancelStart(expectedRevision: number)
	if typeof(expectedRevision) ~= "number" or expectedRevision % 1 ~= 0 or expectedRevision < 1 then
		return false, "InvalidRevision"
	end
	return self:_request("CancelStart", { ExpectedRevision = expectedRevision })
end

function LobbyController:Destroy()
	if self._destroyed then return end
	self._destroyed = true
	for _, connection in ipairs(self._connections) do
		connection:Disconnect()
	end
	table.clear(self._connections)
	if self._storeUnsubscribe then
		self._storeUnsubscribe()
		self._storeUnsubscribe = nil
	end
	table.clear(self._listeners)
end

return LobbyController
