--!strict
-- Physical hazard pause hooks must stop and resume world effects with the same remaining lifetime.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local MapHazardService = require(Services:WaitForChild("MapHazardService"))
local DisasterEffectCatalog = require(Services:WaitForChild("DisasterEffectCatalog"))
local forgottenValleyEffects = DisasterEffectCatalog.GetForMap("ForgottenValley")
local cinderlineEffects = DisasterEffectCatalog.GetForMap("CinderlineRidge")
assert(typeof(forgottenValleyEffects.TEMPEST_FLASH_FLOOD.Pause) == "function"
	and typeof(forgottenValleyEffects.TEMPEST_FLASH_FLOOD.Resume) == "function",
	"Flash Flood must expose physical tween pause hooks")
assert(typeof(cinderlineEffects.WILDFIRE_FALLING_TIMBER.Pause) == "function"
	and typeof(cinderlineEffects.WILDFIRE_FALLING_TIMBER.Resume) == "function",
	"Falling Timber must expose physical tween pause hooks")

local now = 10
local calls = { Pause = 0, Resume = 0, FailResumeOnce = false }
local service = MapHazardService.new({ Clock = function() return now end })
local zones = Instance.new("Folder")
zones.Name = "HazardZones"
local region = Instance.new("Folder")
region.Name = "REGION_TEST"
region:SetAttribute("RegionId", "REGION_TEST")
region.Parent = zones

local definition = {
	MapId = "ForgottenValley",
	HazardType = "PauseProbe",
	UndoJournalVersion = 1,
	Apply = function(_region, _envelope)
		return { Stage = "Active", Snapshot = { PhysicalTweenState = "Playing" } }
	end,
	Clear = function(_region, _snapshot) return true end,
	Pause = function(_region, undoState)
		assert(undoState.Stage == "Active", "Pause must receive the active undo state")
		calls.Pause += 1
		return true
	end,
	Resume = function(_region, undoState)
		assert(undoState.Stage == "Active", "Resume must receive the active undo state")
		calls.Resume += 1
		if calls.FailResumeOnce then
			calls.FailResumeOnce = false
			return false, "InjectedResumeFailure"
		end
		return true
	end,
}
local initialized, _, initializeReason = service:Initialize(
	{ MatchId = "hazard-pause-test", MapId = "ForgottenValley" },
	{ MapVersion = "FV_PAUSE_TEST_V1", HazardZones = zones },
	{ TEST_PAUSE_EFFECT = definition }
)
assert(initialized == true, "Hazard service init failed: " .. tostring(initializeReason))

local function apply(effectId, expiresAt)
	local signature = "pause-test:" .. effectId
	local fingerprint = MapHazardService.CreateEffectFingerprint(
		"hazard-pause-test", "ForgottenValley", "FV_PAUSE_TEST_V1",
		"TEST_PAUSE_EFFECT", "REGION_TEST", "Active", expiresAt, signature
	)
	return service:ApplyHazard("hazard-pause-test", {
		EffectId = effectId,
		MatchId = "hazard-pause-test",
		MapId = "ForgottenValley",
		MapVersion = "FV_PAUSE_TEST_V1",
		EffectDefinitionId = "TEST_PAUSE_EFFECT",
		TargetId = "REGION_TEST",
		State = "Active",
		ExpiresAt = expiresAt,
		PayloadFingerprint = fingerprint,
		PayloadSignature = signature,
	})
end

local applied, firstSnapshot = apply("effect-01", 30)
assert(applied == "Succeeded" and firstSnapshot ~= nil, "Initial hazard effect should commit")
now = 15
local paused, pauseReason = service:SetMatchPaused("hazard-pause-test", true)
assert(paused == true, "Hazard pause failed: " .. tostring(pauseReason))
assert(calls.Pause == 1, "Active physical adapters must receive Pause")
now = 100
local resumed, resumeReason = service:SetMatchPaused("hazard-pause-test", false)
assert(resumed == true, "Hazard resume failed: " .. tostring(resumeReason))
assert(calls.Resume == 1, "Active physical adapters must receive Resume")
local status, active = service:GetHazardStatus("hazard-pause-test", "effect-01")
assert(status == "Succeeded" and active.ExpiresAt == 115, "Remaining hazard lifetime must exclude paused time")

