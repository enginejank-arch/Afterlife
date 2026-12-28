--!strict
-- RUINED SEASON | Five-map ThreatService facade.
-- MatchService owns phase/outcome. RoleService owns role assignment.
-- Map-specific controllers own ability validation, cooldowns, telegraphs and effects.
-- This facade selects exactly one controller from the immutable MapCatalog pairing.

local ThreatService = {}
ThreatService.__index = ThreatService

local VALID_MODES = table.freeze({
	EmbodiedHunter = "MonsterControllerService",
	EnvironmentController = "DisasterControllerService",
})

local function isPositiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value
		and value > 0 and value < math.huge and value % 1 == 0
end

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function safeCopy(value: any, seen: {[table]: boolean}?): any
	local kind = typeof(value)
	if kind == "nil" or kind == "string" or kind == "boolean" then return value end
	if kind == "number" then
		if value ~= value or value == math.huge or value == -math.huge then
			error("NonFiniteThreatSnapshot")
		end
		return value
	end
	if kind ~= "table" then error("UnsupportedThreatSnapshot:" .. kind) end
	local ancestors = seen or {}
	if ancestors[value] then error("CyclicThreatSnapshot") end
	ancestors[value] = true
	local output = {}
	for key, child in pairs(value) do
		if typeof(key) ~= "string" and not isPositiveInteger(key) then
			error("InvalidThreatSnapshotKey")
		end
		output[key] = safeCopy(child, ancestors)
	end
	ancestors[value] = nil
	return output
end

local function hasControllerMethods(controller: any): boolean
	return typeof(controller) == "table"
		and typeof(controller.Initialize) == "function"
		and typeof(controller.Start) == "function"
		and typeof(controller.GetAbilityCatalog) == "function"
		and typeof(controller.RequestAbility) == "function"
		and typeof(controller.DestroyMatch) == "function"
		and typeof(controller.Destroy) == "function"
end

local function countAssignments(assignments: any, definition: any)
	if typeof(assignments) ~= "table" then return nil, "RoleAssignmentsRequired" end
	local threatCount = 0
	local survivorCount = 0
	local total = 0
	local threatUserId = nil
	for userId, assignment in pairs(assignments) do
		if not isPositiveInteger(userId) or typeof(assignment) ~= "table"
			or assignment.UserId ~= userId then
			return nil, "InvalidRoleAssignment"
		end
		total += 1
		if assignment.Role == "Threat" then
			threatCount += 1
			threatUserId = userId
			if assignment.ThreatRole ~= definition.ThreatRole then
				return nil, "ThreatRoleMapMismatch"
			end
			if assignment.ControllerMode ~= nil and assignment.ControllerMode ~= definition.ControllerMode then
				return nil, "ThreatControllerModeMismatch"
			end
		elseif assignment.Role == "Survivor" then
			survivorCount += 1
		else
			return nil, "InvalidParticipantRole"
		end
	end
	if total < 2 or threatCount ~= 1 or survivorCount < 1 then
		return nil, "InvalidThreatRoster"
	end
	return {
		ThreatUserId = threatUserId,
		ThreatCount = threatCount,
		SurvivorCount = survivorCount,
		ParticipantCount = total,
	}, nil
end

local function sameRoleAssignments(expected: any, actual: any): boolean
	if typeof(expected) ~= "table" or typeof(actual) ~= "table" then return false end
	local expectedCount = 0
	local actualCount = 0
	for userId, assignment in pairs(expected) do
		expectedCount += 1
		local authoritative = actual[userId]
		if typeof(authoritative) ~= "table" or authoritative.UserId ~= userId
			or authoritative.Role ~= assignment.Role
			or authoritative.ThreatRole ~= assignment.ThreatRole
			or authoritative.ControllerMode ~= assignment.ControllerMode then
			return false
		end
	end
	for _ in pairs(actual) do actualCount += 1 end
	return expectedCount == actualCount
end

