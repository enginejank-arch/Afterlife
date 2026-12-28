--!strict
-- Deterministic ThreatAbilityRuntime tests with fake server services.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local ThreatAbilityRuntime = require(Services:WaitForChild("ThreatAbilityRuntime"))
local ThreatAbilityCatalog = require(Services:WaitForChild("ThreatAbilityCatalog"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end

local function findAbility(mapId: string, abilityId: string)
	for _, definition in ipairs(ThreatAbilityCatalog.GetMapAbilities(mapId)) do
		if definition.AbilityId == abilityId then return definition end
	end
	error("Missing ability definition: " .. abilityId)
end

local definition = findAbility("HollowForest", "HF_ROOT_SNARE")
local now = 10
local wallClock = 1000
local player = { UserId = 1001 }
local players = {
	GetPlayerByUserId = function(_, userId)
		if userId == player.UserId then return player end
		return nil
	end,
}
local roles = {
	IsThreat = function(_, candidate) return candidate.UserId == 1001 end,
	IsSurvivor = function() return false end,
}
local hazardFolder = Instance.new("Folder")
hazardFolder.Name = "HazardZones"
local region = Instance.new("Part")
region.Name = "HF_FOREST_EDGE"
region:SetAttribute("RegionId", "HF_FOREST_EDGE")
region.Anchored = true
region.Parent = hazardFolder

local hazardEffects = {}
local rejectActiveHazardOnce = false
local activeHazardApplyCalls = 0
local hazards = {
	CreateEffectFingerprint = function(matchId, mapId, mapVersion, definitionId, targetId, state, expiresAt, signature)
		return table.concat({ matchId, mapId, mapVersion, definitionId, targetId, state, tostring(expiresAt), signature }, "|")
	end,
	ApplyHazard = function(_, matchId, envelope)
		if envelope.State == "Active" then
			activeHazardApplyCalls += 1
			if rejectActiveHazardOnce then
				rejectActiveHazardOnce = false
				return "Rejected", nil, "InjectedActiveHazardRejection"
			end
		end
		hazardEffects[envelope.EffectId] = { Status = "Succeeded", Envelope = envelope }
		return "Succeeded", { EffectId = envelope.EffectId, State = envelope.State }, nil
	end,
	ClearHazard = function(_, matchId, effectId, reason)
		local effect = hazardEffects[effectId]
		if effect == nil then return "Rejected", nil, "HazardNotFound" end
		effect.Status = "Cleared"
		return "Succeeded", { EffectId = effectId, Reason = reason }, nil
	end,
	GetHazardStatus = function(_, matchId, effectId)
		local effect = hazardEffects[effectId]
		if effect == nil then return "Rejected", nil, "HazardNotFound" end
		return "Succeeded", effect, nil
	end,
	GetReadiness = function() return true, nil end,
	ValidateEffectDefinition = function() return true, nil end,
}

local targetResolver = {
	ResolveTarget = function()
		return {
			RegionId = "HF_FOREST_EDGE",
			RegionInstance = region,
			Position = region.Position,
			TargetPlayers = {},
			TargetingMode = definition.TargetingMode,
			TargetFingerprint = "SERVER_REGION:HF_FOREST_EDGE",
		}, nil
	end,
	GetCoarseIntel = function() return { Hints = {} }, nil end,
}
local resourcePolicy = {
	MapId = "HollowForest",
	MapVersion = "MAP-TEST-1",
	ThreatUserId = player.UserId,
	PolicyStatus = "Approved",
	NumericTuningApproved = true,
	PolicyVersion = "RESOURCE-TEST-1",
	InitialBalance = 10,
	MaximumBalance = 10,
	RegenerationPerSecond = 0,
}
local profile = {
	MapId = "HollowForest",
	MapVersion = "MAP-TEST-1",
	AbilityId = definition.AbilityId,
	CatalogVersion = definition.CatalogVersion,
	DefinitionVersion = definition.DefinitionVersion,
	CatalogStatus = "Approved",
	NumericTuningApproved = true,
	ProfileVersion = "PROFILE-TEST-1",
	CooldownSeconds = 5,
	ResourceCost = 2,
	TelegraphSeconds = 1,
	ActiveSeconds = 3,
	RangeStuds = 100,
	MaxTargets = 1,
	RequireLineOfSight = false,
	CooldownStartPolicy = "OnEffectCommit",
	ResourceConsumptionPolicy = "OnEffectCommit",
	TargetingMode = definition.TargetingMode,
	EffectRoute = definition.EffectRoute,
	TelegraphEffectDefinitionId = definition.EffectDefinitionId,
	TelegraphEffectDefinitionVersion = "1",
	EffectDefinitionId = definition.EffectDefinitionId,
	EffectDefinitionVersion = "1",
	EffectParameters = { TargetWalkSpeed = 8 },
	AllowedRegionIds = { "HF_FOREST_EDGE" },
}
local configProvider = {
	GetResourcePolicy = function(_, mapId, mapVersion, threatUserId)
		if mapId ~= resourcePolicy.MapId or mapVersion ~= resourcePolicy.MapVersion
			or threatUserId ~= resourcePolicy.ThreatUserId then
			return "Unavailable", nil, "ResourcePolicyMismatch"
		end
		return "Found", resourcePolicy, nil
	end,
	GetAbilityProfile = function(_, mapId, mapVersion, abilityId)
		if mapId ~= profile.MapId or mapVersion ~= profile.MapVersion or abilityId ~= profile.AbilityId then
			return "Unavailable", nil, "AbilityProfileMissing"
		end
		return "Found", profile, nil
	end,
}
local runtime = ThreatAbilityRuntime.new({
	Players = players,
	RoleService = roles,
	MapHazardService = hazards,
	CombatService = {
		GetReadiness = function() return true, nil end,
	},
	MovementService = {
		Paused = false,
		InitializeMatch = function() return true, {}, nil end,
		GetReadiness = function() return true, nil end,
		ApplyMovement = function() return "Succeeded", {}, nil end,
		GetMovementStatus = function() return "Found", { Snapshot = {} }, nil end,
		SetMatchPaused = function(self, _matchId, paused)
			self.Paused = paused
			return true, nil
		end,
		DestroyMatch = function() return true, nil end,
		Destroy = function() return true, nil end,
	},
	AbilityConfigProvider = configProvider,
	TargetResolver = targetResolver,
	Now = function() return now end,
	Clock = function() return wallClock end,
	IsInstance = function(value) return typeof(value) == "table" and value.ClassName ~= nil end,
	IsPlayer = function(candidate) return typeof(candidate) == "table" and candidate.UserId ~= nil end,
})
local context = {
	MatchId = "MATCH_THREAT_RUNTIME_TEST",
	MapId = "HollowForest",
	MapVersion = "MAP-TEST-1",
	Phase = "Active",
	PhaseRevision = 1,
	RosterRevision = 1,
	ThreatUserId = player.UserId,
	ControllerMode = "EmbodiedHunter",
	MapContext = {
		MapId = "HollowForest",
		MapVersion = "MAP-TEST-1",
		HazardZones = hazardFolder,
	},
}

local status, reservation, reason = runtime:ValidateAndReserve(
	context, player, definition, nil, "CLIENT-REQ-1", "SERVER-REQ-1", "SERVER-EFFECT-1"
)
expect(status, "Succeeded", "reservation (" .. tostring(reason) .. ")")
expect(reason, nil, "reservation reason")
expect(reservation.State, "Reserved", "reservation state")
local initialResourceStatus, initialResourceSnapshot = runtime:GetResourceSnapshot(context.MatchId, player.UserId)
expect(initialResourceStatus, "Found", "resource snapshot status")
expect(initialResourceSnapshot.Balance >= 0, true, "initial resource balance")

local telegraphStatus, telegraph = runtime:StartTelegraph(
	context, player, definition, reservation, "SERVER-REQ-1", "SERVER-EFFECT-1"
)
expect(telegraphStatus, "Succeeded", "telegraph")
expect(telegraph.RegionId, "HF_FOREST_EDGE", "telegraph region")
local duplicateTelegraphStatus = runtime:StartTelegraph(
	context, player, definition, reservation, "SERVER-REQ-1", "SERVER-EFFECT-1"
)
expect(duplicateTelegraphStatus, "AlreadyApplied", "duplicate telegraph")

now = 11
wallClock = 1001
local commitStatus = runtime:CommitEffect(
	context, player, definition, reservation, "SERVER-REQ-1", "SERVER-EFFECT-1"
)
expect(commitStatus, "Succeeded", "effect commit")
expect(reservation.State, "Committed", "committed reservation")
local resourceStatus, resourceSnapshot = runtime:GetResourceSnapshot(context.MatchId, player.UserId)
expect(resourceStatus, "Found", "post-commit resource status")
expect(resourceSnapshot.Balance, 8, "post-commit resource balance")

local duplicateCommitStatus = runtime:CommitEffect(
	context, player, definition, reservation, "SERVER-REQ-1", "SERVER-EFFECT-1"
)
expect(duplicateCommitStatus, "AlreadyApplied", "duplicate effect commit")
local effectStatus, effectRecord = runtime:GetEffectStatus(context.MatchId, "SERVER-EFFECT-1")
expect(effectStatus, "Found", "effect reconciliation")
expect(effectRecord.Status, "Succeeded", "effect reconciliation status")

local cooldownStatus = runtime:ValidateAndReserve(
	context, player, definition, nil, "CLIENT-REQ-2", "SERVER-REQ-2", "SERVER-EFFECT-2"
)
expect(cooldownStatus, "Rejected", "cooldown enforcement")

local unauthorizedPlayer = { UserId = 1002 }
local unauthorizedStatus = runtime:ValidateAndReserve(
	context, unauthorizedPlayer, definition, nil, "CLIENT-REQ-3", "SERVER-REQ-3", "SERVER-EFFECT-3"
)
expect(unauthorizedStatus, "Rejected", "controller identity enforcement")

local releasedDefinition = table.clone(definition)
releasedDefinition.AbilityId = "HF_ROOT_SNARE_RELEASE_TEST"
local releasedProfile = table.clone(profile)
releasedProfile.AbilityId = releasedDefinition.AbilityId
local originalGetProfile = configProvider.GetAbilityProfile
configProvider.GetAbilityProfile = function(_, mapId, mapVersion, abilityId)
	if abilityId == releasedDefinition.AbilityId then return "Found", releasedProfile, nil end
	return originalGetProfile(configProvider, mapId, mapVersion, abilityId)
end
local releaseStatus, releaseReservation = runtime:ValidateAndReserve(
	context, player, releasedDefinition, nil, "CLIENT-REQ-4", "SERVER-REQ-4", "SERVER-EFFECT-4"
)
expect(releaseStatus, "Succeeded", "second reservation")
local released, releaseReason = runtime:ReleaseReservation(context, releaseReservation, "TestCancellation")
expect(released, true, "reservation refund")
expect(releaseReason, nil, "reservation refund reason")
local resourceAfterRefundStatus, resourceAfterRefund = runtime:GetResourceSnapshot(context.MatchId, player.UserId)
expect(resourceAfterRefundStatus, "Found", "resource after refund status")
expect(resourceAfterRefund.Balance, 8, "resource refund balance")

local phaseReservationStatus, phaseReservation = runtime:ValidateAndReserve(
	context, player, releasedDefinition, nil, "CLIENT-REQ-5", "SERVER-REQ-5", "SERVER-EFFECT-5"
)
expect(phaseReservationStatus, "Succeeded", "phase reservation")
local staleContext = table.clone(context)
staleContext.PhaseRevision = 2
local staleCommitStatus, _, staleCommitReason = runtime:CommitEffect(
	staleContext, player, releasedDefinition, phaseReservation, "SERVER-REQ-5", "SERVER-EFFECT-5"
)
expect(staleCommitStatus, "Rejected", "stale phase commit")
expect(staleCommitReason, "StaleThreatPhaseRevision", "stale phase reason")
local phaseReleased = runtime:ReleaseReservation(context, phaseReservation, "PhaseChanged")
expect(phaseReleased, true, "stale reservation release")

-- Pause at an exact monotonic boundary: accrue up to pause, then freeze both
-- resource regeneration and cooldown time until the controller resumes.
resourcePolicy.RegenerationPerSecond = 1
now = 12
local paused, pauseReason = runtime:SetMatchPaused(context.MatchId, true)
expect(paused, true, "runtime pause")
expect(pauseReason, nil, "runtime pause reason")
expect(runtime._movement.Paused, true, "embodied movement pause")
local pausedResourceStatus, pausedResource = runtime:GetResourceSnapshot(context.MatchId, player.UserId)
expect(pausedResourceStatus, "Found", "paused resource snapshot status")
expect(pausedResource.Balance, 9, "resource accrued only until pause boundary")
now = 112
local stillPausedStatus, stillPaused = runtime:GetResourceSnapshot(context.MatchId, player.UserId)
expect(stillPausedStatus, "Found", "resource while paused")
expect(stillPaused.Balance, 9, "resource must not regenerate during pause")
local forgedWhilePaused = runtime:ValidateAndReserve(
	context, player, definition, nil, "CLIENT-PAUSED", "SERVER-PAUSED", "SERVER-PAUSED-EFFECT"
)
expect(forgedWhilePaused, "Rejected", "ability request while paused")
local resumed, resumeReason = runtime:SetMatchPaused(context.MatchId, false)
expect(resumed, true, "runtime resume")
expect(resumeReason, nil, "runtime resume reason")
expect(runtime._movement.Paused, false, "embodied movement resume")
local cooldownDuringPause = runtime:ValidateAndReserve(
	context, player, definition, nil, "CLIENT-COOLDOWN-PAUSE", "SERVER-COOLDOWN-PAUSE", "SERVER-COOLDOWN-PAUSE-EFFECT"
)
expect(cooldownDuringPause, "Rejected", "cooldown must retain remaining time across pause")
now = 116
local afterPauseReservationStatus, afterPauseReservation = runtime:ValidateAndReserve(
	context, player, definition, nil, "CLIENT-AFTER-PAUSE", "SERVER-AFTER-PAUSE", "SERVER-AFTER-PAUSE-EFFECT"
)
expect(afterPauseReservationStatus, "Succeeded", "cooldown becomes ready after paused remaining time")
local afterPauseReleased = runtime:ReleaseReservation(context, afterPauseReservation, "PauseClockTestComplete")
expect(afterPauseReleased, true, "after-pause reservation refund")

-- Corrupt a saved cooldown while paused. Resume must fail before movement is
-- unfrozen, retain pause ownership, then succeed when the ledger is repaired.
local secondPause, secondPauseReason = runtime:SetMatchPaused(context.MatchId, true)
expect(secondPause, true, "second runtime pause")
expect(secondPauseReason, nil, "second runtime pause reason")
runtime._matches[context.MatchId].Cooldowns.INJECTED_INVALID = math.huge
local invalidResume, invalidResumeReason = runtime:SetMatchPaused(context.MatchId, false)
expect(invalidResume, false, "invalid cooldown ledger must block resume")
expect(invalidResumeReason, "ThreatCooldownClockInvalid", "invalid cooldown resume reason")
expect(runtime._movement.Paused, true, "movement remains paused after invalid cooldown")
expect(runtime._matches[context.MatchId].IsPaused, true, "runtime remains paused after invalid cooldown")
runtime._matches[context.MatchId].Cooldowns.INJECTED_INVALID = nil
local repairedResume, repairedResumeReason = runtime:SetMatchPaused(context.MatchId, false)
expect(repairedResume, true, "repaired cooldown ledger resumes")
expect(repairedResumeReason, nil, "repaired cooldown resume reason")
expect(runtime._movement.Paused, false, "movement resumes after ledger repair")

resourcePolicy.RegenerationPerSecond = 0

-- A deterministic adapter rejection is remembered by EffectId. Status lookup
-- must return that rejection rather than interpreting an absent active hazard
-- as NotFound and replaying the adapter mutation.
local beforeRejectedResourceStatus, beforeRejectedResource = runtime:GetResourceSnapshot(
	context.MatchId, player.UserId
)
expect(beforeRejectedResourceStatus, "Found", "resource before rejected effect")
local rejectedReservationStatus, rejectedReservation = runtime:ValidateAndReserve(
	context, player, releasedDefinition, nil,
	"CLIENT-TERMINAL-REJECT", "SERVER-TERMINAL-REJECT", "SERVER-TERMINAL-REJECT-EFFECT"
)
expect(rejectedReservationStatus, "Succeeded", "rejected effect reservation")
local rejectedTelegraphStatus = runtime:StartTelegraph(
	context, player, releasedDefinition, rejectedReservation,
	"SERVER-TERMINAL-REJECT", "SERVER-TERMINAL-REJECT-EFFECT"
)
expect(rejectedTelegraphStatus, "Succeeded", "rejected effect telegraph")
now += releasedProfile.TelegraphSeconds
local activeCallsBeforeRejection = activeHazardApplyCalls
rejectActiveHazardOnce = true
local terminalRejectStatus, _, terminalRejectReason = runtime:CommitEffect(
	context, player, releasedDefinition, rejectedReservation,
	"SERVER-TERMINAL-REJECT", "SERVER-TERMINAL-REJECT-EFFECT"
)
expect(terminalRejectStatus, "Rejected", "terminal active hazard rejection")
expect(terminalRejectReason, "InjectedActiveHazardRejection", "terminal rejection reason")
local terminalStatus, terminalRecord = runtime:GetEffectStatus(
	context.MatchId, "SERVER-TERMINAL-REJECT-EFFECT"
)
expect(terminalStatus, "Found", "terminal rejection status lookup")
expect(terminalRecord.Status, "Rejected", "terminal rejection remains authoritative")
expect(terminalRecord.Reason, "InjectedActiveHazardRejection", "terminal rejection reason retained")
local repeatedRejectStatus = runtime:CommitEffect(
	context, player, releasedDefinition, rejectedReservation,
	"SERVER-TERMINAL-REJECT", "SERVER-TERMINAL-REJECT-EFFECT"
)
expect(repeatedRejectStatus, "Rejected", "duplicate terminal commit rejection")
expect(activeHazardApplyCalls, activeCallsBeforeRejection + 1, "rejected active adapter must not be replayed")
local releasedRejectedReservation, rejectedReleaseReason = runtime:ReleaseReservation(
	context, rejectedReservation, "TerminalEffectRejected"
)
expect(releasedRejectedReservation, true, "terminal rejected reservation release")
expect(rejectedReleaseReason, nil, "terminal rejected reservation release reason")
local afterRejectedResourceStatus, afterRejectedResource = runtime:GetResourceSnapshot(
	context.MatchId, player.UserId
)
expect(afterRejectedResourceStatus, "Found", "resource after rejected effect")
expect(afterRejectedResource.Balance, beforeRejectedResource.Balance,
	"uncommitted resource reservation refunded after terminal rejection")

local destroyed, destroyReason = runtime:DestroyMatch(context.MatchId, "TestComplete")
expect(destroyed, true, "runtime destroy")
expect(destroyReason, nil, "runtime destroy reason")
runtime:Destroy()
hazardFolder:Destroy()

print("ThreatAbilityRuntime self-test: passed")
