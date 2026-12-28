--!strict
-- ThreatService role, idempotency, telegraph, phase and effect-recovery tests.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local ThreatService = require(Services:WaitForChild("ThreatService"))
local MapCatalog = require(Services:WaitForChild("MapCatalog"))
local MapManifestCatalog = require(Services:WaitForChild("MapManifestCatalog"))
local ThreatAbilityCatalog = require(Services:WaitForChild("ThreatAbilityCatalog"))

local mapId = "HollowForest"
local profile = ThreatAbilityCatalog.GetMapProfile(mapId)
local sourceManifest = MapManifestCatalog.Get(mapId)
local mapVersion = MapCatalog.Get(mapId).MapVersion
local manifest = {
	MapId = mapId,
	MapVersion = mapVersion,
	ThreatArchetypeId = profile.ThreatArchetypeId,
	ControllerMode = profile.ControllerMode,
	ThreatAbilities = sourceManifest.ThreatAbilities,
	RuntimeReady = true,
	PrototypeOnly = false,
}
local context = {
	MatchId = "threat-match-01",
	MapId = mapId,
	MapVersion = mapVersion,
	Phase = "Active",
	PhaseRevision = 1,
	RosterRevision = 4,
}
local roles = {
	[1001] = { UserId = 1001, Role = "Threat", ThreatRole = profile.ThreatArchetypeId },
	[2001] = { UserId = 2001, Role = "Survivor" },
}

local catalog = {
	GetMapProfile = function(id) return ThreatAbilityCatalog.GetMapProfile(id) end,
	ValidateManifest = function(_id, _ids) return true, nil end,
	IsProductionReady = function(_id) return true, nil end,
	Get = function(_id, abilityId)
		return { AbilityId = abilityId, ActivationPhaseAllowlist = { "Active" } }
	end,
	GetMapAbilities = function(_id) return {} end,
}
local runtime = {
	Effects = {},
	ValidateCalls = 0,
	CommitCalls = 0,
	TelegraphDuration = 0,
	PendingValidationOnce = false,
	PendingCommitOnce = false,
	CancelFailOnce = false,
	StuckEffect = false,
	RejectedCommitPendingOnce = false,
	ReleaseCalls = 0,
	DestroyCalls = 0,
	DestroyFailOnce = false,
	ValidateAndReserve = function(self, _context, _player, _definition, _aim, _clientId, _requestId, _effectId)
		self.ValidateCalls += 1
		if self.PendingValidationOnce then
			self.PendingValidationOnce = false
			return "Pending", nil, "ValidationTemporarilyPending"
		end
		return "Succeeded", { ReservationId = "reservation-" .. tostring(self.ValidateCalls) }, nil
	end,
	StartTelegraph = function(self, _context, _player, _definition, _reservation, _requestId, _effectId)
		return "Succeeded", { DurationSeconds = self.TelegraphDuration }, nil
	end,
	CommitEffect = function(self, _context, _player, _definition, _reservation, _requestId, effectId)
		self.CommitCalls += 1
		if self.PendingCommitOnce then
			self.PendingCommitOnce = false
			return "Pending", nil, "EffectCommitPending"
		end
		if self.RejectedCommitPendingOnce then
			self.RejectedCommitPendingOnce = false
			self.Effects[effectId] = { Status = "Rejected", Reason = "InjectedDeterministicEffectRejection" }
			return "Pending", nil, "EffectCommitResponseUnknown"
		end
		if self.StuckEffect then return "Pending", nil, "EffectStillPending" end
		local result = { Status = "Succeeded", Snapshot = { EffectId = effectId } }
		self.Effects[effectId] = result
		return "Succeeded", result, nil
	end,
	GetEffectStatus = function(self, _matchId, effectId)
		if self.StuckEffect then return "Found", { Status = "Pending" }, nil end
		local result = self.Effects[effectId]
		if result then return "Found", result, nil end
		return "NotFound", nil, "EffectNotFound"
	end,
	ReleaseReservation = function(self, _context, _reservation, _reason)
		self.ReleaseCalls += 1
		return true
	end,
	DestroyMatch = function(self, _matchId, _reason)
		self.DestroyCalls += 1
		if self.DestroyFailOnce then
			self.DestroyFailOnce = false
			return false, "InjectedRuntimeTeardownPending"
		end
		return true, nil
	end,
	CancelTelegraph = function(self, _context, _requestId, _reason)
		if self.CancelFailOnce then
			self.CancelFailOnce = false
			return false, "CancelTelegraphPending"
		end
		return true
	end,
	ValidateMapReadiness = function(_self, readinessContext, definitions)
		return true, {
				MatchId = readinessContext.MatchId,
			MapId = readinessContext.MapId,
			MapVersion = readinessContext.MapVersion,
			AbilityProfileCount = #definitions,
		}, nil
	end,
	SetMatchPaused = function(self, _matchId, paused)
		self.RuntimePaused = paused
		return true, nil
	end,
}
local roleService = { IsThreat = function(_self, player) return player.UserId == 1001 end }
local now = 100
local operationCounter = 0
local function fakeDelay(_seconds, callback)
	return { Callback = callback, Cancelled = false }
