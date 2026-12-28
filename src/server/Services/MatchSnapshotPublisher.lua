--!strict
-- AFTERLIFE | MatchSnapshotPublisher
-- Publishes version-fenced, server-authored match state to admitted clients.
-- Never forwards the internal MatchService snapshot wholesale: role and roster
-- details are projected per recipient to avoid cross-player information leaks.

local Publisher = {}
Publisher.__index = Publisher

local REMOTE_FOLDER_NAME = "RuinedSeasonRemotes"
local PROTOCOL_VERSION = "1"
local REMOTE_NAMES = table.freeze({
	Snapshot = "MatchSnapshot",
	Notification = "MatchNotification",
	StatusResponse = "MatchStatusResponse",
})

local function isNonEmptyString(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function isPositiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value
		and value > 0 and value < math.huge and value % 1 == 0
end

local function ensureFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing ~= nil then
		assert(existing:IsA("Folder"), "MatchRemoteFolderClassMismatch")
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function ensureRemote(folder: Folder, name: string): RemoteEvent
	local existing = folder:FindFirstChild(name)
	if existing ~= nil then
		assert(existing:IsA("RemoteEvent"), "MatchRemoteClassMismatch:" .. name)
		return existing
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = folder
	return remote
end

function Publisher.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.ReplicatedStorage ~= nil, "ReplicatedStorageRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")
	assert(dependencies.MatchService ~= nil, "MatchServiceRequired")
	assert(isNonEmptyString(dependencies.MatchConfigVersion), "MatchConfigVersionRequired")
	local clock = dependencies.Clock or os.time
	assert(typeof(clock) == "function", "ClockRequired")

	return setmetatable({
		_players = dependencies.Players,
		_isPlayer = dependencies.IsPlayer or function(player)
			return typeof(player) == "Instance" and player:IsA("Player") and player.Parent == dependencies.Players
		end,
		_replicatedStorage = dependencies.ReplicatedStorage,
		_http = dependencies.HttpService,
		_matchService = dependencies.MatchService,
		_matchConfigVersion = dependencies.MatchConfigVersion,
		_clock = clock,
		_remoteFolderName = dependencies.RemoteFolderName or REMOTE_FOLDER_NAME,
		_domainRevision = 0,
		_connections = {},
		_started = false,
		_destroyed = false,
		_remotes = nil,
	}, Publisher)
end

function Publisher:_ensureRemotes()
	local folder = ensureFolder(self._replicatedStorage, self._remoteFolderName)
	self._remotes = {
		Snapshot = ensureRemote(folder, REMOTE_NAMES.Snapshot),
		Notification = ensureRemote(folder, REMOTE_NAMES.Notification),
		StatusResponse = ensureRemote(folder, REMOTE_NAMES.StatusResponse),
	}
end

function Publisher:_readSnapshot()
	if self._destroyed then return nil, "ServiceUnavailable" end
	local ok, snapshot, reason = pcall(function()
		return self._matchService:GetMatchSnapshot()
	end)
	if not ok then return nil, "MatchSnapshotUnavailable" end
	if typeof(snapshot) ~= "table" then return nil, reason or "MatchNotInitialized" end
	if not isNonEmptyString(snapshot.MatchId)
		or not isNonEmptyString(snapshot.MapId)
		or not isNonEmptyString(snapshot.MapVersion)
		or not isNonEmptyString(snapshot.Phase)
		or not isPositiveInteger(snapshot.PhaseRevision) then
		return nil, "InvalidAuthoritativeMatchSnapshot"
	end
	return snapshot, nil
end

function Publisher:_nextRevision(): number
	self._domainRevision += 1
	return self._domainRevision
end

-- Only admitted participants may learn this match's identity or state.
-- Missing/malformed roster data fails closed.
function Publisher:_isRecipientAdmitted(snapshot: any, player: any): boolean
	if not self._isPlayer(player) or not isPositiveInteger(player.UserId)
		or typeof(snapshot) ~= "table" or typeof(snapshot.RosterUserIds) ~= "table" then
		return false
	end
	for _, userId in ipairs(snapshot.RosterUserIds) do
		if userId == player.UserId then return true end
	end
	return false
end

