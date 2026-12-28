--!strict
-- RUINED SEASON | Server-authoritative Threat ability orchestration.
-- ThreatService owns role/map/phase eligibility, request identity, telegraph
-- lifecycle and recovery. Domain services own effects, cooldowns and resources.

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

local function stableEncode(value: any, seen: {[table]: boolean}?): string
	local kind = typeof(value)
	if kind == "nil" then return "nil" end
	if kind == "string" then return "s" .. tostring(#value) .. ":" .. value end
	if kind == "number" then
		if not isFinite(value) then error("NonFiniteThreatRequest") end
		return "n" .. string.format("%.17g", value)
	end
	if kind == "boolean" then return if value then "b1" else "b0" end
	if kind ~= "table" then error("UnsupportedThreatRequestValue:" .. kind) end
	local ancestors = seen or {}
	if ancestors[value] then error("CyclicThreatRequest") end
	ancestors[value] = true
	local keys = {}
	for key in pairs(value) do
		if typeof(key) ~= "string" and not (typeof(key) == "number" and isFinite(key)) then
			error("InvalidThreatRequestKey")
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

local function freezeDeep(value: any): any
	if typeof(value) ~= "table" then return value end
	for _, child in pairs(value) do freezeDeep(child) end
	-- Deep snapshots can share already-frozen catalog/policy leaves. Roblox and
	-- Luau reject a second table.freeze call, so make this helper idempotent.
	if table.isfrozen(value) then return value end
	return table.freeze(value)
end

local function normalizeAimHint(value: any): any?
	if value == nil then return nil end
	if typeof(value) == "Vector3" then
		return { X = value.X, Y = value.Y, Z = value.Z }
	end
	if typeof(value) == "table" and isFinite(value.X) and isFinite(value.Y) and isFinite(value.Z) then
		return { X = value.X, Y = value.Y, Z = value.Z }
	end
	return nil
end

local function copyRequest(record: any): any
	return freezeDeep({
		MatchId = record.MatchId,
		MapId = record.MapId,
		MapVersion = record.MapVersion,
		UserId = record.UserId,
		AbilityId = record.AbilityId,
		ClientRequestId = record.ClientRequestId,
		AbilityRequestId = record.AbilityRequestId,
		EffectId = record.EffectId,
		PhaseRevision = record.PhaseRevision,
		State = record.State,
		RequestedAt = record.RequestedAt,
		TelegraphStartedAt = record.TelegraphStartedAt,
		TelegraphEndsAt = record.TelegraphEndsAt,
		CompletedAt = record.CompletedAt,
		TelegraphSnapshot = record.TelegraphSnapshot,
		EffectSnapshot = record.EffectSnapshot,
		EffectCommitStartedAt = record.EffectCommitStartedAt,
		Stage = record.Stage,
		CancelReasonCode = record.CancelReasonCode,
		Reason = record.Reason,
	})
end

function Service.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.RoleService ~= nil, "RoleServiceRequired")
	assert(typeof(dependencies.AbilityCatalog) == "table", "AbilityCatalogRequired")
	assert(typeof(dependencies.AbilityRuntime) == "table", "AbilityRuntimeRequired")
	assert(typeof(dependencies.Now) == "function", "ThreatClockRequired")
	assert(typeof(dependencies.OperationIdFactory) == "function", "ThreatOperationIdFactoryRequired")
	return setmetatable({
		_players = dependencies.Players,
		_roles = dependencies.RoleService,
		_catalog = dependencies.AbilityCatalog,
		_runtime = dependencies.AbilityRuntime,
		_now = dependencies.Now,
		_delay = dependencies.Delay or task.delay,
		_cancelDelay = dependencies.CancelDelay or task.cancel,
		_operationIdFactory = dependencies.OperationIdFactory,
		_isPlayer = dependencies.IsPlayer or function(player)
			return typeof(player) == "Instance" and player:IsA("Player") and player.Parent == dependencies.Players
		end,
		_matches = {},
		_destroyed = false,
	}, Service)
end

