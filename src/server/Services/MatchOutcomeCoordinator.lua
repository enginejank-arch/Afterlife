--!strict
-- RUINED SEASON | Canonical match outcome and disconnect coordinator.
-- MatchService remains the only phase/winner authority. This coordinator only
-- snapshots canonical participant/objective state and evaluates approved policies.

local Coordinator = {}
Coordinator.__index = Coordinator

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function positiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value
		and value > 0 and value < math.huge and value % 1 == 0
end

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function validateInitializedContext(contexts: any, matchContext: any): (boolean, string?)
	local initialized = contexts[matchContext.MatchId]
	if initialized == nil then return false, "OutcomeMatchContextNotInitialized" end
	if initialized.MapId ~= matchContext.MapId
		or initialized.MapVersion ~= matchContext.MapVersion
		or initialized.RosterRevision ~= matchContext.RosterRevision then
		return false, "OutcomeMatchContextConflict"
	end
	return true, nil
end

local function validateParticipantSnapshot(matchContext: any, snapshot: any): (boolean, string?)
	if typeof(snapshot) ~= "table"
		or snapshot.MatchId ~= matchContext.MatchId
		or snapshot.MapVersion ~= matchContext.MapVersion
		or snapshot.RosterRevision ~= matchContext.RosterRevision then
		return false, "CanonicalParticipantSnapshotIdentityMismatch"
	end
	if matchContext.Phase ~= nil and snapshot.Phase ~= matchContext.Phase then
		return false, "CanonicalParticipantPhaseStale"
	end
	if matchContext.PhaseRevision ~= nil and snapshot.PhaseRevision ~= matchContext.PhaseRevision then
		return false, "CanonicalParticipantPhaseRevisionStale"
	end
	if typeof(matchContext.IsPaused) == "boolean" and snapshot.IsPaused ~= matchContext.IsPaused then
		return false, "CanonicalParticipantPauseStateStale"
	end
	return true, nil
end

local function validateObjectiveSnapshot(matchContext: any, snapshot: any): (boolean, string?)
	if typeof(snapshot) ~= "table" or snapshot.MatchId ~= matchContext.MatchId
		or snapshot.MapId ~= matchContext.MapId
		or snapshot.MapVersion ~= matchContext.MapVersion
		or snapshot.RosterRevision ~= matchContext.RosterRevision then
		return false, "ObjectiveSnapshotIdentityMismatch"
	end
	if typeof(matchContext.IsPaused) == "boolean" and snapshot.IsPaused ~= matchContext.IsPaused then
		return false, "ObjectiveSnapshotPauseStateStale"
	end
	if typeof(snapshot.ExtractionReady) ~= "boolean" then
		return false, "ObjectiveExtractionReadinessMissing"
	end
	return true, nil
end

function Coordinator.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.SurvivorStateService ~= nil, "SurvivorStateServiceRequired")
	assert(dependencies.ObjectiveService ~= nil, "ObjectiveServiceRequired")
	assert(typeof(dependencies.SurvivorVictoryPolicy) == "table"
		and typeof(dependencies.SurvivorVictoryPolicy.Evaluate) == "function", "SurvivorVictoryPolicyRequired")
	assert(typeof(dependencies.DisconnectPolicy) == "table"
		and typeof(dependencies.DisconnectPolicy.Evaluate) == "function", "DisconnectPolicyRequired")
	assert(typeof(dependencies.PolicyProvider) == "table"
		and typeof(dependencies.PolicyProvider.GetPolicies) == "function", "OutcomePolicyProviderRequired")
	assert(typeof(dependencies.Now) == "function", "MonotonicClockRequired")
	assert(typeof(dependencies.OperationIdFactory) == "function", "OperationIdFactoryRequired")
	return setmetatable({
		_participants = dependencies.SurvivorStateService,
		_objectives = dependencies.ObjectiveService,
		_victoryPolicy = dependencies.SurvivorVictoryPolicy,
		_disconnectPolicy = dependencies.DisconnectPolicy,
		_policyProvider = dependencies.PolicyProvider,
		_now = dependencies.Now,
		_operationIdFactory = dependencies.OperationIdFactory,
		_contexts = {},
		_destroyed = false,
	}, Coordinator)
