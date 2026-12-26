--!strict
-- AFTERLIFE | RoleHistoryStore
-- Persistent per-user threat history with compare-and-commit selection.
-- A stale concurrent match cannot commit the same candidate from an old version.

local RoleHistoryStore = {}
RoleHistoryStore.__index = RoleHistoryStore

local function keyFor(userId: number): string
	return "U_" .. tostring(userId)
end

local function defaultRecord()
	return {
		Version = 0,
		ThreatCount = 0,
		LastThreatAt = 0,
		LastThreatMatchId = nil,
		WaitingSince = 0,
	}
end

local function copyRecord(record: any)
	local source = if typeof(record) == "table" then record else defaultRecord()
	return {
		Version = source.Version or 0,
		ThreatCount = source.ThreatCount or 0,
		LastThreatAt = source.LastThreatAt or 0,
		LastThreatMatchId = source.LastThreatMatchId,
		WaitingSince = source.WaitingSince or 0,
	}
end

function RoleHistoryStore.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.DataStoreService ~= nil, "DataStoreServiceRequired")
	local self = setmetatable({}, RoleHistoryStore)
	self._clock = dependencies.Clock or os.time
	self._store = dependencies.DataStoreService:GetDataStore("AFTERLIFE_RoleHistory_v1")
	self._destroyed = false
	assert(typeof(self._clock) == "function", "InvalidClock")
	return self
end

function RoleHistoryStore:GetSnapshot(candidateUserIds: {number})
	if self._destroyed then return nil, "StoreUnavailable" end
	if typeof(candidateUserIds) ~= "table" then return nil, "InvalidCandidates" end
	local histories = {}
	local versions = {}
	local seen = {}
	for _, userId in ipairs(candidateUserIds) do
		if typeof(userId) ~= "number" or userId <= 0 or userId % 1 ~= 0 or seen[userId] then
			return nil, "InvalidCandidates"
		end
		seen[userId] = true
		local record = nil
		local lastError = nil
		for attempt = 1, 3 do
			local ok, result = pcall(function()
				return self._store:GetAsync(keyFor(userId))
			end)
			if ok then
				record = result
				lastError = nil
				break
			end
			lastError = result
			if attempt < 3 then task.wait(attempt) end
		end
		if lastError ~= nil then return nil, "RoleHistoryUnavailable" end
		local history = copyRecord(record)
		histories[tostring(userId)] = history
		versions[tostring(userId)] = history.Version
	end
	return {
		Version = versions,
		Histories = histories,
	}, nil
end

function RoleHistoryStore:CommitSelection(expectedVersion: number, selectedUserId: number, matchId: string, assignedAt: number)
	if self._destroyed then return false, "StoreUnavailable" end
	if typeof(expectedVersion) ~= "number" or expectedVersion < 0 or expectedVersion % 1 ~= 0
		or typeof(selectedUserId) ~= "number" or selectedUserId <= 0 or selectedUserId % 1 ~= 0
		or typeof(matchId) ~= "string" or matchId == ""
		or typeof(assignedAt) ~= "number" then
		return false, "InvalidSelection"
	end

	local latest = nil
	local lastError = nil
	local versionConflict = false
	for attempt = 1, 3 do
		versionConflict = false
		local ok, result = pcall(function()
			return self._store:UpdateAsync(keyFor(selectedUserId), function(previous)
				local current = copyRecord(previous)
				if current.LastThreatMatchId == matchId then
					return current
				end
				if current.Version ~= expectedVersion then
					versionConflict = true
					return current
				end
				current.Version += 1
				current.ThreatCount += 1
				current.LastThreatAt = assignedAt
				current.LastThreatMatchId = matchId
				current.WaitingSince = assignedAt
				return current
			end)
		end)
		if ok then
			latest = result
			lastError = nil
			break
		end
		lastError = result
		if attempt < 3 then task.wait(attempt) end
	end
	if lastError ~= nil or latest == nil then return false, "PersistencePending" end
	if latest.LastThreatMatchId == matchId then return true, nil end
	if versionConflict then return false, "VersionConflict" end
	return false, "PersistencePending"
end

function RoleHistoryStore:GetHistory(userId: number)
	if self._destroyed then return nil, "StoreUnavailable" end
	if typeof(userId) ~= "number" or userId <= 0 or userId % 1 ~= 0 then
		return nil, "InvalidUserId"
	end
	local ok, record = pcall(function()
		return self._store:GetAsync(keyFor(userId))
	end)
	if not ok then return nil, "RoleHistoryUnavailable" end
	return copyRecord(record), nil
end

function RoleHistoryStore:Destroy()
	self._destroyed = true
	return true
end

return RoleHistoryStore
