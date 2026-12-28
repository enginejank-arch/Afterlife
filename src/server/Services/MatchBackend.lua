--!strict
-- AFTERLIFE | MatchBackend
-- Durable reserved-match preparation and transfer reconciliation.
-- Uses ReservedServerId + TeleportAsync; legacy access codes are intentionally omitted.

local MapCatalog = require(script.Parent:WaitForChild("MapCatalog"))

local MatchBackend = {}
MatchBackend.__index = MatchBackend

local function isInteger(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
		and value % 1 == 0
end

local function copyMap(source: any): any
	local result = {}
	if typeof(source) == "table" then
		for key, value in pairs(source) do result[key] = value end
	end
	return result
end

local function copyArray(source: any): {any}
	local result = {}
	if typeof(source) == "table" then
		for _, value in ipairs(source) do table.insert(result, value) end
	end
	return result
end

local function copyRoster(source: any): {any}
	local result = {}
	if typeof(source) == "table" then
		for _, entry in ipairs(source) do
			table.insert(result, {
				UserId = entry.UserId,
				JoinOrder = entry.JoinOrder,
				JoinedAt = entry.JoinedAt,
			})
		end
	end
	return result
end

local function preparedMatch(record: any): any
	return {
		MatchId = record.MatchId,
		PlaceId = record.PlaceId,
		ReservedServerId = record.ReservedServerId,
		MapId = record.MapId,
		MapVersion = record.MapVersion,
		VersionBundle = table.clone(record.VersionBundle or {}),
		MatchConfigVersion = record.MatchConfigVersion,
		RosterUserIds = copyArray(record.RosterUserIds),
		Roster = copyRoster(record.Roster),
	}
end

local function recordKey(lobbyId: string): string
	return "L_" .. lobbyId
end

function MatchBackend.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.TeleportService ~= nil, "TeleportServiceRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")
	assert(typeof(dependencies.MatchRecordRepository) == "table", "MatchRecordRepositoryRequired")
	assert(typeof(dependencies.MatchRecordRepository.Read) == "function", "MatchRecordRepositoryReadRequired")
	assert(typeof(dependencies.MatchRecordRepository.Update) == "function", "MatchRecordRepositoryUpdateRequired")
	assert(typeof(dependencies.MatchRecordRepository.ReadComposite) == "function", "MatchRecordRepositoryReadCompositeRequired")
	assert(typeof(dependencies.MatchRecordRepository.UpdateComposite) == "function", "MatchRecordRepositoryUpdateCompositeRequired")
	assert(typeof(dependencies.Config) == "table", "ConfigRequired")

	local self = setmetatable({}, MatchBackend)
	self._teleport = dependencies.TeleportService
	self._players = dependencies.Players
	self._http = dependencies.HttpService
	self._clock = dependencies.Clock or os.time
	self._config = dependencies.Config
	self._logger = dependencies.Logger
	self._repository = dependencies.MatchRecordRepository
	self._inFlight = {}
	self._activeByUserId = {}
	self._destroyed = false

	local validConfig, configReason = self._config.Validate(self._config)
	assert(validConfig, configReason or "InvalidConfig")

	self._teleportConnection = self._teleport.TeleportInitFailed:Connect(function(player, teleportResult, errorMessage, placeId, teleportOptions)
		if placeId ~= self._config.MatchPlaceId then return end
		local compositeOk, teleportData = pcall(function()
			return if teleportOptions then teleportOptions:GetTeleportData() else nil
		end)
		if compositeOk and typeof(teleportData) == "table" and typeof(teleportData.MatchId) == "string"
			and typeof(teleportData.TransferId) == "string" and typeof(teleportData.GroupId) == "string" then
			task.spawn(function()
				self:_recordCompositeTeleportFailure(player, teleportData)
			end)
			return
		end
		local active = self._activeByUserId[player.UserId]
		if active ~= nil then
			task.spawn(function()
				self:_recordTeleportFailure(active.LobbyId, active.StartToken, player.UserId)
			end)
		end
	end)

	return self
end

function MatchBackend:_now(): number
	return self._clock()
end

function MatchBackend:_isAvailable(): boolean
	return not self._destroyed
end

function MatchBackend:_log(eventName: string, details: any?)
	if typeof(self._logger) == "function" then
		task.defer(function()
			pcall(self._logger, eventName, details)
		end)
	end
end

function MatchBackend:_read(lobbyId: string)
	return self._repository:Read(lobbyId)
end

function MatchBackend:_write(lobbyId: string, transform: (any) -> any)
	return self._repository:Update(lobbyId, transform)
end

function MatchBackend:_validateSnapshot(snapshot: any): (boolean, string?, {number}?, {any}?)
	if typeof(snapshot) ~= "table" or typeof(snapshot.Id) ~= "string" or #snapshot.Id < 1 or #snapshot.Id > 48 then
		return false, "InvalidSnapshot", nil
	end
	if typeof(snapshot.Members) ~= "table" then return false, "InvalidRoster", nil, nil end
	local roster = {}
	local rosterEntries = {}
	local seen = {}
	for _, member in ipairs(snapshot.Members) do
		if typeof(member) ~= "table" or not isInteger(member.UserId) or member.UserId <= 0
			or not isInteger(member.JoinOrder) or member.JoinOrder < 1
			or not isInteger(member.JoinedAt) or member.JoinedAt <= 0 then
			return false, "InvalidRoster", nil, nil
		end
		if seen[member.UserId] then return false, "DuplicateRosterUser", nil, nil end
		seen[member.UserId] = true
		table.insert(roster, member.UserId)
		table.insert(rosterEntries, {
			UserId = member.UserId,
			JoinOrder = member.JoinOrder,
			JoinedAt = member.JoinedAt,
		})
	end
	if #roster < self._config.MinimumPlayers or #roster > self._config.MaximumPlayers then
		return false, "InvalidRosterSize", nil, nil
	end
	table.sort(roster)
	table.sort(rosterEntries, function(a, b)
		if a.JoinOrder == b.JoinOrder then return a.UserId < b.UserId end
		return a.JoinOrder < b.JoinOrder
	end)
	return true, nil, roster, rosterEntries
end

function MatchBackend:_buildPrepared(record: any)
	if typeof(record) ~= "table"
		or typeof(record.MatchId) ~= "string"
		or typeof(record.PlaceId) ~= "number"
		or typeof(record.ReservedServerId) ~= "string"
		or typeof(record.MapId) ~= "string"
		or typeof(record.RosterUserIds) ~= "table"
		or typeof(record.Roster) ~= "table" then
		return nil
	end
	return preparedMatch(record)
