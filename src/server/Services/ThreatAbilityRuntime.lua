--!strict
-- RUINED SEASON | Production Threat Ability Runtime
-- Injected by ThreatService. Client input is intent only; profile values, target
-- resolution, resources, cooldowns, telegraphs and effects are server-owned.
--
-- Configuration is deliberately fail-closed. No cooldown, damage, range,
-- resource, warning, duration or effect values are defaulted in this module.

local Runtime = {}
Runtime.__index = Runtime

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function isDescendantOf(instance: any, ancestor: any, isInstance: (any) -> boolean): boolean
	if not isInstance(instance) or not isInstance(ancestor) then return false end
	local current = instance
	while current ~= nil do
		if current == ancestor then return true end
		current = current.Parent
	end
	return false
end

local function positive(value: any): boolean
	return finite(value) and value > 0
end

local function nonNegative(value: any): boolean
	return finite(value) and value >= 0
end

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function stableEncode(value: any, ancestors: {[table]: boolean}?): string
	local kind = typeof(value)
	if kind == "nil" then return "nil" end
	if kind == "string" then return "s" .. tostring(#value) .. ":" .. value end
	if kind == "number" then
		if not finite(value) then error("NonFiniteThreatRuntimeValue") end
		return "n" .. string.format("%.17g", value)
	end
	if kind == "boolean" then return if value then "b1" else "b0" end
	if kind ~= "table" then error("UnsupportedThreatRuntimeValue:" .. kind) end
	local seen = ancestors or {}
	if seen[value] then error("CyclicThreatRuntimeValue") end
	seen[value] = true
	local keys = {}
	for key in pairs(value) do
		if typeof(key) ~= "string" and not (typeof(key) == "number" and finite(key)) then
			error("InvalidThreatRuntimeKey")
		end
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	local parts = { "t", tostring(#keys), ":" }
	for _, key in ipairs(keys) do
		table.insert(parts, stableEncode(key, seen))
		table.insert(parts, stableEncode(value[key], seen))
	end
	seen[value] = nil
	return table.concat(parts)
end

local function copyTarget(target: any): any
	if typeof(target) ~= "table" then return nil end
	local ids, seen = {}, {}
	for _, userId in ipairs(target.TargetUserIds or {}) do
		if positive(userId) and userId % 1 == 0 and not seen[userId] then
			seen[userId] = true
			table.insert(ids, userId)
		end
	end
	if #ids == 0 then
		for _, player in ipairs(target.TargetPlayers or {}) do
			if typeof(player) == "Instance" and player:IsA("Player") and not seen[player.UserId] then
				seen[player.UserId] = true
				table.insert(ids, player.UserId)
			end
		end
	end
	table.sort(ids)
	return {
		RegionId = target.RegionId,
		Position = target.Position,
		TargetUserIds = ids,
		TargetingMode = target.TargetingMode,
		TargetFingerprint = target.TargetFingerprint,
	}
end

local function validProfile(profile: any, definition: any, context: any): (boolean, string?)
	if typeof(profile) ~= "table" or profile.CatalogStatus ~= "Approved"
		or profile.NumericTuningApproved ~= true then
		return false, "ThreatAbilityProfileNotApproved"
	end
	if profile.MapId ~= context.MapId or profile.MapVersion ~= context.MapVersion
		or profile.AbilityId ~= definition.AbilityId
		or profile.CatalogVersion ~= definition.CatalogVersion
		or profile.DefinitionVersion ~= definition.DefinitionVersion
		or profile.TargetingMode ~= definition.TargetingMode
		or profile.EffectRoute ~= definition.EffectRoute
		or profile.TelegraphEffectDefinitionId ~= definition.EffectDefinitionId then
		return false, "ThreatAbilityProfileIdentityMismatch"
	end
	if not positive(profile.CooldownSeconds) or not nonNegative(profile.ResourceCost)
		or not positive(profile.TelegraphSeconds) or not positive(profile.ActiveSeconds)
		or not positive(profile.RangeStuds) or not positive(profile.MaxTargets)
		or profile.MaxTargets % 1 ~= 0
		or typeof(profile.RequireLineOfSight) ~= "boolean"
		or (profile.CooldownStartPolicy ~= "OnReservation" and profile.CooldownStartPolicy ~= "OnTelegraphStart" and profile.CooldownStartPolicy ~= "OnEffectCommit")
		or (profile.ResourceConsumptionPolicy ~= "OnReservation" and profile.ResourceConsumptionPolicy ~= "OnTelegraphStart" and profile.ResourceConsumptionPolicy ~= "OnEffectCommit") then
		return false, "ThreatAbilityProfileIncomplete"
	end
	if not nonEmpty(profile.ProfileVersion) or not nonEmpty(profile.TelegraphEffectDefinitionId)
		or not nonEmpty(profile.TelegraphEffectDefinitionVersion)
		or typeof(profile.AllowedRegionIds) ~= "table" or #profile.AllowedRegionIds == 0 then
		return false, "ThreatTelegraphOrTargetProfileMissing"
	end
	if definition.AbilityId == "HF_POUNCE" or definition.AbilityId == "AF_RIPPER_CHARGE" then
		local movement = profile.MovementParameters
		local expectedMode = if definition.AbilityId == "HF_POUNCE" then "Pounce" else "Charge"
		if typeof(movement) ~= "table" or movement.Mode ~= expectedMode
			or not positive(movement.Speed) or not positive(movement.MaxTravelStuds)
			or not nonNegative(movement.VerticalSpeed)
			or (movement.DirectionMode ~= "Horizontal" and movement.DirectionMode ~= "Full3D") then
			return false, "ThreatEmbodiedMovementProfileMissing"
		end
	end
	if profile.EffectRoute == "MapHazard" or profile.EffectRoute == "Movement" then
		if profile.EffectDefinitionId ~= definition.EffectDefinitionId
			or not nonEmpty(profile.EffectDefinitionVersion) then
			return false, "ThreatMapEffectProfileMissing"
		end
	if definition.AbilityId == "HF_ROOT_SNARE" then
		local parameters = profile.EffectParameters
		if typeof(parameters) ~= "table" or not positive(parameters.TargetWalkSpeed) then
			return false, "ThreatRootSnareTuningMissing"
		end
	end
	elseif profile.EffectRoute == "Combat" then
		if not nonEmpty(profile.CombatEffectDefinitionId)
			or not nonEmpty(profile.CombatEffectDefinitionVersion)
			or (profile.TargetRole ~= "Survivor" and profile.TargetRole ~= "Threat") then
			return false, "ThreatCombatEffectProfileMissing"
		end
	elseif profile.EffectRoute ~= "ThreatIntel" then
		return false, "UnsupportedThreatEffectRoute"
	end
	return true, nil
end

local function findPlayer(players: any, userId: number): any?
	if players == nil or typeof(players.GetPlayerByUserId) ~= "function" then return nil end
	local player = players:GetPlayerByUserId(userId)
	if player == nil or player.Parent ~= players then return nil end
	return player
end

function Runtime.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.RoleService ~= nil, "RoleServiceRequired")
	assert(dependencies.MapHazardService ~= nil, "MapHazardServiceRequired")
	assert(dependencies.CombatService ~= nil, "CombatServiceRequired")
	assert(typeof(dependencies.MovementService) == "table", "ThreatMovementServiceRequired")
	assert(typeof(dependencies.MovementService.SetMatchPaused) == "function", "ThreatMovementPauseRequired")
	assert(typeof(dependencies.AbilityConfigProvider) == "table", "AbilityConfigProviderRequired")
	assert(typeof(dependencies.AbilityConfigProvider.GetAbilityProfile) == "function", "GetAbilityProfileRequired")
	assert(typeof(dependencies.AbilityConfigProvider.GetResourcePolicy) == "function", "GetResourcePolicyRequired")
	assert(typeof(dependencies.TargetResolver) == "table", "ThreatTargetResolverRequired")
	assert(typeof(dependencies.TargetResolver.ResolveTarget) == "function", "ResolveTargetRequired")
	assert(typeof(dependencies.TargetResolver.GetCoarseIntel) == "function", "GetCoarseIntelRequired")
	assert(typeof(dependencies.Now) == "function", "MonotonicClockRequired")
	assert(typeof(dependencies.Clock) == "function", "WallClockRequired")
	return setmetatable({
		_players = dependencies.Players,
		_roles = dependencies.RoleService,
		_hazards = dependencies.MapHazardService,
		_combat = dependencies.CombatService,
		_movement = dependencies.MovementService,
		_config = dependencies.AbilityConfigProvider,
		_targets = dependencies.TargetResolver,
		_now = dependencies.Now,
		_clock = dependencies.Clock,
		_isInstance = dependencies.IsInstance or function(value)
			return typeof(value) == "Instance"
		end,
		_isPlayer = dependencies.IsPlayer or function(player)
			return typeof(player) == "Instance" and player:IsA("Player")
				and player.Parent == dependencies.Players
		end,
		_matches = {},
		_destroyed = false,
	}, Runtime)
end

function Runtime:_getMatch(context: any, threatUserId: number)
	local matchId = context and context.MatchId
	if not nonEmpty(matchId) then return nil, "InvalidMatchContext" end
	local existing = self._matches[matchId]
	if existing ~= nil then
		if existing.MapId ~= context.MapId or existing.MapVersion ~= context.MapVersion
			or existing.RosterRevision ~= context.RosterRevision or existing.ThreatUserId ~= threatUserId
			or existing.ControllerMode ~= context.ControllerMode then
			return nil, "ThreatRuntimeContextConflict"
		end
		return existing, nil
	end
	local status, policy, reason = self._config:GetResourcePolicy(
		context.MapId, context.MapVersion, threatUserId
	)
	if status ~= "Found" or typeof(policy) ~= "table" then
		return nil, reason or "ThreatResourcePolicyUnavailable"
	end
	if policy.PolicyStatus ~= "Approved" or policy.NumericTuningApproved ~= true
		or not nonEmpty(policy.PolicyVersion) or not nonNegative(policy.InitialBalance)
		or not positive(policy.MaximumBalance) or policy.InitialBalance > policy.MaximumBalance
		or not nonNegative(policy.RegenerationPerSecond) then
		return nil, "ThreatResourcePolicyNotApproved"
	end
	local now = self._now()
	if not finite(now) then return nil, "ThreatRuntimeClockUnavailable" end
	local match = {
		MatchId = matchId,
		MapId = context.MapId,
		MapVersion = context.MapVersion,
		RosterRevision = context.RosterRevision,
		ThreatUserId = threatUserId,
		ControllerMode = context.ControllerMode,
		IsPaused = false,
		PausedAt = nil,
		Revision = 1,
		ResourcePolicy = policy,
		Balance = policy.InitialBalance,
		LastRegeneratedAt = now,
		Reservations = {},
		Effects = {},
		Cooldowns = {},
		Destroyed = false,
	}
	self._matches[matchId] = match
	return match, nil
end

function Runtime:_refreshResource(match: any)
	local now = self._now()
	if not finite(now) or now < match.LastRegeneratedAt then return false, "ThreatResourceClockInvalid" end
	if match.IsPaused == true then return true, nil end
	local elapsed = now - match.LastRegeneratedAt
	match.Balance = math.min(match.ResourcePolicy.MaximumBalance,
		match.Balance + elapsed * match.ResourcePolicy.RegenerationPerSecond)
	match.LastRegeneratedAt = now
	return true, nil
end

function Runtime:SetMatchPaused(matchId: string, paused: boolean)
	if self._destroyed then return false, "ServiceDestroyed" end
	if not nonEmpty(matchId) or typeof(paused) ~= "boolean" then
		return false, "InvalidPauseContext"
	end
	local match = self._matches[matchId]
	if match == nil or match.Destroyed then return false, "MatchNotInitialized" end
	if match.IsPaused == paused then return true, nil end
	local now = self._now()
	if not finite(now) then return false, "ThreatResourceClockUnavailable" end
	if paused then
		local refreshed, refreshReason = self:_refreshResource(match)
		if not refreshed then return false, refreshReason end
		now = self._now()
		if not finite(now) or now < match.LastRegeneratedAt then return false, "ThreatPauseClockInvalid" end
		if match.ControllerMode == "EmbodiedHunter" then
			local movementPaused, movementReason = self._movement:SetMatchPaused(matchId, true)
			if movementPaused ~= true then return false, movementReason or "ThreatMovementPausePending" end
		end
		match.IsPaused = true
		match.PausedAt = now
		match.Revision += 1
		return true, nil
	end
	local pausedAt = match.PausedAt
	if not finite(pausedAt) or now < pausedAt then return false, "ThreatPauseClockInvalid" end
	local pausedDuration = now - pausedAt
	-- Validate and stage every cooldown before unfreezing movement. A malformed
	-- ledger must never leave the embodied controller moving while this runtime
	-- still reports IsPaused=true.
	local adjustedCooldowns = {}
	for cooldownKey, untilAt in pairs(match.Cooldowns) do
		if not finite(untilAt) then return false, "ThreatCooldownClockInvalid" end
		local adjusted = if untilAt > pausedAt then untilAt + pausedDuration else untilAt
		if not finite(adjusted) then return false, "ThreatCooldownClockOverflow" end
		adjustedCooldowns[cooldownKey] = adjusted
	end
	if match.ControllerMode == "EmbodiedHunter" then
		local movementResumed, movementReason = self._movement:SetMatchPaused(matchId, false)
		if movementResumed ~= true then return false, movementReason or "ThreatMovementResumePending" end
	end
	for cooldownKey, adjusted in pairs(adjustedCooldowns) do
		match.Cooldowns[cooldownKey] = adjusted
	end
	match.LastRegeneratedAt = now
	match.PausedAt = nil
	match.IsPaused = false
	match.Revision += 1
	return true, nil
end

function Runtime:_loadProfile(context: any, definition: any)
	local status, profile, reason = self._config:GetAbilityProfile(
		context.MapId, context.MapVersion, definition.AbilityId,
		definition.CatalogVersion, definition.DefinitionVersion
	)
	if status ~= "Found" or typeof(profile) ~= "table" then
		return nil, reason or "ThreatAbilityProfileUnavailable"
	end
	local valid, validationReason = validProfile(profile, definition, context)
	if not valid then return nil, validationReason end
	return profile, nil
end

function Runtime:_applyChargePoint(match: any, reservation: any, point: string)
	local profile = reservation.Profile
	if profile.ResourceConsumptionPolicy == point and reservation.ResourceState == "Reserved" then
		reservation.ResourceState = "Consumed"
	end
	if profile.CooldownStartPolicy == point and reservation.CooldownCharged ~= true then
		local now = self._now()
		if not finite(now) then return false, "ThreatRuntimeClockUnavailable" end
		match.Cooldowns[reservation.CooldownKey] = now + profile.CooldownSeconds
		reservation.CooldownCharged = true
	end
	return true, nil
end

function Runtime:_finalizeCommit(match: any, reservation: any)
	local charged, reason = self:_applyChargePoint(match, reservation, "OnEffectCommit")
	if not charged then return false, reason end
	reservation.State = "Committed"
	return true, nil
end

function Runtime:ValidateMapReadiness(context: any, definitions: {any})
	if self._destroyed then return false, "ServiceDestroyed" end
	if typeof(context) ~= "table" or typeof(definitions) ~= "table" or #definitions == 0 then
		return false, "InvalidThreatMapReadinessContext"
	end
	local match, matchReason = self:_getMatch(context, context.ThreatUserId)
	if match == nil then return false, matchReason or "ThreatResourcePolicyUnavailable" end
	local profiles = {}
	local seen = {}
	local sharedCooldownStartPolicy = nil
	for _, definition in ipairs(definitions) do
		if typeof(definition) ~= "table" or not nonEmpty(definition.AbilityId) or seen[definition.AbilityId] then
			return false, "InvalidThreatAbilityReadinessDefinition"
		end
		seen[definition.AbilityId] = true
		local profile, profileReason = self:_loadProfile(context, definition)
		if profile == nil then return false, profileReason or "ThreatAbilityProfileUnavailable" end
		local requiresActiveMapEffect = profile.EffectRoute == "MapHazard" or profile.EffectRoute == "Movement"
		local effectReady, effectReason = self._hazards:ValidateEffectDefinition(
			context.MatchId, profile.TelegraphEffectDefinitionId, requiresActiveMapEffect
		)
		if effectReady ~= true then return false, effectReason or ("ThreatTelegraphEffectMissing:" .. definition.AbilityId) end
		if sharedCooldownStartPolicy == nil then
			sharedCooldownStartPolicy = profile.CooldownStartPolicy
		elseif sharedCooldownStartPolicy ~= profile.CooldownStartPolicy then
			return false, "ThreatCooldownChargePointMustBeSharedAcrossArchetypes"
		end
		table.insert(profiles, profile)
	end
	if typeof(self._targets.ValidateMapContext) ~= "function" then
		return false, "ThreatTargetResolverMapValidationMissing"
	end
	local targetReady, targetReason = self._targets:ValidateMapContext(context, profiles)
	if targetReady ~= true then return false, targetReason or "ThreatTargetMapNotReady" end
	if context.ControllerMode == "EmbodiedHunter" then
		local movementInitialized, _, movementInitReason = self._movement:InitializeMatch(context, context.MapContext)
		if movementInitialized ~= true then return false, movementInitReason or "ThreatMovementInitializationFailed" end
		local movementReady, movementReason = self._movement:GetReadiness(context.MatchId)
		if movementReady ~= true then return false, movementReason or "ThreatMovementServiceNotReady" end
	end
	local hazardSnapshot, hazardReason = self._hazards:GetReadiness(context.MatchId)
	if typeof(hazardSnapshot) ~= "table" or hazardSnapshot.PendingEffectCount ~= 0 then
		return false, hazardReason or "MapHazardServiceNotReady"
	end
	local combatReady, combatReason = self._combat:GetReadiness(context.MatchId)
	if combatReady ~= true then return false, combatReason or "CombatServiceNotReady" end
	return true, {
		MatchId = context.MatchId,
		MapId = context.MapId,
		MapVersion = context.MapVersion,
		AbilityProfileCount = #profiles,
		CooldownStartPolicy = sharedCooldownStartPolicy,
		ResourcePolicyVersion = match.ResourcePolicy.PolicyVersion,
	}
end

function Runtime:ValidateAndReserve(context: any, player: any, definition: any, aimHint: any,
	clientRequestId: string, abilityRequestId: string, effectId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	if typeof(context) ~= "table" or not nonEmpty(context.MatchId)
		or not nonEmpty(context.MapId) or not nonEmpty(context.MapVersion)
		or not positive(context.PhaseRevision) or not positive(context.RosterRevision)
		or not self._isPlayer(player) or not positive(context.ThreatUserId) or player.UserId ~= context.ThreatUserId
		or typeof(definition) ~= "table" or not nonEmpty(definition.AbilityId)
		or not nonEmpty(clientRequestId)
		or not nonEmpty(abilityRequestId) or not nonEmpty(effectId) then
		return "Rejected", nil, "InvalidThreatReservationContext"
	end
	if definition.MapId ~= context.MapId or not table.find(definition.ActivationPhaseAllowlist, context.Phase) then
		return "Rejected", nil, "ThreatAbilityMapOrPhaseMismatch"
	end
	local roleOk, isThreat = pcall(self._roles.IsThreat, self._roles, player)
	if not roleOk then return "Unavailable", nil, "ThreatRoleValidationUnavailable" end
	if isThreat ~= true then return "Rejected", nil, "ThreatControllerRequired" end
	local match, matchReason = self:_getMatch(context, player.UserId)
	if match == nil then return "Unavailable", nil, matchReason end
	if match.IsPaused == true then return "Rejected", nil, "MatchPaused" end
	local profile, profileReason = self:_loadProfile(context, definition)
	if profile == nil then return "Unavailable", nil, profileReason end
	local targetOk, target, targetReason = pcall(
		self._targets.ResolveTarget, self._targets, context, player, definition, aimHint, profile
	)
	if not targetOk then return "Unavailable", nil, "ThreatTargetResolutionUnavailable" end
	if typeof(target) ~= "table" or not nonEmpty(target.RegionId)
		or not self._isInstance(target.RegionInstance)
		or typeof(context.MapContext) ~= "table"
		or not self._isInstance(context.MapContext.HazardZones)
		or not isDescendantOf(target.RegionInstance, context.MapContext.HazardZones, self._isInstance)
		or (target.RegionInstance:GetAttribute("RegionId") or target.RegionInstance.Name) ~= target.RegionId then
		return "Rejected", nil, targetReason or "ThreatTargetNotInActiveMap"
	end
	local targetPlayers = target.TargetPlayers or {}
	if typeof(targetPlayers) ~= "table" or #targetPlayers > profile.MaxTargets then
		return "Rejected", nil, "ThreatTargetSetInvalid"
	end
	local targetIds, seen = {}, {}
	for _, candidate in ipairs(targetPlayers) do
		if not self._isPlayer(candidate) or seen[candidate.UserId] then
			return "Rejected", nil, "ThreatTargetSetInvalid"
		end
		local targetRoleOk, targetRoleMatches = pcall(function()
			if profile.TargetRole == "Survivor" then return self._roles:IsSurvivor(candidate) end
			if profile.TargetRole == "Threat" then return self._roles:IsThreat(candidate) end
			return false
		end)
		if not targetRoleOk or targetRoleMatches ~= true then
			return "Rejected", nil, "ThreatTargetRoleMismatch"
		end
		seen[candidate.UserId] = true
		table.insert(targetIds, candidate.UserId)
	end
	table.sort(targetIds)
	local now = self._now()
	if not finite(now) then return "Unavailable", nil, "ThreatRuntimeClockUnavailable" end
	local cooldownKey = tostring(player.UserId) .. ":" .. definition.AbilityId
	if now < (match.Cooldowns[cooldownKey] or 0) then
		return "Rejected", nil, "AbilityOnCooldown"
	end
	local resourceOk, resourceReason = self:_refreshResource(match)
	if not resourceOk then return "Unavailable", nil, resourceReason end
	if match.Balance < profile.ResourceCost then return "Rejected", nil, "InsufficientThreatResource" end
	local fingerprintOk, fingerprint = pcall(stableEncode, {
		MatchId = context.MatchId, MapId = context.MapId, MapVersion = context.MapVersion,
		UserId = player.UserId, AbilityId = definition.AbilityId,
		AbilityRequestId = abilityRequestId, EffectId = effectId,
		PhaseRevision = context.PhaseRevision, Target = copyTarget(target),
		ProfileVersion = profile.ProfileVersion, ResourceCost = profile.ResourceCost,
	})
	if not fingerprintOk then return "Rejected", nil, tostring(fingerprint) end
	local previous = match.Reservations[abilityRequestId]
	if previous ~= nil then
		if previous.Fingerprint ~= fingerprint then return "Conflict", nil, "ThreatReservationPayloadConflict" end
		return "AlreadyApplied", previous, nil
	end
	match.Balance -= profile.ResourceCost
	local reservation = {
		MatchId = context.MatchId,
		MapId = context.MapId,
		MapVersion = context.MapVersion,
		UserId = player.UserId,
		AbilityId = definition.AbilityId,
		AbilityRequestId = abilityRequestId,
		EffectId = effectId,
		PhaseRevision = context.PhaseRevision,
		Fingerprint = fingerprint,
		Profile = profile,
		Target = copyTarget(target),
		TargetPlayers = targetPlayers,
		CombatOperations = {},
		ResourceCost = profile.ResourceCost,
		ResourceState = "Reserved",
		CooldownKey = cooldownKey,
		CooldownCharged = false,
		State = "Reserved",
		TelegraphEffectId = effectId .. ":telegraph",
		CreatedAt = now,
	}
	match.Reservations[abilityRequestId] = reservation
	local charged, chargeReason = self:_applyChargePoint(match, reservation, "OnReservation")
	if not charged then return "Unavailable", nil, chargeReason end
	return "Succeeded", reservation, nil
end

function Runtime:StartTelegraph(context: any, player: any, definition: any, reservation: any,
	abilityRequestId: string, effectId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	local match = self._matches[context.MatchId]
	if match == nil or reservation == nil or reservation.State ~= "Reserved"
		or reservation.AbilityRequestId ~= abilityRequestId or reservation.EffectId ~= effectId then
		return "Rejected", nil, "ThreatReservationMissing"
	end
	if match.IsPaused == true then return "Rejected", nil, "MatchPaused" end
	if reservation.PhaseRevision ~= context.PhaseRevision then
		return "Rejected", nil, "StaleThreatPhaseRevision"
	end
	if reservation.TelegraphSnapshot ~= nil then
		local charged, chargeReason = self:_applyChargePoint(match, reservation, "OnTelegraphStart")
		if not charged then return "Unavailable", reservation.TelegraphSnapshot, chargeReason end
		return "AlreadyApplied", reservation.TelegraphSnapshot, nil
	end
	local profile = reservation.Profile
	local now = self._clock()
	if not finite(now) then return "Unavailable", nil, "ThreatWallClockUnavailable" end
	local expiresAt = now + profile.TelegraphSeconds
	local signature = table.concat({ context.MatchId, tostring(player.UserId), definition.AbilityId,
		reservation.Target.RegionId, abilityRequestId }, "|")
	local fingerprint = self._hazards.CreateEffectFingerprint(
		context.MatchId, context.MapId, context.MapVersion,
		profile.TelegraphEffectDefinitionId, reservation.Target.RegionId,
		"Warning", expiresAt, signature
	)
	local status, snapshot, reason = self._hazards:ApplyHazard(context.MatchId, {
		EffectId = reservation.TelegraphEffectId,
		MatchId = context.MatchId,
		MapId = context.MapId,
		MapVersion = context.MapVersion,
		EffectDefinitionId = profile.TelegraphEffectDefinitionId,
		TargetId = reservation.Target.RegionId,
		State = "Warning",
		ExpiresAt = expiresAt,
		PayloadFingerprint = fingerprint,
		PayloadSignature = signature,
		SourceUserId = player.UserId,
	})
	if status ~= "Succeeded" and status ~= "AlreadyApplied" then
		return status, nil, reason or "ThreatTelegraphCreationFailed"
	end
	reservation.TelegraphSnapshot = {
		EffectId = reservation.TelegraphEffectId,
		RegionId = reservation.Target.RegionId,
		StartedAt = now,
		EndsAt = expiresAt,
		DurationSeconds = profile.TelegraphSeconds,
		HazardSnapshot = snapshot,
	}
	local charged, chargeReason = self:_applyChargePoint(match, reservation, "OnTelegraphStart")
	if not charged then return "Unavailable", reservation.TelegraphSnapshot, chargeReason end
	return "Succeeded", reservation.TelegraphSnapshot, nil
end

function Runtime:_applyMapEffect(context: any, player: any, definition: any, reservation: any)
	local profile = reservation.Profile
	local now = self._clock()
	if not finite(now) then return "Unavailable", nil, "ThreatWallClockUnavailable" end
	local expiresAt = now + profile.ActiveSeconds
	local signature = table.concat({ tostring(player.UserId), definition.AbilityId,
		reservation.Target.RegionId, reservation.AbilityRequestId,
		stableEncode(profile.EffectParameters or {}) }, "|")
	local fingerprint = self._hazards.CreateEffectFingerprint(
		context.MatchId, context.MapId, context.MapVersion,
		profile.EffectDefinitionId, reservation.Target.RegionId,
		"Active", expiresAt, signature
	)
	return self._hazards:ApplyHazard(context.MatchId, {
		EffectId = reservation.EffectId,
		MatchId = context.MatchId,
		MapId = context.MapId,
		MapVersion = context.MapVersion,
		EffectDefinitionId = profile.EffectDefinitionId,
		TargetId = reservation.Target.RegionId,
		State = "Active",
		ExpiresAt = expiresAt,
		PayloadFingerprint = fingerprint,
		PayloadSignature = signature,
		SourceUserId = player.UserId,
		TargetUserIds = reservation.Target.TargetUserIds,
		TargetWalkSpeed = profile.EffectParameters and profile.EffectParameters.TargetWalkSpeed or nil,
		EffectParameters = profile.EffectParameters,
	})
end

function Runtime:_applyCombatEffect(context: any, player: any, definition: any, reservation: any)
	local profile = reservation.Profile
	local results, appliedCount, skippedCount = {}, 0, 0
	reservation.CombatOperations = reservation.CombatOperations or {}
	for _, userId in ipairs(reservation.Target.TargetUserIds) do
		local childEffectId = reservation.EffectId .. ":" .. tostring(userId)
		local operation = reservation.CombatOperations[userId]
		if operation ~= nil and operation.Status == "Succeeded" then
			appliedCount += 1
			table.insert(results, { UserId = userId, Snapshot = operation.Snapshot })
		elseif operation ~= nil and operation.Status == "Rejected" then
			skippedCount += 1
			table.insert(results, { UserId = userId, Status = "SkippedIneligible", Reason = operation.Reason })
		else
			local targetPlayer = findPlayer(self._players, userId)
			if operation == nil and targetPlayer == nil then
				skippedCount += 1
				table.insert(results, { UserId = userId, Status = "SkippedDisconnected" })
			elseif operation == nil then
				local targetRoleOk, targetRoleMatches = pcall(function()
					if profile.TargetRole == "Survivor" then return self._roles:IsSurvivor(targetPlayer) end
					if profile.TargetRole == "Threat" then return self._roles:IsThreat(targetPlayer) end
					return false
				end)
				if not targetRoleOk then return "Unavailable", { TargetResults = results }, "ThreatTargetRoleValidationUnavailable" end
				if targetRoleMatches ~= true then
					skippedCount += 1
					table.insert(results, { UserId = userId, Status = "SkippedIneligible" })
				else
					local fingerprint = stableEncode({
						MatchId = context.MatchId,
						MapVersion = context.MapVersion,
						PhaseRevision = context.PhaseRevision,
						RosterRevision = context.RosterRevision,
						ParentEffectId = reservation.EffectId,
						ChildEffectId = childEffectId,
						TargetUserId = userId,
						EffectDefinitionId = profile.CombatEffectDefinitionId,
						EffectDefinitionVersion = profile.CombatEffectDefinitionVersion,
					})
					operation = { Fingerprint = fingerprint, EffectId = childEffectId, Status = "Pending" }
					reservation.CombatOperations[userId] = operation
					reservation.PartialCommit = true
					local applyOk, status, snapshot, reason = pcall(
						self._combat.ApplyEffect,
						self._combat,
						context.MatchId,
						targetPlayer,
						{
							EffectId = childEffectId,
							EffectDefinitionId = profile.CombatEffectDefinitionId,
							EffectDefinitionVersion = profile.CombatEffectDefinitionVersion,
							SourceContext = {
								SourceService = "ThreatService",
								SourceUserId = player.UserId,
								AbilityId = definition.AbilityId,
								AbilityRequestId = reservation.AbilityRequestId,
								ParentEffectId = reservation.EffectId,
								TargetUserId = userId,
							},
							MapVersion = context.MapVersion,
							PhaseRevision = context.PhaseRevision,
						}
					)
					if not applyOk then
						return "Pending", { TargetResults = results }, "ThreatCombatEffectOutcomeUncertain"
					elseif status == "Succeeded" or status == "AlreadyApplied" then
						operation.Status = "Succeeded"
						operation.Snapshot = snapshot
						appliedCount += 1
						table.insert(results, { UserId = userId, Snapshot = snapshot })
					elseif status == "Rejected" then
						operation.Status = "Rejected"
						operation.Reason = reason
						if profile.MovementParameters == nil then
							local hasPartialOperation = false
						for _, prior in pairs(reservation.CombatOperations) do
							if prior.Status == "Pending" or prior.Status == "Succeeded" then hasPartialOperation = true break end
						end
						reservation.PartialCommit = hasPartialOperation
						end
						skippedCount += 1
						table.insert(results, { UserId = userId, Status = "SkippedIneligible", Reason = reason })
					elseif status == "Conflict" then
						return "Conflict", { TargetResults = results }, reason or "ThreatCombatEffectIdentityConflict"
					else
						return "Pending", { TargetResults = results }, reason or "ThreatCombatEffectOutcomeUncertain"
					end
				end
			else
				-- A prior ApplyEffect call may have mutated health before failing to
				-- record its ledger entry. Never replay it when status is NotFound.
				local statusOk, status, recordSnapshot, reason = pcall(
					self._combat.GetEffectStatus, self._combat, context.MatchId, childEffectId
				)
				if not statusOk then return "Pending", { TargetResults = results }, "ThreatCombatEffectReconciliationUnavailable" end
				if status == "Found" and typeof(recordSnapshot) == "table" then
					if recordSnapshot.Status == "Succeeded" or recordSnapshot.Status == "AlreadyApplied" then
						operation.Status = "Succeeded"
						operation.Snapshot = recordSnapshot.Snapshot
						appliedCount += 1
						table.insert(results, { UserId = userId, Snapshot = recordSnapshot.Snapshot })
					elseif recordSnapshot.Status == "Rejected" then
						operation.Status = "Rejected"
						operation.Reason = recordSnapshot.Reason
						skippedCount += 1
						table.insert(results, { UserId = userId, Status = "SkippedIneligible", Reason = recordSnapshot.Reason })
					else
						return "Pending", { TargetResults = results }, "ThreatCombatEffectOutcomeUncertain"
					end
				elseif status == "Conflict" then
					return "Conflict", { TargetResults = results }, reason or "ThreatCombatEffectIdentityConflict"
				else
					return "Pending", { TargetResults = results }, reason or "ThreatCombatEffectOutcomeUncertain"
				end
			end
		end
	end
	if appliedCount == 0 and skippedCount > 0 then
		return "Rejected", { TargetResults = results }, "NoThreatCombatTargetsCommitted"
	end
	return "Succeeded", { TargetResults = results, AppliedCount = appliedCount, SkippedCount = skippedCount }, nil
end

function Runtime:CommitEffect(context: any, player: any, definition: any, reservation: any,
	abilityRequestId: string, effectId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	local match = self._matches[context.MatchId]
	if match == nil or reservation == nil or reservation.AbilityRequestId ~= abilityRequestId
		or reservation.EffectId ~= effectId then
		return "Rejected", nil, "ThreatReservationMissing"
	end
	local previous = match.Effects[effectId]
	if previous ~= nil then
		if previous.Fingerprint ~= reservation.Fingerprint then return "Conflict", nil, "ThreatEffectPayloadConflict" end
		if previous.Status == "Succeeded" then return "AlreadyApplied", previous.Snapshot, nil end
		if previous.Status == "Rejected" then return "Rejected", previous.Snapshot, previous.Reason end
		if previous.Status == "Conflict" then return "Conflict", previous.Snapshot, previous.Reason end
	end
	if match.IsPaused == true then return "Pending", nil, "MatchPaused" end
	if reservation.PhaseRevision ~= context.PhaseRevision then
		return "Rejected", nil, "StaleThreatPhaseRevision"
	end
	if reservation.State == "Released" then return "Rejected", nil, "ThreatReservationReleased" end
	local telegraphStatus, _, telegraphReason = self._hazards:ClearHazard(
		context.MatchId, reservation.TelegraphEffectId, "TelegraphCommitted"
	)
	if telegraphStatus ~= "Succeeded" and telegraphStatus ~= "AlreadyApplied" and telegraphStatus ~= "Rejected" then
		return telegraphStatus, nil, telegraphReason or "ThreatTelegraphCleanupPending"
	end
	local profile = reservation.Profile
	local status, snapshot, reason
	if profile.EffectRoute == "MapHazard" or profile.EffectRoute == "Movement" then
		status, snapshot, reason = self:_applyMapEffect(context, player, definition, reservation)
	elseif profile.EffectRoute == "Combat" then
		local movementSnapshot = nil
		if profile.MovementParameters ~= nil then
			local movementEffectId = effectId .. ":movement"
			local movementFingerprint = reservation.Fingerprint .. ":movement"
			local movementStatus, movementRecord, movementReason
			if reservation.PartialCommit == true then
				movementStatus, movementRecord, movementReason = self._movement:GetMovementStatus(
					context.MatchId, movementEffectId, movementFingerprint
				)
				if movementStatus == "NotFound" then
					return "Pending", nil, "ThreatMovementCommitUncertain"
				end
			else
				movementStatus, movementRecord, movementReason = self._movement:ApplyMovement(
					context.MatchId,
					context.MapVersion,
					context.PhaseRevision,
					player,
					movementEffectId,
					movementFingerprint,
					reservation.Target.Position,
					profile.MovementParameters
				)
			end
			if movementStatus ~= "Succeeded" and movementStatus ~= "AlreadyApplied" and movementStatus ~= "Found" then
				if movementStatus == "Pending" or movementStatus == "Conflict" then reservation.PartialCommit = true end
				return movementStatus, movementRecord, movementReason or "ThreatMovementCommitPending"
			end
			reservation.PartialCommit = true
			movementSnapshot = movementRecord and movementRecord.Snapshot or movementRecord
			local movementFinalized, movementFinalizeReason = self:_finalizeCommit(match, reservation)
			if not movementFinalized then return "Unavailable", movementSnapshot, movementFinalizeReason end
		end
		local combatStatus, combatSnapshot, combatReason = self:_applyCombatEffect(context, player, definition, reservation)
		if movementSnapshot ~= nil then
			if combatStatus == "Rejected" then
				status = "Succeeded"
				snapshot = { Movement = movementSnapshot, Combat = { Status = "NoEligibleTargets", Reason = combatReason } }
			elseif combatStatus == "Succeeded" or combatStatus == "AlreadyApplied" then
				status = "Succeeded"
				snapshot = { Movement = movementSnapshot, Combat = combatSnapshot }
			else
				status, snapshot, reason = combatStatus, { Movement = movementSnapshot, Combat = combatSnapshot }, combatReason
			end
		else
			status, snapshot, reason = combatStatus, combatSnapshot, combatReason
		end
	elseif profile.EffectRoute == "ThreatIntel" then
		local ok, intel, intelReason = pcall(
			self._targets.GetCoarseIntel, self._targets, context, player, definition, reservation.Target, profile
		)
		if not ok then return "Unavailable", nil, "ThreatIntelResolutionUnavailable" end
		if typeof(intel) ~= "table" then return "Unavailable", nil, intelReason or "ThreatIntelUnavailable" end
		status, snapshot, reason = "Succeeded", intel, nil
	else
		return "Rejected", nil, "UnsupportedThreatEffectRoute"
	end
	if status == "Succeeded" or status == "AlreadyApplied" then
		local finalized, finalizeReason = self:_finalizeCommit(match, reservation)
		if not finalized then return "Unavailable", snapshot, finalizeReason end
		match.Effects[effectId] = { Fingerprint = reservation.Fingerprint, Status = "Succeeded", Snapshot = snapshot }
		return status, snapshot, nil
	end
	match.Effects[effectId] = { Fingerprint = reservation.Fingerprint, Status = status, Snapshot = snapshot, Reason = reason }
	return status, snapshot, reason
end

function Runtime:GetEffectStatus(matchId: string, effectId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotInitialized" end
	local record = match.Effects[effectId]
	if record ~= nil and (record.Status == "Succeeded"
		or record.Status == "Rejected" or record.Status == "Conflict") then
		-- These are terminal/identity outcomes already recorded for this exact
		-- EffectId. Do not fall through to route-specific "not found" handling:
		-- that would replay a deterministic rejection as a fresh mutation.
		return "Found", {
			Status = record.Status,
			Snapshot = record.Snapshot,
			Reason = record.Reason,
		}, nil
	end
	local reservation = nil
	for _, candidate in pairs(match.Reservations) do
		if candidate.EffectId == effectId then reservation = candidate break end
	end
	if reservation == nil then return "NotFound", nil, "ThreatEffectNotFound" end
	if reservation.Profile.EffectRoute == "MapHazard" or reservation.Profile.EffectRoute == "Movement" then
		local status, snapshot, reason = self._hazards:GetHazardStatus(matchId, effectId)
		if status == "Succeeded" or status == "AlreadyApplied" then
			local finalized, finalizeReason = self:_finalizeCommit(match, reservation)
			if not finalized then return "Unavailable", nil, finalizeReason end
			match.Effects[effectId] = { Fingerprint = reservation.Fingerprint, Status = "Succeeded", Snapshot = snapshot }
			return "Found", { Status = "Succeeded", Snapshot = snapshot }, nil
		end
		if status == "Pending" and typeof(self._hazards.ReconcilePendingHazard) == "function" then
			local reconcileOk, reconcileStatus = pcall(
				self._hazards.ReconcilePendingHazard,
				self._hazards,
				matchId,
				effectId,
				"ThreatEffectStatusReconciliation"
			)
			if reconcileOk and (reconcileStatus == "Succeeded" or reconcileStatus == "AlreadyReconciled") then
				status, snapshot, reason = self._hazards:GetHazardStatus(matchId, effectId)
			end
		end
		if status == "Succeeded" or status == "AlreadyApplied" then
			local finalized, finalizeReason = self:_finalizeCommit(match, reservation)
			if not finalized then return "Unavailable", nil, finalizeReason end
			match.Effects[effectId] = { Fingerprint = reservation.Fingerprint, Status = "Succeeded", Snapshot = snapshot }
			return "Found", { Status = "Succeeded", Snapshot = snapshot }, nil
		end
		if status == "Rejected" then return "NotFound", nil, reason end
		return status, nil, reason
	elseif reservation.Profile.EffectRoute == "Combat" then
		local movementSnapshot = nil
		if reservation.Profile.MovementParameters ~= nil then
			local movementStatus, movementRecord, movementReason = self._movement:GetMovementStatus(
				matchId, effectId .. ":movement", reservation.Fingerprint .. ":movement"
			)
			if movementStatus == "NotFound" then
				if reservation.PartialCommit == true then
					return "Pending", nil, "ThreatMovementCommitUncertain"
				end
				return "NotFound", nil, movementReason
			end
			if movementStatus ~= "Found" then
				if movementStatus == "Conflict" then reservation.PartialCommit = true end
				return movementStatus, nil, movementReason or "ThreatMovementStatusPending"
			end
			reservation.PartialCommit = true
			movementSnapshot = movementRecord.Snapshot
		end
		local results = {}
		reservation.CombatOperations = reservation.CombatOperations or {}
		for _, userId in ipairs(reservation.Target.TargetUserIds) do
			local childId = effectId .. ":" .. tostring(userId)
			local operation = reservation.CombatOperations[userId]
			if operation == nil then
				operation = { EffectId = childId, Status = "Unknown" }
				reservation.CombatOperations[userId] = operation
			end
			if operation.Status == "Succeeded" then
				table.insert(results, { UserId = userId, Snapshot = operation.Snapshot })
			elseif operation.Status == "Rejected" then
				if movementSnapshot ~= nil then
					table.insert(results, { UserId = userId, Status = "SkippedIneligible", Reason = operation.Reason })
				else
					return "Rejected", nil, operation.Reason or "ThreatCombatTargetRejected"
				end
			else
				local statusOk, status, recordSnapshot, reason = pcall(
					self._combat.GetEffectStatus, self._combat, matchId, childId
				)
				if not statusOk then return "Pending", nil, "ThreatCombatEffectReconciliationUnavailable" end
				if status == "NotFound" then
					if operation.Status == "Pending" then
						return "Pending", nil, "ThreatCombatEffectOutcomeUncertain"
					end
					if operation.Status == "Unknown" then reservation.CombatOperations[userId] = nil end
					return "NotFound", nil, reason
				end
				if status ~= "Found" or typeof(recordSnapshot) ~= "table" then
					return status == "Conflict" and "Conflict" or "Pending", nil, reason or "ThreatCombatEffectStatusPending"
				end
				if recordSnapshot.Status == "Succeeded" or recordSnapshot.Status == "AlreadyApplied" then
					operation.Status = "Succeeded"
					operation.Snapshot = recordSnapshot.Snapshot
					table.insert(results, { UserId = userId, Snapshot = recordSnapshot.Snapshot })
				elseif recordSnapshot.Status == "Rejected" then
					operation.Status = "Rejected"
					operation.Reason = recordSnapshot.Reason
					if movementSnapshot == nil then
						local hasPartialOperation = false
						for _, prior in pairs(reservation.CombatOperations) do
							if prior.Status == "Pending" or prior.Status == "Succeeded" then hasPartialOperation = true break end
						end
						reservation.PartialCommit = hasPartialOperation
					end
					if movementSnapshot ~= nil then
						table.insert(results, { UserId = userId, Status = "SkippedIneligible", Reason = operation.Reason })
					else
						return "Rejected", nil, operation.Reason or "ThreatCombatTargetRejected"
					end
				else
					return "Pending", nil, "ThreatCombatEffectOutcomeUncertain"
				end
			end
		end
		local finalized, finalizeReason = self:_finalizeCommit(match, reservation)
		if not finalized then return "Unavailable", nil, finalizeReason end
		local snapshot = { TargetResults = results, Movement = movementSnapshot }
		match.Effects[effectId] = { Fingerprint = reservation.Fingerprint, Status = "Succeeded", Snapshot = snapshot }
		return "Found", { Status = "Succeeded", Snapshot = snapshot }, nil
	end
	if record ~= nil then return "Found", record, nil end
	return "NotFound", nil, "ThreatEffectNotFound"
end

function Runtime:ReleaseReservation(context: any, reservation: any, reasonCode: string)
	if self._destroyed then return false, "ServiceDestroyed" end
	local match = context and self._matches[context.MatchId]
	if match == nil or reservation == nil then return false, "ThreatReservationNotFound" end
	local current = match.Reservations[reservation.AbilityRequestId]
	if current == nil then return true, nil end
	if current.State == "Committed" then return false, "ThreatReservationAlreadyCommitted" end
	if current.PartialCommit == true then return false, "ThreatPartialEffectRequiresRecovery" end
	if current.State == "Released" then return true, nil end
	if current.ResourceState == "Reserved" then
		local ok, reason = self:_refreshResource(match)
		if not ok then return false, reason end
		match.Balance = math.min(match.ResourcePolicy.MaximumBalance, match.Balance + current.ResourceCost)
		current.ResourceState = "Refunded"
	end
	current.State = "Released"
	current.ReleaseReason = reasonCode
	return true, nil
end

function Runtime:CancelTelegraph(context: any, abilityRequestId: string, reasonCode: string)
	if self._destroyed then return false, "ServiceDestroyed" end
	local match = context and self._matches[context.MatchId]
	if match == nil then return true, nil end
	local reservation = match.Reservations[abilityRequestId]
	if reservation == nil or reservation.TelegraphSnapshot == nil then return true, nil end
	local status, _, reason = self._hazards:ClearHazard(
		context.MatchId, reservation.TelegraphEffectId, reasonCode
	)
	if status == "Succeeded" or status == "AlreadyApplied" then
		reservation.TelegraphSnapshot.Cleared = true
		return true, nil
	end
	if status == "Rejected" then return true, nil end
	return false, reason or "ThreatTelegraphCleanupPending"
end

function Runtime:GetResourceSnapshot(matchId: string, userId: number)
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotInitialized" end
	local ok, reason = true, nil
	if match.IsPaused ~= true then ok, reason = self:_refreshResource(match) end
	if not ok then return "Unavailable", nil, reason end
	return "Found", {
		MatchId = matchId,
		UserId = userId,
		Balance = match.Balance,
		MaximumBalance = match.ResourcePolicy.MaximumBalance,
		PolicyVersion = match.ResourcePolicy.PolicyVersion,
		IsPaused = match.IsPaused == true,
	}, nil
end

function Runtime:GetPlayerSnapshot(matchId: string, userId: number)
	if self._destroyed then return nil end
	local match = self._matches[matchId]
	if match == nil or not positive(userId) or userId % 1 ~= 0 then return nil end
	local ok = true
	if match.IsPaused ~= true then ok = self:_refreshResource(match) end
	if not ok then return nil end
	local now = if match.IsPaused == true then match.PausedAt else self._now()
	if not finite(now) then return nil end
	local cooldowns = {}
	local prefix = tostring(userId) .. ":"
	for cooldownKey, untilAt in pairs(match.Cooldowns) do
		if string.sub(cooldownKey, 1, #prefix) == prefix then
			local abilityId = string.sub(cooldownKey, #prefix + 1)
			cooldowns[abilityId] = math.max(0, untilAt - now)
		end
	end
	local pending = {}
	for _, reservation in pairs(match.Reservations) do
		if reservation.UserId == userId and reservation.State ~= "Committed"
			and reservation.State ~= "Released" then
			table.insert(pending, {
				AbilityId = reservation.AbilityId,
				AbilityRequestId = reservation.AbilityRequestId,
				EffectId = reservation.EffectId,
				State = reservation.State,
				RegionId = reservation.Target.RegionId,
			})
		end
	end
	table.sort(pending, function(a, b) return a.AbilityRequestId < b.AbilityRequestId end)
	return {
		Resource = {
			Balance = match.Balance,
			MaximumBalance = match.ResourcePolicy.MaximumBalance,
			PolicyVersion = match.ResourcePolicy.PolicyVersion,
		},
		Cooldowns = cooldowns,
		PendingOperations = pending,
		IsPaused = match.IsPaused == true,
	}
end

function Runtime:DestroyMatch(matchId: string)
	local match = self._matches[matchId]
	if match == nil then return true, nil end
	for _, reservation in pairs(match.Reservations) do
		if reservation.State == "Reserved" then
			local released, reason = self:ReleaseReservation({ MatchId = matchId }, reservation, "MatchDestroyed")
			if not released then return false, reason end
		end
	end
	local movementDestroyed, movementReason = self._movement:DestroyMatch(matchId)
	if movementDestroyed ~= true then return false, movementReason or "ThreatMovementCleanupPending" end
	self._matches[matchId] = nil
	return true, nil
end

function Runtime:Destroy()
	if self._destroyed then return true, nil end
	local ids = {}
	for matchId in pairs(self._matches) do table.insert(ids, matchId) end
	table.sort(ids)
	for _, matchId in ipairs(ids) do
		local destroyed, reason = self:DestroyMatch(matchId)
		if not destroyed then return false, reason end
	end
	local movementDestroyed, movementReason = self._movement:Destroy()
	if movementDestroyed ~= true then return false, movementReason or "ThreatMovementServiceCleanupPending" end
	self._destroyed = true
	return true, nil
end

return Runtime
