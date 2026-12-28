--!strict
-- RUIN SEASON | MatchPlace client transport composition.
-- Owns remote provisioning, safe Match-domain registration and publication
-- lifecycle. Domain payloads remain provider-owned.

local MatchRemoteProvisioner = require(script.Parent:WaitForChild("MatchRemoteProvisioner"))
local MatchSnapshotPublisher = require(script.Parent:WaitForChild("MatchSnapshotPublisher"))
local MatchPhaseSnapshotProvider = require(script.Parent:WaitForChild("MatchPhaseSnapshotProvider"))

local Runtime = {}
Runtime.__index = Runtime

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function positiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value
		and value > 0 and value < math.huge and value % 1 == 0
end

local function playerContext(dependencies: any, player: any)
	if player == nil or player.Parent ~= dependencies.Players
		or player:GetAttribute("AfterlifeMatchAdmission") ~= "Accepted" then
		return nil
	end
	local ok, snapshot = pcall(function()
		return dependencies.MatchService:GetMatchSnapshot()
	end)
	if not ok or typeof(snapshot) ~= "table"
		or not nonEmpty(snapshot.MatchId) or not nonEmpty(snapshot.MapId)
		or not nonEmpty(snapshot.MapVersion) or not nonEmpty(snapshot.Phase)
		or not positiveInteger(snapshot.PhaseRevision)
		or typeof(snapshot.Assignments) ~= "table"
		or typeof(snapshot.Assignments[player.UserId]) ~= "table" then
		return nil
	end
	return {
		MatchId = snapshot.MatchId,
		MapId = snapshot.MapId,
		MapVersion = snapshot.MapVersion,
		MatchConfigVersion = dependencies.MatchConfigVersion,
		Phase = snapshot.Phase,
		PhaseRevision = snapshot.PhaseRevision,
	}
end

function Runtime.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.ReplicatedStorage ~= nil, "ReplicatedStorageRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")
	assert(dependencies.MatchService ~= nil, "MatchServiceRequired")
	assert(dependencies.MatchArrivalService ~= nil, "MatchArrivalServiceRequired")
	assert(nonEmpty(dependencies.MatchConfigVersion), "MatchConfigVersionRequired")
	assert(nonEmpty(dependencies.ProtocolVersion), "ProtocolVersionRequired")
	assert(typeof(dependencies.Clock or os.time) == "function", "InvalidClock")

	local folder, remotes, provisionReason = MatchRemoteProvisioner.GetOrCreate(dependencies.ReplicatedStorage)
	if folder == nil or remotes == nil then
		error("MatchRemoteProvisioningFailed:" .. tostring(provisionReason))
	end

	local resolved = {
		Players = dependencies.Players,
		MatchService = dependencies.MatchService,
		MatchConfigVersion = dependencies.MatchConfigVersion,
	}
	local publisher = MatchSnapshotPublisher.new({
		ProtocolVersion = dependencies.ProtocolVersion,
		MatchSnapshotRemote = remotes.MatchSnapshot,
		MatchNotificationRemote = remotes.MatchNotification,
		GetPlayerMatchContext = function(player)
			return playerContext(resolved, player)
		end,
		HttpService = dependencies.HttpService,
		Clock = dependencies.Clock,
	})
	local provider = MatchPhaseSnapshotProvider.new({ MatchService = dependencies.MatchService })
	local registered, registerReason = publisher:RegisterDomain("Match", provider)
	if not registered then
		provider:Destroy()
		publisher:Destroy()
		error("MatchSnapshotDomainRegistrationFailed:" .. tostring(registerReason))
	end

	return setmetatable({
		_players = dependencies.Players,
		_arrival = dependencies.MatchArrivalService,
		_matchService = dependencies.MatchService,
		_publisher = publisher,
		_provider = provider,
		_connections = {},
		_started = false,
		_destroyed = false,
	}, Runtime)
end

function Runtime:_publishAdmittedPlayers()
	if self._destroyed or not self._started then return end
	for _, player in ipairs(self._players:GetPlayers()) do
		if player.Parent == self._players then
			local published, reason = self._publisher:PublishAll(player)
			if not published and reason ~= "MatchContextUnavailable" then
				warn("RuinedSeason match snapshot publication failed: " .. tostring(reason))
			end
		end
	end
end

function Runtime:Start()
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._started then return false, "AlreadyStarted" end
	local phaseChanged = self._matchService.PhaseChanged
	if phaseChanged == nil or typeof(phaseChanged.Connect) ~= "function" then
		return false, "MatchPhaseSignalRequired"
	end
	local playerAdmitted = self._arrival.PlayerAdmitted
	if playerAdmitted == nil or playerAdmitted.Event == nil
		or typeof(playerAdmitted.Event.Connect) ~= "function" then
		return false, "PlayerAdmittedSignalRequired"
	end

	self._started = true
	table.insert(self._connections, phaseChanged:Connect(function()
		task.defer(function() self:_publishAdmittedPlayers() end)
	end))
	table.insert(self._connections, playerAdmitted.Event:Connect(function(player)
		task.defer(function()
			if self._destroyed or not self._started then return end
			local published, reason = self._publisher:PublishAll(player)
			if not published and reason ~= "MatchContextUnavailable" then
				warn("RuinedSeason admitted-player snapshot publication failed: " .. tostring(reason))
			end
		end)
	end))
	self:_publishAdmittedPlayers()
	return true, nil
end

function Runtime:Destroy()
	if self._destroyed then return true, nil end
	self._destroyed = true
	local failures = {}
	for _, connection in ipairs(self._connections) do
		local ok, reason = pcall(function() connection:Disconnect() end)
		if not ok then table.insert(failures, tostring(reason)) end
	end
	table.clear(self._connections)
	local providerOk, providerReason = pcall(function() return self._provider:Destroy() end)
	if not providerOk or providerReason == false then
		table.insert(failures, "MatchPhaseSnapshotProviderDestroyFailed")
	end
	local publisherOk, publisherReason = pcall(function() return self._publisher:Destroy() end)
	if not publisherOk or publisherReason == false then
		table.insert(failures, "MatchSnapshotPublisherDestroyFailed")
	end
	if #failures > 0 then return false, table.concat(failures, ";") end
	return true, nil
end

return Runtime