end

function MatchBackend:PrepareMatch(player: any, snapshot: any, startToken: string)
	if not self:_isAvailable() then return false, nil, "BackendUnavailable" end
	if typeof(startToken) ~= "string" or #startToken < 16 or #startToken > 128 then
		return false, nil, "InvalidStartToken"
	end
	local valid, reason, roster, rosterEntries = self:_validateSnapshot(snapshot)
	if not valid then return false, nil, reason end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players then
		return false, nil, "InvalidPlayer"
	end
	if snapshot.HostUserId ~= player.UserId then return false, nil, "NotHost" end
	if typeof(snapshot.MapId) ~= "string" or snapshot.MapId == "" or #snapshot.MapId > 64 then
		return false, nil, "MapSelectionRequired"
	end
	for _, userId in ipairs(roster) do
		local connected = self._players:GetPlayerByUserId(userId)
		if connected == nil or connected.Parent ~= self._players then
			return false, nil, "PlayerUnavailable"
		end
	end

	local proposed = {
		Version = 1,
		LobbyId = snapshot.Id,
		StartToken = startToken,
		MatchId = self._http:GenerateGUID(false),
		PlaceId = self._config.MatchPlaceId,
		ReservedServerId = self._http:GenerateGUID(false),
		MapId = snapshot.MapId,
		RosterUserIds = roster,
		Roster = rosterEntries,
		Arrivals = {},
		FailedUserIds = {},
		RetryingUserIds = {},
		RetryAttempts = {},
		LaunchAttempts = 0,
		State = "Prepared",
		CreatedAt = self:_now(),
		UpdatedAt = self:_now(),
	}

	local stored, writeReason = self:_write(snapshot.Id, function(previous)
		if previous ~= nil then
			if previous.LobbyId == snapshot.Id and previous.StartToken == startToken then
				return previous
			end
			local terminal = previous.State == "Rejected"
				or previous.State == "Cancelled"
				or previous.State == "Completed"
			if not terminal then return previous end
		end
		return proposed
	end)
	if stored == nil then return false, nil, writeReason or "Pending" end
	if stored.LobbyId ~= snapshot.Id or stored.StartToken ~= startToken then
		return false, nil, "Pending"
	end
	if stored.State == "Rejected" or stored.State == "Cancelled" then
		return false, nil, "StartRejected"
	end
	local result = self:_buildPrepared(stored)
	if result == nil then return false, nil, "Pending" end
	return true, result, nil
end

function MatchBackend:ReconcileStart(lobbyId: string, startToken: string)
	if not self:_isAvailable() then return "Pending", nil, "BackendUnavailable" end
	if typeof(lobbyId) ~= "string" or typeof(startToken) ~= "string" then
		return "Rejected", nil, "InvalidStartIdentity"
	end
	local record = self:_read(lobbyId)
	if record == nil then return "Pending", nil, "RecordUnavailable" end
	if record.LobbyId ~= lobbyId or record.StartToken ~= startToken then
		return "Rejected", nil, "StartTokenMismatch"
	end
	if record.State == "Rejected" or record.State == "Cancelled" then
		return "Rejected", nil, "StartRejected"
	end
	local match = self:_buildPrepared(record)
	if match == nil then return "Pending", nil, "MalformedPreparedMatch" end
	return "Accepted", match, nil
end

function MatchBackend:LaunchTransfer(lobbyId: string, startToken: string, prepared: any, snapshot: any)
	if not self:_isAvailable() then return false, "Pending" end
	if typeof(lobbyId) ~= "string" or typeof(startToken) ~= "string" then
		return false, "InvalidStartIdentity"
	end
	local valid, _, roster, rosterEntries = self:_validateSnapshot(snapshot)
	if not valid or snapshot.Id ~= lobbyId then return false, "InvalidSnapshot" end
	if typeof(prepared) ~= "table"
		or typeof(prepared.MatchId) ~= "string"
		or typeof(prepared.ReservedServerId) ~= "string"
		or prepared.PlaceId ~= self._config.MatchPlaceId
		or typeof(prepared.MapId) ~= "string"
		or prepared.MapId ~= snapshot.MapId
		or typeof(prepared.RosterUserIds) ~= "table"
		or typeof(prepared.Roster) ~= "table" then
		return false, "InvalidPreparedMatch"
	end
	if #prepared.RosterUserIds ~= #roster or #prepared.Roster ~= #rosterEntries then
		return false, "InvalidPreparedMatch"
	end
	for index, userId in ipairs(roster) do
		if prepared.RosterUserIds[index] ~= userId then return false, "InvalidPreparedMatch" end
	end
	for index, entry in ipairs(rosterEntries) do
		local preparedEntry = prepared.Roster[index]
		if preparedEntry.UserId ~= entry.UserId
			or preparedEntry.JoinOrder ~= entry.JoinOrder
			or preparedEntry.JoinedAt ~= entry.JoinedAt then
			return false, "InvalidPreparedMatch"
		end
	end
	local operationKey = lobbyId .. ":" .. startToken
	if self._inFlight[operationKey] then return false, "Pending" end
	self._inFlight[operationKey] = true

	local ok, result, resultReason = pcall(function()
		local claimed = false
		local launchLimitReached = false
		local record, updateReason = self:_write(lobbyId, function(previous)
			claimed = false
			launchLimitReached = false
			if previous == nil or previous.StartToken ~= startToken or previous.MatchId ~= prepared.MatchId then
				return previous
			end
			if previous.State == "Prepared" or previous.State == "NotLaunched" then
				local launchAttempts = previous.LaunchAttempts or 0
				if launchAttempts >= self._config.TransferRecovery.MaxFullLaunchAttempts then
					launchLimitReached = true
					return previous
				end
				claimed = true
				local nextRecord = table.clone(previous)
				nextRecord.State = "LaunchRequested"
				nextRecord.LaunchAttempts = launchAttempts + 1
				nextRecord.FailedUserIds = {}
				nextRecord.RetryingUserIds = {}
				nextRecord.UpdatedAt = self:_now()
				return nextRecord
			end
			return previous
		end)
		if record == nil then return false, updateReason or "Pending" end
		if record.StartToken ~= startToken or record.MatchId ~= prepared.MatchId then
			return false, "Pending"
		end
		if record.State == "Completed" then return true, "Completed" end
		if launchLimitReached then return false, "RetryLimitReached" end
		-- LaunchRequested may mean another server already claimed the launch,
		-- or the previous process crashed between claiming and calling TeleportAsync.
		-- Neither case is proof that a new launch is safe.
		if not claimed then return false, "Pending" end
		if record.State ~= "LaunchRequested" then return false, "Pending" end

		local playersToMove = {}
		local missingPlayer = false
		for _, userId in ipairs(roster) do
			if record.Arrivals == nil or record.Arrivals[tostring(userId)] ~= true then
				local member = self._players:GetPlayerByUserId(userId)
				if member == nil or member.Parent ~= self._players then
					missingPlayer = true
					break
				end
				table.insert(playersToMove, member)
			end
		end
		if missingPlayer then
			-- No TeleportAsync call has happened yet, so resetting to NotLaunched
			-- is safe and lets the coordinator retry once the roster is present.
			self:_write(lobbyId, function(previous)
				if previous and previous.StartToken == startToken and previous.State == "LaunchRequested" then
					local nextRecord = table.clone(previous)
					nextRecord.State = "NotLaunched"
					nextRecord.LaunchAttempts = math.max(0, (previous.LaunchAttempts or 1) - 1)
					nextRecord.UpdatedAt = self:_now()
					return nextRecord
				end
				return previous
			end)
			return false, "Pending"
		end
		if #playersToMove == 0 then return true, "Completed" end
		for _, member in ipairs(playersToMove) do
			self._activeByUserId[member.UserId] = { LobbyId = lobbyId, StartToken = startToken }
		end

		local options = Instance.new("TeleportOptions")
		options.ReservedServerId = record.ReservedServerId
		options:SetTeleportData({
			MatchId = record.MatchId,
			LobbyId = record.LobbyId,
		})
		local teleportOk = pcall(function()
			self._teleport:TeleportAsync(record.PlaceId, playersToMove, options)
		end)
		if not teleportOk then
			self:_write(lobbyId, function(previous)
				if previous and previous.StartToken == startToken then
					local nextRecord = table.clone(previous)
					nextRecord.State = "Pending"
					nextRecord.UpdatedAt = self:_now()
					return nextRecord
				end
				return previous
			end)
			return false, "Pending"
		end

		local updated = self:_write(lobbyId, function(previous)
			if previous and previous.StartToken == startToken and previous.State == "LaunchRequested" then
				local nextRecord = table.clone(previous)
				nextRecord.State = "Launched"
				nextRecord.UpdatedAt = self:_now()
				return nextRecord
			end
			return previous
		end)
		if updated == nil then return false, "Pending" end
		return true, "Launched"
	end)

	self._inFlight[operationKey] = nil
	if not ok then
		self:_log("LaunchTransferException", { LobbyId = lobbyId })
		return false, "Pending"
	end
	return result, resultReason