function Service:Initialize(matchContext: any, mapContext: any, roleAssignments: any, options: any?)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	if typeof(matchContext) ~= "table" or not nonEmpty(matchContext.MatchId)
		or not nonEmpty(matchContext.MapId) or not nonEmpty(matchContext.MapVersion)
		or not nonEmpty(matchContext.Phase) or not isPositiveInteger(matchContext.PhaseRevision)
		or not isPositiveInteger(matchContext.RosterRevision)
		or typeof(mapContext) ~= "table" or typeof(mapContext.Manifest) ~= "table"
		or typeof(roleAssignments) ~= "table" then
		return "Rejected", nil, "InvalidThreatInitialization"
	end
	local manifest = mapContext.Manifest
	local profile = self._catalog.GetMapProfile(matchContext.MapId)
	if profile == nil or manifest.MapId ~= matchContext.MapId
		or manifest.MapVersion ~= matchContext.MapVersion
		or manifest.ThreatArchetypeId ~= profile.ThreatArchetypeId
		or manifest.ControllerMode ~= profile.ControllerMode then
		return "Rejected", nil, "ThreatMapIdentityMismatch"
	end
	local manifestValid, manifestReason = self._catalog.ValidateManifest(matchContext.MapId, manifest.ThreatAbilities)
	if manifestValid ~= true then return "Rejected", nil, manifestReason or "ThreatAbilityManifestMismatch" end

	local rosterSet, threatUserId, threatRole, survivorCount = {}, nil, nil, 0
	for userId, assignment in pairs(roleAssignments) do
		if not isPositiveInteger(userId) or typeof(assignment) ~= "table"
			or assignment.UserId ~= userId or (assignment.Role ~= "Threat" and assignment.Role ~= "Survivor")
			or rosterSet[userId] then
			return "Rejected", nil, "InvalidThreatRoleAssignments"
		end
		rosterSet[userId] = true
		if assignment.Role == "Threat" then
			if threatUserId ~= nil then return "Rejected", nil, "MultipleThreatControllers" end
			threatUserId = userId
			threatRole = assignment.ThreatRole
		else
			survivorCount += 1
		end
	end
	local participantCount = 0
	for _ in pairs(rosterSet) do participantCount += 1 end
	if participantCount < 2 or participantCount > 12 or threatUserId == nil
		or survivorCount < 1 or survivorCount > 11 or threatRole ~= profile.ThreatArchetypeId then
		return "Rejected", nil, "ThreatRosterOrArchetypeMismatch"
	end

	local purpose = if typeof(options) == "table" and options.Purpose ~= nil then options.Purpose else "Production"
	if purpose ~= "Production" and purpose ~= "Authoring" then return "Rejected", nil, "InvalidThreatPurpose" end
	if purpose == "Production" and (manifest.RuntimeReady ~= true or manifest.PrototypeOnly == true) then
		return "Unavailable", nil, "MapManifestNotProductionReady"
	end
	local productionReady, productionReason = self._catalog.IsProductionReady(matchContext.MapId)
	if purpose == "Production" and productionReady ~= true then
		return "Unavailable", nil, productionReason or "ThreatAbilityCatalogNotProductionReady"
	end
	for _, methodName in ipairs({ "ValidateAndReserve", "StartTelegraph", "CommitEffect", "ReleaseReservation", "GetEffectStatus", "CancelTelegraph", "SetMatchPaused", "DestroyMatch" }) do
		if typeof(self._runtime[methodName]) ~= "function" then return "Unavailable", nil, "ThreatRuntimeMissing:" .. methodName end
	end
	local existing = self._matches[matchContext.MatchId]
	local fingerprint = stableEncode({
		MatchId = matchContext.MatchId,
		MapId = matchContext.MapId,
		MapVersion = matchContext.MapVersion,
		RosterRevision = matchContext.RosterRevision,
		Phase = matchContext.Phase,
		PhaseRevision = matchContext.PhaseRevision,
		ThreatUserId = threatUserId,
		ThreatRole = threatRole,
		Purpose = purpose,
		ManifestIdentity = {
			MapId = manifest.MapId,
			MapVersion = manifest.MapVersion,
			ThreatArchetypeId = manifest.ThreatArchetypeId,
			ControllerMode = manifest.ControllerMode,
			ThreatAbilities = manifest.ThreatAbilities,
			RuntimeReady = manifest.RuntimeReady,
			PrototypeOnly = manifest.PrototypeOnly,
			NumericTuningApproved = manifest.NumericTuningApproved,
		},
	})
	if existing then
		if existing.InitializeFingerprint ~= fingerprint then return "Conflict", nil, "ThreatInitializationConflict" end
		return "AlreadyApplied", self:GetThreatSnapshot(matchContext.MatchId), nil
	end
	local now = self._now()
	if not isFinite(now) then return "Unavailable", nil, "ThreatClockUnavailable" end
	local runtimeContext = table.clone(matchContext)
	runtimeContext.MapContext = mapContext
	runtimeContext.ThreatUserId = threatUserId
	runtimeContext.ThreatRole = threatRole
	runtimeContext.ControllerMode = profile.ControllerMode
	local match = {
		MatchId = matchContext.MatchId,
		Context = runtimeContext,
		MapContext = mapContext,
		Runtime = self._runtime,
		MapId = matchContext.MapId,
		MapVersion = matchContext.MapVersion,
		RosterRevision = matchContext.RosterRevision,
		Phase = matchContext.Phase,
		PhaseRevision = matchContext.PhaseRevision,
		ThreatUserId = threatUserId,
		ThreatRole = threatRole,
		ControllerMode = profile.ControllerMode,
		ProductionReady = productionReady == true and purpose == "Production",
		Purpose = purpose,
		Abilities = {},
		Requests = {},
		RequestsByClientId = {},
		Destroyed = false,
		IsPaused = false,
		PausePending = false,
		InitializeFingerprint = fingerprint,
		CreatedAt = now,
		Revision = 1,
	}
	local abilityDefinitions = {}
	for _, abilityId in ipairs(manifest.ThreatAbilities) do
		local definition = self._catalog.Get(match.MapId, abilityId)
		if definition == nil then
			pcall(function() self._runtime:DestroyMatch(match.MatchId, "AbilityDefinitionMissing") end)
			return "Rejected", nil, "ThreatAbilityDefinitionMissing:" .. abilityId
		end
		match.Abilities[abilityId] = definition
		table.insert(abilityDefinitions, definition)
	end
	if purpose == "Production" then
		if typeof(self._runtime.ValidateMapReadiness) ~= "function" then
			pcall(function() self._runtime:DestroyMatch(match.MatchId, "RuntimeReadinessMissing") end)
			return "Unavailable", nil, "ThreatRuntimeMapReadinessValidationMissing"
		end
		local runtimeReady, readinessSnapshot, readinessReason = self._runtime:ValidateMapReadiness(
			runtimeContext, abilityDefinitions
		)
		if runtimeReady ~= true then
			pcall(function() self._runtime:DestroyMatch(match.MatchId, "RuntimeNotReady") end)
			return "Unavailable", nil, readinessReason or "ThreatRuntimeNotReady"
		end
		match.RuntimeReadiness = readinessSnapshot
	end
	self._matches[match.MatchId] = match
	return "Succeeded", self:GetThreatSnapshot(match.MatchId), nil