end
local function fakeCancel(thread)
	thread.Cancelled = true
end
local service = ThreatService.new({
	Players = {},
	RoleService = roleService,
	AbilityCatalog = catalog,
	AbilityRuntime = runtime,
	Now = function() return now end,
	Delay = fakeDelay,
	CancelDelay = fakeCancel,
	IsPlayer = function(player) return typeof(player) == "table" and player.UserId ~= nil end,
	OperationIdFactory = function(_matchId, _userId, _clientId, kind)
		operationCounter += 1
		return kind .. "-" .. tostring(operationCounter)
	end,
})
local initializationStatus, _, initializationReason = service:Initialize(
	context, { Manifest = manifest }, roles, { Purpose = "Production" }
)
assert(initializationStatus == "Succeeded",
	"ThreatService initialization failed: " .. tostring(initializationStatus) .. ":" .. tostring(initializationReason))
local initializedThreatSnapshot = service:GetThreatSnapshot(context.MatchId)
assert(initializedThreatSnapshot ~= nil and initializedThreatSnapshot.RosterRevision == context.RosterRevision,
	"Threat outcome snapshot must retain the exact initialized roster revision")

local player = { UserId = 1001 }
local abilityId = manifest.ThreatAbilities[1]
local requestStatus, requestSnapshot = service:RequestAbility(player, abilityId, "client-001", { X = 1, Y = 2, Z = 3 })
assert(requestStatus == "Succeeded" and requestSnapshot.State == "Applied", "Immediate ability request did not apply")
local duplicateStatus = service:RequestAbility(player, abilityId, "client-001", { X = 1, Y = 2, Z = 3 })
assert(duplicateStatus == "AlreadyApplied", "Duplicate client request must be idempotent")
local changedPayload = service:RequestAbility(player, manifest.ThreatAbilities[2], "client-001", { X = 1, Y = 2, Z = 3 })
assert(changedPayload == "Conflict", "Changed ability payload must conflict")
local statusLookup, stored = service:GetAbilityRequestStatus(context.MatchId, requestSnapshot.AbilityRequestId)
assert(statusLookup == "Succeeded" and stored.State == "Applied", "Ability request status lookup failed")
local cancelApplied = service:CancelAbility(player, abilityId, "client-001", "UserCancelled")
assert(cancelApplied == "Rejected", "An applied effect cannot be cancelled")

runtime.PendingValidationOnce = true
local pendingValidation, pendingValidationSnapshot = service:RequestAbility(player, abilityId, "client-validate-pending")
assert(pendingValidation == "Pending" and pendingValidationSnapshot.State == "RecoveryPending", "Transient validation must remain pending")
local recoveredValidation = service:GetAbilityRequestStatus(context.MatchId, pendingValidationSnapshot.AbilityRequestId)
assert(recoveredValidation == "Succeeded", "Validation recovery did not resume the same request")

runtime.PendingCommitOnce = true
local pendingCommit, pendingSnapshot = service:RequestAbility(player, abilityId, "client-commit-pending")
assert(pendingCommit == "Pending" and pendingSnapshot.State == "RecoveryPending", "Uncertain effect commit must be recoverable")
local recoveredCommit = service:GetAbilityRequestStatus(context.MatchId, pendingSnapshot.AbilityRequestId)
assert(recoveredCommit == "Succeeded", "Effect commit recovery failed")

-- A deterministic rejection discovered only during recovery must be terminal,
-- must not retry CommitEffect, and must release its still-reserved resources.
runtime.RejectedCommitPendingOnce = true
local rejectedPending, rejectedSnapshot = service:RequestAbility(player, abilityId, "client-commit-rejected")
assert(rejectedPending == "Pending" and rejectedSnapshot.State == "RecoveryPending",
	"Lost rejection response must remain recoverable")
local releasesBeforeRejectedRecovery = runtime.ReleaseCalls
local commitsBeforeRejectedRecovery = runtime.CommitCalls
local recoveredRejectedStatus, recoveredRejectedSnapshot =
	service:GetAbilityRequestStatus(context.MatchId, rejectedSnapshot.AbilityRequestId)
assert(recoveredRejectedStatus == "Rejected" and recoveredRejectedSnapshot.State == "Rejected",
	"Recovered deterministic rejection must become terminal")
