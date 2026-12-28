--!strict
-- CombatService effect catalog, idempotency, health and revive lifecycle tests.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local CombatService = require(Services:WaitForChild("CombatService"))
local SurvivorStateService = require(Services:WaitForChild("SurvivorStateService"))

local function newSignal()
	local listeners = {}
	local event = {}
	function event:Connect(callback)
		table.insert(listeners, callback)
		local connected = true
		return { Disconnect = function()
			if not connected then return end
			connected = false
			for index, existing in ipairs(listeners) do
				if existing == callback then table.remove(listeners, index) break end
			end
		end }
	end
	function event:Fire(...)
		for _, callback in ipairs(table.clone(listeners)) do callback(...) end
	end
	function event:Destroy() table.clear(listeners) end
	local bindable = { Event = event }
	function bindable:Fire(...) return event:Fire(...) end
	function bindable:Destroy() return event:Destroy() end
	function bindable:Connect(callback) return event:Connect(callback) end
	return bindable
end

local now = 100
local function clock() return now end
local stateService = SurvivorStateService.new({ Now = clock, CreateSignal = newSignal })
local context = {
	MatchId = "match-combat-01",
	RosterRevision = 5,
	MapVersion = "HOLLOW-FOREST-V1",
	Phase = "Active",
	PhaseRevision = 2,
}
local roster = { 1001, 2001, 2002 }
local roles = {
	[1001] = { UserId = 1001, Role = "Threat" },
	[2001] = { UserId = 2001, Role = "Survivor" },
	[2002] = { UserId = 2002, Role = "Survivor" },
}
local stateConfig = {
	PolicyVersion = "RS_PARTICIPANT_STATE_V1",
	DownedEnabled = true,
	ReconnectEnabled = false,
}
assert(stateService:Initialize(context, roster, roles, stateConfig) == "Succeeded", "Survivor state initialization failed")

local definitions = {
	LIGHT = {
		EffectDefinitionId = "LIGHT",
		Version = 1,
		EffectType = "Damage",
		Damage = 25,
		AllowedTargetRoles = { "Survivor" },
		AllowedParticipantStates = { "Active", "Revived" },
	},
	HEAVY = {
		EffectDefinitionId = "HEAVY",
		Version = 1,
		EffectType = "Damage",
		Damage = 100,
		AllowedTargetRoles = { "Survivor" },
		AllowedParticipantStates = { "Active", "Revived" },
	},
	SLOW = {
		EffectDefinitionId = "SLOW",
		Version = 1,
		EffectType = "Status",
		StatusEffect = { StatusId = "Slow", DurationSeconds = 10, StackPolicy = "Replace" },
		AllowedTargetRoles = { "Survivor" },
		AllowedParticipantStates = { "Active", "Revived" },
	},
}
local effectCatalog = {
	Get = function(_self, effectId, version)
		local definition = definitions[effectId]
		if definition and definition.Version == version then return definition end
		return nil
	end,
}
local authorization = {
	ValidateEffect = function(_self, _context, _target, _source, _definition)
		return true, nil
	end,
}
local reviveValidator = {
	Validate = function(_self, _context, _reviver, _targetUserId)
		return true, nil
	end,
}
local operationCounter = 0
local combat = CombatService.new({
	Now = clock,
	CreateSignal = newSignal,
	IsPlayer = function(player) return typeof(player) == "table" and player.UserId ~= nil end,
})
local combatConfig = {
	PolicyVersion = "RS_COMBAT_V1",
	MaxHealth = 100,
	InitialHealth = 100,
	MaxDamagePerEffect = 100,
	MaxStatusEffectsPerPlayer = 4,
	DownedEnabled = true,
	ReviveEnabled = true,
	ReviveDurationSeconds = 5,
	ReviveHealth = 30,
	EffectCatalog = effectCatalog,
	Authorization = authorization,
	SurvivorStateService = stateService,
	ReviveValidator = reviveValidator,
	OperationIdFactory = function()
		operationCounter += 1
		return "revive-op-" .. tostring(operationCounter)
	end,
}
assert(combat:Initialize(context, roster, roles, combatConfig) == "Succeeded", "Combat initialization failed")
local participantChanges = {}
combat.ParticipantChanged.Event:Connect(function(matchId, userId, reason)
	table.insert(participantChanges, { MatchId = matchId, UserId = userId, Reason = reason })
end)
local selfCombatStatus, selfCombat = combat:GetParticipantCombatSnapshot(context.MatchId, { UserId = 2001 })
assert(selfCombatStatus == "Found" and selfCombat.Health == 100 and selfCombat.MaxHealth == 100,
	"Self-only combat snapshot failed")