end

function Service:GetArchetype(matchId: string)
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotInitialized" end
	return "Found", freezeDeep({
		MatchId = match.MatchId,
		MapId = match.MapId,
		MapVersion = match.MapVersion,
		RosterRevision = match.RosterRevision,
		ThreatUserId = match.ThreatUserId,
		ThreatArchetypeId = match.ThreatRole,
		ControllerMode = match.ControllerMode,
	}), nil
end

function Service:GetAbilitySnapshot(player: any)
	if not self._isPlayer(player) then return "Rejected", nil, "InvalidPlayer" end
	local match = nil
	for _, candidate in pairs(self._matches) do
		if candidate.ThreatUserId == player.UserId then match = candidate break end
	end
	if match == nil then return "NotFound", nil, "ThreatMatchNotFound" end
	local runtimeSnapshot = nil
	if typeof(self._runtime.GetPlayerSnapshot) == "function" then
		local ok, snapshot = pcall(self._runtime.GetPlayerSnapshot, self._runtime, match.MatchId, player.UserId)
		if not ok then return "Unavailable", nil, "ThreatRuntimeSnapshotUnavailable" end
		runtimeSnapshot = snapshot
	end
	return "Found", freezeDeep({
		MatchId = match.MatchId,
		MapId = match.MapId,
		MapVersion = match.MapVersion,
		RosterRevision = match.RosterRevision,
		ThreatUserId = match.ThreatUserId,
		ThreatArchetypeId = match.ThreatRole,
		ControllerMode = match.ControllerMode,
		Phase = match.Phase,
		PhaseRevision = match.PhaseRevision,
		IsPaused = match.IsPaused == true,
		PausePending = match.PausePending == true,
		Abilities = self._catalog.GetMapAbilities(match.MapId),
		Runtime = runtimeSnapshot,
	}), nil
end

function Service:_requestSnapshot(record: any): any
	return copyRequest(record)
end

local function cleanupSucceeded(ok: boolean, status: any): boolean
	return ok and (status == true or status == "Succeeded" or status == "AlreadyApplied")
end

local function cancelTelegraphTimer(record: any, cancelDelay: (any) -> ())
	record.TelegraphGeneration = (record.TelegraphGeneration or 0) + 1
	local thread = record.TelegraphThread
	record.TelegraphThread = nil
	if thread ~= nil and coroutine.running() ~= thread then
		-- Generation fencing remains authoritative if the thread is already
		-- executing or the scheduler refuses cancellation.
		pcall(cancelDelay, thread)
	end
end