end

function Coordinator:Initialize(matchContext: any)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	if typeof(matchContext) ~= "table" or not nonEmpty(matchContext.MatchId)
		or not nonEmpty(matchContext.MapId) or not nonEmpty(matchContext.MapVersion)
		or not positiveInteger(matchContext.RosterRevision) then
		return "Rejected", nil, "InvalidOutcomeMatchContext"
	end
	local existing = self._contexts[matchContext.MatchId]
	if existing then
		if existing.MapId ~= matchContext.MapId or existing.MapVersion ~= matchContext.MapVersion
			or existing.RosterRevision ~= matchContext.RosterRevision then
			return "Conflict", nil, "OutcomeMatchContextConflict"
		end
		return "AlreadyApplied", existing, nil
	end
	self._contexts[matchContext.MatchId] = {
		MatchId = matchContext.MatchId,
		MapId = matchContext.MapId,
		MapVersion = matchContext.MapVersion,
		RosterRevision = matchContext.RosterRevision,
	}
	return "Succeeded", self._contexts[matchContext.MatchId], nil
end

function Coordinator:_policies(context: any)
	local status, policies, reason = self._policyProvider:GetPolicies(context.MapId, context.MapVersion)
	if status ~= "Found" or typeof(policies) ~= "table" then
		return nil, reason or "OwnerApprovedOutcomePoliciesRequired"
	end
	-- A non-candidate configuration string is not sufficient: the executable
	-- policy implementation and its immutable version must also match exactly.
	if policies.SurvivorVictoryPolicyVersion ~= self._victoryPolicy.Version then
		return nil, "SurvivorVictoryPolicyImplementationMismatch"
	end
	if policies.DisconnectPolicyVersion ~= self._disconnectPolicy.Version then
		return nil, "DisconnectPolicyImplementationMismatch"
	end
	return policies, nil
end

function Coordinator:ValidateStoredCandidate(matchContext: any, candidate: any)
	if self._destroyed then return false, "ServiceDestroyed" end
	if typeof(matchContext) ~= "table" or not nonEmpty(matchContext.MatchId)
		or not nonEmpty(matchContext.MapId) or not nonEmpty(matchContext.MapVersion)
		or not positiveInteger(matchContext.RosterRevision) then
		return false, "InvalidOutcomeMatchContext"
	end
	local contextValid, contextReason = validateInitializedContext(self._contexts, matchContext)
	if not contextValid then return false, contextReason end
	if typeof(candidate) ~= "table"
		or candidate.MatchId ~= matchContext.MatchId
		or candidate.MapId ~= matchContext.MapId
		or candidate.MapVersion ~= matchContext.MapVersion
		or candidate.RosterRevision ~= matchContext.RosterRevision
		or (candidate.Outcome ~= "SurvivorVictory" and candidate.Outcome ~= "ThreatVictory"
			and candidate.Outcome ~= "Draw" and candidate.Outcome ~= "InvalidMatch"
			and candidate.Outcome ~= "AbortedNoContest") then
		return false, "StoredFinalizationCandidateIdentityMismatch"
	end
	local policies, policyReason = self:_policies(matchContext)
	if policies == nil then return false, policyReason or "OwnerApprovedOutcomePoliciesRequired" end
	if candidate.PolicyRevision ~= policies.PolicyRevision
		or candidate.SurvivorVictoryPolicyVersion ~= policies.SurvivorVictoryPolicyVersion
		or candidate.DisconnectPolicyVersion ~= policies.DisconnectPolicyVersion
		or candidate.ResultDefinitionVersion ~= policies.ResultDefinitionVersion then
		return false, "StoredFinalizationPolicyVersionMismatch"
	end
	return true, nil
