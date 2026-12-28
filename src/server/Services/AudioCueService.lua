--!strict
-- Ruin Season | Server-authorized semantic audio cue relay.
-- This service intentionally sends no world positions, target IDs, exact distances,
-- or hidden-player data. Callers choose each authorized recipient explicitly.

local AudioCueCatalog = require(game:GetService("ReplicatedStorage"):WaitForChild("RuinSeasonShared"):WaitForChild("Audio"):WaitForChild("AudioCueCatalog"))

local AudioCueService = {}
AudioCueService.__index = AudioCueService

local VALID_INTENSITY = table.freeze({ Calm = true, Tension = true, Chase = true, Critical = true })
local VALID_THREAT_BAND = table.freeze({ Distant = true, Nearby = true, Immediate = true })
local MAX_EVENT_ID_LENGTH = 96
local EVENT_RETENTION_SECONDS = 12
local PLAYER_CUE_COOLDOWN_SECONDS = 0.18

local function validString(value: any, maximum: number): boolean
	return typeof(value) == "string" and #value > 0 and #value <= maximum
end
local function finite(value: any): boolean
	return typeof(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local MAP_PREFIXES = table.freeze({
	HollowForest = { "Map.HollowForest.", "Threat.Warden." },
	RookeryFairgrounds = { "Map.RookeryFairgrounds.", "Threat.Bellman." },
	AshglassFoundry = { "Map.AshglassFoundry.", "Threat.Breaker." },
	ForgottenValley = { "Map.ForgottenValley.", "Disaster.Tempest." },
	CinderlineRidge = { "Map.CinderlineRidge.", "Disaster.Wildfire." },
})

function AudioCueService.ValidateCueRequest(mapId: any, cueId: any, options: any?): (boolean, string?, {[string]: any}?, string?, string?)
	if MAP_PREFIXES[mapId] == nil then return false, "InvalidMapId", nil, nil, nil end
	if not validString(cueId, 128) then return false, "InvalidCueId", nil, nil, nil end
	local definition = AudioCueCatalog.Get(cueId)
	if definition == nil then return false, "UnknownCue", nil, nil, nil end
	local mapSpecific = string.sub(cueId, 1, 4) == "Map." or string.sub(cueId, 1, 7) == "Threat." or string.sub(cueId, 1, 9) == "Disaster."
	if mapSpecific then
		local allowed = false
		for _, prefix in ipairs(MAP_PREFIXES[mapId]) do
			if string.sub(cueId, 1, #prefix) == prefix then allowed = true; break end
		end
		if not allowed and cueId ~= "Disaster.Hazard.Expired" and cueId ~= "Disaster.Infrastructure.Restored" then
			return false, "CueMapMismatch", nil, nil, nil
		end
	end
	if typeof(options) ~= "table" and options ~= nil then return false, "InvalidOptions", nil, nil, nil end
	local settings = options or {}
	if settings.Position ~= nil or settings.Distance ~= nil or settings.TargetUserId ~= nil
		or settings.SourceUserId ~= nil or settings.WorldPosition ~= nil or settings.Bearing ~= nil then
		return false, "PrivateSpatialDataForbidden", nil, nil, nil
	end
	for key in pairs(settings) do
		if key ~= "Intensity" and key ~= "ThreatBand" then return false, "UnsupportedOption", nil, nil, nil end
	end
	local intensity = settings.Intensity or "Calm"
	if not VALID_INTENSITY[intensity] then return false, "InvalidIntensity", nil, nil, nil end
	local threatBand = settings.ThreatBand
	if threatBand ~= nil and (definition.AllowsThreatBand ~= true or not VALID_THREAT_BAND[threatBand]) then
		return false, "InvalidThreatBand", nil, nil, nil
	end
	return true, nil, definition, intensity, threatBand
end

function AudioCueService.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.ReplicatedStorage ~= nil, "ReplicatedStorageRequired")
	assert(validString(dependencies.MatchId, 128), "MatchIdRequired")
	assert(validString(dependencies.MapId, 64), "MapIdRequired")
	assert(MAP_PREFIXES[dependencies.MapId] ~= nil, "UnsupportedMapId")
	assert(typeof(dependencies.Clock or os.clock) == "function", "InvalidClock")
	local self = setmetatable({}, AudioCueService)
	self._players = dependencies.Players
	self._replicatedStorage = dependencies.ReplicatedStorage
	self._matchId = dependencies.MatchId
	self._mapId = dependencies.MapId
	self._clock = dependencies.Clock or os.clock
	self._folder = nil
	self._remote = nil
	self._ownsFolder = false
	self._ownsRemote = false
	self._seenEvents = {}
	self._lastCueByUser = {}
	self._started = false
	self._destroyed = false
	return self
end

function AudioCueService:Start(): (boolean, string?)
	if self._destroyed then return false, "ServiceDestroyed" end
	if self._started then return false, "AlreadyStarted" end
	local folder = self._replicatedStorage:FindFirstChild("RuinSeasonAudioRemotes")
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = "RuinSeasonAudioRemotes"
		folder.Parent = self._replicatedStorage
		self._ownsFolder = true
	end
	if not folder:IsA("Folder") then return false, "AudioRemoteFolderConflict" end
	local remote = folder:FindFirstChild("SemanticCue")
	if remote == nil then
		remote = Instance.new("RemoteEvent")
		remote.Name = "SemanticCue"
		remote.Parent = folder
		self._ownsRemote = true
	end
	if not remote:IsA("RemoteEvent") then return false, "AudioRemoteConflict" end
	self._folder = folder
	self._remote = remote
	self._started = true
	return true, nil
end

function AudioCueService:_prune(now: number)
	for eventId, timestamp in pairs(self._seenEvents) do
		if now - timestamp > EVENT_RETENTION_SECONDS then self._seenEvents[eventId] = nil end
	end
	for userId, cues in pairs(self._lastCueByUser) do
		for cueId, timestamp in pairs(cues) do
			if now - timestamp > EVENT_RETENTION_SECONDS then cues[cueId] = nil end
		end
		if next(cues) == nil then self._lastCueByUser[userId] = nil end
	end
end

function AudioCueService:PublishToPlayer(player: Player, cueId: string, eventId: string, options: any?): (boolean, string?)
	if self._destroyed or not self._started or self._remote == nil then return false, "ServiceUnavailable" end
	if player == nil or player.Parent ~= self._players then return false, "InvalidRecipient" end
	if not validString(eventId, MAX_EVENT_ID_LENGTH) then return false, "InvalidEventId" end
	local valid, validationReason, definition, intensity, threatBand = AudioCueService.ValidateCueRequest(self._mapId, cueId, options)
	if not valid or definition == nil or intensity == nil then return false, validationReason or "InvalidCueRequest" end

	local now = self._clock()
	if not finite(now) then return false, "InvalidClock" end
	self:_prune(now)
	if self._seenEvents[eventId] ~= nil then return false, "DuplicateEvent" end
	local playerCues = self._lastCueByUser[player.UserId]
	if playerCues == nil then playerCues = {}; self._lastCueByUser[player.UserId] = playerCues end
	local lastCue = playerCues[cueId]
	local cooldown = if finite(definition.CooldownSeconds) then math.max(0, definition.CooldownSeconds) else PLAYER_CUE_COOLDOWN_SECONDS
	if lastCue ~= nil and now - lastCue < cooldown then return false, "CueRateLimited" end

	local payload = {
		Version = 1,
		MatchId = self._matchId,
		MapId = self._mapId,
		EventId = eventId,
		CueId = cueId,
		ServerTime = now,
		Intensity = intensity,
		ThreatBand = threatBand,
	}
	self._seenEvents[eventId] = now
	playerCues[cueId] = now
	self._remote:FireClient(player, payload)
	return true, nil
end

function AudioCueService:PublishToPlayers(players: {Player}, cueId: string, eventId: string, options: any?): (number, {string})
	if typeof(players) ~= "table" then return 0, { "InvalidRecipients" } end
	if not validString(eventId, MAX_EVENT_ID_LENGTH) then return 0, { "InvalidEventId" } end
	if #players > 12 then return 0, { "RecipientLimitExceeded" } end
	local delivered = 0
	local failures = {}
	local seenRecipients = {}
	for index, player in ipairs(players) do
		if player == nil or seenRecipients[player] then
			table.insert(failures, "InvalidOrDuplicateRecipient")
		else
			seenRecipients[player] = true
			local recipientEventId = eventId .. ":" .. tostring(index)
			local ok, reason = self:PublishToPlayer(player, cueId, recipientEventId, options)
			if ok then delivered += 1 else table.insert(failures, tostring(reason)) end
		end
	end
	return delivered, failures
end

function AudioCueService:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	self._started = false
	self._seenEvents = {}
	self._lastCueByUser = {}
	if self._ownsRemote and self._remote ~= nil and self._remote.Parent ~= nil then self._remote:Destroy() end
	if self._ownsFolder and self._folder ~= nil and self._folder.Parent ~= nil and #self._folder:GetChildren() == 0 then self._folder:Destroy() end
	self._remote = nil
	self._folder = nil
	return true
end

return AudioCueService