end

function MatchBackend:_recordTeleportFailure(lobbyId: string, startToken: string, userId: number)
	if not self:_isAvailable() then return end
	local updated = self:_write(lobbyId, function(previous)
		if previous == nil or previous.StartToken ~= startToken then return previous end
		local nextRecord = table.clone(previous)
		nextRecord.FailedUserIds = copyMap(previous.FailedUserIds)
		nextRecord.FailedUserIds[tostring(userId)] = true
		nextRecord.RetryingUserIds = copyMap(previous.RetryingUserIds)
		nextRecord.RetryingUserIds[tostring(userId)] = nil
		local allFailed = true
		for _, rosterUserId in ipairs(previous.RosterUserIds) do
			if nextRecord.FailedUserIds[tostring(rosterUserId)] ~= true
				or (previous.Arrivals and previous.Arrivals[tostring(rosterUserId)] == true) then
				allFailed = false
				break
			end
		end
		if allFailed then
			nextRecord.State = "NotLaunched"
		elseif previous.State == "LaunchRequested" or previous.State == "Pending" then
			nextRecord.State = "Launched"
		end
		nextRecord.UpdatedAt = self:_now()
		return nextRecord
	end)
	self._activeByUserId[userId] = nil
	if updated == nil then self:_log("TeleportFailureRecordPending", { LobbyId = lobbyId }) end
end

function MatchBackend:RecordArrival(lobbyId: string, matchId: string, player: any, privateServerId: string)
	if not self:_isAvailable() then return false, "BackendUnavailable" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players then
		return false, "InvalidPlayer"
	end
	if typeof(privateServerId) ~= "string" or privateServerId == "" then
		return false, "InvalidReservedServer"
	end
	local updated, reason = self:_write(lobbyId, function(previous)
		if previous == nil or previous.MatchId ~= matchId or previous.ReservedServerId ~= privateServerId then
			return previous
		end
		local allowed = previous.State == "LaunchRequested"
			or previous.State == "Launched"
			or previous.State == "Pending"
		if not allowed then return previous end
		local isRosterMember = false
		for _, userId in ipairs(previous.RosterUserIds) do
			if userId == player.UserId then isRosterMember = true break end
		end
		if not isRosterMember then return previous end
		local nextRecord = table.clone(previous)
		nextRecord.Arrivals = copyMap(previous.Arrivals)
		nextRecord.Arrivals[tostring(player.UserId)] = true
		nextRecord.FailedUserIds = copyMap(previous.FailedUserIds)
		nextRecord.FailedUserIds[tostring(player.UserId)] = nil
		nextRecord.RetryingUserIds = copyMap(previous.RetryingUserIds)
		nextRecord.RetryingUserIds[tostring(player.UserId)] = nil
		local allArrived = true
		for _, userId in ipairs(previous.RosterUserIds) do
			if nextRecord.Arrivals[tostring(userId)] ~= true then allArrived = false break end
		end
		if allArrived then
			nextRecord.State = "Completed"
		elseif previous.State == "LaunchRequested" or previous.State == "Pending" then
			-- Any verified arrival proves that the reserved-server launch occurred.
			nextRecord.State = "Launched"
		end
		nextRecord.UpdatedAt = self:_now()
		return nextRecord
	end)
	if updated == nil then return false, reason or "Pending" end
	if updated.MatchId ~= matchId or updated.ReservedServerId ~= privateServerId then
		return false, "ArrivalRejected"
	end
	local arrived = updated.Arrivals and updated.Arrivals[tostring(player.UserId)] == true
	if not arrived then return false, "ArrivalRejected" end
	self._activeByUserId[player.UserId] = nil
	local rosterEntry = nil
	for _, entry in ipairs(updated.Roster or {}) do
		if entry.UserId == player.UserId then rosterEntry = entry break end
	end
	if rosterEntry == nil then return false, "ArrivalRejected" end
	return true, {
		Status = if updated.State == "Completed" then "Completed" else "Arrived",
		JoinedAt = rosterEntry.JoinedAt,
		JoinOrder = rosterEntry.JoinOrder,
	}
end