local clearedFirst = service:ClearHazard("hazard-pause-test", "effect-01", "PauseTestIsolated")
assert(clearedFirst == "Succeeded", "First hazard cleanup failed")
local appliedSecond = apply("effect-02", 130)
assert(appliedSecond == "Succeeded", "Second hazard should commit")
now = 105
local secondPause, secondPauseReason = service:SetMatchPaused("hazard-pause-test", true)
assert(secondPause == true, "Second pause failed: " .. tostring(secondPauseReason))
now = 110
calls.FailResumeOnce = true
local failedResume = service:SetMatchPaused("hazard-pause-test", false)
assert(failedResume == false, "Adapter resume failure must fail closed")
assert(service._matches["hazard-pause-test"].IsPaused == true, "Hazards must remain paused after adapter failure")
assert(service._matches["hazard-pause-test"].PausePropagationPending == true, "Pending propagation must be observable")
local retryResume, retryReason = service:SetMatchPaused("hazard-pause-test", false)
assert(retryResume == true, "Retry should reconcile physical adapter: " .. tostring(retryReason))
assert(service._matches["hazard-pause-test"].IsPaused == false, "Successful retry should release pause")
local secondStatus, secondActive = service:GetHazardStatus("hazard-pause-test", "effect-02")
assert(secondStatus == "Succeeded" and secondActive.ExpiresAt == 135, "Retry must preserve the original remaining duration")

local appliedThird = apply("effect-03", 180)
assert(appliedThird == "Succeeded", "Third hazard should commit")
local currentMatch = service._matches["hazard-pause-test"]
local savedDefinition = currentMatch.Definitions.TEST_PAUSE_EFFECT
currentMatch.Definitions.TEST_PAUSE_EFFECT = nil
local missingDefinitionStatus, _, missingDefinitionReason = service:ClearHazard(
	"hazard-pause-test", "effect-03", "MissingAdapterTest"
)
assert(missingDefinitionStatus == "Unavailable"
	and string.find(tostring(missingDefinitionReason), "HazardCleanupDefinitionUnavailable", 1, true) ~= nil,
	"Missing clear adapter must preserve the cleanup obligation")
assert(currentMatch.Effects["effect-03"].State == "Active",
	"Missing clear adapter must not mark an effect as cleared")
currentMatch.Definitions.TEST_PAUSE_EFFECT = savedDefinition

local savedClear = savedDefinition.Clear
savedDefinition.Clear = function() return false, "InjectedUndoFailure" end
local failedUndoStatus, _, failedUndoReason = service:ClearHazard(
	"hazard-pause-test", "effect-03", "UndoFailureTest"
)
assert(failedUndoStatus == "Unavailable" and failedUndoReason == "InjectedUndoFailure",
	"Explicit adapter undo failure must remain visible")
assert(currentMatch.Effects["effect-03"].State == "Active",
	"Failed undo must not mark an effect as cleared")
savedDefinition.Clear = savedClear

local savedRegion = currentMatch.Regions.REGION_TEST
currentMatch.Regions.REGION_TEST = nil
local missingRegionStatus, _, missingRegionReason = service:ClearHazard(
	"hazard-pause-test", "effect-03", "MissingRegionTest"
)
assert(missingRegionStatus == "Unavailable"
	and string.find(tostring(missingRegionReason), "HazardCleanupRegionUnavailable", 1, true) ~= nil,
	"Missing authored region must preserve the cleanup obligation")
currentMatch.Regions.REGION_TEST = savedRegion

local finalClear = service:ClearHazard("hazard-pause-test", "effect-03", "CleanupAfterRepair")
assert(finalClear == "Succeeded", "Cleanup must succeed after authored reference is restored")

local appliedFourth = apply("effect-04", 190)
assert(appliedFourth == "Succeeded", "Fourth hazard should commit")
local destroyDefinition = currentMatch.Definitions.TEST_PAUSE_EFFECT
currentMatch.Definitions.TEST_PAUSE_EFFECT = nil
local destroyedWhileMissing = service:DestroyMatch("hazard-pause-test", "MissingAdapterShutdownTest")
assert(destroyedWhileMissing == false,
	"DestroyMatch must not report successful teardown when a reversible adapter is missing")
assert(currentMatch.Effects["effect-04"].State == "Active",
	"DestroyMatch must preserve unresolved effect state after missing adapter")
currentMatch.Definitions.TEST_PAUSE_EFFECT = destroyDefinition

assert(service:DestroyMatch("hazard-pause-test", "TestComplete") == true, "Hazard match cleanup failed")
assert(service:Destroy() == true, "Hazard service cleanup failed")
zones:Destroy()
print("MapHazardPauseTest: physical adapter pause, remaining lifetime and failed-resume retry passed")