function ThreatService.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.RoleService ~= nil, "RoleServiceRequired")
	assert(dependencies.MatchService ~= nil, "MatchServiceRequired")
	assert(typeof(dependencies.MapCatalog) == "table", "MapCatalogRequired")
	assert(typeof(dependencies.MapCatalog.GetDefinition) == "function", "MapCatalogGetDefinitionRequired")
	assert(typeof(dependencies.MapCatalog.IsRuntimeReady) == "function", "MapCatalogReadinessRequired")
	assert(hasControllerMethods(dependencies.MonsterControllerService), "MonsterControllerServiceContractRequired")
	assert(hasControllerMethods(dependencies.DisasterControllerService), "DisasterControllerServiceContractRequired")

	local self = setmetatable({}, ThreatService)
	self._roles = dependencies.RoleService
	self._matches = dependencies.MatchService
	self._mapCatalog = dependencies.MapCatalog
	self._monster = dependencies.MonsterControllerService
	self._disaster = dependencies.DisasterControllerService
	self._isPlayer = dependencies.IsPlayer or function(player: any)
		return typeof(player) == "Instance" and player:IsA("Player")
	end
	self._contexts = {}
	self._started = false
	self._destroyed = false
	return self
end

function ThreatService:Start()
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._startFailed then return false, "StartupCleanupRequired" end
	if self._started then return false, "AlreadyStarted" end
	local monsterOk, monsterReason = self._monster:Start()
	if monsterOk ~= true then return false, monsterReason or "MonsterControllerStartFailed" end
	local disasterOk, disasterReason = self._disaster:Start()
	if disasterOk ~= true then
		-- A partially started facade must not remain advertised as healthy.
		self._startFailed = true
		local cleanupOk = self:Destroy()
		return false, disasterReason or (if cleanupOk then "DisasterControllerStartFailed" else "StartupCleanupPending")
	end
	self._started = true
	return true, nil
end