function Service:_cancelRequest(match: any, record: any, reasonCode: string)
	if record.State == "Applied" or record.State == "Rejected" or record.State == "Cancelled" then
		return true, nil
	end
	cancelTelegraphTimer(record, self._cancelDelay)
	if record.Stage == "EffectCommit" and (record.State == "EffectCommitted" or record.State == "RecoveryPending") then
		return false, "EffectOutcomeUncertain"
	end
	if record.CleanupTelegraphRequired == nil then
		record.CleanupTelegraphRequired = record.Stage == "Telegraph" or record.State == "Telegraphing"
	end
	if record.CleanupTelegraphRequired then
		local ok, status, reason = pcall(
			match.Runtime.CancelTelegraph, match.Runtime, record.Context, record.AbilityRequestId, reasonCode
		)
		if not cleanupSucceeded(ok, status) then
			record.State = "RecoveryPending"
			record.Stage = "Cleanup"
			record.CancelReasonCode = reasonCode
			record.Reason = reason or "ThreatTelegraphCleanupPending"
			return false, record.Reason
		end
		record.CleanupTelegraphRequired = false
	end
	if record.Reservation ~= nil then
		local ok, status, reason = pcall(
			match.Runtime.ReleaseReservation, match.Runtime, record.Context, record.Reservation, reasonCode
		)
		if not cleanupSucceeded(ok, status) then
			record.State = "RecoveryPending"
			record.Stage = "Cleanup"
			record.CancelReasonCode = reasonCode
			record.Reason = reason or "ThreatReservationReleasePending"
			return false, record.Reason
		end
		record.Reservation = nil
	end
	local now = self._now()
	local terminalState = record.CleanupTerminalState or "Cancelled"
	record.State = terminalState
	record.Stage = "Completed"
	record.CancelReasonCode = reasonCode
	if terminalState == "Cancelled" then record.Reason = reasonCode
	else record.Reason = record.CleanupFinalReason or record.Reason end
	record.CompletedAt = if isFinite(now) then now else nil
	record.CleanupTerminalState = nil
	record.CleanupFinalReason = nil
	match.Revision += 1
	return true, nil
end

function Service:_commitRequest(match: any, record: any)
	if match.IsPaused == true then return end
	if record.Stage ~= "EffectCommit" then return end
	if record.State ~= "Telegraphing" and record.State ~= "RecoveryPending" and record.State ~= "EffectCommitted" then return end
	cancelTelegraphTimer(record, self._cancelDelay)
	if record.State == "Telegraphing" and record.PhaseRevision ~= match.PhaseRevision then
		self:_cancelRequest(match, record, "StalePhaseRevision")
		return
	end
	record.State = "EffectCommitted"
	record.EffectCommitStartedAt = record.EffectCommitStartedAt or self._now()
	local ok, status, effectSnapshot, reason = pcall(
		match.Runtime.CommitEffect, match.Runtime, record.Context, record.Player,
		record.Definition, record.Reservation, record.AbilityRequestId, record.EffectId
	)
	if not ok then
		record.State = "RecoveryPending"
		record.Reason = "EffectCommitOutcomeUnknown"
	elseif status == "Succeeded" or status == "AlreadyApplied" then
		record.State = "Applied"
		record.EffectSnapshot = effectSnapshot
		record.CompletedAt = self._now()
		record.Reason = nil
	elseif status == "Pending" or status == "Unavailable" or status == "Conflict" then
		record.State = "RecoveryPending"
		record.Reason = reason or if status == "Conflict" then "EffectCommitIdentityConflict" else "EffectCommitPending"
	else
		record.CleanupTerminalState = "Rejected"
		record.CleanupFinalReason = reason or "EffectCommitRejected"
		record.State = "RecoveryPending"
		record.Stage = "Cleanup"
		record.CleanupTelegraphRequired = false
		local cleaned, cleanupReason = self:_cancelRequest(match, record, "EffectCommitRejected")
		if not cleaned then record.Reason = cleanupReason end
	end
	match.Revision += 1
end

