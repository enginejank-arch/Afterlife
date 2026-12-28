--!strict
-- RUINED SEASON | MonsterControllerService
-- Server-authoritative Warden, Bellman and Breaker ability requests.
-- Clients submit ability/region intent only. Target selection and effects are server-owned.

local MonsterControllerService = {}
MonsterControllerService.__index = MonsterControllerService

local MapCatalog = require(script.Parent:WaitForChild("MapCatalog"))

local VALID_PHASES = table.freeze({
	Preparation = true,
	Active = true,
	Escalation = true,
	FinalObjective = true,
})

local INTEL_ABILITIES = table.freeze({
	WARDEN_SCENT_TRACE = true,
	WARDEN_ECHO_HOWL = true,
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
	for _, value in ipairs(values) do if value == target then return true end end
	return false
end

local function regionVolume(region: Instance): BasePart?
	if region:IsA("BasePart") then return region end
	local named = region:FindFirstChild("RegionVolume", true)
	if named ~= nil and named:IsA("BasePart") then return named end
	for _, child in ipairs(region:GetDescendants()) do
		if child:IsA("BasePart") then return child end
	end
	return nil
end

local function playerInsideRegion(player: Player, region: Instance): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local volume = regionVolume(region)
	if root == nil or not root:IsA("BasePart") or volume == nil then return false end
	local localPosition = volume.CFrame:PointToObjectSpace(root.Position)
	local half = volume.Size * 0.5
	return math.abs(localPosition.X) <= half.X
		and math.abs(localPosition.Y) <= half.Y
		and math.abs(localPosition.Z) <= half.Z
end

function MonsterControllerService.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.ReplicatedStorage ~= nil, "ReplicatedStorageRequired")
	assert(dependencies.RoleService ~= nil, "RoleServiceRequired")
	assert(dependencies.MatchService ~= nil, "MatchServiceRequired")
	assert(dependencies.MapHazardService ~= nil, "MapHazardServiceRequired")
	assert(typeof(dependencies.MonsterEffectCatalog) == "table", "MonsterEffectCatalogRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")
	local self = setmetatable({}, MonsterControllerService)
	self._players = dependencies.Players
	self._replicatedStorage = dependencies.ReplicatedStorage
	self._roles = dependencies.RoleService
	self._matches = dependencies.MatchService
	self._effects = dependencies.MapHazardService
	self._catalog = dependencies.MonsterEffectCatalog
	self._http = dependencies.HttpService
	self._clock = dependencies.Clock or os.time
	self._monotonicClock = dependencies.MonotonicClock or os.clock
	self._contexts = {}
	self._ledger = {}
	self._cooldowns = {}
	self._connections = {}
	self._destroyed = false
	self._requestEvent = self._replicatedStorage:FindFirstChild("AfterlifeMonsterAbilityRequest")
	if self._requestEvent == nil then
		self._requestEvent = Instance.new("RemoteEvent")
		self._requestEvent.Name = "AfterlifeMonsterAbilityRequest"
		self._requestEvent.Parent = self._replicatedStorage
	end
	self._resultEvent = self._replicatedStorage:FindFirstChild("AfterlifeMonsterAbilityResult")
	if self._resultEvent == nil then
		self._resultEvent = Instance.new("RemoteEvent")
		self._resultEvent.Name = "AfterlifeMonsterAbilityResult"
		self._resultEvent.Parent = self._replicatedStorage
	end
	local catalogFunction = self._replicatedStorage:FindFirstChild("AfterlifeMonsterCatalogRequest")
	if catalogFunction == nil then
		catalogFunction = Instance.new("RemoteFunction")
		catalogFunction.Name = "AfterlifeMonsterCatalogRequest"
		catalogFunction.Parent = self._replicatedStorage
	end
	assert(catalogFunction:IsA("RemoteFunction"), "AfterlifeMonsterCatalogRequestTypeConflict")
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

function MonsterControllerService:GetAbilityCatalog(player: Player)
	if self._destroyed or typeof(player) ~= "Instance" or not player:IsA("Player")
		or player.Parent ~= self._players then
		return { Status = "Unavailable" }
	end
	local matchId = self._roles:GetPlayerMatchId(player)
	local context = matchId and self._contexts[matchId]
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
		ControllerMode = "EmbodiedMonster",
		Abilities = abilities,
	}