function ThreatService:Initialize(matchContext: any, mapContext: any, roleAssignments: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if not self._started then return false, nil, "ServiceNotStarted" end
	if typeof(matchContext) ~= "table" or not nonEmpty(matchContext.MatchId)
		or not nonEmpty(matchContext.MapId) or not isPositiveInteger(matchContext.RosterRevision)
		or not nonEmpty(matchContext.MapVersion) or typeof(mapContext) ~= "table" then
		return false, nil, "InvalidThreatInitialization"
	end
	if self._contexts[matchContext.MatchId] ~= nil then
		return false, nil, "AlreadyInitialized"
	end

	local definition = self._mapCatalog.GetDefinition(matchContext.MapId)
	if typeof(definition) ~= "table" or definition.MapId ~= matchContext.MapId then
		return false, nil, "UnsupportedMap"
	end
	local controllerName = VALID_MODES[definition.ControllerMode]
	if controllerName == nil or not nonEmpty(definition.ThreatRole) then
		return false, nil, "InvalidMapThreatPairing"
	end
	local runtimeReadyOk, runtimeReady = pcall(function()
		return self._mapCatalog.IsRuntimeReady(matchContext.MapId)
	end)
	if not runtimeReadyOk or runtimeReady ~= true then
		return false, nil, "MapNotRuntimeReady"
	end
	if definition.MapVersion ~= matchContext.MapVersion then
		return false, nil, "MapVersionMismatch"
	end

	local counts, countReason = countAssignments(roleAssignments, definition)
	if counts == nil then return false, nil, countReason end
	local authoritativeAssignments, assignmentsReason = self._roles:GetAssignments(matchContext.MatchId)
	if typeof(authoritativeAssignments) ~= "table"
		or not sameRoleAssignments(roleAssignments, authoritativeAssignments) then
		return false, nil, assignmentsReason or "RoleAssignmentSnapshotMismatch"
	end

	local controller = if controllerName == "MonsterControllerService" then self._monster else self._disaster
	local initializeOk, initialized, controllerSnapshot, initializeReason = pcall(function()
		return controller:Initialize(matchContext, mapContext)
	end)
	if not initializeOk then return false, nil, "ThreatControllerInitializationFailed" end
	if initialized ~= true then
		return false, nil, initializeReason or "ThreatControllerInitializationRejected"
	end

	local context = {
		MatchId = matchContext.MatchId,
		MapId = matchContext.MapId,
		MapVersion = matchContext.MapVersion,
		RosterRevision = matchContext.RosterRevision,
		ControllerMode = definition.ControllerMode,
		ThreatRole = definition.ThreatRole,
		ThreatUserId = counts.ThreatUserId,
		ParticipantCount = counts.ParticipantCount,
		Controller = controller,
		PhaseRevision = 0,
	}
	self._contexts[matchContext.MatchId] = context
	return true, {
		MatchId = context.MatchId,
		MapId = context.MapId,
		MapVersion = context.MapVersion,
		ControllerMode = context.ControllerMode,
		ThreatRole = context.ThreatRole,
		ThreatUserId = context.ThreatUserId,
		ParticipantCount = context.ParticipantCount,
		ControllerSnapshot = if controllerSnapshot ~= nil then safeCopy(controllerSnapshot) else nil,
	}, nil
end

function ThreatService:_getPlayerContext(player: any)
	if not self._isPlayer(player) then return nil, nil, "InvalidPlayer" end
	local matchId = self._roles:GetPlayerMatchId(player)
	if not nonEmpty(matchId) then return nil, nil, "PlayerNotInMatch" end
	local context = self._contexts[matchId]
	if context == nil then return nil, nil, "ThreatContextNotReady" end
	local role = self._roles:GetPlayerRole(player)
	if role ~= "Threat" or context.ThreatUserId ~= player.UserId then
		return nil, nil, "ThreatRoleRequired"
	end
	local snapshotOk, matchSnapshot = pcall(function()
		return self._matches:GetMatchSnapshot()
	end)
	if not snapshotOk or typeof(matchSnapshot) ~= "table"
		or matchSnapshot.MatchId ~= context.MatchId
		or matchSnapshot.MapId ~= context.MapId
		or (matchSnapshot.MapVersion ~= nil and matchSnapshot.MapVersion ~= context.MapVersion) then
		return nil, nil, "MatchContextMismatch"
	end
	return context, matchSnapshot, nil
end

function ThreatService:GetArchetype(matchId: string)
	local context = self._contexts[matchId]
	if context == nil then return nil, "ThreatContextNotReady" end
	return {
		MapId = context.MapId,
		MapVersion = context.MapVersion,
		ControllerMode = context.ControllerMode,
		ThreatRole = context.ThreatRole,
		ThreatUserId = context.ThreatUserId,
	}, nil
end

function ThreatService:GetAbilitySnapshot(player: any)
	if self._destroyed then return { Status = "Unavailable" } end
	local context, _, reason = self:_getPlayerContext(player)
	if context == nil then return { Status = "Forbidden", Reason = reason } end
	local ok, snapshot = pcall(function()
		return context.Controller:GetAbilityCatalog(player)
	end)
	if not ok or typeof(snapshot) ~= "table" then
		return { Status = "Unavailable", Reason = "ThreatCatalogUnavailable" }
	end
	local copyOk, safeSnapshot = pcall(safeCopy, snapshot)
	if not copyOk then return { Status = "Unavailable", Reason = "ThreatCatalogInvalid" } end
	if safeSnapshot.MapId ~= context.MapId or safeSnapshot.MapVersion ~= context.MapVersion
		or safeSnapshot.ControllerMode ~= context.ControllerMode then
		return { Status = "Unavailable", Reason = "ThreatCatalogContextMismatch" }
	end
	return safeSnapshot
end

function ThreatService:RequestAbility(player: any, abilityId: string, requestId: string, clientAimData: any)
	if self._destroyed then return nil, "ServiceUnavailable" end
	local context, matchSnapshot, reason = self:_getPlayerContext(player)
	if context == nil then return nil, reason end
	if not nonEmpty(abilityId) or #abilityId > 64
		or not nonEmpty(requestId) or #requestId > 96 then
		return nil, "InvalidRequest"
	end
	if typeof(clientAimData) ~= "table" then return nil, "InvalidAimIntent" end
	local regionId = clientAimData.RegionId
	if not nonEmpty(regionId) or #regionId > 64 then return nil, "InvalidRegionIntent" end
	-- Controllers independently validate role, map, phase, ability allowlist,
	-- region membership, cooldown, idempotency and world-effect authorization.
	if not nonEmpty(matchSnapshot.Phase) then return nil, "MatchPhaseUnavailable" end
	local ok, result, controllerReason = pcall(function()
		return context.Controller:RequestAbility(player, abilityId, regionId, requestId)
	end)
	if not ok then return nil, "ThreatControllerRequestFailed" end
	return result, controllerReason
end

function ThreatService:ApplyMatchPhase(matchId: string, phase: string, phaseRevision: number)
	if self._destroyed then return false, "ServiceUnavailable" end
	local context = self._contexts[matchId]
	if context == nil then return false, "ThreatContextNotReady" end
	if not nonEmpty(phase) or not isPositiveInteger(phaseRevision) then
		return false, "InvalidPhaseContext"
	end
	local ok, snapshot = pcall(function()
		return self._matches:GetMatchSnapshot()
	end)
	if not ok or typeof(snapshot) ~= "table" or snapshot.MatchId ~= matchId or snapshot.Phase ~= phase then
		return false, "MatchPhaseNotAuthoritative"
	end
	if phaseRevision < context.PhaseRevision then return false, "StalePhaseRevision" end
	context.PhaseRevision = phaseRevision
	-- The archetype controllers read the authoritative phase from MatchService
	-- on every request; no second phase source or duplicate transition is stored.
	return true, nil
end

function ThreatService:GetReadiness(matchId: string)
	if self._destroyed then return false, "ServiceUnavailable" end
	local context = self._contexts[matchId]
	if context == nil then return false, "ThreatContextNotInitialized" end
	local ok, snapshot = pcall(function()
		return self._matches:GetMatchSnapshot()
	end)
	if not ok or typeof(snapshot) ~= "table" or snapshot.MatchId ~= matchId
		or snapshot.MapId ~= context.MapId then
		return false, "MatchContextMismatch"
	end
	return true, nil
end

function ThreatService:GetThreatSnapshot(matchId: string)
	if self._destroyed then return nil, "ServiceUnavailable" end
	local context = self._contexts[matchId]
	if context == nil then return nil, "ThreatContextNotInitialized" end
	local assignments, reason = self._roles:GetAssignments(matchId)
	if typeof(assignments) ~= "table" then return nil, reason or "RoleAssignmentsUnavailable" end
	local ok, snapshot = pcall(safeCopy, {
		MatchId = context.MatchId,
		MapId = context.MapId,
		MapVersion = context.MapVersion,
		RosterRevision = context.RosterRevision,
		ControllerMode = context.ControllerMode,
		ThreatRole = context.ThreatRole,
		ThreatUserId = context.ThreatUserId,
		ParticipantCount = context.ParticipantCount,
		Assignments = assignments,
	})
	if not ok then return nil, "ThreatSnapshotInvalid" end
	return snapshot, nil
end

function ThreatService:DestroyMatch(matchId: string)
	local context = self._contexts[matchId]
	if context == nil then return true, nil end
	local ok, result, reason = pcall(function()
		return context.Controller:DestroyMatch(matchId)
	end)
	if not ok or result == false then return false, reason or "ThreatControllerCleanupPending" end
	self._contexts[matchId] = nil
	return true, nil
end

function ThreatService:Destroy()
	if self._destroyed then return true, nil end
	local failures = {}
	for name, controller in pairs({
		MonsterControllerService = self._monster,
		DisasterControllerService = self._disaster,
	}) do
		local ok, result, reason = pcall(function()
			return controller:Destroy()
		end)
		if not ok or result == false then
			table.insert(failures, name .. ":" .. tostring(reason or result))
		end
	end
	if #failures > 0 then return false, table.concat(failures, ";") end
	self._destroyed = true
	self._started = false
	table.clear(self._contexts)
	return true, nil
end

return ThreatService