function Publisher:_buildEnvelope(player: Player, snapshot: any, domainRevision: number)
	local assignment = if typeof(snapshot.Assignments) == "table"
		then snapshot.Assignments[player.UserId] else nil
	local ownRole = if typeof(assignment) == "table" then assignment.Role else nil
	local payload = {
		PhaseStartedAt = snapshot.PhaseStartedAt,
		PhaseDeadline = snapshot.PhaseDeadline,
		Outcome = snapshot.Outcome,
		ActiveSurvivorCount = snapshot.ActiveSurvivorCount,
		ExtractionReady = snapshot.ExtractionReady == true,
		EscapedCount = snapshot.EscapedCount or 0,
		OwnRole = ownRole,
	}
	return {
		ProtocolVersion = PROTOCOL_VERSION,
		SnapshotType = "MatchPhase",
		MatchId = snapshot.MatchId,
		MapId = snapshot.MapId,
		MapVersion = snapshot.MapVersion,
		MatchConfigVersion = self._matchConfigVersion,
		Phase = snapshot.Phase,
		PhaseRevision = snapshot.PhaseRevision,
		DomainType = "Match",
		DomainRevision = domainRevision,
		ServerTimestamp = self._clock(),
		Payload = payload,
	}
end

function Publisher:PublishAll()
	if self._destroyed or not self._started then return false, "ServiceUnavailable" end
	local snapshot, reason = self:_readSnapshot()
	if snapshot == nil then return false, reason end
	local revision = self:_nextRevision()
	for _, player in ipairs(self._players:GetPlayers()) do
		if player.Parent == self._players and self:_isRecipientAdmitted(snapshot, player) then
			self._remotes.Snapshot:FireClient(player, self:_buildEnvelope(player, snapshot, revision))
		end
	end
	return true, nil
end

function Publisher:PublishPlayer(player: Player)
	if self._destroyed or not self._started then return false, "ServiceUnavailable" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players then
		return false, "InvalidPlayer"
	end
	local snapshot, reason = self:_readSnapshot()
	if snapshot == nil then return false, reason end
	if not self:_isRecipientAdmitted(snapshot, player) then return false, "PlayerNotInMatchRoster" end
	local revision = self:_nextRevision()
	self._remotes.Snapshot:FireClient(player, self:_buildEnvelope(player, snapshot, revision))
	return true, nil
end

function Publisher:_publishPhaseNotification(snapshot: any)
	if self._destroyed or not self._started then return false end
	local revision = self:_nextRevision()
	local eventId = self._http:GenerateGUID(false)
	for _, player in ipairs(self._players:GetPlayers()) do
		if player.Parent == self._players and self:_isRecipientAdmitted(snapshot, player) then
			self._remotes.Notification:FireClient(player, {
				ProtocolVersion = PROTOCOL_VERSION,
				EventId = eventId,
				MatchId = snapshot.MatchId,
				MapId = snapshot.MapId,
				MapVersion = snapshot.MapVersion,
				MatchConfigVersion = self._matchConfigVersion,
				Phase = snapshot.Phase,
				PhaseRevision = snapshot.PhaseRevision,
				DomainType = "Match",
				DomainRevision = revision,
				ServerTimestamp = self._clock(),
				Payload = { EventType = "PhaseChanged" },
			})
		end
	end
	return true
end

function Publisher:Start()
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._started then return false, "AlreadyStarted" end
	local phaseChanged = self._matchService.PhaseChanged
	if phaseChanged == nil or typeof(phaseChanged.Connect) ~= "function" then
		return false, "MatchPhaseSignalRequired"
	end

	local ok, reason = pcall(function() self:_ensureRemotes() end)
	if not ok then return false, tostring(reason) end
	self._started = true

	table.insert(self._connections, phaseChanged:Connect(function(_, eventSnapshot)
		task.defer(function()
			if self._destroyed then return end
			local current, readReason = self:_readSnapshot()
			if current == nil then
				warn("AFTERLIFE MatchSnapshotPublisher phase publish skipped: " .. tostring(readReason))
				return
			end
			local published, publishReason = self:PublishAll()
			if not published then
				warn("AFTERLIFE MatchSnapshotPublisher snapshot publish failed: " .. tostring(publishReason))
				return
			end
			self:_publishPhaseNotification(current or eventSnapshot)
		end)
	end))

	table.insert(self._connections, self._players.PlayerAdded:Connect(function(player)
		task.defer(function()
			if not self._destroyed then self:PublishPlayer(player) end
		end)
	end))

	-- A publisher may be started after a match has already been initialized.
	self:PublishAll()
	return true, nil
end

function Publisher:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	for _, connection in ipairs(self._connections) do connection:Disconnect() end
	table.clear(self._connections)
	self._remotes = nil
	return true
end

return Publisher
