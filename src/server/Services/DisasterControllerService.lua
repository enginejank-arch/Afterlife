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
	self._requestEvent = self._replicatedStorage:FindFirstChild("AfterlifeDisasterAbilityRequest")
	if self._requestEvent == nil then
		self._requestEvent = Instance.new("RemoteEvent")
		self._requestEvent.Name = "AfterlifeDisasterAbilityRequest"
		self._requestEvent.Parent = self._replicatedStorage
	end
	self._resultEvent = self._replicatedStorage:FindFirstChild("AfterlifeDisasterAbilityResult")
	if self._resultEvent == nil then
		self._resultEvent = Instance.new("RemoteEvent")
		self._resultEvent.Name = "AfterlifeDisasterAbilityResult"
		self._resultEvent.Parent = self._replicatedStorage
	end
	local catalogFunction = self._replicatedStorage:FindFirstChild("AfterlifeDisasterCatalogRequest")
	if catalogFunction == nil then
		catalogFunction = Instance.new("RemoteFunction")
		catalogFunction.Name = "AfterlifeDisasterCatalogRequest"
		catalogFunction.Parent = self._replicatedStorage
	end
	assert(catalogFunction:IsA("RemoteFunction"), "AfterlifeDisasterCatalogRequestTypeConflict")
	self._catalogFunction = catalogFunction
	self._ownsCatalogFunction = catalogFunction:GetAttribute("AfterlifeOwned") == true
	if catalogFunction:GetAttribute("AfterlifeOwned") ~= true then
		catalogFunction:SetAttribute("AfterlifeOwned", true)
		self._ownsCatalogFunction = true
	end
	self._catalogFunction.OnServerInvoke = function(player)
		return self:GetAbilityCatalog(player)
	end
	return self
end

function DisasterControllerService:GetAbilityCatalog(player: Player)
	if self._destroyed or typeof(player) ~= "Instance" or not player:IsA("Player")
		or player.Parent ~= self._players then
		return { Status = "Unavailable" }
	end
	local matchId = self._roles:GetPlayerMatchId(player)
	local context = matchId and self._matchContexts[matchId]
	if context == nil then return { Status = "NotReady" } end
	local assignments = self._roles:GetAssignments(matchId)
	local assignment = assignments and assignments[player.UserId]
	if assignment == nil or assignment.Role ~= "Threat"
		or assignment.ThreatRole ~= MapCatalog.GetThreatRole(context.MapId) then
		return { Status = "Forbidden" }
	end
	local abilities = {}
	for _, ability in pairs(context.Abilities) do
		local regions = table.clone(ability.AllowedRegions)
		local phases = table.clone(ability.AllowedPhases)
		table.sort(regions)
		table.sort(phases)
		table.insert(abilities, {
			AbilityId = ability.AbilityId,
			AllowedRegions = regions,
			AllowedPhases = phases,
			CooldownSeconds = ability.CooldownSeconds,
			WarningSeconds = ability.WarningSeconds,
			ActiveSeconds = ability.ActiveSeconds,
			IsIntel = ability.IsIntel == true,
		})
	end
	table.sort(abilities, function(a, b) return a.AbilityId < b.AbilityId end)
	return {
		Status = "Ready",
		MapId = context.MapId,
		MapVersion = context.MapVersion,
		ControllerMode = "EnvironmentController",
		Abilities = abilities,
	}
end

