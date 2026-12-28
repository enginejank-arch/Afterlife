--!strict
-- AFTERLIFE | MatchRecordRepository
-- Sole DataStore writer for legacy lobby transfers (L_<LobbyId>) and composite
-- match transfers (M_<MatchId>). UpdateAsync is the cross-server atomic boundary.

local Repository = {}
Repository.__index = Repository

local STORE_NAME = "AFTERLIFE_MatchTransfers_v1"

local function validId(value: any, maximum: number): boolean
	return typeof(value) == "string" and #value > 0 and #value <= maximum
		and string.match(value, "^[%w_%-]+$") ~= nil
end

local function lobbyKey(lobbyId: string): string
	return "L_" .. lobbyId
end

local function compositeKey(matchId: string): string
	return "M_" .. matchId
end

function Repository.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.DataStoreService ~= nil, "DataStoreServiceRequired")
	local self = setmetatable({}, Repository)
	self._store = dependencies.DataStoreService:GetDataStore(STORE_NAME)
	self._queues = {}
	self._destroyed = false
	return self
end

function Repository:_withKeyQueue(key: string, callback: (string) -> (any, string?))
	if self._destroyed then return nil, "Unavailable" end
	local queue = self._queues[key]
	if queue == nil then
		queue = { Waiters = {} }
		self._queues[key] = queue
	else
		local waiter = Instance.new("BindableEvent")
		table.insert(queue.Waiters, waiter)
		waiter.Event:Wait()
		waiter:Destroy()
	end
	local result, reason
	if self._destroyed then
		reason = "Unavailable"
	else
		local ok, value, valueReason = pcall(callback, key)
		if ok then result, reason = value, valueReason else reason = "Pending" end
	end
	local nextWaiter = table.remove(queue.Waiters, 1)
	if nextWaiter ~= nil then nextWaiter:Fire() else self._queues[key] = nil end
	return result, reason
end

-- V1 compatibility API. Preserve the existing L_<LobbyId> schema unchanged.
function Repository:Read(lobbyId: string)
	if not validId(lobbyId, 48) then return nil, "InvalidLobbyId" end
	return self:_withKeyQueue(lobbyKey(lobbyId), function(key)
		local ok, result = pcall(function() return self._store:GetAsync(key) end)
		if not ok then return nil, "Pending" end
		return result, nil
	end)
end

function Repository:Update(lobbyId: string, transform: (any) -> any)
	if not validId(lobbyId, 48) then return nil, "InvalidLobbyId" end
	if typeof(transform) ~= "function" then return nil, "InvalidTransform" end
	return self:_withKeyQueue(lobbyKey(lobbyId), function(key)
		local ok, result = pcall(function() return self._store:UpdateAsync(key, transform) end)
		if not ok then return nil, "Pending" end
		return result, nil
	end)
end

-- V2 composite API. One M_<MatchId> aggregate owns all source groups and players.
function Repository:ReadComposite(matchId: string)
	if not validId(matchId, 48) then return nil, "InvalidMatchId" end
	return self:_withKeyQueue(compositeKey(matchId), function(key)
		local ok, result = pcall(function() return self._store:GetAsync(key) end)
		if not ok then return nil, "Pending" end
		return result, nil
	end)
end

function Repository:UpdateComposite(matchId: string, transform: (any) -> any)
	if not validId(matchId, 96) then return nil, "InvalidMatchId" end
	if typeof(transform) ~= "function" then return nil, "InvalidTransform" end
	return self:_withKeyQueue(compositeKey(matchId), function(key)
		local ok, result = pcall(function() return self._store:UpdateAsync(key, transform) end)
		if not ok then return nil, "Pending" end
		return result, nil
	end)
end

function Repository:Destroy()
	if self._destroyed then return true end
	-- Durable records and queues with in-flight operations are never deleted.
	self._destroyed = true
	return true
end

return table.freeze(Repository)
