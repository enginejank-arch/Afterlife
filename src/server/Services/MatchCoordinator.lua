--!strict
-- AFTERLIFE | MatchCoordinator
-- Owns start preparation and transfer orchestration. Backend state is authoritative
-- for transfer reconciliation; LobbyService remains the only lobby-state owner.

local MatchCoordinator = {}
MatchCoordinator.__index = MatchCoordinator

local function operationKey(lobbyId: string, startToken: string): string
	return lobbyId .. ":" .. startToken
end

function MatchCoordinator.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.LobbyService ~= nil, "LobbyServiceRequired")
	assert(dependencies.Backend ~= nil, "BackendRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")

	local self = setmetatable({}, MatchCoordinator)
	self._lobbies = dependencies.LobbyService
	self._backend = dependencies.Backend
	self._players = dependencies.Players
	self._accepting = {}
	self._inFlight = {}
	self._prepared = {}
	self._destroyed = false
	return self
end

function MatchCoordinator:_isAvailable(): boolean
	return not self._destroyed
end

function MatchCoordinator:AcceptStart(player: any, suppliedSnapshot: any, startToken: string)
	if not self:_isAvailable() then return "Pending", nil, "CoordinatorUnavailable" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return false, nil, "InvalidPlayer"
	end
	if typeof(suppliedSnapshot) ~= "table"
		or typeof(suppliedSnapshot.Id) ~= "string"
		or typeof(suppliedSnapshot.Revision) ~= "number"
		or typeof(startToken) ~= "string" then
		return false, nil, "InvalidStartRequest"
	end
	local lobbyId = suppliedSnapshot.Id
	local key = operationKey(lobbyId, startToken)
	if self._accepting[key] then return "Pending", nil, "StartAlreadyProcessing" end
	self._accepting[key] = true

	local ok, result, prepared, reason = pcall(function()
		local valid, authoritativeSnapshot, validationReason = self._lobbies:ValidateStartToken(
			lobbyId,
			startToken,
			suppliedSnapshot.Revision
		)
		if not valid then return false, nil, validationReason end
		if authoritativeSnapshot.HostUserId ~= player.UserId then
			return false, nil, "NotHost"
		end
		if player.Parent ~= self._players then return false, nil, "InvalidPlayer" end
		local preparedOk, preparedMatch, backendReason = self._backend:PrepareMatch(
			player,
			authoritativeSnapshot,
			startToken
		)
		if preparedOk then return true, preparedMatch, nil end
		if backendReason == "Pending" or backendReason == "BackendUnavailable" then
			return "Pending", nil, backendReason
		end
		return false, nil, backendReason
	end)

	self._accepting[key] = nil
	if not ok then return "Pending", nil, "StartPreparationUncertain" end
	if result == true then
		self._prepared[key] = prepared
		return true, prepared, nil
	end
	return result, nil, reason
end

function MatchCoordinator:ReconcileStart(lobbyId: string, startToken: string)
	if not self:_isAvailable() then return "Pending", nil, "CoordinatorUnavailable" end
	local status, prepared, reason = self._backend:ReconcileStart(lobbyId, startToken)
	if status == "Accepted" and prepared ~= nil then
		self._prepared[operationKey(lobbyId, startToken)] = prepared
	end
	if status ~= "Accepted" and status ~= "Rejected" and status ~= "Pending" then
		return "Pending", nil, "UnknownBackendStartStatus"
	end
	return status, prepared, reason
end

function MatchCoordinator:_completeLobby(lobbyId: string, startToken: string)
	local completed, _, reason = self._lobbies:CompleteTransfer(lobbyId, startToken, true)
	if completed then return true, nil end
	-- A lobby record can be absent after its Waiting Room server has restarted.
	-- Durable backend completion remains authoritative; absence must not trigger
	-- another launch or fabricate a new lobby record.
	if reason == "LobbyNotFound" then return true, nil end
	return false, reason or "LobbyCompletionPending"
end

function MatchCoordinator:BeginTransfer(lobbyId: string, startToken: string, preparedMatch: any, snapshot: any)
	if not self:_isAvailable() then return false, "CoordinatorUnavailable" end
	if typeof(lobbyId) ~= "string" or typeof(startToken) ~= "string"
		or typeof(preparedMatch) ~= "table" or typeof(snapshot) ~= "table"
		or snapshot.Id ~= lobbyId then
		return false, "InvalidTransferRequest"
	end
	local key = operationKey(lobbyId, startToken)
	if self._inFlight[key] then return false, "Pending" end
	self._inFlight[key] = true

	local ok, success, outcome = pcall(function()
		local marked, authoritativeSnapshot, markReason = self._lobbies:MarkTransferring(lobbyId, startToken)
		if not marked then
			local existingStatus = self._backend:ReconcileTransfer(lobbyId, startToken)
			if existingStatus == "Completed" then
				local completed, completeReason = self:_completeLobby(lobbyId, startToken)
				return completed, if completed then "Completed" else completeReason
			end
			return false, markReason or "TransferNotAuthorized"
		end

		local status, reconcileReason = self._backend:ReconcileTransfer(lobbyId, startToken)
		if status == "Completed" then
			local completed, completeReason = self:_completeLobby(lobbyId, startToken)
			return completed, if completed then "Completed" else completeReason
		end
		if status == "Launched" or status == "Pending" then
			return true, status
		end
		if status ~= "NotLaunched" then
			return false, reconcileReason or "Pending"
		end

		local launched, launchStatus = self._backend:LaunchTransfer(
			lobbyId,
			startToken,
			preparedMatch,
			authoritativeSnapshot
		)
		if launched and launchStatus == "Completed" then
			local completed, completeReason = self:_completeLobby(lobbyId, startToken)
			return completed, if completed then "Completed" else completeReason
		end
		if launched then return true, launchStatus or "Launched" end
		return false, launchStatus or "Pending"
	end)

	self._inFlight[key] = nil
	if not ok then return false, "Pending" end
	return success, outcome
end

function MatchCoordinator:RecoverTransfer(lobbyId: string, startToken: string, snapshot: any)
	if not self:_isAvailable() then return false, "CoordinatorUnavailable" end
	local status, prepared, reason = self:ReconcileStart(lobbyId, startToken)
	if status ~= "Accepted" or prepared == nil then
		return false, reason or status
	end
	return self:BeginTransfer(lobbyId, startToken, prepared, snapshot)
end

function MatchCoordinator:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	-- Pending backend records and active guards are not rewritten or marked complete.
	table.clear(self._prepared)
	return true
end

return MatchCoordinator