function Service:_advanceRequest(match: any, record: any)
	if record.Stage == "Validation" then
		local ok, status, reservation, reason = pcall(
			match.Runtime.ValidateAndReserve, match.Runtime, record.Context, record.Player,
			record.Definition, record.AimHint, record.ClientRequestId, record.AbilityRequestId, record.EffectId
		)
		if not ok or status == "Pending" or status == "Unavailable" then
			record.State = "RecoveryPending"
			record.Reason = reason or "AbilityValidationPending"
			return "Pending", self:_requestSnapshot(record), record.Reason
		end
		if status ~= "Succeeded" and status ~= "AlreadyApplied" then
			record.State = "Rejected"
			record.Reason = reason or "AbilityValidationRejected"
			return "Rejected", self:_requestSnapshot(record), record.Reason
		end
		record.Reservation = reservation
		record.Stage = "Telegraph"
		record.State = "ResourceReserved"
	end
	if record.Stage == "Telegraph" then
		local ok, status, telegraphSnapshot, reason = pcall(
			match.Runtime.StartTelegraph, match.Runtime, record.Context, record.Player,
			record.Definition, record.Reservation, record.AbilityRequestId, record.EffectId
		)
		if not ok or status == "Pending" or status == "Unavailable" then
			record.State = "RecoveryPending"
			record.Reason = reason or "TelegraphStartPending"
			return "Pending", self:_requestSnapshot(record), record.Reason
		end
		if status ~= "Succeeded" and status ~= "AlreadyApplied" then
			record.CleanupTerminalState = "Rejected"
			record.CleanupFinalReason = reason or "TelegraphStartRejected"
			record.State = "RecoveryPending"
			record.Stage = "Cleanup"
			record.CleanupTelegraphRequired = true
			local cleaned, cleanupReason = self:_cancelRequest(match, record, "TelegraphStartRejected")
			if not cleaned then return "Pending", self:_requestSnapshot(record), cleanupReason end
			return "Rejected", self:_requestSnapshot(record), record.Reason
		end
		if typeof(telegraphSnapshot) ~= "table" or not isFinite(telegraphSnapshot.DurationSeconds)
			or telegraphSnapshot.DurationSeconds < 0 then
			record.CleanupTerminalState = "Rejected"
			record.CleanupFinalReason = "InvalidTelegraphSnapshot"
			record.State = "RecoveryPending"
			record.Stage = "Cleanup"
			record.CleanupTelegraphRequired = true
			local cleaned, cleanupReason = self:_cancelRequest(match, record, "InvalidTelegraphSnapshot")
			if not cleaned then return "Pending", self:_requestSnapshot(record), cleanupReason end
			return "Rejected", self:_requestSnapshot(record), record.Reason
		end
		record.Stage = "EffectCommit"
		record.State = "Telegraphing"
		record.TelegraphSnapshot = telegraphSnapshot
		record.TelegraphStartedAt = self._now()
		record.TelegraphEndsAt = record.TelegraphStartedAt + telegraphSnapshot.DurationSeconds
		match.Revision += 1
		if telegraphSnapshot.DurationSeconds > 0 then
			record.TelegraphGeneration = (record.TelegraphGeneration or 0) + 1
			local generation = record.TelegraphGeneration
			local scheduledThread = self._delay(telegraphSnapshot.DurationSeconds, function()
				local currentMatch = self._matches[match.MatchId]
				local currentRecord = currentMatch and currentMatch.Requests[record.AbilityRequestId]
				if currentMatch ~= nil and currentMatch.IsPaused ~= true
					and currentRecord ~= nil and currentRecord.State == "Telegraphing"
					and currentRecord.TelegraphGeneration == generation then
					currentRecord.TelegraphThread = nil
					self:_commitRequest(currentMatch, currentRecord)
				end
			end)
			record.TelegraphThread = scheduledThread
			return "Pending", self:_requestSnapshot(record), nil
		end
	end
	if record.Stage == "EffectCommit" then
		if record.State == "Telegraphing" and isFinite(record.TelegraphEndsAt) and self._now() < record.TelegraphEndsAt then
			return "Pending", self:_requestSnapshot(record), nil
		end
		self:_commitRequest(match, record)
	end
	local status = if record.State == "Applied" then "Succeeded"
		elseif record.State == "Rejected" then "Rejected" else "Pending"
	return status, self:_requestSnapshot(record), record.Reason
end