assert(selfCombat.ParticipationState == "Active" and selfCombat.PhaseRevision == 2
	and selfCombat.ParticipantPhaseRevision == 2,
	"Self-only combat snapshot must include safe participant/phase state")
assert(selfCombat.UserId == nil and selfCombat.PolicyVersion == nil,
	"Self-only combat snapshot must omit internal identity/policy fields")
local invalidSelfStatus = combat:GetParticipantCombatSnapshot(context.MatchId, nil)
assert(invalidSelfStatus == "Rejected", "Invalid self snapshot caller must be rejected")
local samePhaseStatus = combat:ApplyMatchPhase(context.MatchId, "Active", 2)
assert(samePhaseStatus == "AlreadyApplied", "Same phase revision/value must be idempotent")
local conflictPhaseStatus, _, conflictPhaseReason = combat:ApplyMatchPhase(context.MatchId, "Results", 2)
assert(conflictPhaseStatus == "Conflict" and conflictPhaseReason == "PhaseRevisionPayloadConflict",
	"Same phase revision with a different phase must conflict")
local stalePhaseStatus, _, stalePhaseReason = combat:ApplyMatchPhase(context.MatchId, "Preparation", 1)
assert(stalePhaseStatus == "Conflict" and stalePhaseReason == "StalePhaseRevision",
	"Stale phase revision must conflict")

local driftPhaseStatus = combat:ApplyMatchPhase(context.MatchId, "Escalation", 3)
assert(driftPhaseStatus == "Succeeded", "Combat phase should advance before Survivor phase fan-out")
local driftEffectEnvelope = {
	EffectId = "phase-drift-effect",
	EffectDefinitionId = "LIGHT",
	EffectDefinitionVersion = 1,
	SourceContext = { SourceType = "ThreatAbility", SourceUserId = 1001 },
	MapVersion = context.MapVersion,
	PhaseRevision = 3,
}
local driftEffectStatus, _, driftEffectReason =
	combat:ApplyEffect(context.MatchId, { UserId = 2001 }, driftEffectEnvelope)
assert(driftEffectStatus == "Unavailable" and driftEffectReason == "ParticipantPhaseRevisionMismatch",
	"Effects must fail closed while Survivor phase fan-out is incomplete")
local driftReviveStatus, _, driftReviveReason =
	combat:BeginRevive(context.MatchId, { UserId = 2002 }, 2001, "phase-drift-revive")
assert(driftReviveStatus == "Unavailable" and driftReviveReason == "ParticipantPhaseRevisionMismatch",
	"Revives must fail closed while Survivor phase fan-out is incomplete")
local stateDriftPhaseStatus = stateService:ApplyMatchPhase(context.MatchId, "Escalation", 3)
assert(stateDriftPhaseStatus == "Succeeded", "Survivor phase fan-out should catch up")
context.PhaseRevision = 3

local function envelope(effectId, definitionId, sourceUserId)
	return {
		EffectId = effectId,
		EffectDefinitionId = definitionId,
		EffectDefinitionVersion = 1,
		SourceContext = { SourceType = "ThreatAbility", SourceUserId = sourceUserId or 1001 },
		MapVersion = context.MapVersion,
		PhaseRevision = context.PhaseRevision,
	}
