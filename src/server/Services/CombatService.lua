--!strict
-- RUINED SEASON | Server-authoritative combat/effect ledger.
-- Effect values come only from the versioned server EffectCatalog. Runtime tuning,
-- status stacking, source authorization and revive validation are injected policies.

local Service = {}
Service.__index = Service

local function isFinite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function isPositiveInteger(value: any): boolean
	return isFinite(value) and value > 0 and value % 1 == 0
end

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local ACTIVE_COMBAT_PHASES = table.freeze({
	Active = true,
	Escalation = true,
	FinalObjective = true,
})

local function freezeDeep(value: any): any
	if typeof(value) ~= "table" then return value end
	for _, child in pairs(value) do freezeDeep(child) end
	return table.freeze(value)
end

local function safeCopy(value: any, seen: {[table]: boolean}?): any
	local valueType = typeof(value)
	if valueType == "nil" or valueType == "string" or valueType == "boolean" then return value end
	if valueType == "number" then
		if not isFinite(value) then error("NonFiniteCombatValue") end
		return value
	end
	if valueType ~= "table" then error("UnsupportedCombatValue:" .. valueType) end
	local ancestors = seen or {}
	if ancestors[value] then error("CyclicCombatValue") end
	ancestors[value] = true
	local output = {}
	for key, child in pairs(value) do
		if typeof(key) ~= "string" and not (typeof(key) == "number" and isFinite(key)) then
			error("InvalidCombatKey")
		end
		output[key] = safeCopy(child, ancestors)
	end
	ancestors[value] = nil
	return output
end