function Service:RequestAbility(player: any, abilityId: string, clientRequestId: string, clientAimData: any?)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	if not self._isPlayer(player) or not isPositiveInteger(player.UserId)
		or not nonEmpty(abilityId) or not nonEmpty(clientRequestId) or #clientRequestId > 128 then
		return "Rejected", nil, "InvalidAbilityRequest"
	end
	local match = nil
	for _, candidate in pairs(self._matches) do
		if candidate.ThreatUserId == player.UserId then match = candidate break end
	end
	if match == nil then return "Rejected", nil, "PlayerIsNotActiveThreat" end
	if match.IsPaused == true then return "Rejected", nil, "MatchPaused" end
	if not match.ProductionReady then return "Unavailable", nil, "ThreatAbilityCatalogNotProductionReady" end
	local definition = match.Abilities[abilityId]
	if definition == nil then return "Rejected", nil, "AbilityNotAvailableOnMap" end
	local isThreatOk, isThreat = pcall(self._roles.IsThreat, self._roles, player)
	if not isThreatOk then return "Unavailable", nil, "RoleValidationUnavailable" end
	if isThreat ~= true then return "Rejected", nil, "ThreatRoleRequired" end
	if not table.find(definition.ActivationPhaseAllowlist, match.Phase) then
		return "Rejected", nil, "AbilityPhaseNotAllowed"
	end
	local aimHint = normalizeAimHint(clientAimData)
	if clientAimData ~= nil and aimHint == nil then return "Rejected", nil, "InvalidClientAimHint" end
	local fingerprintOk, fingerprint = pcall(stableEncode, {
		MatchId = match.MatchId,
		UserId = player.UserId,
		AbilityId = abilityId,
		ClientRequestId = clientRequestId,
		AimHint = aimHint,
		PhaseRevision = match.PhaseRevision,
	})
	if not fingerprintOk then return "Rejected", nil, tostring(fingerprint) end
	local clientKey = tostring(player.UserId) .. ":" .. clientRequestId
	local previous = match.RequestsByClientId[clientKey]
	if previous then
		if previous.Fingerprint ~= fingerprint then return "Conflict", self:_requestSnapshot(previous), "AbilityRequestPayloadConflict" end
		local status, snapshot, reason = self:GetAbilityRequestStatus(match.MatchId, previous.AbilityRequestId)
		if status == "Succeeded" then status = "AlreadyApplied" end
		return status, snapshot, reason
	end
	local requestIdOk, abilityRequestId = pcall(self._operationIdFactory, match.MatchId, player.UserId, clientRequestId, "AbilityRequest")
	local effectIdOk, effectId = pcall(self._operationIdFactory, match.MatchId, player.UserId, clientRequestId, "AbilityEffect")
	local operationCollision = not requestIdOk or not effectIdOk or not nonEmpty(abilityRequestId)
		or not nonEmpty(effectId) or abilityRequestId == effectId
		or match.Requests[abilityRequestId] ~= nil
	for _, existingRecord in pairs(match.Requests) do
		if existingRecord.EffectId == effectId or existingRecord.AbilityRequestId == abilityRequestId then
			operationCollision = true
			break
		end
	end
	if operationCollision then return "Unavailable", nil, "ThreatOperationIdUnavailableOrCollision" end
	local now = self._now()
	if not isFinite(now) then return "Unavailable", nil, "ThreatClockUnavailable" end
	local record = {
		MatchId = match.MatchId,
		MapId = match.MapId,
		MapVersion = match.MapVersion,
		UserId = player.UserId,
		Player = player,
		AbilityId = abilityId,
		Definition = definition,
		ClientRequestId = clientRequestId,
		AbilityRequestId = abilityRequestId,
		EffectId = effectId,
		PhaseRevision = match.PhaseRevision,
		Fingerprint = fingerprint,
		State = "Requested",
		RequestedAt = now,
		Reservation = nil,
		TelegraphSnapshot = nil,
		EffectSnapshot = nil,
		Reason = nil,
		Stage = "Validation",
		AimHint = aimHint,
		Context = table.clone(match.Context),
	}
	match.Requests[abilityRequestId] = record
	match.RequestsByClientId[clientKey] = record

	return self:_advanceRequest(match, record)
end