end

function Coordinator:GetReadiness(matchContext: any)
	if self._destroyed then return false, "ServiceDestroyed" end
	if typeof(matchContext) ~= "table" or not nonEmpty(matchContext.MatchId)
		or not nonEmpty(matchContext.MapId) or not nonEmpty(matchContext.MapVersion)
		or not positiveInteger(matchContext.RosterRevision) then
		return false, "InvalidOutcomeMatchContext"
	end
	local contextValid, contextReason = validateInitializedContext(self._contexts, matchContext)
	if not contextValid then return false, contextReason end
	local policies, reason = self:_policies(matchContext)
	if policies == nil then return false, reason or "OwnerApprovedOutcomePoliciesRequired" end
	local stateReady, stateReason = self._participants:GetReadiness(matchContext.MatchId)
	if stateReady ~= true then return false, stateReason or "SurvivorStateNotReady" end
	local stateStatus, participantSnapshot, participantReason = self._participants:GetOutcomeSnapshot(matchContext.MatchId)
	if stateStatus ~= "Found" or typeof(participantSnapshot) ~= "table" then
		return false, participantReason or "CanonicalParticipantSnapshotUnavailable"
	end
	local participantValid, participantReasonCode = validateParticipantSnapshot(matchContext, participantSnapshot)
	if not participantValid then return false, participantReasonCode end
	local objectiveOk, objectiveSnapshot = pcall(
		self._objectives.GetOutcomeSnapshot, self._objectives, matchContext.MatchId
	)
	if not objectiveOk or typeof(objectiveSnapshot) ~= "table" then
		return false, "ObjectiveOutcomeSnapshotUnavailable"
	end
	local objectiveValid, objectiveReason = validateObjectiveSnapshot(matchContext, objectiveSnapshot)
	if not objectiveValid then return false, objectiveReason end
	return true, nil
end

function Coordinator:GetCanonicalSnapshot(matchContext: any, flags: any?)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	if typeof(matchContext) ~= "table" or not nonEmpty(matchContext.MatchId)
		or not nonEmpty(matchContext.MapId) or not nonEmpty(matchContext.MapVersion)
		or not positiveInteger(matchContext.RosterRevision) then
		return "Rejected", nil, "InvalidOutcomeMatchContext"
	end
	local contextValid, contextReason = validateInitializedContext(self._contexts, matchContext)
	if not contextValid then return "Conflict", nil, contextReason end
	local stateStatus, participantSnapshot, stateReason = self._participants:GetOutcomeSnapshot(matchContext.MatchId)
	if stateStatus ~= "Found" or typeof(participantSnapshot) ~= "table" then
		return stateStatus, nil, stateReason or "CanonicalParticipantSnapshotUnavailable"
	end
	local participantValid, participantReason = validateParticipantSnapshot(matchContext, participantSnapshot)
	if not participantValid then
		local stalePhase = participantReason == "CanonicalParticipantPhaseStale"
			or participantReason == "CanonicalParticipantPhaseRevisionStale"
			or participantReason == "CanonicalParticipantPauseStateStale"
		return if stalePhase then "Pending" else "Conflict", nil, participantReason
	end
	local objectiveOk, objectiveSnapshot = pcall(self._objectives.GetOutcomeSnapshot, self._objectives, matchContext.MatchId)
	if not objectiveOk or typeof(objectiveSnapshot) ~= "table" then
		return "Unavailable", nil, "ObjectiveOutcomeSnapshotUnavailable"
	end
	local objectiveValid, objectiveReason = validateObjectiveSnapshot(matchContext, objectiveSnapshot)
	if not objectiveValid then
		local stalePause = objectiveReason == "ObjectiveSnapshotPauseStateStale"
		return if stalePause then "Pending" else "Conflict", nil, objectiveReason
	end
	local policies, policyReason = self:_policies(matchContext)
	if policies == nil then return "Pending", nil, policyReason end
	local snapshot = table.clone(participantSnapshot)
	snapshot.Phase = matchContext.Phase
	snapshot.PhaseRevision = matchContext.PhaseRevision
	snapshot.MatchPaused = matchContext.IsPaused == true
	snapshot.DisconnectPolicyVersion = policies.DisconnectPolicyVersion
	snapshot.SurvivorVictoryPolicyVersion = policies.SurvivorVictoryPolicyVersion
	snapshot.ExtractionReady = objectiveSnapshot.ExtractionReady == true
	snapshot.DeadlineReached = flags and flags.DeadlineReached == true or false
	snapshot.ThreatForfeit = flags and flags.ThreatForfeit == true or false
	snapshot.PreStartAborted = flags and flags.PreStartAborted == true or false
	snapshot.InfrastructureRecoveryPending = flags and flags.InfrastructureRecoveryPending == true or false
	snapshot.InfrastructureTerminalFailure = flags and flags.InfrastructureTerminalFailure == true or false
	snapshot.DownedEnabled = flags and flags.DownedEnabled == true or false
	snapshot.ResultDefinitionVersion = policies.ResultDefinitionVersion
	snapshot.PolicyRevision = policies.PolicyRevision
	return "Found", snapshot, nil