function MatchBackend:GetMatchRecord(lobbyId: string, matchId: string, privateServerId: string)
	if not self:_isAvailable() then return nil, "BackendUnavailable" end
	if typeof(lobbyId) ~= "string" or typeof(matchId) ~= "string"
		or typeof(privateServerId) ~= "string" then
		return nil, "InvalidMatchIdentity"
	end
	local record, reason = self:_read(lobbyId)
	if record == nil then return nil, reason or "MatchNotFound" end
	if record.MatchId ~= matchId or record.ReservedServerId ~= privateServerId then
		return nil, "MatchIdentityMismatch"
	end
	return {
		MatchId = record.MatchId,
		LobbyId = record.LobbyId,
		MapId = record.MapId,
		PlaceId = record.PlaceId,
		RosterUserIds = copyArray(record.RosterUserIds),
		Roster = copyRoster(record.Roster),
		Arrivals = copyMap(record.Arrivals),
		FailedUserIds = copyMap(record.FailedUserIds),
		State = record.State,
	}, nil
end

function MatchBackend:RetryFailedPlayers(lobbyId: string, startToken: string, prepared: any)
	if not self:_isAvailable() then return false, "BackendUnavailable" end
	if typeof(prepared) ~= "table" or prepared.MatchId == nil
		or prepared.ReservedServerId == nil or prepared.PlaceId == nil then
		return false, "InvalidPreparedMatch"
	end
	local key = operationKey(lobbyId, startToken) .. ":retry"
	if self._inFlight[key] then return false, "Pending" end
	self._inFlight[key] = true

	local ok, success, outcome = pcall(function()
		local record, readReason = self:_read(lobbyId)
		if record == nil then return false, readReason or "Pending" end
		if record.StartToken ~= startToken or record.MatchId ~= prepared.MatchId
			or record.ReservedServerId ~= prepared.ReservedServerId
			or record.PlaceId ~= prepared.PlaceId then
			return false, "InvalidPreparedMatch"
		end
		if record.State == "Completed" then return true, "Completed" end
		if record.State ~= "Launched" and record.State ~= "Pending" then
			return false, record.State
		end

		local candidatePlayers = {}
		for userIdString, failed in pairs(record.FailedUserIds or {}) do
			local userId = tonumber(userIdString)
			if userId ~= nil and failed == true
				and not (record.Arrivals and record.Arrivals[userIdString] == true) then
				local player = self._players:GetPlayerByUserId(userId)
				if player ~= nil and player.Parent == self._players then
					candidatePlayers[userIdString] = player
				end
			end
		end
		if next(candidatePlayers) == nil then return false, "Pending" end

		local now = self:_now()
		local claimed = {}
		local retryLimitReached = false
		local updated, updateReason = self:_write(lobbyId, function(previous)
			claimed = {}
			retryLimitReached = false
			if previous == nil or previous.StartToken ~= startToken
				or previous.MatchId ~= prepared.MatchId
				or (previous.State ~= "Launched" and previous.State ~= "Pending") then
				return previous
			end
			local arrivals = copyMap(previous.Arrivals)
			local failures = copyMap(previous.FailedUserIds)
			local retrying = copyMap(previous.RetryingUserIds)
			local attempts = copyMap(previous.RetryAttempts)
			for userIdString in pairs(candidatePlayers) do
				if failures[userIdString] == true and arrivals[userIdString] ~= true then
					local lease = retrying[userIdString]
					local leaseUntil = if typeof(lease) == "table" then lease.LeaseUntil or 0 else 0
					local attemptCount = attempts[userIdString] or 0
					if attemptCount >= self._config.TransferRecovery.MaxPlayerTransferRetries then
						retryLimitReached = true
					elseif leaseUntil <= now then
						attemptCount += 1
						attempts[userIdString] = attemptCount
						retrying[userIdString] = {
							LeaseUntil = now + self._config.TransferRecovery.RetryLeaseSeconds,
							Attempt = attemptCount,
						}
						claimed[userIdString] = true
					end
				end
			end
			local nextRecord = table.clone(previous)
			nextRecord.RetryingUserIds = retrying
			nextRecord.RetryAttempts = attempts
			nextRecord.UpdatedAt = now
			return nextRecord
		end)
		if updated == nil then return false, updateReason or "Pending" end

		local playersToTeleport = {}
		for userIdString in pairs(claimed) do
			local player = candidatePlayers[userIdString]
			if player ~= nil and player.Parent == self._players then
				table.insert(playersToTeleport, player)
			end
		end
		if #playersToTeleport == 0 then
			return false, if retryLimitReached then "RetryLimitReached" else "Pending"
		end

		local options = Instance.new("TeleportOptions")
		options.ReservedServerId = prepared.ReservedServerId
		options:SetTeleportData({
			MatchId = prepared.MatchId,
			LobbyId = lobbyId,
		})
		for _, player in ipairs(playersToTeleport) do
			self._activeByUserId[player.UserId] = {
				LobbyId = lobbyId,
				StartToken = startToken,
				MatchId = prepared.MatchId,
			}
		end

		local teleportOk = pcall(function()
			self._teleport:TeleportAsync(prepared.PlaceId, playersToTeleport, options)
		end)
		if not teleportOk then
			self:_write(lobbyId, function(previous)
				if previous == nil or previous.StartToken ~= startToken then return previous end
				local nextRecord = table.clone(previous)
				nextRecord.State = "Pending"
				nextRecord.UpdatedAt = self:_now()
				return nextRecord
			end)
			return false, "Pending"
		end
		local launchedRecord = self:_write(lobbyId, function(previous)
			if previous == nil or previous.StartToken ~= startToken then return previous end
			if previous.State == "Pending" then
				local nextRecord = table.clone(previous)
				nextRecord.State = "Launched"
				nextRecord.UpdatedAt = self:_now()
				return nextRecord
			end
			return previous
		end)
		if launchedRecord == nil then return false, "Pending" end
		return true, "Launched"
	end)

	self._inFlight[key] = nil
	if not ok then return false, "Pending" end
	return success, outcome
end

function MatchBackend:ReconcileTransfer(lobbyId: string, startToken: string)
	if not self:_isAvailable() then return "Pending", "BackendUnavailable" end
	local record = self:_read(lobbyId)
	if record == nil then return "Pending", "RecordUnavailable" end
	if record.LobbyId ~= lobbyId or record.StartToken ~= startToken then
		return "Pending", "StartTokenMismatch"
	end
	if record.State == "Completed" then return "Completed", nil end
	if record.State == "NotLaunched" or record.State == "Prepared" then
		if (record.LaunchAttempts or 0) >= self._config.TransferRecovery.MaxFullLaunchAttempts then
			return "RetryLimitReached", "LaunchAttemptLimitReached"
		end
		return "NotLaunched", nil
	end
	if record.State == "Launched" then return "Launched", nil end
	return "Pending", nil
