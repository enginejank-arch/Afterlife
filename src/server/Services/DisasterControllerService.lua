--!strict
-- RUINED SEASON | DisasterControllerService
-- Server-authoritative ability requests for Tempest and Wildfire.
-- Clients send only ability/region intent and a bounded request ID. Timing,
-- effect IDs, fingerprints, targets and all world mutations are server-owned.

local DisasterControllerService = {}
DisasterControllerService.__index = DisasterControllerService

local MapCatalog = require(script.Parent:WaitForChild("MapCatalog"))

local VALID_PHASES = table.freeze({
	Preparation = true,
	Active = true,
	Escalation = true,
	FinalObjective = true,
})

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function splitIds(value: any): {string}?
	if typeof(value) ~= "string" or value == "" or #value > 512 then return nil end
	local result, seen = {}, {}
	for token in string.gmatch(value, "[^,]+") do
		local id = string.gsub(token, "^%s*(.-)%s*$", "%1")
		if id == "" or #id > 64 or seen[id] then return nil end
		seen[id] = true
		table.insert(result, id)
	end
	return result
end

local function contains(values: {string}, target: string): boolean
	for _, value in ipairs(values) do
		if value == target then return true end
	end
	return false
end

function DisasterControllerService.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.ReplicatedStorage ~= nil, "ReplicatedStorageRequired")
	assert(dependencies.RoleService ~= nil, "RoleServiceRequired")
	assert(dependencies.MatchService ~= nil, "MatchServiceRequired")
	assert(dependencies.MapHazardService ~= nil, "MapHazardServiceRequired")
	assert(typeof(dependencies.DisasterEffectCatalog) == "table", "DisasterEffectCatalogRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")
	local self = setmetatable({}, DisasterControllerService)
	self._players = dependencies.Players
	self._replicatedStorage = dependencies.ReplicatedStorage
	self._roles = dependencies.RoleService
	self._matches = dependencies.MatchService
	self._hazards = dependencies.MapHazardService
	self._effectCatalog = dependencies.DisasterEffectCatalog
	self._http = dependencies.HttpService
	self._clock = dependencies.Clock or os.time
	self._monotonicClock = dependencies.MonotonicClock or os.clock
	self._matchContexts = {}
	self._requestLedger = {}
	self._cooldowns = {}
	self._connections = {}
	self._destroyed = false
	self._requestEvent = self._replicatedStorage:FindFirstChild("RuinedSeasonDisasterAbilityRequest")
	if self._requestEvent == nil then
		self._requestEvent = Instance.new("RemoteEvent")
		self._requestEvent.Name = "RuinedSeasonDisasterAbilityRequest"
		self._requestEvent.Parent = self._replicatedStorage
	end
	self._resultEvent = self._replicatedStorage:FindFirstChild("RuinedSeasonDisasterAbilityResult")
	self._snapshotFunction = self._replicatedStorage:FindFirstChild("RuinedSeasonDisasterAbilitySnapshot")
	if self._snapshotFunction == nil then
		self._snapshotFunction = Instance.new("RemoteFunction")
		self._snapshotFunction.Name = "RuinedSeasonDisasterAbilitySnapshot"
		self._snapshotFunction.Parent = self._replicatedStorage
	end
	if self._resultEvent == nil then
		self._resultEvent = Instance.new("RemoteEvent")
		self._resultEvent.Name = "RuinedSeasonDisasterAbilityResult"
		self._resultEvent.Parent = self._replicatedStorage
	end
	return self
end

function DisasterControllerService:SetThreatService(service: any)
	if service == nil or typeof(service.RequestAbility) ~= "function"
		or typeof(service.GetThreatSnapshot) ~= "function" then
		return false, "ThreatServiceRequired"
	end
	if next(self._matchContexts) ~= nil then return false, "MatchAlreadyInitialized" end
	self._threatService = service
	return true, nil
end

