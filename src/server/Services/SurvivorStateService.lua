--!strict
-- RUINED SEASON | Canonical roster-scoped participant state machine.
-- Numeric combat/revive tuning and reconnect admission are injected policy inputs;
-- this service does not invent them or decide match victory.

local Service = {}
Service.__index = Service

local VALID_ROLES = table.freeze({ Threat = true, Survivor = true })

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

local function stableEncode(value: any, ancestors: {[table]: boolean}?): string
	local valueType = typeof(value)
	if valueType == "nil" then return "nil" end
	if valueType == "string" then return "s" .. tostring(#value) .. ":" .. value end
	if valueType == "number" then
		if not isFinite(value) then error("NonFiniteOperationValue") end
		return "n" .. string.format("%.17g", value)
	end
	if valueType == "boolean" then return if value then "b1" else "b0" end
	if valueType ~= "table" then error("UnsupportedOperationValue:" .. valueType) end
	local seen = ancestors or {}
	if seen[value] then error("CyclicOperationValue") end
	seen[value] = true
	local keys = {}
	for key in pairs(value) do
		local keyType = typeof(key)
		if keyType ~= "string" and not (keyType == "number" and isFinite(key)) then
			error("InvalidOperationKey")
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

local function copySafe(value: any, ancestors: {[table]: boolean}?): any
	local valueType = typeof(value)
	if valueType == "nil" or valueType == "string" or valueType == "boolean" then return value end
	if valueType == "number" then
		if not isFinite(value) then error("NonFiniteSnapshotValue") end
		return value
	end
	if valueType ~= "table" then error("UnsupportedSnapshotValue:" .. valueType) end
	local seen = ancestors or {}
	if seen[value] then error("CyclicSnapshotValue") end
	seen[value] = true
	local output = {}
	for key, child in pairs(value) do
		if typeof(key) ~= "string" and not (typeof(key) == "number" and isFinite(key)) then
			error("InvalidSnapshotKey")
		end
		output[key] = copySafe(child, seen)
	end
	seen[value] = nil
	return output
end

local function freezeDeep(value: any): any
	if typeof(value) ~= "table" or table.isfrozen(value) then return value end
	for _, child in pairs(value) do freezeDeep(child) end
	return table.freeze(value)
end

function Service.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(typeof(dependencies.Now) == "function", "MonotonicNowRequired")
	local stateChanged = if typeof(dependencies.CreateSignal) == "function"
		then dependencies.CreateSignal()
		else Instance.new("BindableEvent")
	assert(stateChanged ~= nil and typeof(stateChanged.Fire) == "function"
		and typeof(stateChanged.Destroy) == "function", "StateChangedSignalRequired")
	return setmetatable({
		_now = dependencies.Now,
		_rejoinValidator = dependencies.RejoinValidator,
		_matches = {},
		StateChanged = stateChanged,
		_destroyed = false,
	}, Service)
end

function Service:Initialize(matchContext: any, roster: {any}, roleAssignments: any, stateConfig: any)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	if typeof(matchContext) ~= "table" or not nonEmpty(matchContext.MatchId)
		or not isPositiveInteger(matchContext.RosterRevision) or not nonEmpty(matchContext.MapVersion)
		or not isPositiveInteger(matchContext.PhaseRevision) or not nonEmpty(matchContext.Phase)
		or typeof(roster) ~= "table"
		or typeof(roleAssignments) ~= "table" or typeof(stateConfig) ~= "table"
		or not nonEmpty(stateConfig.PolicyVersion)
		or typeof(stateConfig.DownedEnabled) ~= "boolean"
		or typeof(stateConfig.ReconnectEnabled) ~= "boolean" then
		return "Rejected", nil, "InvalidInitializationContext"
	end
	if stateConfig.ReconnectEnabled and typeof(self._rejoinValidator) ~= "function" then
		return "Rejected", nil, "ReconnectValidatorRequired"
	end
	local rosterKeys = {}
	for key in pairs(roster) do
		if not isPositiveInteger(key) then return "Rejected", nil, "InvalidRosterArray" end
		table.insert(rosterKeys, key)
	end
	table.sort(rosterKeys)
	if #rosterKeys ~= #roster then return "Rejected", nil, "InvalidRosterArray" end
	for index, key in ipairs(rosterKeys) do
		if key ~= index then return "Rejected", nil, "InvalidRosterArray" end
	end
	local rosterIds, seen, normalizedRoles = {}, {}, {}
	local threatCount, survivorCount = 0, 0
	for _, key in ipairs(rosterKeys) do
		local entry = roster[key]
		local userId = if typeof(entry) == "Instance" then entry.UserId
			elseif typeof(entry) == "table" then entry.UserId else entry
		if not isPositiveInteger(userId) or seen[userId] then return "Rejected", nil, "InvalidRoster" end
		local assignment = roleAssignments[userId]
		local role = if typeof(assignment) == "table" then assignment.Role else assignment
		if typeof(assignment) == "table" and assignment.UserId ~= nil and assignment.UserId ~= userId then
			return "Rejected", nil, "RoleAssignmentIdentityMismatch"
		end
		if not VALID_ROLES[role] then return "Rejected", nil, "InvalidRoleAssignment" end
		seen[userId] = true
		normalizedRoles[userId] = role
		table.insert(rosterIds, userId)
		if role == "Threat" then threatCount += 1 else survivorCount += 1 end
	end
	local assignmentCount = 0
	for userId in pairs(roleAssignments) do
		if not isPositiveInteger(userId) or not seen[userId] then
			return "Rejected", nil, "RoleAssignmentRosterMismatch"
		end
		assignmentCount += 1
	end
	if assignmentCount ~= #rosterIds or #rosterIds < 2 or #rosterIds > 12
		or threatCount ~= 1 or survivorCount < 1 or survivorCount > 11 then
		return "Rejected", nil, "InvalidMatchRoster"
	end
	table.sort(rosterIds)
	local fingerprint = stableEncode({
		MatchId = matchContext.MatchId,
		RosterRevision = matchContext.RosterRevision,
		MapVersion = matchContext.MapVersion,
		PhaseRevision = matchContext.PhaseRevision,
		RosterUserIds = rosterIds,
		Roles = normalizedRoles,
		PolicyVersion = stateConfig.PolicyVersion,
		DownedEnabled = stateConfig.DownedEnabled,
		ReconnectEnabled = stateConfig.ReconnectEnabled,
	})
	local existing = self._matches[matchContext.MatchId]
	if existing then
		if existing.InitializeFingerprint ~= fingerprint then return "Conflict", nil, "MatchInitializationConflict" end
		return "AlreadyApplied", self:_outcomeSnapshot(existing), nil
	end
	local match = {
		MatchId = matchContext.MatchId,
		RosterRevision = matchContext.RosterRevision,
		MapVersion = matchContext.MapVersion,
		Phase = matchContext.Phase,
		PhaseRevision = matchContext.PhaseRevision,
		IsPaused = false,
		PolicyVersion = stateConfig.PolicyVersion,
		DownedEnabled = stateConfig.DownedEnabled,
		ReconnectEnabled = stateConfig.ReconnectEnabled,
		InitializeFingerprint = fingerprint,
		StateRevision = 1,
		Participants = {},
		Operations = {},
		Destroyed = false,
	}
	for _, userId in ipairs(rosterIds) do
		local createdAt = self._now()
		if not isFinite(createdAt) then return "Unavailable", nil, "ClockUnavailable" end
		match.Participants[userId] = {
			UserId = userId,
			Role = normalizedRoles[userId],
			ParticipationState = "Active",
			StateRevision = 1,
			RosterRevision = matchContext.RosterRevision,
			MapVersion = matchContext.MapVersion,
			PhaseRevision = matchContext.PhaseRevision,
			CreatedAt = createdAt,
			LastTransition = nil,
			EscapedAt = nil,
			EliminatedAt = nil,
			DisconnectedAt = nil,
			ReasonCode = nil,
			RejoinEligible = stateConfig.ReconnectEnabled,
		}
	end
	self._matches[matchContext.MatchId] = match
	return "Succeeded", self:_outcomeSnapshot(match), nil
end

function Service:_participantSnapshot(match: any, participant: any): any
	local copy = copySafe(participant)
	copy.MatchId = match.MatchId
	copy.PolicyVersion = match.PolicyVersion
	return freezeDeep(copy)
end

function Service:_outcomeSnapshot(match: any): any
	local participants = {}
	local counts = {
		ParticipantCount = 0,
		SurvivorCount = 0,
		ActiveSurvivorCount = 0,
		DownedSurvivorCount = 0,
		EscapedSurvivorCount = 0,
		EliminatedSurvivorCount = 0,
		DisconnectedSurvivorCount = 0,
		ThreatControllerUserId = nil,
		ThreatControllerState = nil,
	}
	local userIds = {}
	for userId in pairs(match.Participants) do table.insert(userIds, userId) end
	table.sort(userIds)
	local maxRevision = 0
	for _, userId in ipairs(userIds) do
		local participant = match.Participants[userId]
		counts.ParticipantCount += 1
		if participant.Role == "Threat" then
			counts.ThreatControllerUserId = userId
			counts.ThreatControllerState = participant.ParticipationState
		else
			counts.SurvivorCount += 1
			local state = participant.ParticipationState
			if state == "Active" or state == "Revived" then
				counts.ActiveSurvivorCount += 1
			elseif state == "Downed" then
				counts.DownedSurvivorCount += 1
			elseif state == "Escaped" then
				counts.EscapedSurvivorCount += 1
			elseif state == "Eliminated" then
				counts.EliminatedSurvivorCount += 1
			elseif state == "Disconnected" or state == "DisconnectedPending"
				or state == "DisconnectedTerminal" or state == "ReconnectPending" then
				counts.DisconnectedSurvivorCount += 1
			end
		end
		maxRevision = math.max(maxRevision, participant.StateRevision)
		table.insert(participants, self:_participantSnapshot(match, participant))
	end
	return freezeDeep({
		MatchId = match.MatchId,
		RosterRevision = match.RosterRevision,
		MapVersion = match.MapVersion,
		Phase = match.Phase,
		PhaseRevision = match.PhaseRevision,
		IsPaused = match.IsPaused == true,
		PolicyVersion = match.PolicyVersion,
		SnapshotRevision = maxRevision,
		Participants = participants,
		Counts = counts,
	})
end

function Service:SetMatchPaused(matchId: string, paused: boolean)
	if self._destroyed then return false, "ServiceDestroyed" end
	if typeof(paused) ~= "boolean" then return false, "InvalidPauseState" end
	local match = self._matches[matchId]
	if match == nil or match.Destroyed then return false, "MatchNotFound" end
	if match.IsPaused == paused then return true, nil end
	match.IsPaused = paused
	match.StateRevision += 1
	self.StateChanged:Fire(matchId, nil, self:_outcomeSnapshot(match), "PauseChanged")
	return true, nil
end

function Service:ApplyMatchPhase(matchId: string, phase: string, phaseRevision: number)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	if not nonEmpty(matchId) or not nonEmpty(phase) or not isPositiveInteger(phaseRevision) then
		return "Rejected", nil, "InvalidMatchPhaseContext"
	end
	local match = self._matches[matchId]
	if match == nil or match.Destroyed then return "NotFound", nil, "MatchNotFound" end
	if phaseRevision < match.PhaseRevision then return "Rejected", nil, "StalePhaseRevision" end
	if phaseRevision == match.PhaseRevision then
		if match.Phase == phase then return "AlreadyApplied", self:_outcomeSnapshot(match), nil end
		return "Conflict", nil, "PhaseRevisionPayloadConflict"
	end
	if phaseRevision ~= match.PhaseRevision + 1 then return "Rejected", nil, "PhaseRevisionGap" end
	match.Phase = phase
	match.PhaseRevision = phaseRevision
	match.StateRevision += 1
	local snapshot = self:_outcomeSnapshot(match)
	self.StateChanged:Fire(matchId, nil, snapshot, "PhaseChanged")
	return "Succeeded", snapshot, nil
end

function Service:GetParticipantSnapshot(matchId: string, userId: number)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	local match = self._matches[matchId]
	if match == nil or match.Destroyed then return "NotFound", nil, "MatchNotFound" end
	local participant = match.Participants[userId]
	if participant == nil then return "NotFound", nil, "ParticipantNotFound" end
	return "Found", self:_participantSnapshot(match, participant), nil
end

function Service:GetOutcomeSnapshot(matchId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	local match = self._matches[matchId]
	if match == nil or match.Destroyed then return "NotFound", nil, "MatchNotFound" end
	return "Found", self:_outcomeSnapshot(match), nil
end

function Service:_applyTransition(matchId: string, userId: number, operationId: string, operationType: string, payload: any, allowedStates: {[string]: boolean}, nextState: string, metadata: any?)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	if not nonEmpty(matchId) or not isPositiveInteger(userId) or not nonEmpty(operationId) then
		return "Rejected", nil, "InvalidMutationContext"
	end
	local match = self._matches[matchId]
	if match == nil or match.Destroyed then return "NotFound", nil, "MatchNotFound" end
	local participant = match.Participants[userId]
	if participant == nil then return "NotFound", nil, "ParticipantNotFound" end
	local fingerprintOk, fingerprint = pcall(stableEncode, {
		MatchId = matchId,
		UserId = userId,
		OperationType = operationType,
		Payload = payload,
	})
	if not fingerprintOk then return "Rejected", nil, tostring(fingerprint) end
	local previous = match.Operations[operationId]
	if previous then
		if previous.Fingerprint ~= fingerprint then return "Conflict", nil, "OperationPayloadConflict" end
		return "AlreadyApplied", previous.Snapshot, previous.Reason
	end
	if match.Phase == "Results" or match.Phase == "Returning" or match.Phase == "Closed" then
		return "Rejected", self:_participantSnapshot(match, participant), "ParticipantStateMutationClosedForPhase"
	end
	if match.IsPaused and operationType ~= "DisconnectedPending" and operationType ~= "DisconnectedTerminal"
		and operationType ~= "Rejoined" then
		return "Rejected", self:_participantSnapshot(match, participant), "ParticipantStateMutationBlockedWhilePaused"
	end
	if participant.ParticipationState == nextState then
		local snapshot = self:_participantSnapshot(match, participant)
		match.Operations[operationId] = { Fingerprint = fingerprint, Snapshot = snapshot, Reason = nil }
		return "AlreadyApplied", snapshot, nil
	end
	if not allowedStates[participant.ParticipationState] then
		return "Rejected", self:_participantSnapshot(match, participant), "InvalidParticipantStateTransition"
	end
	local now = self._now()
	if not isFinite(now) then return "Unavailable", nil, "ClockUnavailable" end
	local previousState = participant.ParticipationState
	participant.ParticipationState = nextState
	participant.StateRevision += 1
	match.StateRevision += 1
	participant.LastTransition = {
		OperationId = operationId,
		OperationType = operationType,
		FromState = previousState,
		ToState = nextState,
		At = now,
	}
	if metadata then
		for key, value in pairs(metadata) do
			if key == "ClearDisconnectMetadata" and value == true then
				participant.DisconnectId = nil
				participant.DisconnectGraceDeadline = nil
				participant.StateBeforeDisconnect = nil
				participant.DisconnectedAt = nil
			elseif key ~= "FromState" then
				participant[key] = copySafe(value)
			end
		end
	end
	if nextState == "Escaped" then participant.EscapedAt = now end
	if nextState == "Eliminated" then participant.EliminatedAt = now end
	if nextState == "Disconnected" or nextState == "DisconnectedPending"
		or nextState == "DisconnectedTerminal" then
		participant.DisconnectedAt = now
	end
	local snapshot = self:_participantSnapshot(match, participant)
	match.Operations[operationId] = { Fingerprint = fingerprint, Snapshot = snapshot, Reason = nil }
	self.StateChanged:Fire(matchId, userId, snapshot, operationType)
	return "Succeeded", snapshot, nil
end

function Service:MarkDowned(matchId: string, userId: number, effectId: string)
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotFound" end
	if not match.DownedEnabled then return "Rejected", nil, "DownedDisabled" end
	local participant = match.Participants[userId]
	if participant == nil or participant.Role ~= "Survivor" then return "Rejected", nil, "SurvivorTargetRequired" end
	return self:_applyTransition(matchId, userId, effectId, "MarkDowned", {}, { Active = true, Revived = true }, "Downed")
end

function Service:MarkRevived(matchId: string, userId: number, reviveOperationId: string)
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotFound" end
	if not match.DownedEnabled then return "Rejected", nil, "DownedDisabled" end
	local participant = match.Participants[userId]
	if participant == nil or participant.Role ~= "Survivor" then return "Rejected", nil, "SurvivorTargetRequired" end
	return self:_applyTransition(matchId, userId, reviveOperationId, "MarkRevived", {}, { Downed = true }, "Revived")
end

function Service:MarkEliminated(matchId: string, userId: number, reasonCode: string, operationId: string)
	if not nonEmpty(reasonCode) then return "Rejected", nil, "ReasonCodeRequired" end
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotFound" end
	local participant = match.Participants[userId]
	if participant == nil or participant.Role ~= "Survivor" then return "Rejected", nil, "SurvivorTargetRequired" end
	return self:_applyTransition(matchId, userId, operationId, "MarkEliminated", { ReasonCode = reasonCode },
		{ Active = true, Revived = true, Downed = true, Disconnected = true, ReconnectPending = true },
		"Eliminated", { ReasonCode = reasonCode })
end

function Service:MarkEscaped(matchId: string, userId: number, escapeOperationId: string, extractionContext: any)
	if typeof(extractionContext) ~= "table" or not nonEmpty(extractionContext.ExtractionId)
		or not nonEmpty(extractionContext.MapVersion) then
		return "Rejected", nil, "InvalidExtractionContext"
	end
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotFound" end
	if match.IsPaused then return "Rejected", nil, "MatchPaused" end
	if match.Phase ~= "Active" and match.Phase ~= "Escalation" and match.Phase ~= "FinalObjective" then
		return "Rejected", nil, "InvalidMatchPhase"
	end
	if extractionContext.MapVersion ~= match.MapVersion then return "Rejected", nil, "ExtractionMapVersionMismatch" end
	local participant = match.Participants[userId]
	if participant == nil or participant.Role ~= "Survivor" then return "Rejected", nil, "SurvivorTargetRequired" end
	return self:_applyTransition(matchId, userId, escapeOperationId, "MarkEscaped", extractionContext,
		{ Active = true, Revived = true }, "Escaped", { ExtractionContext = extractionContext })
end

function Service:MarkDisconnectedPending(matchId: string, userId: number, disconnectId: string, graceDeadline: number)
	if not nonEmpty(disconnectId) or not isFinite(graceDeadline) then
		return "Rejected", nil, "InvalidDisconnectContext"
	end
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotFound" end
	local participant = match.Participants[userId]
	if participant == nil then return "NotFound", nil, "ParticipantNotFound" end
	if participant.Role ~= "Threat" and participant.Role ~= "Survivor" then
		return "Rejected", nil, "InvalidParticipantRole"
	end
	local previousState = participant.ParticipationState
	if previousState == "DisconnectedPending" or previousState == "Disconnected"
		or previousState == "ReconnectPending" then
		if participant.DisconnectId ~= disconnectId
			or participant.DisconnectGraceDeadline ~= graceDeadline then
			return "Conflict", self:_participantSnapshot(match, participant), "ConflictingDisconnectEvent"
		end
	end
	if previousState ~= "Active" and previousState ~= "Revived" and previousState ~= "Downed"
		and previousState ~= "DisconnectedPending" then
		return "Rejected", self:_participantSnapshot(match, participant), "InvalidParticipantStateTransition"
	end
	local stateBeforeDisconnect = participant.StateBeforeDisconnect or previousState
	return self:_applyTransition(matchId, userId, disconnectId, "MarkDisconnectedPending", {
		DisconnectId = disconnectId,
		GraceDeadline = graceDeadline,
		StateBeforeDisconnect = stateBeforeDisconnect,
	}, { Active = true, Revived = true, Downed = true }, "DisconnectedPending", {
		DisconnectId = disconnectId,
		DisconnectGraceDeadline = graceDeadline,
		StateBeforeDisconnect = stateBeforeDisconnect,
	})
end

-- Compatibility API for older callers which do not yet supply a grace deadline.
-- New MatchPlace composition must call MarkDisconnectedPending.
function Service:MarkDisconnected(matchId: string, userId: number, disconnectId: string, graceDeadline: number?)
	if graceDeadline ~= nil then
		return self:MarkDisconnectedPending(matchId, userId, disconnectId, graceDeadline)
	end
	if not nonEmpty(disconnectId) then return "Rejected", nil, "DisconnectIdRequired" end
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotFound" end
	local participant = match.Participants[userId]
	if participant == nil then return "NotFound", nil, "ParticipantNotFound" end
	local previousState = participant.ParticipationState
	return self:_applyTransition(matchId, userId, disconnectId, "MarkDisconnected", {}, {
		Active = true, Revived = true, Downed = true, ReconnectPending = true,
	}, "Disconnected", {
		DisconnectId = disconnectId,
		StateBeforeDisconnect = participant.StateBeforeDisconnect or previousState,
	})
end

function Service:MarkDisconnectedTerminal(matchId: string, userId: number, disconnectId: string, graceDeadline: number, operationId: string?)
	if not nonEmpty(disconnectId) or not isFinite(graceDeadline) then
		return "Rejected", nil, "InvalidDisconnectContext"
	end
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotFound" end
	local participant = match.Participants[userId]
	if participant == nil then return "NotFound", nil, "ParticipantNotFound" end
	local stableOperationId = operationId or (disconnectId .. ":expired")
	local transitionPayload = {
		DisconnectId = disconnectId,
		GraceDeadline = graceDeadline,
	}
	local allowedStates = {
		DisconnectedPending = true,
		Disconnected = true,
		ReconnectPending = true,
	}
	-- Resolve existing operation IDs before current-state checks. The first
	-- expiry transitions to DisconnectedTerminal, but exact retries must still
	-- return AlreadyApplied through the operation ledger.
	if match.Operations[stableOperationId] ~= nil then
		return self:_applyTransition(matchId, userId, stableOperationId,
			"MarkDisconnectedTerminal", transitionPayload, allowedStates, "DisconnectedTerminal")
	end
	if participant.ParticipationState ~= "DisconnectedPending"
		and participant.ParticipationState ~= "Disconnected"
		and participant.ParticipationState ~= "ReconnectPending" then
		return "Rejected", self:_participantSnapshot(match, participant), "ParticipantNotDisconnectedPending"
	end
	if participant.DisconnectId ~= disconnectId
		or participant.DisconnectGraceDeadline ~= graceDeadline then
		return "Conflict", self:_participantSnapshot(match, participant), "DisconnectIdentityMismatch"
	end
	return self:_applyTransition(matchId, userId, stableOperationId, "MarkDisconnectedTerminal",
		transitionPayload, allowedStates, "DisconnectedTerminal")
end

function Service:ReconcileRejoin(matchId: string, player: any, transferIdentity: any)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	if typeof(player) ~= "Instance" or not isPositiveInteger(player.UserId)
		or typeof(transferIdentity) ~= "table" or transferIdentity.MatchId ~= matchId
		or not nonEmpty(transferIdentity.TransferId) then
		return "Rejected", nil, "InvalidReconnectIdentity"
	end
	local match = self._matches[matchId]
	if match == nil then return "NotFound", nil, "MatchNotFound" end
	if not match.ReconnectEnabled then return "Rejected", nil, "ReconnectDisabled" end
	if transferIdentity.RosterRevision ~= match.RosterRevision or transferIdentity.MapVersion ~= match.MapVersion then
		return "Rejected", nil, "ReconnectRosterOrMapMismatch"
	end
	if typeof(self._rejoinValidator) ~= "function" then return "Unavailable", nil, "ReconnectValidatorUnavailable" end
	local participant = match.Participants[player.UserId]
	if participant == nil or (participant.Role ~= "Survivor" and participant.Role ~= "Threat") then
		return "Rejected", nil, "ParticipantReconnectRequired"
	end
	local fingerprintOk, fingerprint = pcall(stableEncode, {
		MatchId = matchId,
		UserId = player.UserId,
		OperationType = "ReconcileRejoin",
		Payload = transferIdentity,
	})
	if not fingerprintOk then return "Rejected", nil, tostring(fingerprint) end
	local previous = match.Operations[transferIdentity.TransferId]
	if previous then
		if previous.Fingerprint ~= fingerprint then return "Conflict", nil, "OperationPayloadConflict" end
		return "AlreadyApplied", previous.Snapshot, previous.Reason
	end
	if participant.ParticipationState ~= "Disconnected"
		and participant.ParticipationState ~= "DisconnectedPending"
		and participant.ParticipationState ~= "ReconnectPending" then
		return "Rejected", self:_participantSnapshot(match, participant), "ParticipantNotDisconnected"
	end
	local ok, accepted, reason = pcall(self._rejoinValidator, match, player, transferIdentity)
	if not ok then return "Unavailable", nil, "ReconnectValidationFailed" end
	if accepted == "Pending" then
		if participant.ParticipationState == "Disconnected"
			or participant.ParticipationState == "DisconnectedPending" then
			return self:_applyTransition(matchId, player.UserId, transferIdentity.TransferId .. ":pending",
				"ReconcileRejoinPending", transferIdentity,
				{ Disconnected = true, DisconnectedPending = true }, "ReconnectPending",
				{ RejoinEligible = true })
		end
		return "Pending", self:_participantSnapshot(match, participant), reason or "ReconnectValidationPending"
	end
	if accepted ~= true then return "Rejected", self:_participantSnapshot(match, participant), reason or "ReconnectNotAuthorized" end
	local restoreState = participant.StateBeforeDisconnect
	if restoreState ~= "Active" and restoreState ~= "Revived" and restoreState ~= "Downed" then
		return "Rejected", self:_participantSnapshot(match, participant), "CanonicalRestoreStateUnavailable"
	end
	if restoreState == "Downed" and not match.DownedEnabled then
		return "Rejected", self:_participantSnapshot(match, participant), "DownedStateNotEnabled"
	end
	return self:_applyTransition(matchId, player.UserId, transferIdentity.TransferId, "ReconcileRejoin",
		transferIdentity, { Disconnected = true, DisconnectedPending = true, ReconnectPending = true },
		restoreState, { RejoinEligible = true, ClearDisconnectMetadata = true })
end

function Service:GetReadiness(matchId: string)
	if self._destroyed then return false, "ServiceDestroyed" end
	local match = self._matches[matchId]
	if match == nil or match.Destroyed then return false, "MatchNotInitialized" end
	return true, nil
end

function Service:DestroyMatch(matchId: string, reason: string?)
	local match = self._matches[matchId]
	if match == nil then return true, nil end
	match.Destroyed = true
	match.DestroyReason = reason or "MatchDestroyed"
	self._matches[matchId] = nil
	return true, nil
end

function Service:Destroy()
	if self._destroyed then return true, nil end
	self._destroyed = true
	table.clear(self._matches)
	self.StateChanged:Destroy()
	return true, nil
end

return Service