end


local function validCompositeId(value: any, maximum: number?): boolean
	return typeof(value) == "string" and #value > 0 and #value <= (maximum or 96)
		and string.match(value, "^[%w_%-]+$") ~= nil
end

local function sameCompositeGroups(a: any, b: any): boolean
	if typeof(a) ~= "table" or typeof(b) ~= "table" or #a ~= #b then return false end
	for index, group in ipairs(a) do
		local other = b[index]
		if other == nil then return false end
		for _, key in ipairs({
			"GroupId", "GroupKind", "GroupGeneration", "RoleEligibility", "LobbyId",
			"ExpectedLobbyRevision", "LockedLobbyRevision", "ExpectedGroupRevision",
			"LockedGroupRevision", "StartToken", "SourcePlaceId", "SourceJobId",
		}) do
			if group[key] ~= other[key] then return false end
		end
		if typeof(group.Members) ~= "table" or typeof(other.Members) ~= "table"
			or #group.Members ~= #other.Members then return false end
		for memberIndex, member in ipairs(group.Members) do
			local otherMember = other.Members[memberIndex]
			if otherMember == nil or member.UserId ~= otherMember.UserId
				or member.JoinOrder ~= otherMember.JoinOrder or member.JoinedAt ~= otherMember.JoinedAt then
				return false
			end
		end
	end
	return true
end

local function compositePrepared(record: any): any
	return {
		MatchId = record.MatchId,
		TransferId = record.TransferId,
		PlaceId = record.PlaceId,
		ReservedServerId = record.ReservedServerId,
		MapId = record.MapId,
		RosterUserIds = copyArray(record.RosterUserIds),
		Roster = table.clone(record.Roster),
		RecordRevision = record.RecordRevision,
	}
end

function MatchBackend:PrepareCompositeMatch(matchId: string, request: any)
	if not self:_isAvailable() then return false, nil, "BackendUnavailable" end
	if not validCompositeId(matchId) or typeof(request) ~= "table"
		or not validCompositeId(request.ReservationId) or not validCompositeId(request.MapId, 64)
		or typeof(request.Groups) ~= "table" then
		return false, nil, "InvalidCompositeRequest"
	end
	if not MapCatalog.IsKnown(request.MapId) then return false, nil, "InvalidMapId" end
	if not MapCatalog.IsRuntimeReady(request.MapId) then return false, nil, "MapNotRuntimeReady" end
	if not validCompositeId(request.MatchConfigVersion) or request.MatchConfigVersion ~= self._config.MatchConfigVersion then return false, nil, "InvalidMatchConfigVersion" end
	local groups, roster, seenGroups, seenUsers = {}, {}, {}, {}
	local total, hasControllerCandidate = 0, false
	for _, source in ipairs(request.Groups) do
		if typeof(source) ~= "table" or not validCompositeId(source.GroupId)
			or not validCompositeId(source.LobbyId, 48)
			or not validCompositeId(source.StartToken)
			or not validCompositeId(source.SourceJobId)
			or source.SourcePlaceId ~= self._config.LobbyPlaceId
			or not isInteger(source.GroupGeneration) or source.GroupGeneration < 1
			or not isInteger(source.ExpectedLobbyRevision) or not isInteger(source.LockedLobbyRevision)
			or not isInteger(source.ExpectedGroupRevision) or not isInteger(source.LockedGroupRevision)
			or source.LockedLobbyRevision < source.ExpectedLobbyRevision
			or source.LockedGroupRevision <= source.ExpectedGroupRevision
			or typeof(source.Members) ~= "table"
			or (source.GroupKind ~= "Party" and source.GroupKind ~= "Solo")
			or (source.RoleEligibility ~= "SurvivorOnly" and source.RoleEligibility ~= "ControllerOrSurvivor")
			or seenGroups[source.GroupId] then
			return false, nil, "InvalidSourceGroup"
		end
		seenGroups[source.GroupId] = true
		local members = {}
		for _, member in ipairs(source.Members) do
			if typeof(member) ~= "table" or not isInteger(member.UserId) or member.UserId <= 0
				or not isInteger(member.JoinOrder) or member.JoinOrder < 1
				or not isInteger(member.JoinedAt) or member.JoinedAt <= 0
				or seenUsers[member.UserId] then
				return false, nil, "InvalidGroupMembers"
			end
			seenUsers[member.UserId] = true
			table.insert(members, { UserId = member.UserId, JoinOrder = member.JoinOrder, JoinedAt = member.JoinedAt })
			table.insert(roster, {
				UserId = member.UserId, GroupId = source.GroupId, GroupKind = source.GroupKind,
					GroupGeneration = source.GroupGeneration, GroupRevision = source.LockedGroupRevision,
				RoleEligibility = source.RoleEligibility,
				JoinOrder = member.JoinOrder, JoinedAt = member.JoinedAt,
			})
			total += 1
		end
		if source.GroupKind == "Party" then
			if #members < 2 or #members > 3 or source.RoleEligibility ~= "SurvivorOnly" then
				return false, nil, "InvalidPartySize"
			end
		else
			if #members ~= 1 or source.RoleEligibility ~= "ControllerOrSurvivor" then
				return false, nil, "InvalidSoloGroup"
			end
			hasControllerCandidate = true
		end
		table.sort(members, function(a, b)
			if a.JoinOrder == b.JoinOrder then return a.UserId < b.UserId end
			return a.JoinOrder < b.JoinOrder
		end)
		table.insert(groups, {
			GroupId = source.GroupId, GroupKind = source.GroupKind,
			GroupGeneration = source.GroupGeneration, RoleEligibility = source.RoleEligibility,
			LobbyId = source.LobbyId, ExpectedLobbyRevision = source.ExpectedLobbyRevision,
			LockedLobbyRevision = source.LockedLobbyRevision,
			ExpectedGroupRevision = source.ExpectedGroupRevision, LockedGroupRevision = source.LockedGroupRevision,
			StartToken = source.StartToken, SourcePlaceId = source.SourcePlaceId,
			SourceJobId = source.SourceJobId, Members = members,
		})
	end
	if total < self._config.MinimumPlayers or total > self._config.MaximumPlayers then
		return false, nil, "InvalidRoster"
	end
	if not hasControllerCandidate then return false, nil, "InvalidGroups" end
	table.sort(groups, function(a, b) return a.GroupId < b.GroupId end)
	table.sort(roster, function(a, b)
		if a.JoinOrder == b.JoinOrder then return a.UserId < b.UserId end
		return a.JoinOrder < b.JoinOrder
	end)
	local fingerprintParts = { request.ReservationId, request.MapId }
	for _, group in ipairs(groups) do
		table.insert(fingerprintParts, table.concat({
			group.GroupId, group.GroupKind, tostring(group.GroupGeneration), group.RoleEligibility,
			group.LobbyId, tostring(group.ExpectedLobbyRevision), tostring(group.LockedLobbyRevision),
			 tostring(group.ExpectedGroupRevision), tostring(group.LockedGroupRevision),
			group.StartToken, tostring(group.SourcePlaceId), group.SourceJobId,
		}, ":"))
		for _, member in ipairs(group.Members) do
			table.insert(fingerprintParts, table.concat({ tostring(member.UserId), tostring(member.JoinOrder), tostring(member.JoinedAt) }, ":"))
		end
	end
	local fingerprint = table.concat(fingerprintParts, "|")
	local proposed = {
		SchemaVersion = 2, MatchId = matchId, ReservationId = request.ReservationId,
		TransferId = self._http:GenerateGUID(false), PlaceId = self._config.MatchPlaceId,
		ReservedServerId = self._http:GenerateGUID(false), MapId = request.MapId,
		MapVersion = MapCatalog.GetDefinition(request.MapId).MapVersion,
		VersionBundle = MapCatalog.GetVersionBundle(request.MapId),
		MatchConfigVersion = request.MatchConfigVersion,
		RosterUserIds = {}, Roster = roster, Groups = groups, GroupTransfers = {},
		Arrivals = {}, State = "Prepared", RecordRevision = 1,
		Fingerprint = fingerprint, CreatedAt = self:_now(), UpdatedAt = self:_now(),
	}
	for _, member in ipairs(roster) do table.insert(proposed.RosterUserIds, member.UserId) end
	for _, group in ipairs(groups) do
		proposed.GroupTransfers[group.GroupId] = {
			GroupId = group.GroupId, State = "Prepared", PlayerAttempts = {},
		}
	end
	local stored, writeReason = self._repository:UpdateComposite(matchId, function(previous)
		if previous ~= nil then return previous end
		return proposed
	end)
	if stored == nil then return false, nil, writeReason or "Pending" end
	if stored.MatchId ~= matchId or stored.ReservationId ~= request.ReservationId
		or stored.Fingerprint ~= fingerprint then
		return false, nil, "AllocationPayloadConflict"
	end
	local result = compositePrepared(stored)
	if result == nil then return false, nil, "Pending" end
	return true, result, nil