end

function Coordinator:Evaluate(matchContext: any, flags: any?)
	local status, snapshot, reason = self:GetCanonicalSnapshot(matchContext, flags)
	if status ~= "Found" or snapshot == nil then return "Pending", nil, reason or status end
	local policies = self:_policies(matchContext)
	if policies == nil then return "Pending", snapshot, "OwnerApprovedOutcomePoliciesRequired" end
	if snapshot.MatchPaused == true and not (flags and (flags.ThreatForfeit == true
		or flags.PreStartAborted == true or flags.InfrastructureTerminalFailure == true)) then
		return "Pending", snapshot, "MatchPaused"
	end
	local ok, decision, decisionReason, returnedVersion = pcall(
		self._victoryPolicy.Evaluate, snapshot, policies.SurvivorVictoryPolicyVersion
	)
	if not ok then return "Pending", snapshot, "SurvivorVictoryPolicyUnavailable" end
	if returnedVersion ~= nil and returnedVersion ~= policies.SurvivorVictoryPolicyVersion then
		return "Pending", snapshot, "SurvivorVictoryPolicyVersionMismatch"
	end
	if decision == "Continue" or decision == "SurvivorVictory" or decision == "ThreatVictory"
		or decision == "AbortedNoContest" or decision == "Pending" then
		return decision, snapshot, decisionReason
	end
	return "Pending", snapshot, "UnknownSurvivorVictoryDecision"
end