end

function MonsterControllerService:Initialize(matchContext: any, mapContext: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if typeof(matchContext) ~= "table" or typeof(mapContext) ~= "table"
		or typeof(matchContext.MatchId) ~= "string" or typeof(matchContext.MapId) ~= "string" then
		return false, nil, "InvalidMatchContext"
	end
	if self._contexts[matchContext.MatchId] ~= nil then return false, nil, "AlreadyInitialized" end
	local mapDefinition = MapCatalog.GetDefinition(matchContext.MapId)
	if mapDefinition == nil or mapDefinition.ControllerMode ~= "EmbodiedMonster"
		or typeof(mapContext.ThreatSpawn) ~= "Instance" or not mapContext.ThreatSpawn:IsA("BasePart") then
		return false, nil, "MonsterThreatSpawnMissing"
	end
	local definitionsFolder = mapContext.ThreatAbilityDefinitions
	if typeof(definitionsFolder) ~= "Instance" or not definitionsFolder:IsA("Folder") then
		return false, nil, "ThreatAbilityDefinitionsMissing"
	end
	local effectDefinitions = self._catalog.GetForMap(matchContext.MapId)
	if typeof(effectDefinitions) ~= "table" then return false, nil, "MonsterEffectCatalogMissing" end
	local regions = {}
	for _, region in ipairs(mapContext.HazardZones:GetChildren()) do
		local regionId = region:GetAttribute("RegionId") or region.Name
		regions[regionId] = region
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
		local targetWalkSpeed = definition:GetAttribute("TargetWalkSpeed")
		local isIntel = INTEL_ABILITIES[abilityId] == true
		if typeof(abilityId) ~= "string" or abilityId == "" or #abilityId > 64
			or (not isIntel and (typeof(effectDefinitionId) ~= "string" or effectDefinitions[effectDefinitionId] == nil))
			or not finite(cooldownSeconds) or cooldownSeconds <= 0
			or not finite(warningSeconds) or warningSeconds < 0
			or not finite(activeSeconds) or activeSeconds <= 0
			or allowedPhases == nil or #allowedPhases == 0
			or allowedRegions == nil or #allowedRegions == 0
			or abilities[abilityId] ~= nil
			or ((abilityId == "WARDEN_POUNCE" or abilityId == "WARDEN_ROOT_SNARE")
				and (not finite(targetWalkSpeed) or targetWalkSpeed <= 0)) then
			return false, nil, "InvalidAbilityDefinition:" .. tostring(abilityId)
		end
		for _, phase in ipairs(allowedPhases) do
			if not VALID_PHASES[phase] then return false, nil, "InvalidAbilityPhase" end
		end
		for _, regionId in ipairs(allowedRegions) do
			if regions[regionId] == nil then return false, nil, "AbilityRegionNotFound:" .. regionId end
		end
		abilities[abilityId] = {
			AbilityId = abilityId,
			EffectDefinitionId = effectDefinitionId,
			CooldownSeconds = cooldownSeconds,
			WarningSeconds = warningSeconds,
			ActiveSeconds = activeSeconds,
			AllowedPhases = allowedPhases,
			AllowedRegions = allowedRegions,
			TargetWalkSpeed = targetWalkSpeed,
			IsIntel = isIntel,
		}
	end
	if next(abilities) == nil then return false, nil, "NoMonsterAbilitiesDefined" end
	self._contexts[matchContext.MatchId] = {
		MatchId = matchContext.MatchId,
		MapId = matchContext.MapId,
		MapVersion = mapContext.MapVersion,
		Abilities = abilities,
		Regions = regions,
		Pending = {},
	}
	return true, { MatchId = matchContext.MatchId, AbilityCount = (function()
		local count = 0
		for _ in pairs(abilities) do count += 1 end
		return count
	end)() }, nil
end

function MonsterControllerService:_reject(player: Player, requestId: string?, reason: string)
	local result = { Status = "Rejected", RequestId = requestId, Reason = reason }
	self._resultEvent:FireClient(player, result)
	return result
end

function MonsterControllerService:_getIntelHints(context: any)
	local hints = {}
	for regionId, region in pairs(context.Regions) do
		local count = 0
		for _, player in ipairs(self._players:GetPlayers()) do
			if self._roles:IsSurvivor(player) and playerInsideRegion(player, region) then count += 1 end
		end
		if count > 0 then table.insert(hints, { RegionId = regionId, ActivityLevel = if count > 1 then "Multiple" else "Possible" }) end
	end
	table.sort(hints, function(a, b) return a.RegionId < b.RegionId end)
	return hints
end

function MonsterControllerService:RequestAbility(player: Player, abilityId: string, regionId: string, requestId: string)
	if self._destroyed then return self:_reject(player, requestId, "ServiceUnavailable") end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players
		or typeof(abilityId) ~= "string" or #abilityId > 64
		or typeof(regionId) ~= "string" or #regionId > 64
		or typeof(requestId) ~= "string" or requestId == "" or #requestId > 96 then
		return nil, "InvalidRequest"
	end
	local matchId = self._roles:GetPlayerMatchId(player)
	local context = matchId and self._contexts[matchId]
	if context == nil then return self:_reject(player, requestId, "NoActiveMonsterMatch") end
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
	if not contains(ability.AllowedRegions, regionId) or context.Regions[regionId] == nil then
		return self:_reject(player, requestId, "InvalidAbilityRegion")
	end

	local ledgerKey = matchId .. ":" .. tostring(player.UserId) .. ":" .. requestId
	local requestFingerprint = abilityId .. "|" .. regionId
	local previous = self._ledger[ledgerKey]
	if previous ~= nil then
		if previous.Fingerprint ~= requestFingerprint then return self:_reject(player, requestId, "RequestIdPayloadConflict") end
		self._resultEvent:FireClient(player, previous.Result)
		return previous.Result
	end
	local cooldownKey = matchId .. ":" .. tostring(player.UserId) .. ":" .. abilityId
	local now = self._monotonicClock()
	if now < (self._cooldowns[cooldownKey] or 0) then return self:_reject(player, requestId, "AbilityOnCooldown") end

	local result = {
		Status = "Accepted",
		RequestId = requestId,
		AbilityId = abilityId,
		RegionId = regionId,
		EffectId = self._http:GenerateGUID(false),
	}
	self._ledger[ledgerKey] = { Fingerprint = requestFingerprint, Result = result }
	self._cooldowns[cooldownKey] = now + ability.CooldownSeconds
	self._resultEvent:FireClient(player, result)

	if ability.IsIntel then
		local intel = {
			Status = "Applied",
			RequestId = requestId,
			AbilityId = abilityId,
			Hints = self:_getIntelHints(context),
		}
		self._ledger[ledgerKey].Result = intel
		self._resultEvent:FireClient(player, intel)
		return intel
	end

	local targetUserIds = {}
	if abilityId == "WARDEN_POUNCE" then
		for _, survivor in ipairs(self._players:GetPlayers()) do
			if self._roles:IsSurvivor(survivor) and playerInsideRegion(survivor, context.Regions[regionId]) then
				table.insert(targetUserIds, survivor.UserId)
			end
		end
		if #targetUserIds == 0 then
			local rejected = { Status = "Rejected", RequestId = requestId, Reason = "NoSurvivorInPounceZone" }
			self._ledger[ledgerKey].Result = rejected
			self._resultEvent:FireClient(player, rejected)
			return rejected
		end
		table.sort(targetUserIds)
	end

	local effectId = result.EffectId
	local function applyActive()
		local current = self._contexts[matchId]
		if self._destroyed or current == nil or current.Pending[requestId] ~= effectId then return end
		local latest = self._matches:GetMatchSnapshot()
		if latest == nil or latest.MatchId ~= matchId or not contains(ability.AllowedPhases, latest.Phase) then
			current.Pending[requestId] = nil
			local rejected = { Status = "Rejected", RequestId = requestId, Reason = "MatchPhaseChangedDuringWarning" }
			self._ledger[ledgerKey].Result = rejected
			self._resultEvent:FireClient(player, rejected)
			return
		end
		current.Pending[requestId] = nil
		local expiresAt = self._clock() + ability.ActiveSeconds
		local signature = table.concat({
			tostring(player.UserId),
			table.concat(targetUserIds, ","),
			tostring(ability.TargetWalkSpeed or ""),
		}, "|")
		local fingerprint = self._effects.CreateEffectFingerprint(
			matchId, context.MapId, context.MapVersion, ability.EffectDefinitionId,
			regionId, "Active", expiresAt, signature
		)
		local status = self._effects:ApplyHazard(matchId, {
			EffectId = effectId,
			MatchId = matchId,
			MapId = context.MapId,
			MapVersion = context.MapVersion,
			EffectDefinitionId = ability.EffectDefinitionId,
			TargetId = regionId,
			State = "Active",
			ExpiresAt = expiresAt,
			PayloadFingerprint = fingerprint,
			PayloadSignature = signature,
			SourceUserId = player.UserId,
			TargetUserIds = targetUserIds,
			TargetWalkSpeed = ability.TargetWalkSpeed,
		})
		local applied = {
			Status = if status == "Succeeded" then "Applied" else "Rejected",
			RequestId = requestId,
			AbilityId = abilityId,
			RegionId = regionId,
			EffectId = effectId,
			Reason = if status == "Succeeded" then nil else "MonsterEffectFailed",
		}
		self._ledger[ledgerKey].Result = applied
		self._resultEvent:FireClient(player, applied)
	end

	context.Pending[requestId] = effectId
	if ability.WarningSeconds > 0 then
		local warningId = effectId .. ":warning"
		local warningExpiresAt = self._clock() + ability.WarningSeconds
		local signature = tostring(player.UserId)
		local fingerprint = self._effects.CreateEffectFingerprint(
			matchId, context.MapId, context.MapVersion, ability.EffectDefinitionId,
			regionId, "Warning", warningExpiresAt, signature
		)
		local warningStatus = self._effects:ApplyHazard(matchId, {
			EffectId = warningId,
			MatchId = matchId,
			MapId = context.MapId,
			MapVersion = context.MapVersion,
			EffectDefinitionId = ability.EffectDefinitionId,
			TargetId = regionId,
			State = "Warning",
			ExpiresAt = warningExpiresAt,
			PayloadFingerprint = fingerprint,
			PayloadSignature = signature,
		})
		if warningStatus ~= "Succeeded" then
			context.Pending[requestId] = nil
			local rejected = { Status = "Rejected", RequestId = requestId, Reason = "MonsterWarningFailed" }
			self._ledger[ledgerKey].Result = rejected
			self._resultEvent:FireClient(player, rejected)
			return rejected
		end
		task.delay(ability.WarningSeconds, function()
			self._effects:ClearHazard(matchId, warningId, "WarningElapsed")
			applyActive()
		end)
	else
		applyActive()
	end
	return result
end

function MonsterControllerService:Start()
	if self._destroyed then return false, "ServiceUnavailable" end
	if #self._connections > 0 then return false, "AlreadyStarted" end
	table.insert(self._connections, self._requestEvent.OnServerEvent:Connect(function(player, abilityId, regionId, requestId)
		self:RequestAbility(player, abilityId, regionId, requestId)
	end))
	return true, nil
end

function MonsterControllerService:DestroyMatch(matchId: string)
	self._contexts[matchId] = nil
	local prefix = matchId .. ":"
	for key in pairs(self._ledger) do
		if string.sub(key, 1, #prefix) == prefix then self._ledger[key] = nil end
	end
	for key in pairs(self._cooldowns) do
		if string.sub(key, 1, #prefix) == prefix then self._cooldowns[key] = nil end
	end
	return true, nil
end

function MonsterControllerService:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	for _, connection in ipairs(self._connections) do connection:Disconnect() end
	table.clear(self._connections)
	table.clear(self._contexts)
	if self._catalogFunction ~= nil then
		self._catalogFunction.OnServerInvoke = nil
		if self._ownsCatalogFunction and self._catalogFunction.Parent ~= nil then
			self._catalogFunction:Destroy()
		end
		self._catalogFunction = nil
	end
	table.clear(self._ledger)
	table.clear(self._cooldowns)
	return true
end

return MonsterControllerService