end

function MatchBackend:LaunchCompositeGroup(matchId: string, dispatch: any)
	if not self:_isAvailable() then return false, "BackendUnavailable" end
	if not validCompositeId(matchId) or typeof(dispatch) ~= "table"
		or not validCompositeId(dispatch.GroupId) or not validCompositeId(dispatch.StartToken)
		or not validCompositeId(dispatch.SourceJobId) then return false, "InvalidCompositeDispatch" end
	local record, readReason = self._repository:ReadComposite(matchId)
	if record == nil then return false, readReason or "Pending" end
	if record.MatchId ~= matchId or record.State == "Rejected" then return false, "CompositeMatchInvalid" end
	local sourceGroup, transfer = nil, record.GroupTransfers and record.GroupTransfers[dispatch.GroupId]
	for _, group in ipairs(record.Groups or {}) do
		if group.GroupId == dispatch.GroupId then sourceGroup = group break end
	end
	if sourceGroup == nil or transfer == nil or sourceGroup.LobbyId ~= dispatch.LobbyId
		or sourceGroup.StartToken ~= dispatch.StartToken
		or sourceGroup.SourceJobId ~= dispatch.SourceJobId
		or sourceGroup.SourcePlaceId ~= dispatch.SourcePlaceId
		or sourceGroup.LockedLobbyRevision ~= dispatch.LockedLobbyRevision
		or sourceGroup.LockedGroupRevision ~= dispatch.LockedGroupRevision
		or sourceGroup.GroupGeneration ~= dispatch.GroupGeneration
		or sourceGroup.GroupKind ~= dispatch.GroupKind
		or sourceGroup.RoleEligibility ~= dispatch.RoleEligibility
		or typeof(dispatch.Members) ~= "table" or #dispatch.Members ~= #sourceGroup.Members then
		return false, "CompositeGroupMismatch"
	end
	for index, member in ipairs(sourceGroup.Members) do
		local dispatched = dispatch.Members[index]
		if dispatched == nil or dispatched.UserId ~= member.UserId
			or dispatched.JoinOrder ~= member.JoinOrder or dispatched.JoinedAt ~= member.JoinedAt then
			return false, "CompositeMemberMismatch"
		end
	end
	local players = {}
	for _, member in ipairs(sourceGroup.Members) do
		local player = self._players:GetPlayerByUserId(member.UserId)
		if player == nil or player.Parent ~= self._players then return false, "SourcePlayerUnavailable" end
		table.insert(players, player)
	end
	local operationKey = matchId .. ":" .. dispatch.GroupId
	if self._inFlight[operationKey] then return false, "Pending" end
	self._inFlight[operationKey] = true
	local launchAttemptId = self._http:GenerateGUID(false)
	local attemptIds = {}
	for _, member in ipairs(sourceGroup.Members) do
		attemptIds[tostring(member.UserId)] = self._http:GenerateGUID(false)
	end
	local claimed, alreadyLaunched, saved = false, false, nil
	local updated, updateReason = self._repository:UpdateComposite(matchId, function(previous)
		if previous == nil or previous.Fingerprint ~= record.Fingerprint then return previous end
		local current = previous.GroupTransfers and previous.GroupTransfers[dispatch.GroupId]
		if current == nil then return previous end
		if current.State == "Launched" then alreadyLaunched = true; saved = previous; return previous end
		if current.State == "LaunchClaimed" or current.State == "LaunchUnknown" or current.State == "PartiallyArrived" then
			saved = previous
			return previous
		end
		if current.State ~= "Prepared" then return previous end
		local nextRecord = table.clone(previous)
		nextRecord.GroupTransfers = table.clone(previous.GroupTransfers)
		local nextTransfer = table.clone(current)
		nextTransfer.State = "LaunchClaimed"
		nextTransfer.LaunchAttemptId = launchAttemptId
		nextTransfer.PlayerAttempts = {}
		for userId, attemptId in pairs(attemptIds) do
			nextTransfer.PlayerAttempts[userId] = { PlayerTransferAttemptId = attemptId, State = "TeleportRequested" }
		end
		nextRecord.GroupTransfers[dispatch.GroupId] = nextTransfer
		nextRecord.State = "LaunchClaimed"
		nextRecord.RecordRevision += 1
		nextRecord.UpdatedAt = self:_now()
		claimed, saved = true, nextRecord
		return nextRecord
	end)
	if updated == nil then
		self._inFlight[operationKey] = nil
		return false, updateReason or "Pending"
	end
	if alreadyLaunched then
		self._inFlight[operationKey] = nil
		return true, record.TransferId
	end
	if not claimed then
		self._inFlight[operationKey] = nil
		return false, "Pending"
	end
	local options = Instance.new("TeleportOptions")
	options.ReservedServerId = record.ReservedServerId
	options:SetTeleportData({
		MatchId = matchId, TransferId = record.TransferId, GroupId = dispatch.GroupId,
		LaunchAttemptId = launchAttemptId, PlayerTransferAttemptIds = attemptIds,
	})
	local teleportOk = pcall(function()
		self._teleport:TeleportAsync(record.PlaceId, players, options)
	end)
	local finalRecord = self._repository:UpdateComposite(matchId, function(previous)
		if previous == nil then return previous end
		local current = previous.GroupTransfers and previous.GroupTransfers[dispatch.GroupId]
		if current == nil or current.LaunchAttemptId ~= launchAttemptId then return previous end
		local nextRecord = table.clone(previous)
		nextRecord.GroupTransfers = table.clone(previous.GroupTransfers)
		local nextTransfer = table.clone(current)
		if teleportOk then
			nextTransfer.State = if next(previous.Arrivals or {}) ~= nil then "PartiallyArrived" else "Launched"
		else
			-- The engine call may have reached Roblox even when the caller sees an
			-- exception. Preserve uncertainty; never relaunch the group blindly.
			nextTransfer.State = "LaunchUnknown"
		end
		nextRecord.GroupTransfers[dispatch.GroupId] = nextTransfer
		local allArrived = true
		for _, userId in ipairs(previous.RosterUserIds) do
			if nextRecord.Arrivals[tostring(userId)] == nil then allArrived = false break end
		end
		nextRecord.State = if allArrived then "Completed"
			elseif next(previous.Arrivals or {}) ~= nil then "PartiallyArrived"
			elseif teleportOk then "Launched" else "LaunchUnknown"
		nextRecord.RecordRevision += 1
		nextRecord.UpdatedAt = self:_now()
		return nextRecord
	end)
	self._inFlight[operationKey] = nil
	if finalRecord == nil then return false, "Pending" end
	if not teleportOk then return false, "Pending" end
	return true, record.TransferId