function Coordinator:HandleDisconnect(matchContext: any, player: any, disconnectRequest: any?)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	if typeof(matchContext) ~= "table" or typeof(player) ~= "Instance" or not player:IsA("Player") then
		return "Rejected", nil, "InvalidDisconnectContext"
	end

	-- MatchService creates this request once and retains it through bounded
	-- recovery. Retrying must never mint a new disconnect ID or move its
	-- occurrence timestamp / grace deadline forward.
	local request = disconnectRequest
	if request == nil then
		local occurredAt = self._now()
		if not finite(occurredAt) then return "Unavailable", nil, "DisconnectClockUnavailable" end
		local disconnectId = self._operationIdFactory(matchContext.MatchId, player.UserId, "Disconnect")
		if not nonEmpty(disconnectId) then return "Unavailable", nil, "DisconnectOperationIdentityUnavailable" end
		request = {
			UserId = player.UserId,
			DisconnectId = disconnectId,
			OccurredAt = occurredAt,
			GraceDeadline = nil,
		}
	end
	if typeof(request) ~= "table" or request.UserId ~= player.UserId
		or not nonEmpty(request.DisconnectId) or not finite(request.OccurredAt) then
		return "Rejected", nil, "InvalidDisconnectRetryIdentity"
	end

	local policies, policyReason = self:_policies(matchContext)
	if policies == nil then return "Pending", request, policyReason end
	if request.PolicyRevision == nil then
		request.PolicyRevision = policies.PolicyRevision
	elseif request.PolicyRevision ~= policies.PolicyRevision then
		return "Pending", request, "DisconnectPolicyRevisionChanged"
	end
	local configuredDeadline = request.OccurredAt + policies.DisconnectGraceSeconds
	if not finite(configuredDeadline) or configuredDeadline < request.OccurredAt then
		return "Pending", request, "DisconnectGraceDeadlineInvalid"
	end
	if request.GraceDeadline == nil then
		request.GraceDeadline = configuredDeadline
	elseif not finite(request.GraceDeadline) or request.GraceDeadline < request.OccurredAt then
		return "Rejected", request, "DisconnectGraceDeadlineInvalid"
	elseif request.GraceDeadline ~= configuredDeadline then
		return "Pending", request, "DisconnectGraceDeadlineChanged"
	end

	local snapshotStatus, snapshot, snapshotReason = self:GetCanonicalSnapshot(matchContext)
	if snapshotStatus ~= "Found" or snapshot == nil then
		return "Pending", request, snapshotReason or "DisconnectSnapshotUnavailable"
	end
	local event = {
		Type = "Disconnect",
		MatchId = matchContext.MatchId,
		RosterRevision = matchContext.RosterRevision,
		UserId = player.UserId,
		DisconnectId = request.DisconnectId,
		OccurredAt = request.OccurredAt,
		GraceDeadline = request.GraceDeadline,
		MapVersion = matchContext.MapVersion,
	}
	local ok, action, participantState, matchState, policyDeadline, reason = pcall(
		self._disconnectPolicy.Evaluate, snapshot, event, policies.DisconnectPolicyVersion
	)
	if not ok then return "Pending", request, "DisconnectPolicyUnavailable" end
	if action == "RejectStaleEvent" then return "Rejected", request, reason or "DisconnectEventRejected" end
	if action == "RecoveryPending" then return "Pending", request, reason or "DisconnectRecoveryPending" end
	local effectiveDeadline = policyDeadline or request.GraceDeadline
	if effectiveDeadline ~= request.GraceDeadline then
		return "Rejected", request, "DisconnectPolicyChangedGraceDeadline"
	end
	local pendingStatus, pendingSnapshot, pendingReason = self._participants:MarkDisconnectedPending(
		matchContext.MatchId, player.UserId, request.DisconnectId, effectiveDeadline
	)
	if pendingStatus ~= "Succeeded" and pendingStatus ~= "AlreadyApplied" then
		return "Pending", request, pendingReason or "DisconnectParticipantTransitionPending"
	end
	if action == "AbortPreStart" then
		local terminalStatus, terminalSnapshot, terminalReason = self._participants:MarkDisconnectedTerminal(
			matchContext.MatchId, player.UserId, request.DisconnectId, effectiveDeadline,
			request.DisconnectId .. ":prestart-terminal"
		)
		if terminalStatus ~= "Succeeded" and terminalStatus ~= "AlreadyApplied" then
			return "Pending", request, terminalReason or "PreStartDisconnectTerminalPending"
		end
		return action, {
			UserId = player.UserId,
			DisconnectId = request.DisconnectId,
			OccurredAt = request.OccurredAt,
			GraceDeadline = nil,
			MatchState = matchState,
			ParticipantSnapshot = terminalSnapshot,
		}, reason
	end
	return action, {
		UserId = player.UserId,
		DisconnectId = request.DisconnectId,
		OccurredAt = request.OccurredAt,
		GraceDeadline = request.GraceDeadline,
		PolicyRevision = request.PolicyRevision,
		ParticipantState = participantState,
		MatchState = matchState,
		ParticipantSnapshot = pendingSnapshot,
	}, reason
end