local function stableEncode(value: any, seen: {[table]: boolean}?): string
	local valueType = typeof(value)
	if valueType == "nil" then return "nil" end
	if valueType == "string" then return "s" .. tostring(#value) .. ":" .. value end
	if valueType == "number" then
		if not isFinite(value) then error("NonFiniteCombatValue") end
		return "n" .. string.format("%.17g", value)
	end
	if valueType == "boolean" then return if value then "b1" else "b0" end
	if valueType ~= "table" then error("UnsupportedCombatFingerprint:" .. valueType) end
	local ancestors = seen or {}
	if ancestors[value] then error("CyclicCombatFingerprint") end
	ancestors[value] = true
	local keys = {}
	for key in pairs(value) do
		if typeof(key) ~= "string" and not (typeof(key) == "number" and isFinite(key)) then
			error("InvalidCombatFingerprintKey")
		end
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	local parts = { "t", tostring(#keys), ":" }
	for _, key in ipairs(keys) do
		table.insert(parts, stableEncode(key, ancestors))
		table.insert(parts, stableEncode(value[key], ancestors))
	end
	ancestors[value] = nil
	return table.concat(parts)
end

local function denseArrayLength(source: any): number?
	if typeof(source) ~= "table" then return nil end
	local keys = {}
	for key in pairs(source) do
		if not isPositiveInteger(key) then return nil end
		table.insert(keys, key)
	end
	table.sort(keys)
	if #keys ~= #source then return nil end
	for index, key in ipairs(keys) do if key ~= index then return nil end end
	return #keys
end

local function contains(values: any, wanted: string): boolean
	if typeof(values) ~= "table" then return false end
	for _, value in ipairs(values) do if value == wanted then return true end end
	return false
end

local function validDefinition(definition: any, definitionId: string, version: any, maxDamage: number)
	if typeof(definition) ~= "table" or definition.EffectDefinitionId ~= definitionId
		or definition.Version ~= version then return false, "EffectDefinitionVersionMismatch" end
	local effectType = definition.EffectType
	if effectType ~= "Damage" and effectType ~= "Status" and effectType ~= "DamageAndStatus" then
		return false, "UnsupportedEffectType"
	end
	local roleCount = denseArrayLength(definition.AllowedTargetRoles)
	local stateCount = denseArrayLength(definition.AllowedParticipantStates)
	if roleCount == nil or roleCount == 0 or stateCount == nil or stateCount == 0 then
		return false, "EffectTargetPolicyMissing"
	end
	for _, role in ipairs(definition.AllowedTargetRoles) do
		if role ~= "Survivor" and role ~= "Threat" then return false, "InvalidEffectTargetRole" end
	end
	local validStates = { Active = true, Downed = true, Revived = true, Escaped = true, Eliminated = true, Disconnected = true, ReconnectPending = true }
	for _, state in ipairs(definition.AllowedParticipantStates) do
		if not validStates[state] then return false, "InvalidEffectParticipantState" end
	end
	if effectType == "Damage" or effectType == "DamageAndStatus" then
		if not isFinite(definition.Damage) or definition.Damage <= 0 or definition.Damage > maxDamage then
			return false, "InvalidEffectDamage"
		end
	end
	if effectType == "Status" or effectType == "DamageAndStatus" then
		local status = definition.StatusEffect
		if typeof(status) ~= "table" or not nonEmpty(status.StatusId)
			or not isFinite(status.DurationSeconds) or status.DurationSeconds <= 0
			or (status.StackPolicy ~= "Replace" and status.StackPolicy ~= "Refresh" and status.StackPolicy ~= "RejectIfActive") then
			return false, "InvalidStatusEffectDefinition"
		end
	end
	return true, nil
end

function Service.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(typeof(dependencies.Now) == "function", "CombatClockRequired")
	return setmetatable({
		_now = dependencies.Now,
		_isPlayer = dependencies.IsPlayer or function(player)
			return typeof(player) == "Instance" and player:IsA("Player")
		end,
		_matches = {},
		_destroyed = false,
	}, Service)
end

function Service:Initialize(matchContext: any, roster: {any}, roleAssignments: any, config: any)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	if typeof(matchContext) ~= "table" or not nonEmpty(matchContext.MatchId)
		or not isPositiveInteger(matchContext.RosterRevision) or not nonEmpty(matchContext.MapVersion)
		or not isPositiveInteger(matchContext.PhaseRevision) or typeof(roster) ~= "table"
		or typeof(roleAssignments) ~= "table" or typeof(config) ~= "table" then
		return "Rejected", nil, "InvalidCombatInitialization"
	end
	if not isFinite(config.MaxHealth) or config.MaxHealth <= 0
		or not isFinite(config.InitialHealth) or config.InitialHealth <= 0 or config.InitialHealth > config.MaxHealth
		or not isFinite(config.MaxDamagePerEffect) or config.MaxDamagePerEffect <= 0
		or typeof(config.DownedEnabled) ~= "boolean" or typeof(config.ReviveEnabled) ~= "boolean"
		or not nonEmpty(config.PolicyVersion)
		or typeof(config.EffectCatalog) ~= "table" or typeof(config.EffectCatalog.Get) ~= "function"
		or typeof(config.Authorization) ~= "table" or typeof(config.Authorization.ValidateEffect) ~= "function"
		or typeof(config.SurvivorStateService) ~= "table"
		or typeof(config.SurvivorStateService.GetParticipantSnapshot) ~= "function"
		or typeof(config.SurvivorStateService.MarkDowned) ~= "function"
		or typeof(config.SurvivorStateService.MarkEliminated) ~= "function" then
		return "Rejected", nil, "CombatPolicyOrDependencyMissing"
	end
	if config.ReviveEnabled then
		if not config.DownedEnabled or typeof(config.SurvivorStateService.MarkRevived) ~= "function"
			or not isFinite(config.ReviveDurationSeconds) or config.ReviveDurationSeconds <= 0
			or not isFinite(config.ReviveHealth) or config.ReviveHealth <= 0 or config.ReviveHealth > config.MaxHealth
			or typeof(config.ReviveValidator) ~= "table" or typeof(config.ReviveValidator.Validate) ~= "function"
			or typeof(config.OperationIdFactory) ~= "function" then
			return "Rejected", nil, "RevivePolicyIncomplete"
		end
	end
	local rosterKeys = {}
	for key in pairs(roster) do
		if not isPositiveInteger(key) then return "Rejected", nil, "InvalidCombatRosterArray" end
		table.insert(rosterKeys, key)
	end
	table.sort(rosterKeys)
	if #rosterKeys ~= #roster then return "Rejected", nil, "InvalidCombatRosterArray" end
	for index, key in ipairs(rosterKeys) do if index ~= key then return "Rejected", nil, "InvalidCombatRosterArray" end end
	local ids, seen, normalizedRoles = {}, {}, {}
	local threatCount, survivorCount = 0, 0
	for _, key in ipairs(rosterKeys) do
		local entry = roster[key]
		local userId = if typeof(entry) == "Instance" then entry.UserId
			elseif typeof(entry) == "table" then entry.UserId else entry
		if not isPositiveInteger(userId) or seen[userId] then return "Rejected", nil, "InvalidCombatRoster" end
		local assignment = roleAssignments[userId]
		local role = if typeof(assignment) == "table" then assignment.Role else assignment
		if typeof(assignment) == "table" and assignment.UserId ~= nil and assignment.UserId ~= userId then
			return "Rejected", nil, "CombatRoleIdentityMismatch"
		end
		if role ~= "Threat" and role ~= "Survivor" then return "Rejected", nil, "InvalidCombatRole" end
		seen[userId] = true
		normalizedRoles[userId] = role
		table.insert(ids, userId)
		if role == "Threat" then threatCount += 1 else survivorCount += 1 end
	end
	local assignmentCount = 0
	for userId in pairs(roleAssignments) do
		if not seen[userId] then return "Rejected", nil, "CombatRoleRosterMismatch" end
		assignmentCount += 1
	end
	if #ids < 2 or #ids > 12 or assignmentCount ~= #ids or threatCount ~= 1
		or survivorCount < 1 or survivorCount > 11 then return "Rejected", nil, "InvalidCombatRoster" end
	table.sort(ids)
	local stateReady, stateReason = config.SurvivorStateService:GetReadiness(matchContext.MatchId)
	if stateReady ~= true then return "Unavailable", nil, stateReason or "SurvivorStateUnavailable" end
	local fingerprintOk, fingerprint = pcall(stableEncode, {
		MatchId = matchContext.MatchId,
		RosterRevision = matchContext.RosterRevision,
		MapVersion = matchContext.MapVersion,
		Phase = matchContext.Phase,
		PhaseRevision = matchContext.PhaseRevision,
		RosterUserIds = ids,
		Roles = normalizedRoles,
		PolicyVersion = config.PolicyVersion,
		MaxHealth = config.MaxHealth,
		InitialHealth = config.InitialHealth,
		MaxDamagePerEffect = config.MaxDamagePerEffect,
		MaxStatusEffectsPerPlayer = config.MaxStatusEffectsPerPlayer,
		DownedEnabled = config.DownedEnabled,
		ReviveEnabled = config.ReviveEnabled,
		ReviveDurationSeconds = config.ReviveDurationSeconds,
		ReviveHealth = config.ReviveHealth,
	})
	if not fingerprintOk then return "Rejected", nil, tostring(fingerprint) end
	local existing = self._matches[matchContext.MatchId]
	if existing then
		if existing.InitializeFingerprint ~= fingerprint then return "Conflict", nil, "CombatInitializationConflict" end
		return "AlreadyApplied", self:_matchSnapshot(existing), nil
	end
	local now = self._now()
	if not isFinite(now) then return "Unavailable", nil, "CombatClockUnavailable" end
	local match = {
		MatchId = matchContext.MatchId,
		RosterRevision = matchContext.RosterRevision,
		MapVersion = matchContext.MapVersion,
		Phase = if nonEmpty(matchContext.Phase) then matchContext.Phase else nil,
		PhaseRevision = matchContext.PhaseRevision,
		PolicyVersion = config.PolicyVersion,
		MaxHealth = config.MaxHealth,
		InitialHealth = config.InitialHealth,
		MaxDamagePerEffect = config.MaxDamagePerEffect,
		DownedEnabled = config.DownedEnabled,
		ReviveEnabled = config.ReviveEnabled,
		ReviveDurationSeconds = config.ReviveDurationSeconds,
		ReviveHealth = config.ReviveHealth,
		EffectCatalog = config.EffectCatalog,
		Authorization = config.Authorization,
		SurvivorStateService = config.SurvivorStateService,
		ReviveValidator = config.ReviveValidator,
		OperationIdFactory = config.OperationIdFactory,
		InitializeFingerprint = fingerprint,
		Health = {},
		Statuses = {},
		Effects = {},
		Revives = {},
		ReviveRequests = {},
		ActiveReviveByTarget = {},
		Revision = 1,
	}
	for _, userId in ipairs(ids) do
		match.Health[userId] = config.InitialHealth
		match.Statuses[userId] = {}
	end
	self._matches[matchContext.MatchId] = match
	return "Succeeded", self:_matchSnapshot(match), nil
end

function Service:ApplyMatchPhase(matchId: string, phase: string, phaseRevision: number)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	if not nonEmpty(matchId) or not nonEmpty(phase) or not isPositiveInteger(phaseRevision) then
		return "Rejected", nil, "InvalidPhaseContext"
	end
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotInitialized" end
	if phaseRevision < match.PhaseRevision then return "Conflict", nil, "StalePhaseRevision" end
	if phaseRevision == match.PhaseRevision then
		if match.Phase == nil then
			match.Phase = phase
			return "Succeeded", { MatchId = matchId, Phase = phase, PhaseRevision = phaseRevision, Revision = match.Revision }, nil
		end
		if match.Phase ~= phase then return "Conflict", nil, "PhaseRevisionConflict" end
		return "AlreadyApplied", { MatchId = matchId, Phase = phase, PhaseRevision = phaseRevision, Revision = match.Revision }, nil
	end
	if phaseRevision ~= match.PhaseRevision + 1 then
		return "Conflict", nil, "PhaseRevisionGap"
	end
	local previousPhase = match.Phase
	if previousPhase ~= phase and not ACTIVE_COMBAT_PHASES[phase] then
		local hasActiveRevive = false
		for _, record in pairs(match.Revives) do
			if record.State == "InProgress" then hasActiveRevive = true break end
		end
		local now = nil
		if hasActiveRevive then
			now = self._now()
			if not isFinite(now) then return "Unavailable", nil, "CombatClockUnavailable" end
		end
		for operationId, record in pairs(match.Revives) do
			if record.State == "InProgress" then
				record.State = "Cancelled"
				record.CancelReasonCode = "MatchPhaseChanged"
				record.CancelFingerprint = stableEncode({
					MatchId = matchId,
					ReviveOperationId = operationId,
					ReasonCode = "MatchPhaseChanged",
				})
				record.CancelledAt = now
				match.ActiveReviveByTarget[record.TargetUserId] = nil
				match.Revision += 1
			end
		end
	end
	match.Phase = phase
	match.PhaseRevision = phaseRevision
	match.Revision += 1
	return "Succeeded", { MatchId = matchId, Phase = phase, PhaseRevision = phaseRevision, Revision = match.Revision }, nil
end

function Service:GetParticipantCombatSnapshot(matchId: string, player: any)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	if not self._isPlayer(player) or not isPositiveInteger(player.UserId) then
		return "Rejected", nil, "InvalidPlayer"
	end
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotInitialized" end
	local userId = player.UserId
	if match.Health[userId] == nil then return "NotFound", nil, "ParticipantNotFound" end
	local now = self._now()
	if not isFinite(now) then return "Unavailable", nil, "CombatClockUnavailable" end
	local raw = self:_combatSnapshot(match, userId)
	local statusEffects = {}
	for _, status in ipairs(raw.StatusEffects) do
		if isFinite(status.ExpiresAt) and status.ExpiresAt > now then
			table.insert(statusEffects, {
				StatusId = status.StatusId,
				RemainingSeconds = status.ExpiresAt - now,
			})
		end
	end
	local participantState = raw.ParticipantState
	if typeof(participantState) ~= "table"
		or participantState.PhaseRevision ~= match.PhaseRevision then
		return "Unavailable", nil, "ParticipantPhaseRevisionMismatch"
	end
	return "Found", freezeDeep({
		MatchId = match.MatchId,
		Health = raw.Health,
		MaxHealth = raw.MaxHealth,
		StatusEffects = statusEffects,
		ParticipationState = if typeof(participantState) == "table" then participantState.ParticipationState else nil,
		ParticipantStateRevision = participantState.StateRevision,
		ParticipantPhaseRevision = participantState.PhaseRevision,
		CombatRevision = match.Revision,
		PhaseRevision = match.PhaseRevision,
	}), nil
end

function Service:_combatSnapshot(match: any, userId: number): any
	local statusEffects = {}
	for statusId, status in pairs(match.Statuses[userId] or {}) do
		if status.ExpiresAt > self._now() then table.insert(statusEffects, safeCopy(status)) end
	end
	table.sort(statusEffects, function(a, b) return a.StatusId < b.StatusId end)
	local stateStatus, participantState = match.SurvivorStateService:GetParticipantSnapshot(match.MatchId, userId)
	return freezeDeep({
		MatchId = match.MatchId,
		UserId = userId,
		Health = match.Health[userId],
		MaxHealth = match.MaxHealth,
		StatusEffects = statusEffects,
		ParticipantState = if stateStatus == "Found" then participantState else nil,
		Revision = match.Revision,
		PolicyVersion = match.PolicyVersion,
	})
end

function Service:_matchSnapshot(match: any): any
	local userIds = {}
	for userId in pairs(match.Health) do table.insert(userIds, userId) end
	table.sort(userIds)
	local participants = {}
	for _, userId in ipairs(userIds) do table.insert(participants, self:_combatSnapshot(match, userId)) end
	return freezeDeep({
		MatchId = match.MatchId,
		RosterRevision = match.RosterRevision,
		MapVersion = match.MapVersion,
		Phase = match.Phase,
		PhaseRevision = match.PhaseRevision,
		Revision = match.Revision,
		Participants = participants,
		PolicyVersion = match.PolicyVersion,
	})
end

function Service:_recordEffect(match: any, effectId: string, fingerprint: string, status: string, snapshot: any?, reason: string?)
	match.Effects[effectId] = {
		Fingerprint = fingerprint,
		Status = status,
		Snapshot = snapshot,
		Reason = reason,
	}
	return status, snapshot, reason
end

function Service:ApplyEffect(matchId: string, targetPlayer: any, effectEnvelope: any)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotInitialized" end
	if not self._isPlayer(targetPlayer) or not isPositiveInteger(targetPlayer.UserId)
		or typeof(effectEnvelope) ~= "table" or not nonEmpty(effectEnvelope.EffectId)
		or not nonEmpty(effectEnvelope.EffectDefinitionId)
		or effectEnvelope.EffectDefinitionVersion == nil
		or typeof(effectEnvelope.SourceContext) ~= "table" then
		return "Rejected", nil, "InvalidEffectEnvelope"
	end
	if effectEnvelope.Damage ~= nil or effectEnvelope.Amount ~= nil then
		return "Rejected", nil, "ClientSuppliedEffectMagnitudeForbidden"
	end
	local userId = targetPlayer.UserId
	local fingerprintOk, fingerprint = pcall(stableEncode, {
		MatchId = matchId,
		UserId = userId,
		EffectId = effectEnvelope.EffectId,
		EffectDefinitionId = effectEnvelope.EffectDefinitionId,
		EffectDefinitionVersion = effectEnvelope.EffectDefinitionVersion,
		SourceContext = effectEnvelope.SourceContext,
		MapVersion = effectEnvelope.MapVersion,
		PhaseRevision = effectEnvelope.PhaseRevision,
	})
	if not fingerprintOk then return "Rejected", nil, tostring(fingerprint) end
	local previous = match.Effects[effectEnvelope.EffectId]
	if previous then
		if previous.Fingerprint ~= fingerprint then return "Conflict", nil, "EffectPayloadConflict" end
		return "AlreadyApplied", previous.Snapshot, previous.Reason
	end
	if not ACTIVE_COMBAT_PHASES[match.Phase] then return "Rejected", nil, "CombatPhaseNotActive" end
	if effectEnvelope.MapVersion ~= match.MapVersion
		or effectEnvelope.PhaseRevision ~= match.PhaseRevision then
		return "Rejected", nil, "InvalidEffectEnvelope"
	end
	local participantStatus, participant = match.SurvivorStateService:GetParticipantSnapshot(matchId, userId)
	if participantStatus ~= "Found" or participant == nil then
		return "Rejected", nil, "TargetNotInMatchRoster"
	end
	if participant.PhaseRevision ~= match.PhaseRevision then
		return "Unavailable", nil, "ParticipantPhaseRevisionMismatch"
	end
	local definitionOk, definition = pcall(function(){
		return match.EffectCatalog:Get(effectEnvelope.EffectDefinitionId, effectEnvelope.EffectDefinitionVersion)
	end)
	if not definitionOk or definition == nil then return "Unavailable", nil, "EffectDefinitionUnavailable" end
	local validDefinitionResult, definitionReason = validDefinition(definition, effectEnvelope.EffectDefinitionId,
		effectEnvelope.EffectDefinitionVersion, match.MaxDamagePerEffect)
	if not validDefinitionResult then
		return self:_recordEffect(match, effectEnvelope.EffectId, fingerprint, "Rejected", nil, definitionReason)
	end
	if not contains(definition.AllowedTargetRoles, participant.Role)
		or not contains(definition.AllowedParticipantStates, participant.ParticipationState) then
		return self:_recordEffect(match, effectEnvelope.EffectId, fingerprint, "Rejected", nil, "EffectTargetPolicyRejected")
	end
	local authorizationOk, authorized, authorizationReason = pcall(
		match.Authorization.ValidateEffect, match.Authorization, {
			MatchId = match.MatchId,
			RosterRevision = match.RosterRevision,
			MapVersion = match.MapVersion,
			PhaseRevision = match.PhaseRevision,
		}, targetPlayer, effectEnvelope.SourceContext, definition
	)
	if not authorizationOk then return "Unavailable", nil, "EffectAuthorizationUnavailable" end
	if authorized ~= true then
		return self:_recordEffect(match, effectEnvelope.EffectId, fingerprint, "Rejected", nil,
			authorizationReason or "EffectAuthorizationRejected")
	end
	local now = self._now()
	if not isFinite(now) then return "Unavailable", nil, "CombatClockUnavailable" end
	local currentHealth = match.Health[userId]
	if currentHealth == nil then return "Rejected", nil, "TargetHasNoCombatHealth" end
	if currentHealth <= 0 and participant.ParticipationState ~= "Downed"
		and participant.ParticipationState ~= "Eliminated" then
		return "Rejected", nil, "CombatHealthStateMismatch"
	end
	local nextHealth = currentHealth
	if definition.EffectType == "Damage" or definition.EffectType == "DamageAndStatus" then
		nextHealth = math.max(0, currentHealth - definition.Damage)
	end
	local statusPlan = nil
	if definition.EffectType == "Status" or definition.EffectType == "DamageAndStatus" then
		local status = definition.StatusEffect
		local statusMap = match.Statuses[userId]
		local currentStatus = statusMap[status.StatusId]
		local active = currentStatus ~= nil and currentStatus.ExpiresAt > now
		if status.StackPolicy == "RejectIfActive" and active then
			return self:_recordEffect(match, effectEnvelope.EffectId, fingerprint, "Rejected", nil, "StatusAlreadyActive")
		end
		local expiresAt = now + status.DurationSeconds
		if status.StackPolicy == "Refresh" and active then expiresAt = math.max(currentStatus.ExpiresAt, expiresAt) end
		if not active and currentStatus == nil then
			local count = 0
			for _, entry in pairs(statusMap) do if entry.ExpiresAt > now then count += 1 end end
			if count >= match.MaxStatusEffectsPerPlayer then
				return self:_recordEffect(match, effectEnvelope.EffectId, fingerprint, "Rejected", nil, "StatusCapacityReached")
			end
		end
		statusPlan = {
			StatusId = status.StatusId,
			AppliedAt = now,
			ExpiresAt = expiresAt,
			SourceEffectId = effectEnvelope.EffectId,
		}
	end
	local participantTransitionStatus = nil
	if nextHealth <= 0 and currentHealth > 0 then
		if match.DownedEnabled then
			participantTransitionStatus = match.SurvivorStateService:MarkDowned(matchId, userId, effectEnvelope.EffectId)
		else
			participantTransitionStatus = match.SurvivorStateService:MarkEliminated(matchId, userId, "EffectDamage", effectEnvelope.EffectId)
		end
		if participantTransitionStatus ~= "Succeeded" and participantTransitionStatus ~= "AlreadyApplied" then
			local reason = "ParticipantStateTransitionFailed:" .. tostring(participantTransitionStatus)
			if participantTransitionStatus == "Pending" or participantTransitionStatus == "Unavailable" then
				return participantTransitionStatus, nil, reason
			end
			return self:_recordEffect(match, effectEnvelope.EffectId, fingerprint, "Rejected", nil, reason)
		end
	end
	match.Health[userId] = nextHealth
	if statusPlan then match.Statuses[userId][statusPlan.StatusId] = statusPlan end
	match.Revision += 1
	local snapshot = self:_combatSnapshot(match, userId)
	return self:_recordEffect(match, effectEnvelope.EffectId, fingerprint, "Succeeded", snapshot, nil)
end

function Service:GetEffectStatus(matchId: string, effectId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotInitialized" end
	local record = match.Effects[effectId]
	if record == nil then return "NotFound", nil, "EffectNotFound" end
	return "Found", freezeDeep({
		EffectId = effectId,
		Status = record.Status,
		Snapshot = record.Snapshot,
		Reason = record.Reason,
	}), nil
end

function Service:BeginRevive(matchId: string, reviver: any, targetUserId: number, clientRequestId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotInitialized" end
	if not self._isPlayer(reviver) or not isPositiveInteger(reviver.UserId)
		or not isPositiveInteger(targetUserId) or reviver.UserId == targetUserId
		or not nonEmpty(clientRequestId) then
		return "Rejected", nil, "InvalidReviveRequest"
	end
	local requestKey = tostring(reviver.UserId) .. ":" .. clientRequestId
	local fingerprint = stableEncode({ MatchId = matchId, ReviverUserId = reviver.UserId, TargetUserId = targetUserId })
	local previous = match.ReviveRequests[requestKey]
	if previous then
		if previous.Fingerprint ~= fingerprint then return "Conflict", nil, "ReviveRequestConflict" end
		local currentRecord = match.Revives[previous.ReviveOperationId]
		return "AlreadyApplied", freezeDeep(safeCopy(currentRecord or previous.Snapshot)), previous.ReviveOperationId
	end
	if not ACTIVE_COMBAT_PHASES[match.Phase] then return "Rejected", nil, "RevivePhaseNotActive" end
	if not match.ReviveEnabled then return "Rejected", nil, "ReviveDisabled" end
	local reviverStatus, reviverState = match.SurvivorStateService:GetParticipantSnapshot(matchId, reviver.UserId)
	local targetStatus, targetState = match.SurvivorStateService:GetParticipantSnapshot(matchId, targetUserId)
	if reviverStatus ~= "Found" or targetStatus ~= "Found" or reviverState == nil or targetState == nil then
		return "Rejected", nil, "ReviveParticipantStateRejected"
	end
	if reviverState.PhaseRevision ~= match.PhaseRevision
		or targetState.PhaseRevision ~= match.PhaseRevision then
		return "Unavailable", nil, "ParticipantPhaseRevisionMismatch"
	end
	if reviverState.Role ~= "Survivor" or targetState.Role ~= "Survivor"
		or (reviverState.ParticipationState ~= "Active" and reviverState.ParticipationState ~= "Revived")
		or targetState.ParticipationState ~= "Downed" then
		return "Rejected", nil, "ReviveParticipantStateRejected"
	end
	local valid, allowed, reason = pcall(match.ReviveValidator.Validate, match.ReviveValidator,
		{ MatchId = matchId, MapVersion = match.MapVersion, PhaseRevision = match.PhaseRevision }, reviver, targetUserId)
	if not valid then return "Unavailable", nil, "ReviveValidationUnavailable" end
	if allowed == "Pending" then return "Pending", nil, reason or "ReviveValidationPending" end
	if allowed ~= true then return "Rejected", nil, reason or "ReviveValidationRejected" end
	if match.ActiveReviveByTarget[targetUserId] ~= nil then return "Rejected", nil, "TargetAlreadyBeingRevived" end
	local operationIdOk, operationId = pcall(match.OperationIdFactory, matchId, clientRequestId)
	if not operationIdOk or not nonEmpty(operationId) then return "Unavailable", nil, "ReviveOperationIdUnavailable" end
	if match.Revives[operationId] ~= nil then return "Conflict", nil, "ReviveOperationIdCollision" end
	local now = self._now()
	if not isFinite(now) then return "Unavailable", nil, "CombatClockUnavailable" end
	local record = {
		ReviveOperationId = operationId,
		ClientRequestId = clientRequestId,
		ReviverUserId = reviver.UserId,
		TargetUserId = targetUserId,
		StartedAt = now,
		CompletesAt = now + match.ReviveDurationSeconds,
		State = "InProgress",
	}
	match.Revives[operationId] = record
	match.ReviveRequests[requestKey] = {
		Fingerprint = fingerprint,
		ReviveOperationId = operationId,
		Snapshot = freezeDeep(safeCopy(record)),
	}
	match.ActiveReviveByTarget[targetUserId] = operationId
	match.Revision += 1
	return "Succeeded", freezeDeep(safeCopy(record)), operationId
end

function Service:CommitRevive(matchId: string, reviveOperationId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotInitialized" end
	local record = match.Revives[reviveOperationId]
	if record == nil then return "NotFound", nil, "ReviveOperationNotFound" end
	if record.State == "Completed" then return "AlreadyApplied", freezeDeep(safeCopy(record)), nil end
	if record.State == "Cancelled" then return "Rejected", freezeDeep(safeCopy(record)), "ReviveCancelled" end
	if not ACTIVE_COMBAT_PHASES[match.Phase] then
		return "Rejected", freezeDeep(safeCopy(record)), "RevivePhaseNotActive"
	end
	local reviverStatus, reviverState = match.SurvivorStateService:GetParticipantSnapshot(
		matchId, record.ReviverUserId
	)
	local targetStatus, targetState = match.SurvivorStateService:GetParticipantSnapshot(
		matchId, record.TargetUserId
	)
	if reviverStatus ~= "Found" or targetStatus ~= "Found"
		or reviverState == nil or targetState == nil then
		return "Rejected", freezeDeep(safeCopy(record)), "ReviveParticipantStateRejected"
	end
	if reviverState.PhaseRevision ~= match.PhaseRevision
		or targetState.PhaseRevision ~= match.PhaseRevision then
		return "Unavailable", freezeDeep(safeCopy(record)), "ParticipantPhaseRevisionMismatch"
	end
	if reviverState.Role ~= "Survivor" or targetState.Role ~= "Survivor"
		or (reviverState.ParticipationState ~= "Active" and reviverState.ParticipationState ~= "Revived")
		or targetState.ParticipationState ~= "Downed" then
		return "Rejected", freezeDeep(safeCopy(record)), "ReviveParticipantStateRejected"
	end
	local now = self._now()
	if not isFinite(now) then return "Unavailable", nil, "CombatClockUnavailable" end
	if now < record.CompletesAt then return "Pending", freezeDeep(safeCopy(record)), "ReviveNotComplete" end
	local stateStatus, stateSnapshot, stateReason = match.SurvivorStateService:MarkRevived(
		matchId, record.TargetUserId, reviveOperationId
	)
	if stateStatus ~= "Succeeded" and stateStatus ~= "AlreadyApplied" then
		if stateStatus == "Pending" or stateStatus == "Unavailable" then return stateStatus, nil, stateReason end
		return "Rejected", nil, stateReason or "ParticipantReviveTransitionFailed"
	end
	match.Health[record.TargetUserId] = match.ReviveHealth
	record.State = "Completed"
	record.CompletedAt = now
	record.HealthAfter = match.Health[record.TargetUserId]
	record.ParticipantState = stateSnapshot
	match.ActiveReviveByTarget[record.TargetUserId] = nil
	match.Revision += 1
	return "Succeeded", freezeDeep(safeCopy(record)), nil
end

function Service:CancelRevive(matchId: string, reviveOperationId: string, reasonCode: string)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotInitialized" end
	if not nonEmpty(reasonCode) then return "Rejected", nil, "ReasonCodeRequired" end
	local record = match.Revives[reviveOperationId]
	if record == nil then return "NotFound", nil, "ReviveOperationNotFound" end
	if record.State == "Completed" then return "Rejected", freezeDeep(safeCopy(record)), "ReviveAlreadyCompleted" end
	local cancelFingerprint = stableEncode({
		MatchId = matchId,
		ReviveOperationId = reviveOperationId,
		ReasonCode = reasonCode,
	})
	if record.State == "Cancelled" then
		if record.CancelFingerprint ~= cancelFingerprint then return "Conflict", freezeDeep(safeCopy(record)), "ReviveCancellationConflict" end
		return "AlreadyApplied", freezeDeep(safeCopy(record)), nil
	end
	local now = self._now()
	if not isFinite(now) then return "Unavailable", nil, "CombatClockUnavailable" end
	record.State = "Cancelled"
	record.CancelReasonCode = reasonCode
	record.CancelFingerprint = cancelFingerprint
	record.CancelledAt = now
	match.ActiveReviveByTarget[record.TargetUserId] = nil
	match.Revision += 1
	return "Succeeded", freezeDeep(safeCopy(record)), nil
end

function Service:GetReadiness(matchId: string)
	if self._destroyed then return false, "ServiceDestroyed" end
	local match = self._matches[matchId]
	if match == nil then return false, "MatchNotInitialized" end
	return true, nil
end

function Service:DestroyMatch(matchId: string, reason: string?)
	local match = self._matches[matchId]
	if match == nil then return true, nil end
	match.DestroyReason = reason or "MatchDestroyed"
	self._matches[matchId] = nil
	return true, nil
end

function Service:Destroy()
	if self._destroyed then return true, nil end
	self._destroyed = true
	table.clear(self._matches)
	return true, nil
end

return Service