function Service:GetAbilityRequestStatus(matchId: string, abilityRequestId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotInitialized" end
	local record = match.Requests[abilityRequestId]
	if record == nil then return "NotFound", nil, "AbilityRequestNotFound" end
	if record.State == "RecoveryPending" or record.State == "EffectCommitted" then
		if record.Stage == "Cleanup" then
			local cleaned, cleanupReason = self:_cancelRequest(match, record, record.CancelReasonCode or "CleanupRetry")
			if not cleaned then return "Pending", self:_requestSnapshot(record), cleanupReason end
		elseif record.Stage == "Validation" or record.Stage == "Telegraph" then
			return self:_advanceRequest(match, record)
		elseif record.Stage == "EffectCommit" then
			local ok, status, effectRecord, reason = pcall(
				match.Runtime.GetEffectStatus, match.Runtime, match.MatchId, record.EffectId
			)
			if ok and status == "Found" and typeof(effectRecord) == "table" then
				if effectRecord.Status == "Succeeded" or effectRecord.Status == "AlreadyApplied" then
					record.State = "Applied"
					record.EffectSnapshot = effectRecord.Snapshot
					record.CompletedAt = self._now()
					record.Reason = nil
				elseif effectRecord.Status == "Rejected" then
					-- A terminally rejected effect owns no uncertain side effect.
					-- Release its reservation through the same cleanup gate used
					-- by an immediate rejected CommitEffect response.
					record.CleanupTerminalState = "Rejected"
					record.CleanupFinalReason = effectRecord.Reason or "EffectCommitRejected"
					record.State = "RecoveryPending"
					record.Stage = "Cleanup"
					record.CleanupTelegraphRequired = false
					local cleaned, cleanupReason = self:_cancelRequest(
						match,
						record,
						"EffectCommitRejected"
					)
					if not cleaned then
						record.Reason = cleanupReason or "RejectedEffectCleanupPending"
					end
				elseif effectRecord.Status == "Conflict" then
					record.State = "RecoveryPending"
					record.Reason = effectRecord.Reason or "EffectCommitIdentityConflict"
				end
			elseif ok and status == "NotFound" then
				-- Retry only with the same server EffectId; the executor must deduplicate it.
				self:_commitRequest(match, record)
			else
				record.Reason = reason or "EffectOutcomeStillUnknown"
			end
		end
	elseif record.State == "Telegraphing" and isFinite(record.TelegraphEndsAt) and self._now() >= record.TelegraphEndsAt then
		self:_commitRequest(match, record)
	end
	local status = if record.State == "Applied" then "Succeeded"
		elseif record.State == "Rejected" or record.State == "Cancelled" then "Rejected"
		else "Pending"
	return status, self:_requestSnapshot(record), record.Reason
end

function Service:CancelAbility(player: any, abilityId: string, requestId: string, reasonCode: string)
	if not self._isPlayer(player) or not isPositiveInteger(player.UserId)
		or not nonEmpty(abilityId) or not nonEmpty(requestId) or not nonEmpty(reasonCode) then
		return "Rejected", nil, "InvalidCancelRequest"
	end
	local match = nil
	for _, candidate in pairs(self._matches) do
		if candidate.ThreatUserId == player.UserId then match = candidate break end
	end
	if match == nil then return "NotFound", nil, "ThreatMatchNotFound" end
	local clientKey = tostring(player.UserId) .. ":" .. requestId
	local record = match.RequestsByClientId[clientKey] or match.Requests[requestId]
	if record == nil or record.AbilityId ~= abilityId then return "NotFound", nil, "AbilityRequestNotFound" end
	if record.State == "Applied" or record.State == "EffectCommitted"
		or (record.State == "RecoveryPending" and record.Stage == "EffectCommit") then
		return "Rejected", self:_requestSnapshot(record), "AbilityEffectAlreadyCommittedOrUncertain"
	end
	if record.State == "Cancelled" then
		if record.CancelReasonCode ~= reasonCode then return "Conflict", self:_requestSnapshot(record), "AbilityCancelPayloadConflict" end
		return "AlreadyApplied", self:_requestSnapshot(record), nil
	end
	local cleaned, cleanupReason = self:_cancelRequest(match, record, reasonCode)
	if not cleaned then return "Pending", self:_requestSnapshot(record), cleanupReason end
	return "Succeeded", self:_requestSnapshot(record), nil
end

function Service:SetMatchPaused(matchId: string, paused: boolean)
	if self._destroyed then return false, "ServiceDestroyed" end
	if typeof(paused) ~= "boolean" then return false, "InvalidPauseState" end
	local match = self._matches[matchId]
	if match == nil then return false, "MatchNotInitialized" end
	if match.IsPaused == paused and match.PausePending ~= true then return true, nil end
	local now = self._now()
	if not isFinite(now) then return false, "ThreatClockUnavailable" end

	if paused then
		if match.IsPaused ~= true then
			match.IsPaused = true
			for _, record in pairs(match.Requests) do
				if record.State == "Telegraphing" and isFinite(record.TelegraphEndsAt) then
					record.PausedTelegraphRemaining = math.max(0, record.TelegraphEndsAt - now)
					cancelTelegraphTimer(record, self._cancelDelay)
				end
			end
		end
		local runtimeOk, runtimePaused, runtimeReason = pcall(
			self._runtime.SetMatchPaused, self._runtime, matchId, true
		)
		if not runtimeOk or runtimePaused ~= true then
			match.PausePending = true
			match.Revision += 1
			return false, runtimeReason or runtimePaused or "ThreatRuntimePausePending"
		end
		match.PausePending = false
		match.Revision += 1
		return true, nil
	end

	-- Never unfreeze the request/telegraph layer until the injected ability runtime
	-- confirms that resource, cooldown and embodied movement clocks have resumed.
	if match.IsPaused ~= true then return true, nil end
	if match.PausePending == true then
		local ensured, ensuredPaused, ensureReason = pcall(
			self._runtime.SetMatchPaused, self._runtime, matchId, true
		)
		if not ensured or ensuredPaused ~= true then
			return false, ensureReason or ensuredPaused or "ThreatRuntimePauseReconcilePending"
		end
	end
	local runtimeOk, runtimeResumed, runtimeReason = pcall(
		self._runtime.SetMatchPaused, self._runtime, matchId, false
	)
	if not runtimeOk or runtimeResumed ~= true then
		match.PausePending = true
		return false, runtimeReason or runtimeResumed or "ThreatRuntimeResumePending"
	end
	match.IsPaused = false
	match.PausePending = false
	for _, record in pairs(match.Requests) do
		if record.State == "Telegraphing" and record.PausedTelegraphRemaining ~= nil then
			local remaining = record.PausedTelegraphRemaining
			record.PausedTelegraphRemaining = nil
			record.TelegraphStartedAt = now
			record.TelegraphEndsAt = now + remaining
			record.TelegraphGeneration = (record.TelegraphGeneration or 0) + 1
			local generation = record.TelegraphGeneration
			local scheduledThread = self._delay(remaining, function()
				local currentMatch = self._matches[matchId]
				local currentRecord = currentMatch and currentMatch.Requests[record.AbilityRequestId]
				if currentMatch ~= nil and currentMatch.IsPaused ~= true
					and currentMatch.PausePending ~= true
					and currentRecord ~= nil and currentRecord.State == "Telegraphing"
					and currentRecord.TelegraphGeneration == generation then
					currentRecord.TelegraphThread = nil
					self:_commitRequest(currentMatch, currentRecord)
				end
			end)
			record.TelegraphThread = scheduledThread
		end
	end
	match.Revision += 1
	return true, nil
end

function Service:ApplyMatchPhase(matchId: string, phase: string, phaseRevision: number)
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotInitialized" end
	if not nonEmpty(phase) or not isPositiveInteger(phaseRevision) then return "Rejected", nil, "InvalidMatchPhase" end
	if phaseRevision < match.PhaseRevision then return "Conflict", nil, "StalePhaseRevision" end
	if phaseRevision == match.PhaseRevision then
		if phase ~= match.Phase then return "Conflict", nil, "PhaseRevisionPayloadConflict" end
		return "AlreadyApplied", self:GetThreatSnapshot(matchId), nil
	end
	match.Phase = phase
	match.PhaseRevision = phaseRevision
	match.Context.Phase = phase
	match.Context.PhaseRevision = phaseRevision
	for _, record in pairs(match.Requests) do
		local beforeCommit = record.Stage ~= "EffectCommit" or record.State == "Telegraphing"
		if beforeCommit and record.State ~= "Applied" and record.State ~= "Rejected" and record.State ~= "Cancelled" then
			local cleaned, cleanupReason = self:_cancelRequest(match, record, "PhaseChanged")
			if not cleaned then record.Reason = cleanupReason end
		end
	end
	match.Revision += 1
	return "Succeeded", self:GetThreatSnapshot(matchId), nil
end

function Service:GetThreatSnapshot(matchId: string)
	local match = self._matches[matchId]
	if match == nil then return nil end
	local requests = {}
	for _, record in pairs(match.Requests) do table.insert(requests, self:_requestSnapshot(record)) end
	table.sort(requests, function(a, b) return a.AbilityRequestId < b.AbilityRequestId end)
	return freezeDeep({
		MatchId = match.MatchId,
		MapId = match.MapId,
		MapVersion = match.MapVersion,
		RosterRevision = match.RosterRevision,
		ThreatUserId = match.ThreatUserId,
		ThreatArchetypeId = match.ThreatRole,
		ControllerMode = match.ControllerMode,
		Phase = match.Phase,
		PhaseRevision = match.PhaseRevision,
		IsPaused = match.IsPaused == true,
		ProductionReady = match.ProductionReady,
		RuntimeReadiness = match.RuntimeReadiness,
		Revision = match.Revision,
		Requests = requests,
	})
end

function Service:GetReadiness(matchId: string)
	if self._destroyed then return false, "ServiceDestroyed" end
	local match = self._matches[matchId]
	if match == nil then return false, "MatchNotInitialized" end
	if not match.ProductionReady then return false, "ThreatAbilityCatalogNotProductionReady" end
	if typeof(match.RuntimeReadiness) ~= "table"
		or match.RuntimeReadiness.AbilityProfileCount ~= #match.Abilities then
		return false, "ThreatRuntimeProfilesNotReady"
	end
	return true, nil
end

function Service:DestroyMatch(matchId: string, reasonCode: string?)
	local match = self._matches[matchId]
	if match == nil then return true, nil end
	for _, record in pairs(match.Requests) do
		local effectOutcomeUncertain = record.Stage == "EffectCommit"
			and (record.State == "EffectCommitted" or record.State == "RecoveryPending")
		if effectOutcomeUncertain then
			local status, _, reason = self:GetAbilityRequestStatus(matchId, record.AbilityRequestId)
			if status == "Pending" then return false, reason or "ThreatEffectOutcomePending" end
		elseif record.State ~= "Applied" and record.State ~= "Rejected" and record.State ~= "Cancelled" then
			local cleaned, cleanupReason = self:_cancelRequest(match, record, reasonCode or "MatchDestroyed")
			if not cleaned then return false, cleanupReason or "ThreatCleanupPending" end
		end
	end

	-- ThreatAbilityRuntime owns the per-match resource/cooldown reservations and
	-- embodied movement child graph. Do not discard the orchestration state until
	-- the injected runtime confirms its own idempotent teardown.
	local runtimeOk, runtimeDestroyed, runtimeReason = pcall(
		match.Runtime.DestroyMatch,
		match.Runtime,
		matchId,
		reasonCode or "MatchDestroyed"
	)
	if not runtimeOk or runtimeDestroyed ~= true then
		match.Revision += 1
		return false, runtimeReason or runtimeDestroyed or "ThreatRuntimeCleanupPending"
	end
	self._matches[matchId] = nil
	return true, nil
end

function Service:Destroy()
	if self._destroyed then return true, nil end
	local matchIds = {}
	for matchId in pairs(self._matches) do table.insert(matchIds, matchId) end
	table.sort(matchIds)
	for _, matchId in ipairs(matchIds) do
		local destroyed, reason = self:DestroyMatch(matchId, "ServiceDestroyed")
		if not destroyed then return false, reason or "ThreatServiceCleanupPending" end
	end
	self._destroyed = true
	return true, nil
end

return Service