end

local lightStatus, lightSnapshot = combat:ApplyEffect(context.MatchId, { UserId = 2001 }, envelope("effect-light-1", "LIGHT"))
assert(lightStatus == "Succeeded" and lightSnapshot.Health == 75, "Server catalog damage was not applied")
assert(#participantChanges == 1 and participantChanges[1].UserId == 2001 and participantChanges[1].Reason == "EffectApplied", "Committed effect must emit a self-publication signal")
local duplicateStatus = combat:ApplyEffect(context.MatchId, { UserId = 2001 }, envelope("effect-light-1", "LIGHT"))
assert(duplicateStatus == "AlreadyApplied", "Duplicate effect must be idempotent")
assert(#participantChanges == 1, "Duplicate effect replay must not emit a second change event")
local changedPayload = envelope("effect-light-1", "LIGHT", 1002)
local conflictStatus = combat:ApplyEffect(context.MatchId, { UserId = 2001 }, changedPayload)
assert(conflictStatus == "Conflict", "Changed effect payload must conflict")

local statusStatus, statusSnapshot = combat:ApplyEffect(context.MatchId, { UserId = 2001 }, envelope("effect-slow-1", "SLOW"))
assert(statusStatus == "Succeeded" and #statusSnapshot.StatusEffects == 1, "Status effect application failed")
local activeSelfStatus, activeSelfCombat = combat:GetParticipantCombatSnapshot(context.MatchId, { UserId = 2001 })
assert(activeSelfStatus == "Found" and #activeSelfCombat.StatusEffects == 1,
	"Self-only snapshot must include active status")
assert(activeSelfCombat.StatusEffects[1].SourceEffectId == nil
	and activeSelfCombat.StatusEffects[1].RemainingSeconds > 0,
	"Self-only status projection must omit internal effect identity")

local heavyStatus, heavySnapshot = combat:ApplyEffect(context.MatchId, { UserId = 2001 }, envelope("effect-heavy-1", "HEAVY"))
assert(heavyStatus == "Succeeded" and heavySnapshot.Health == 0, "Lethal damage did not reach zero health")
assert(heavySnapshot.ParticipantState.ParticipationState == "Downed", "Lethal damage did not use SurvivorStateService downed transition")

local beginStatus, reviveSnapshot, reviveOperationId = combat:BeginRevive(context.MatchId, { UserId = 2002 }, 2001, "client-revive-1")
assert(beginStatus == "Succeeded" and reviveOperationId ~= nil and reviveSnapshot.State == "InProgress", "BeginRevive failed")
local repeatedBegin = combat:BeginRevive(context.MatchId, { UserId = 2002 }, 2001, "client-revive-1")
assert(repeatedBegin == "AlreadyApplied", "Duplicate revive request must be idempotent")
local earlyCommit = combat:CommitRevive(context.MatchId, reviveOperationId)
assert(earlyCommit == "Pending", "Revive must not complete before its configured duration")
now = now + 6
local commitStatus, committed = combat:CommitRevive(context.MatchId, reviveOperationId)
assert(commitStatus == "Succeeded" and committed.State == "Completed" and committed.HealthAfter == 30, "Revive commit failed")
assert(participantChanges[#participantChanges].UserId == 2001 and participantChanges[#participantChanges].Reason == "ReviveCommitted", "Committed revive must emit a self-publication signal")
local duplicateCommit = combat:CommitRevive(context.MatchId, reviveOperationId)
assert(duplicateCommit == "AlreadyApplied", "Duplicate revive commit must be idempotent")

local heavySecond = combat:ApplyEffect(context.MatchId, { UserId = 2002 }, envelope("effect-heavy-2", "HEAVY"))
assert(heavySecond == "Succeeded", "Second Survivor should be downed for cancellation test")
local beginSecond, _, secondOperationId = combat:BeginRevive(context.MatchId, { UserId = 2001 }, 2002, "client-revive-2")
assert(beginSecond == "Succeeded", "Second revive should begin")
local cancelStatus = combat:CancelRevive(context.MatchId, secondOperationId, "ReviverInterrupted")
assert(cancelStatus == "Succeeded", "Revive cancellation failed")
local duplicateCancel = combat:CancelRevive(context.MatchId, secondOperationId, "ReviverInterrupted")
assert(duplicateCancel == "AlreadyApplied", "Duplicate revive cancellation must be idempotent")
local conflictingCancel = combat:CancelRevive(context.MatchId, secondOperationId, "DifferentReason")
assert(conflictingCancel == "Conflict", "Changed revive cancellation payload must conflict")

local clientDamageStatus = combat:ApplyEffect(context.MatchId, { UserId = 2001 }, {
	EffectId = "client-damage",
	EffectDefinitionId = "LIGHT",
	EffectDefinitionVersion = 1,
	SourceContext = { SourceType = "ThreatAbility", SourceUserId = 1001 },
	MapVersion = context.MapVersion,
	PhaseRevision = context.PhaseRevision,
	Damage = 999999,
})
assert(clientDamageStatus == "Rejected", "Client-supplied damage magnitude must be rejected")

local effectStatus, effectRecord = combat:GetEffectStatus(context.MatchId, "effect-heavy-1")
assert(effectStatus == "Found" and effectRecord.Status == "Succeeded", "Effect ledger lookup failed")
local phaseReviveStatus, _, phaseReviveId = combat:BeginRevive(context.MatchId, { UserId = 2001 }, 2002, "client-revive-phase")
assert(phaseReviveStatus == "Succeeded", "Phase-cancelled revive should begin in an active phase")
local stateEscalationStatus = stateService:ApplyMatchPhase(context.MatchId, "Escalation", 3)
assert(stateEscalationStatus == "Succeeded", "Survivor phase fan-out should advance first")
local driftEffectStatus, _, driftEffectReason = combat:ApplyEffect(
	context.MatchId, { UserId = 2002 }, envelope("phase-drift-effect", "LIGHT")
)
assert(driftEffectStatus == "Unavailable" and driftEffectReason == "ParticipantPhaseRevisionMismatch",
	"Effect application must fail closed during Survivor-first phase fan-out")
local driftBeginStatus, _, driftBeginReason = combat:BeginRevive(
	context.MatchId, { UserId = 2001 }, 2002, "client-revive-drift"
)
assert(driftBeginStatus == "Unavailable" and driftBeginReason == "ParticipantPhaseRevisionMismatch",
	"New revive requests must fail closed during Survivor-first phase fan-out")
local driftCommitStatus, _, driftCommitReason = combat:CommitRevive(context.MatchId, phaseReviveId)
assert(driftCommitStatus == "Unavailable" and driftCommitReason == "ParticipantPhaseRevisionMismatch",
	"Revive commit must fail closed during Survivor-first phase fan-out")
local unsynchronizedSnapshotStatus, _, unsynchronizedReason =
	combat:GetParticipantCombatSnapshot(context.MatchId, { UserId = 2001 })
assert(unsynchronizedSnapshotStatus == "Unavailable"
	and unsynchronizedReason == "ParticipantPhaseRevisionMismatch",
	"Combat snapshot must fail closed before Combat phase fan-out")
local phaseGapStatus, _, phaseGapReason = combat:ApplyMatchPhase(context.MatchId, "Escalation", 4)
assert(phaseGapStatus == "Conflict" and phaseGapReason == "PhaseRevisionGap",
	"Combat service must reject skipped phase revisions")
local phaseStatus, phaseSnapshot = combat:ApplyMatchPhase(context.MatchId, "Escalation", 3)
assert(phaseStatus == "Succeeded" and phaseSnapshot.Phase == "Escalation"
	and phaseSnapshot.PhaseRevision == 3, "Combat phase fan-out failed")
local stateResultsStatus = stateService:ApplyMatchPhase(context.MatchId, "Results", 4)
assert(stateResultsStatus == "Succeeded", "Survivor Results phase fan-out should advance first")
local secondDriftCommitStatus, _, secondDriftReason = combat:CommitRevive(context.MatchId, phaseReviveId)
assert(secondDriftCommitStatus == "Unavailable" and secondDriftReason == "ParticipantPhaseRevisionMismatch",
	"Revive commit must fail closed during terminal phase fan-out")
local phaseResultsStatus, phaseResultsSnapshot = combat:ApplyMatchPhase(context.MatchId, "Results", 4)
assert(phaseResultsStatus == "Succeeded" and phaseResultsSnapshot.Phase == "Results"
	and phaseResultsSnapshot.PhaseRevision == 4, "Terminal phase transition failed")
local phaseReplayStatus = combat:ApplyMatchPhase(context.MatchId, "Results", 4)
assert(phaseReplayStatus == "AlreadyApplied", "Combat phase replay must be idempotent")
local phaseReviveCommit, _, phaseReviveReason = combat:CommitRevive(context.MatchId, phaseReviveId)
assert(phaseReviveCommit == "Rejected" and phaseReviveReason == "ReviveCancelled",
	"Phase transition must cancel in-progress revive")
local oldPhaseEffect = combat:ApplyEffect(context.MatchId, { UserId = 2002 }, envelope("old-phase-effect", "LIGHT"))
assert(oldPhaseEffect == "Rejected", "Old phase effect must be rejected after phase advance")
local resultsPhaseEnvelope = envelope("results-phase-effect", "LIGHT")
resultsPhaseEnvelope.PhaseRevision = 4
local resultsPhaseEffect, _, resultsPhaseReason = combat:ApplyEffect(context.MatchId, { UserId = 2002 }, resultsPhaseEnvelope)
assert(resultsPhaseEffect == "Rejected" and resultsPhaseReason == "CombatPhaseNotActive",
	"Effects must be rejected in Results phase")
local duplicateAfterResults = combat:ApplyEffect(context.MatchId, { UserId = 2001 },
	envelope("effect-light-1", "LIGHT"))
assert(duplicateAfterResults == "AlreadyApplied",
	"Committed effect retry must remain idempotent after phase transition")
local conflictingAfterResults = combat:ApplyEffect(context.MatchId, { UserId = 2001 },
	envelope("effect-light-1", "HEAVY"))
assert(conflictingAfterResults == "Conflict",
	"Reusing a committed effect ID with changed payload must conflict after phase transition")
local cancelledReviveReplay, cancelledReviveRecord = combat:BeginRevive(
	context.MatchId, { UserId = 2001 }, 2002, "client-revive-phase"
)
assert(cancelledReviveReplay == "AlreadyApplied" and cancelledReviveRecord.State == "Cancelled",
	"Revive retry must preserve the original cancelled operation after phase transition")
local resultsRevive = combat:BeginRevive(context.MatchId, { UserId = 2001 }, 2002, "client-revive-after-results")
assert(resultsRevive == "Rejected", "New revive requests must be rejected outside active combat phases")
local updatedCombatStatus, updatedCombat = combat:GetParticipantCombatSnapshot(context.MatchId, { UserId = 2001 })
assert(updatedCombatStatus == "Found" and updatedCombat.PhaseRevision == 4
	and updatedCombat.ParticipantPhaseRevision == 4 and updatedCombat.CombatRevision > selfCombat.CombatRevision,
	"Combat snapshot must advance with phase revision")
assert(combat:DestroyMatch(context.MatchId, "TestComplete") == true, "Combat match cleanup failed")
combat:Destroy()
stateService:Destroy()
print("CombatService self-test: passed")