end

function MatchBackend:_recordCompositeTeleportFailure(player: any, teleportData: any)
	if not self:_isAvailable() or typeof(teleportData) ~= "table" then return end
	local matchId, transferId, groupId = teleportData.MatchId, teleportData.TransferId, teleportData.GroupId
	local launchAttemptId = teleportData.LaunchAttemptId
	local attempts = teleportData.PlayerTransferAttemptIds
	if not validCompositeId(matchId) or not validCompositeId(transferId)
		or not validCompositeId(groupId) or not validCompositeId(launchAttemptId)
		or typeof(attempts) ~= "table" then return end
	local playerAttemptId = attempts[tostring(player.UserId)]
	if not validCompositeId(playerAttemptId) then return end
	local updated = self._repository:UpdateComposite(matchId, function(previous)
		if previous == nil or previous.TransferId ~= transferId then return previous end
		local current = previous.GroupTransfers and previous.GroupTransfers[groupId]
		if current == nil or current.LaunchAttemptId ~= launchAttemptId then return previous end
		local existing = current.PlayerAttempts and current.PlayerAttempts[tostring(player.UserId)]
		if existing == nil or existing.PlayerTransferAttemptId ~= playerAttemptId
			or (previous.Arrivals and previous.Arrivals[tostring(player.UserId)] ~= nil) then return previous end
			local nextRecord = table.clone(previous)
			nextRecord.GroupTransfers = table.clone(previous.GroupTransfers)
			local nextTransfer = table.clone(current)
			nextTransfer.PlayerAttempts = table.clone(current.PlayerAttempts)
			local nextAttempt = table.clone(existing)
			nextAttempt.State = "InitFailed"
			nextAttempt.FailedAt = self:_now()
			nextTransfer.PlayerAttempts[tostring(player.UserId)] = nextAttempt
			nextRecord.GroupTransfers[groupId] = nextTransfer
			nextRecord.RecordRevision += 1
			nextRecord.UpdatedAt = self:_now()
			return nextRecord
	end)
	if updated == nil then self:_log("CompositeTeleportFailurePending", { MatchId = matchId, UserId = player.UserId }) end
end