function DisasterControllerService:Initialize(matchContext: any, mapContext: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if typeof(matchContext) ~= "table" or typeof(mapContext) ~= "table"
		or typeof(matchContext.MatchId) ~= "string" or typeof(matchContext.MapId) ~= "string" then
		return false, nil, "InvalidMatchContext"
	end
	if self._matchContexts[matchContext.MatchId] ~= nil then return false, nil, "AlreadyInitialized" end
	local mapDefinition = MapCatalog.GetDefinition(matchContext.MapId)
	if mapDefinition == nil or mapDefinition.ControllerMode ~= "EnvironmentController"
		or typeof(mapContext.ControllerAnchor) ~= "Instance"
		or not mapContext.ControllerAnchor:IsA("BasePart") then
		return false, nil, "DisasterControllerAnchorMissing"
	end
	local definitionsFolder = mapContext.ThreatAbilityDefinitions
	if typeof(definitionsFolder) ~= "Instance" or not definitionsFolder:IsA("Folder") then
		return false, nil, "ThreatAbilityDefinitionsMissing"
	end

	local effectDefinitions = self._effectCatalog.GetForMap(matchContext.MapId)
	if typeof(effectDefinitions) ~= "table" then return false, nil, "DisasterEffectCatalogMissing" end
	local regionInstances = {}
	for _, region in ipairs(mapContext.HazardZones:GetChildren()) do
		local regionId = region:GetAttribute("RegionId") or region.Name
		regionInstances[regionId] = region
	end
	local abilities = {}
	for _, definition in ipairs(definitionsFolder:GetChildren()) do
		if not definition:IsA("Folder") and not definition:IsA("Configuration") then
			return false, nil, "InvalidAbilityDefinition"
		end
		local abilityId = definition:GetAttribute("AbilityId")
		local effectDefinitionId = definition:GetAttribute("EffectDefinitionId")
		local cooldownSeconds = definition:GetAttribute("CooldownSeconds")
		local warningSeconds = definition:GetAttribute("WarningSeconds")
		local activeSeconds = definition:GetAttribute("ActiveSeconds")
		local allowedPhases = splitIds(definition:GetAttribute("AllowedPhases"))
		local allowedRegions = splitIds(definition:GetAttribute("AllowedRegionIds"))
		if typeof(abilityId) ~= "string" or abilityId == "" or #abilityId > 64
			or typeof(effectDefinitionId) ~= "string" or effectDefinitions[effectDefinitionId] == nil
			or not finite(cooldownSeconds) or cooldownSeconds <= 0
			or not finite(warningSeconds) or warningSeconds < 0
			or not finite(activeSeconds) or activeSeconds <= 0
			or allowedPhases == nil or #allowedPhases == 0
			or allowedRegions == nil or #allowedRegions == 0
			or abilities[abilityId] ~= nil then
			return false, nil, "InvalidAbilityDefinition:" .. tostring(abilityId)
		end
		for _, phase in ipairs(allowedPhases) do
			if not VALID_PHASES[phase] then return false, nil, "InvalidAbilityPhase" end
		end
		for _, regionId in ipairs(allowedRegions) do
			local regionStatus = self._hazards:GetRegionHazardSnapshot(
				matchContext.MatchId,
				mapContext.MapVersion,
				regionId
			)
			if regionStatus ~= "Succeeded" then return false, nil, "AbilityRegionNotFound:" .. regionId end
		end
		abilities[abilityId] = {
			AbilityId = abilityId,
			EffectDefinitionId = effectDefinitionId,
			CooldownSeconds = cooldownSeconds,
			WarningSeconds = warningSeconds,
			ActiveSeconds = activeSeconds,
			AllowedPhases = allowedPhases,
			AllowedRegions = allowedRegions,
		}
	end
	if next(abilities) == nil then return false, nil, "NoDisasterAbilitiesDefined" end
	self._matchContexts[matchContext.MatchId] = {
		MatchId = matchContext.MatchId,
		MapId = matchContext.MapId,
		MapVersion = mapContext.MapVersion,
		ControllerAnchor = mapContext.ControllerAnchor,
		Abilities = abilities,
		RegionInstances = regionInstances,
		Pending = {},
	}
	return true, { MatchId = matchContext.MatchId, AbilityCount = (function()
		local count = 0
		for _ in pairs(abilities) do count += 1 end
		return count
	end)() }, nil
end

function DisasterControllerService:_reject(player: Player, requestId: string?, reason: string)
	local result = { Status = "Rejected", RequestId = requestId, Reason = reason }
	self._resultEvent:FireClient(player, result)
	return result
end

function DisasterControllerService:RequestAbility(player: Player, abilityId: string, regionId: string, requestId: string)
	if self._destroyed then return self:_reject(player, requestId, "ServiceUnavailable") end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players
		or typeof(abilityId) ~= "string" or #abilityId > 64
		or typeof(regionId) ~= "string" or #regionId > 64
		or typeof(requestId) ~= "string" or requestId == "" or #requestId > 96 then
		return nil, "InvalidRequest"
	end
	local matchId = self._roles:GetPlayerMatchId(player)
	local context = matchId and self._matchContexts[matchId]
	if context == nil then return self:_reject(player, requestId, "NoActiveDisasterMatch") end
	local assignments = self._roles:GetAssignments(matchId)
	local assignment = assignments and assignments[player.UserId]
	if assignment == nil or assignment.Role ~= "Threat"
		or assignment.ThreatRole ~= MapCatalog.GetThreatRole(context.MapId) then
		return self:_reject(player, requestId, "ThreatRoleRequired")
	end
	local matchSnapshot = self._matches:GetMatchSnapshot()
	if matchSnapshot == nil or matchSnapshot.MatchId ~= matchId or matchSnapshot.MapId ~= context.MapId then
		return self:_reject(player, requestId, "MatchContextMismatch")
	end
	local ability = context.Abilities[abilityId]
	if ability == nil then return self:_reject(player, requestId, "UnknownAbility") end
	if not contains(ability.AllowedPhases, matchSnapshot.Phase) then
		return self:_reject(player, requestId, "InvalidMatchPhase")
	end
	if not contains(ability.AllowedRegions, regionId) then
		return self:_reject(player, requestId, "InvalidHazardRegion")
	end
	local regionInstance = context.RegionInstances[regionId]
	if regionInstance == nil then return self:_reject(player, requestId, "InvalidHazardRegion") end
	if ability.EffectDefinitionId == "WILDFIRE_SPOT_IGNITION" then
		if regionInstance:GetAttribute("FirebreakActive") == true
			or regionInstance:GetAttribute("AfterlifeFuelConsumed") == true
			or (regionInstance:GetAttribute("FuelLoad") or 0) <= 0 then
			return self:_reject(player, requestId, "FuelUnavailableOrFirebreakActive")
		end
	end

	local ledgerKey = matchId .. ":" .. tostring(player.UserId) .. ":" .. requestId
	local requestFingerprint = abilityId .. "|" .. regionId
	local previous = self._requestLedger[ledgerKey]
	if previous ~= nil then
		if previous.Fingerprint ~= requestFingerprint then
			return self:_reject(player, requestId, "RequestIdPayloadConflict")
		end
		self._resultEvent:FireClient(player, previous.Result)
		return previous.Result
	end

	local cooldownKey = matchId .. ":" .. tostring(player.UserId) .. ":" .. abilityId
	local now = self._monotonicClock()
	local nextAllowed = self._cooldowns[cooldownKey] or 0
	if now < nextAllowed then return self:_reject(player, requestId, "AbilityOnCooldown") end
	local regionStatus = self._hazards:GetRegionHazardSnapshot(
		matchId,
		matchSnapshot.MapVersion or "",
		regionId
	)
	if regionStatus ~= "Succeeded" then return self:_reject(player, requestId, "HazardRegionUnavailable") end

	local effectId = self._http:GenerateGUID(false)
	local result = {
		Status = "Accepted",
		RequestId = requestId,
		AbilityId = abilityId,
		RegionId = regionId,
		EffectId = effectId,
	}
	self._requestLedger[ledgerKey] = { Fingerprint = requestFingerprint, Result = result }
	self._cooldowns[cooldownKey] = now + ability.CooldownSeconds
	self._resultEvent:FireClient(player, result)

	local function applyActive()
		local current = self._matchContexts[matchId]
		if self._destroyed or current == nil or current.Pending[requestId] ~= effectId then return end
		local latestMatch = self._matches:GetMatchSnapshot()
		if latestMatch == nil or latestMatch.MatchId ~= matchId
			or not contains(ability.AllowedPhases, latestMatch.Phase) then
			current.Pending[requestId] = nil
			local rejected = { Status = "Rejected", RequestId = requestId, Reason = "MatchPhaseChangedDuringWarning" }
			self._requestLedger[ledgerKey].Result = rejected
			self._resultEvent:FireClient(player, rejected)
			return
		end
		current.Pending[requestId] = nil
		local createdAt = self._clock()
		local expiresAt = createdAt + ability.ActiveSeconds
		local fingerprint = self._hazards.CreateEffectFingerprint(
			matchId,
			context.MapId,
			matchSnapshot.MapVersion or "",
			ability.EffectDefinitionId,
			regionId,
			"Active",
			expiresAt
		)
		local effectStatus = self._hazards:ApplyHazard(matchId, {
			EffectId = effectId,
			MatchId = matchId,
			MapId = context.MapId,
			MapVersion = matchSnapshot.MapVersion or "",
			EffectDefinitionId = ability.EffectDefinitionId,
			TargetId = regionId,
			State = "Active",
			ExpiresAt = expiresAt,
			PayloadFingerprint = fingerprint,
		})
		local applied = {
			Status = if effectStatus == "Succeeded" then "Applied" else "Rejected",
			RequestId = requestId,
			AbilityId = abilityId,
			RegionId = regionId,
			EffectId = effectId,
			Reason = if effectStatus == "Succeeded" then nil else "HazardEffectFailed",
		}
		self._requestLedger[ledgerKey].Result = applied
		self._resultEvent:FireClient(player, applied)
	end

	context.Pending[requestId] = effectId
	if ability.WarningSeconds > 0 then
		local warningId = effectId .. ":warning"
		local warningExpiresAt = self._clock() + ability.WarningSeconds
		local warningFingerprint = self._hazards.CreateEffectFingerprint(
			matchId,
			context.MapId,
			matchSnapshot.MapVersion or "",
			ability.EffectDefinitionId,
			regionId,
			"Warning",
			warningExpiresAt
		)
		local warningStatus = self._hazards:ApplyHazard(matchId, {
			EffectId = warningId,
			MatchId = matchId,
			MapId = context.MapId,
			MapVersion = matchSnapshot.MapVersion or "",
			EffectDefinitionId = ability.EffectDefinitionId,
			TargetId = regionId,
			State = "Warning",
			ExpiresAt = warningExpiresAt,
			PayloadFingerprint = warningFingerprint,
		})
		if warningStatus ~= "Succeeded" then
			context.Pending[requestId] = nil
			local rejected = { Status = "Rejected", RequestId = requestId, Reason = "HazardWarningFailed" }
			self._requestLedger[ledgerKey].Result = rejected
			self._resultEvent:FireClient(player, rejected)
			return rejected
		end
		task.delay(ability.WarningSeconds, function()
			self._hazards:ClearHazard(matchId, warningId, "WarningElapsed")
			applyActive()
		end)
	else
		applyActive()
	end
	return result
end

function DisasterControllerService:Start()
	if self._destroyed then return false, "ServiceUnavailable" end
	if #self._connections > 0 then return false, "AlreadyStarted" end
	table.insert(self._connections, self._requestEvent.OnServerEvent:Connect(function(player, abilityId, regionId, requestId)
		self:RequestAbility(player, abilityId, regionId, requestId)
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
	table.clear(self._matchContexts)
	if self._catalogFunction ~= nil then
		self._catalogFunction.OnServerInvoke = nil
		if self._ownsCatalogFunction and self._catalogFunction.Parent ~= nil then
			self._catalogFunction:Destroy()
		end
		self._catalogFunction = nil
	end
	table.clear(self._requestLedger)
	table.clear(self._cooldowns)
	return true
end

return DisasterControllerService