function Coordinator:HandleGraceExpired(matchContext: any, userId: number, disconnectId: string, graceDeadline: number, flags: any?)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	local policies, policyReason = self:_policies(matchContext)
	if policies == nil then return "Pending", nil, policyReason end
	local now = self._now()
	if not finite(now) then return "Unavailable", nil, "DisconnectClockUnavailable" end
	local snapshotStatus, snapshot, snapshotReason = self:GetCanonicalSnapshot(matchContext, flags)
	if snapshotStatus ~= "Found" or snapshot == nil then
		return "Pending", nil, snapshotReason or "DisconnectSnapshotUnavailable"
	end
	local event = {
		Type = "GraceExpired",
		MatchId = matchContext.MatchId,
		RosterRevision = matchContext.RosterRevision,
		UserId = userId,
		DisconnectId = disconnectId,
		GraceDeadline = graceDeadline,
		Now = now,
		MapVersion = matchContext.MapVersion,
	}
	local ok, action, participantState, matchState, _, reason = pcall(
		self._disconnectPolicy.Evaluate, snapshot, event, policies.DisconnectPolicyVersion
	)
	if not ok then return "Pending", nil, "DisconnectPolicyUnavailable" end
	if action == "RejectStaleEvent" then return "Rejected", nil, reason or "StaleDisconnectExpiry" end
	if action == "RecoveryPending" then return "Pending", nil, reason or "DisconnectRecoveryPending" end
	if action ~= "MarkDisconnectedTerminal" and action ~= "ThreatForfeit" then
		return "Rejected", nil, "UnexpectedDisconnectExpiryAction"
	end
	local terminalStatus, terminalSnapshot, terminalReason = self._participants:MarkDisconnectedTerminal(
		matchContext.MatchId, userId, disconnectId, graceDeadline, disconnectId .. ":expired"
	)
	if terminalStatus ~= "Succeeded" and terminalStatus ~= "AlreadyApplied" then
		return "Pending", nil, terminalReason or "DisconnectTerminalTransitionPending"
	end
	return action, {
		ParticipantState = participantState,
		MatchState = matchState,
		ParticipantSnapshot = terminalSnapshot,
	}, reason
end

function Coordinator:HandleVerifiedRejoin(matchContext: any, player: any, transferIdentity: any)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	local policies, policyReason = self:_policies(matchContext)
	if policies == nil then return "Pending", nil, policyReason end
	local snapshotStatus, snapshot, snapshotReason = self:GetCanonicalSnapshot(matchContext)
	if snapshotStatus ~= "Found" or snapshot == nil then
		return "Pending", nil, snapshotReason or "ReconnectSnapshotUnavailable"
	end
	local event = table.clone(transferIdentity or {})
	event.Type = "VerifiedRejoin"
	event.MatchId = matchContext.MatchId
	event.RosterRevision = matchContext.RosterRevision
	event.UserId = player.UserId
	event.MapVersion = matchContext.MapVersion
	local ok, action, restoreState, matchState, _, reason = pcall(
		self._disconnectPolicy.Evaluate, snapshot, event, policies.DisconnectPolicyVersion
	)
	if not ok then return "Pending", nil, "DisconnectPolicyUnavailable" end
	if action ~= "RejoinAccepted" then return action, nil, reason or "ReconnectRejected" end
	local status, participantSnapshot, reconcileReason = self._participants:ReconcileRejoin(
		matchContext.MatchId, player, transferIdentity
	)
	if status ~= "Succeeded" and status ~= "AlreadyApplied" then
		return "Pending", nil, reconcileReason or "ReconnectStateReconciliationPending"
	end
	return action, {
		RestoreState = restoreState,
		MatchState = matchState,
		ParticipantSnapshot = participantSnapshot,
	}, nil
end

function Coordinator:DestroyMatch(matchId: string)
	self._contexts[matchId] = nil
	return true
end

function Coordinator:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	table.clear(self._contexts)
	return true
end

return Coordinator