function DisasterControllerService:Initialize(matchContext: any, mapContext: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if typeof(matchContext) ~= "table" or typeof(mapContext) ~= "table"
		or typeof(matchContext.MatchId) ~= "string" or typeof(matchContext.MapId) ~= "string"
		or typeof(mapContext.MapVersion) ~= "string" then
		return false, nil, "InvalidMatchContext"
	end
	if self._threatService == nil then return false, nil, "ThreatServiceNotInjected" end
	if self._matchContexts[matchContext.MatchId] ~= nil then return false, nil, "AlreadyInitialized" end
	local threatSnapshot = self._threatService:GetThreatSnapshot(matchContext.MatchId)
	if typeof(threatSnapshot) ~= "table"
		or threatSnapshot.MapId ~= matchContext.MapId
		or threatSnapshot.ControllerMode ~= "EnvironmentController" then
		return false, nil, "EnvironmentThreatRuntimeNotReady"
	end
	self._matchContexts[matchContext.MatchId] = {
		MatchId = matchContext.MatchId,
		MapId = matchContext.MapId,
		MapVersion = mapContext.MapVersion,
		ThreatUserId = threatSnapshot.ThreatUserId,
		ThreatRole = threatSnapshot.ThreatRole,
		ControllerMode = threatSnapshot.ControllerMode,
	}
	return true, { MatchId = matchContext.MatchId, ControllerMode = "EnvironmentController" }, nil
end

function DisasterControllerService:_reject(player: Player, requestId: string?, reason: string)
	local result = { Status = "Rejected", RequestId = requestId, Reason = reason }
	self._resultEvent:FireClient(player, result)
	return result
end

function DisasterControllerService:RequestAbility(player: Player, abilityId: string, aimHint: any, requestId: string)
	if self._destroyed then return self:_reject(player, requestId, "ServiceUnavailable") end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players
		or typeof(abilityId) ~= "string" or abilityId == "" or #abilityId > 64
		or typeof(requestId) ~= "string" or requestId == "" or #requestId > 96 then
		return nil, "InvalidRequest"
	end
	local matchId = self._roles:GetPlayerMatchId(player)
	local context = matchId and self._matchContexts[matchId]
	if context == nil then return self:_reject(player, requestId, "NoActiveDisasterMatch") end
	if player.UserId ~= context.ThreatUserId or not self._roles:IsThreat(player) then
		return self:_reject(player, requestId, "ThreatRoleRequired")
	end
	local status, snapshot, reason = self._threatService:RequestAbility(player, abilityId, requestId, aimHint)
	local result = { Status = status, RequestId = requestId, Snapshot = snapshot, Reason = reason }
	self._resultEvent:FireClient(player, result)
	return status, snapshot, reason
end

function DisasterControllerService:GetAbilitySnapshot(player: Player)
	if self._destroyed or self._threatService == nil then return "Unavailable", nil, "ThreatRuntimeUnavailable" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players then
		return "Rejected", nil, "InvalidPlayer"
	end
	local matchId = self._roles:GetPlayerMatchId(player)
	local context = matchId and self._matchContexts[matchId]
	if context == nil or context.ThreatUserId ~= player.UserId or not self._roles:IsThreat(player) then
		return "Rejected", nil, "ThreatControllerRequired"
	end
	local status, snapshot, reason = self._threatService:GetAbilitySnapshot(player)
	if status ~= "Found" or typeof(snapshot) ~= "table" then return status, snapshot, reason end
	local matchStatus, matchSnapshot, matchReason = self._matches:GetThreatControllerSnapshot(player)
	if matchStatus ~= "Found" or typeof(matchSnapshot) ~= "table" then
		return matchStatus, nil, matchReason or "ThreatMatchSnapshotUnavailable"
	end
	local enriched = table.clone(snapshot)
	enriched.Match = matchSnapshot
	return "Found", enriched, nil
end

function DisasterControllerService:GetReadiness(matchId: string)
	if self._destroyed then return false, "ServiceDestroyed" end
	local context = self._matchContexts[matchId]
	if context == nil then return false, "ControllerMatchNotInitialized" end
	if self._threatService == nil then return false, "ThreatServiceNotInjected" end
	local ready, reason = self._threatService:GetReadiness(matchId)
	if ready ~= true then return false, reason or "ThreatRuntimeNotReady" end
	return true, nil
end

function DisasterControllerService:Start()
	if self._destroyed then return false, "ServiceUnavailable" end
	if #self._connections > 0 then return true, "AlreadyStarted" end
	self._snapshotFunction.OnServerInvoke = function(player)
		return self:GetAbilitySnapshot(player)
	end
	table.insert(self._connections, self._requestEvent.OnServerEvent:Connect(function(player, abilityId, aimHint, requestId)
		self:RequestAbility(player, abilityId, aimHint, requestId)
	end))
	return true, nil
end

function DisasterControllerService:DestroyMatch(matchId: string)
	self._matchContexts[matchId] = nil
	local prefix = matchId .. ":"
	for key in pairs(self._requestLedger) do
		if string.sub(key, 1, #prefix) == prefix then self._requestLedger[key] = nil end
	end
	for key in pairs(self._cooldowns) do
		if string.sub(key, 1, #prefix) == prefix then self._cooldowns[key] = nil end
	end
	return true, nil
end

function DisasterControllerService:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	for _, connection in ipairs(self._connections) do connection:Disconnect() end
	table.clear(self._connections)
	self._snapshotFunction.OnServerInvoke = nil
	table.clear(self._matchContexts)
	table.clear(self._requestLedger)
	table.clear(self._cooldowns)
	return true
end

return DisasterControllerService
