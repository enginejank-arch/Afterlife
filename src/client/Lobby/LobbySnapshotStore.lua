--!strict
-- Ruined Season | Safe client-side lobby snapshot cache.
-- The server remains authoritative; this store only accepts sanitized snapshots.

local LobbySnapshotStore = {}
LobbySnapshotStore.__index = LobbySnapshotStore

local SNAPSHOT_FIELDS = {
	"Id", "HostUserId", "Privacy", "Capacity", "MapId", "State",
	"Revision", "CreatedAt", "UpdatedAt",
}

local function isInteger(value: any): boolean
	return typeof(value) == "number" and value == value and value ~= math.huge
		and value ~= -math.huge and value % 1 == 0
end

local function isFiniteNumber(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function copySnapshot(source: any)
	if typeof(source) ~= "table"
		or typeof(source.Id) ~= "string"
		or source.Id == ""
		or not isInteger(source.Revision)
		or source.Revision < 1
		or typeof(source.Members) ~= "table" then
		return nil
	end

	local result: {[string]: any} = {}
	for _, field in ipairs(SNAPSHOT_FIELDS) do
		result[field] = source[field]
	end
	if result.HostUserId ~= nil and (not isInteger(result.HostUserId) or result.HostUserId <= 0) then
		return nil
	end
	if result.MapId ~= nil and typeof(result.MapId) ~= "string" then
		return nil
	end
	if (result.Privacy ~= "Public" and result.Privacy ~= "Private")
		or not isInteger(result.Capacity) or result.Capacity < 1 or result.Capacity > 24
		or (result.State ~= "Open" and result.State ~= "Locked"
			and result.State ~= "Transferring" and result.State ~= "Closed") then
		return nil
	end
	if (result.CreatedAt ~= nil and not isFiniteNumber(result.CreatedAt))
		or (result.UpdatedAt ~= nil and not isFiniteNumber(result.UpdatedAt)) then
		return nil
	end

	local members: {any} = {}
	local seenUserIds = {}
	for _, member in ipairs(source.Members) do
		if typeof(member) ~= "table"
			or not isInteger(member.UserId) or member.UserId <= 0
			or not isInteger(member.JoinOrder) or member.JoinOrder < 1
			or not isFiniteNumber(member.JoinedAt)
			or typeof(member.Ready) ~= "boolean"
			or seenUserIds[member.UserId] then
			return nil
		end
		seenUserIds[member.UserId] = true
		table.insert(members, {
			UserId = member.UserId,
			JoinOrder = member.JoinOrder,
			JoinedAt = member.JoinedAt,
			Ready = member.Ready,
		})
	end
	if #members > result.Capacity or #members > 24 then
		return nil
	end
	if #members > 0 and result.HostUserId ~= nil and not seenUserIds[result.HostUserId] then
		return nil
	end
	if #members > 0 and result.HostUserId == nil and result.State ~= "Transferring" then
		return nil
	end
	if #members == 0 and result.State ~= "Closed" and result.State ~= "Transferring" then
		return nil
	end
	if #members == 0 and result.HostUserId ~= nil then
		return nil
	end
	result.Members = members
	return result
end

local function copyPublicSnapshots(snapshots: any)
	if typeof(snapshots) ~= "table" then
		return nil
	end
	local result: {any} = {}
	for _, snapshot in ipairs(snapshots) do
		local safe = copySnapshot(snapshot)
		if safe == nil then
			return nil
		end
		table.insert(result, safe)
	end
	return result
end

function LobbySnapshotStore.new()
	local self: any = setmetatable({
		_current = nil,
		_public = {},
		_pendingNotifications = {},
		_listeners = {},
	}, LobbySnapshotStore)
	return self
end

function LobbySnapshotStore:_emit()
	for listener in pairs(self._listeners) do
		task.defer(function()
			if self._listeners[listener] then
				listener(self:GetState())
			end
		end)
	end
end

function LobbySnapshotStore:GetState()
	return {
		Current = self._current and copySnapshot(self._current) or nil,
		PublicLobbies = copyPublicSnapshots(self._public) or {},
	}
end

function LobbySnapshotStore:Subscribe(callback: (any) -> ())
	assert(typeof(callback) == "function", "CallbackRequired")
	self._listeners[callback] = true
	callback(self:GetState())
	local connected = true
	return function()
		if not connected then return end
		connected = false
		self._listeners[callback] = nil
	end
end

-- Identity changes are allowed only after an explicit successful create/join/read request.
-- Notifications and ordinary updates can never replace the active lobby identity.
function LobbySnapshotStore:Apply(snapshot: any, allowIdentityChange: boolean?, isNotification: boolean?)
	local safe = copySnapshot(snapshot)
	if safe == nil then
		return false, "InvalidSnapshot"
	end

	local current = self._current
	if current == nil and allowIdentityChange ~= true then
		if isNotification == true then
			local pending = self._pendingNotifications[safe.Id]
			if pending == nil or safe.Revision > pending.Revision then
				self._pendingNotifications[safe.Id] = safe
			end
		end
		return false, "NoActiveLobbyIdentity"
	end
	if allowIdentityChange == true then
		local pending = self._pendingNotifications[safe.Id]
		if pending ~= nil and pending.Revision > safe.Revision then
			safe = pending
		end
		table.clear(self._pendingNotifications)
	end
	if current ~= nil then
		if current.Id ~= safe.Id then
			if allowIdentityChange ~= true then
				return false, "LobbyIdentityMismatch"
			end
		elseif safe.Revision <= current.Revision then
			return false, "StaleRevision"
		end
	end

	self._current = safe
	self:_emit()
	return true, nil
end

function LobbySnapshotStore:SetPublicLobbies(snapshots: any)
	local safe = copyPublicSnapshots(snapshots)
	if safe == nil then
		return false, "InvalidPublicLobbyList"
	end
	table.sort(safe, function(a, b)
		return a.Id < b.Id
	end)
	self._public = safe
	self:_emit()
	return true, nil
end

function LobbySnapshotStore:ClearCurrent(expectedLobbyId: string?)
	if expectedLobbyId ~= nil and self._current ~= nil and self._current.Id ~= expectedLobbyId then
		return false
	end
	local hadCurrent = self._current ~= nil
	self._current = nil
	table.clear(self._pendingNotifications)
	if hadCurrent then self:_emit() end
	return hadCurrent
end

function LobbySnapshotStore:Destroy()
	table.clear(self._listeners)
	self._current = nil
	table.clear(self._public)
	table.clear(self._pendingNotifications)
end

return LobbySnapshotStore