function MatchBackend:RecordCompositeArrival(matchId: string, transferId: string, groupId: string,
	player: any, privateServerId: string, teleportData: any)
	if not self:_isAvailable() then return false, "BackendUnavailable" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players
		or not validCompositeId(matchId) or not validCompositeId(transferId) or not validCompositeId(groupId)
		or typeof(privateServerId) ~= "string" or privateServerId == ""
		or typeof(teleportData) ~= "table"
		or teleportData.MatchId ~= matchId or teleportData.TransferId ~= transferId
		or teleportData.GroupId ~= groupId or game.PlaceId ~= self._config.MatchPlaceId then
		return false, "InvalidCompositeArrival"
	end
	local playerAttemptId = teleportData.PlayerTransferAttemptIds
		and teleportData.PlayerTransferAttemptIds[tostring(player.UserId)]
	if not validCompositeId(playerAttemptId) then return false, "InvalidPlayerTransferAttempt" end
	local arrived = false
	local updated, reason = self._repository:UpdateComposite(matchId, function(previous)
		if previous == nil or previous.TransferId ~= transferId
			or previous.ReservedServerId ~= privateServerId then return previous end
		local group = nil
		for _, candidate in ipairs(previous.Groups or {}) do
			if candidate.GroupId == groupId then group = candidate break end
		end
		if group == nil then return previous end
		local memberAllowed = false
		for _, member in ipairs(group.Members or {}) do if member.UserId == player.UserId then memberAllowed = true break end end
		if not memberAllowed then return previous end
		local transfer = previous.GroupTransfers and previous.GroupTransfers[groupId]
		local attempt = transfer and transfer.PlayerAttempts and transfer.PlayerAttempts[tostring(player.UserId)]
		if transfer == nil or attempt == nil or attempt.PlayerTransferAttemptId ~= playerAttemptId
			or transfer.LaunchAttemptId ~= teleportData.LaunchAttemptId then return previous end
		local existing = previous.Arrivals and previous.Arrivals[tostring(player.UserId)]
		if existing ~= nil then
			arrived = existing.PlayerTransferAttemptId == playerAttemptId
			return previous
		end
		local nextRecord = table.clone(previous)
		nextRecord.Arrivals = copyMap(previous.Arrivals)
		nextRecord.Arrivals[tostring(player.UserId)] = {
			UserId = player.UserId, GroupId = groupId, TransferId = transferId,
			PlayerTransferAttemptId = playerAttemptId, ArrivedAt = self:_now(),
			DestinationPlaceId = game.PlaceId, ReservedServerId = privateServerId,
		}
		nextRecord.GroupTransfers = table.clone(previous.GroupTransfers)
		local nextTransfer = table.clone(transfer)
		nextTransfer.State = "Launched"
		nextTransfer.PlayerAttempts = table.clone(transfer.PlayerAttempts)
		local nextAttempt = table.clone(attempt)
		nextAttempt.State = "ArrivalVerified"
		nextAttempt.ArrivedAt = self:_now()
		nextTransfer.PlayerAttempts[tostring(player.UserId)] = nextAttempt
		nextRecord.GroupTransfers[groupId] = nextTransfer
		local allArrived = true
		for _, userId in ipairs(previous.RosterUserIds) do
			if nextRecord.Arrivals[tostring(userId)] == nil then allArrived = false break end
		end
		nextRecord.State = if allArrived then "Completed" else "PartiallyArrived"
		nextRecord.RecordRevision += 1
		nextRecord.UpdatedAt = self:_now()
		arrived = true
		return nextRecord
	end)
	if updated == nil then return false, reason or "Pending" end
	if not arrived then return false, "ArrivalRejected" end
	local rosterEntry = nil
	for _, entry in ipairs(updated.Roster or {}) do if entry.UserId == player.UserId then rosterEntry = entry break end end
	if rosterEntry == nil then return false, "ArrivalRejected" end
	return true, {
		Status = if updated.State == "Completed" then "Completed" else "Arrived",
		JoinedAt = rosterEntry.JoinedAt, JoinOrder = rosterEntry.JoinOrder,
		GroupId = groupId, RecordRevision = updated.RecordRevision,
	}
end

function MatchBackend:GetCompositeMatchRecord(matchId: string, privateServerId: string)
	if not self:_isAvailable() then return nil, "BackendUnavailable" end
	if not validCompositeId(matchId) or typeof(privateServerId) ~= "string" then
		return nil, "InvalidMatchIdentity"
	end
	local record, reason = self._repository:ReadComposite(matchId)
	if record == nil then return nil, reason or "MatchNotFound" end
	if record.MatchId ~= matchId or record.ReservedServerId ~= privateServerId then
		return nil, "MatchIdentityMismatch"
	end
	return {
		MatchId = record.MatchId, TransferId = record.TransferId, MapId = record.MapId,
		MapVersion = record.MapVersion, VersionBundle = table.clone(record.VersionBundle or {}),
		MatchConfigVersion = record.MatchConfigVersion,
		PlaceId = record.PlaceId, ReservedServerId = record.ReservedServerId,
		RosterUserIds = copyArray(record.RosterUserIds), Roster = table.clone(record.Roster),
		Groups = table.clone(record.Groups), Arrivals = copyMap(record.Arrivals),
		State = record.State, RecordRevision = record.RecordRevision,
	}, nil
end

function MatchBackend:MarkCompositeAdmissionFailed(matchId: string, privateServerId: string, reasonCode: string)
	if not self:_isAvailable() then return false, "BackendUnavailable" end
	if not validCompositeId(matchId) or typeof(privateServerId) ~= "string"
		or privateServerId == "" or typeof(reasonCode) ~= "string" or reasonCode == "" then
		return false, "InvalidAdmissionFailure"
	end
	local updated, reason = self._repository:UpdateComposite(matchId, function(previous)
		if previous == nil or previous.MatchId ~= matchId
			or previous.ReservedServerId ~= privateServerId then return previous end
		if previous.State == "AdmissionFailed" then return previous end
		if previous.State ~= "Completed" then return previous end
		local nextRecord = table.clone(previous)
		nextRecord.State = "AdmissionFailed"
		nextRecord.AdmissionFailureCode = reasonCode
		nextRecord.AdmissionFailedAt = self:_now()
		nextRecord.RecordRevision += 1
		nextRecord.UpdatedAt = self:_now()
		return nextRecord
	end)
	if updated == nil then return false, reason or "Pending" end
	return updated.State == "AdmissionFailed", if updated.State == "AdmissionFailed" then nil else "AdmissionStateMismatch"
end

function MatchBackend:ReconcileCompositeTransfer(matchId: string)
	if not self:_isAvailable() then return "Pending", nil, "BackendUnavailable" end
	local record, reason = self._repository:ReadComposite(matchId)
	if record == nil then return "Pending", nil, reason or "RecordUnavailable" end
	if record.MatchId ~= matchId or record.SchemaVersion ~= 2 then return "Invalid", nil, "CompositeRecordInvalid" end
	if record.State == "AdmissionFailed" then
		return "AdmissionFailed", { MatchId = matchId, State = record.State, RecordRevision = record.RecordRevision }, record.AdmissionFailureCode
	end
	local arrived = 0
	for _, userId in ipairs(record.RosterUserIds or {}) do
		if record.Arrivals and record.Arrivals[tostring(userId)] ~= nil then arrived += 1 end
	end
	local total = #(record.RosterUserIds or {})
	local summary = { MatchId = matchId, Arrived = arrived, Total = total, State = record.State, RecordRevision = record.RecordRevision }
	if total > 0 and arrived == total then return "Completed", summary, nil end
	if arrived > 0 then return "PartiallyArrived", summary, nil end
	for _, transfer in pairs(record.GroupTransfers or {}) do
		if transfer.State == "LaunchUnknown" or transfer.State == "LaunchClaimed" then
			return "Pending", summary, transfer.State
		end
	end
	for _, transfer in pairs(record.GroupTransfers or {}) do
		if transfer.State == "Launched" then return "Launched", summary, nil end
	end
	return "NotLaunched", summary, nil
end

function MatchBackend:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	if self._teleportConnection then
		self._teleportConnection:Disconnect()
		self._teleportConnection = nil
	end
	-- Durable transfer records are intentionally preserved for recovery.
	return true
end

return MatchBackend