assert(recoveredRejectedSnapshot.Stage == "Completed", "Rejected reservation cleanup must complete")
assert(runtime.ReleaseCalls == releasesBeforeRejectedRecovery + 1,
	"Recovered deterministic rejection must release reservation exactly once")
assert(runtime.CommitCalls == commitsBeforeRejectedRecovery,
	"Terminal rejection reconciliation must not replay CommitEffect")
local replayRejected = service:GetAbilityRequestStatus(context.MatchId, rejectedSnapshot.AbilityRequestId)
assert(replayRejected == "Rejected", "Repeated rejected status must remain idempotent")
assert(runtime.CommitCalls == commitsBeforeRejectedRecovery,
	"Repeated rejected status must not replay CommitEffect")

runtime.TelegraphDuration = 20
runtime.CancelFailOnce = true
local telegraphStatus, telegraphSnapshot = service:RequestAbility(player, abilityId, "client-telegraph")
assert(telegraphStatus == "Pending" and telegraphSnapshot.State == "Telegraphing", "Telegraph should remain pending")
local telegraphRecord = service._matches[context.MatchId].Requests[telegraphSnapshot.AbilityRequestId]
local telegraphThread = telegraphRecord.TelegraphThread
assert(typeof(telegraphThread) == "table" and telegraphThread.Cancelled == false,
	"Telegraph must retain its cancellable scheduled callback")
local phaseStatus = service:ApplyMatchPhase(context.MatchId, "Results", 2)
assert(phaseStatus == "Succeeded", "Phase transition failed")
assert(telegraphThread.Cancelled == true and telegraphRecord.TelegraphThread == nil,
	"Phase transition must cancel and release the stale telegraph timer immediately")
runtime.CancelFailOnce = true
local pendingCleanupStatus, pendingCleanupSnapshot = service:GetAbilityRequestStatus(context.MatchId, telegraphSnapshot.AbilityRequestId)
assert(pendingCleanupStatus == "Pending" and pendingCleanupSnapshot.Stage == "Cleanup", "Failed telegraph cleanup must remain pending")
local cancelledStatus = service:GetAbilityRequestStatus(context.MatchId, telegraphSnapshot.AbilityRequestId)
assert(cancelledStatus == "Rejected", "Stale telegraph cleanup must reconcile before terminal cancellation")

local archetypeStatus, archetype = service:GetArchetype(context.MatchId)
assert(archetypeStatus == "Found" and archetype.ThreatArchetypeId == profile.ThreatArchetypeId, "Archetype snapshot mismatch")
local catalogProductionReady, catalogProductionReason = ThreatAbilityCatalog.IsProductionReady(mapId)
local threatReady, threatReadyReason = service:GetReadiness(context.MatchId)
assert(threatReady == (catalogProductionReady == true),
	"Threat service readiness must exactly reflect the real catalog production gate")
if not catalogProductionReady then
	assert(threatReadyReason == (catalogProductionReason or "ThreatAbilityCatalogNotProductionReady"),
		"DesignOnly catalog must remain explicitly unavailable for production")
end

assert(service:ApplyMatchPhase(context.MatchId, "Active", 3) == "Succeeded", "Active phase restart for shutdown test failed")
runtime.StuckEffect = true
local stuckStatus, stuckSnapshot = service:RequestAbility(player, abilityId, "client-stuck-effect")
assert(stuckStatus == "Pending" and stuckSnapshot.State == "RecoveryPending", "Stuck effect must remain recoverable")
local destroyPending, destroyReason = service:DestroyMatch(context.MatchId, "TestShutdown")
assert(destroyPending == false and destroyReason ~= nil, "Shutdown must not report success with unresolved effect commit")
runtime.StuckEffect = false
local recoveredBeforeDestroy = service:GetAbilityRequestStatus(context.MatchId, stuckSnapshot.AbilityRequestId)
assert(recoveredBeforeDestroy == "Succeeded", "Effect outcome must reconcile before shutdown")
runtime.DestroyFailOnce = true
local firstDestroy, firstDestroyReason = service:DestroyMatch(context.MatchId, "TestComplete")
assert(firstDestroy == false and firstDestroyReason == "InjectedRuntimeTeardownPending",
	"ThreatService must retain orchestration state while runtime teardown is uncertain")
assert(service:GetThreatSnapshot(context.MatchId) ~= nil,
	"Threat match must remain available for teardown retry")
assert(service:DestroyMatch(context.MatchId, "TestComplete") == true,
	"Threat match cleanup must succeed after runtime teardown recovery")
assert(runtime.DestroyCalls == 2, "Per-match runtime teardown must be retried until confirmed")
service:Destroy()
print("ThreatService self-test: passed")
