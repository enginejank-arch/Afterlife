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
local function newSignal()
	local listeners = {}
	local signal = {}
	function signal:Connect(callback)
		table.insert(listeners, callback)
		return { Disconnect = function()
			for i, candidate in ipairs(listeners) do
				if candidate == callback then table.remove(listeners, i) break end
			end
		end }
	end
	function signal:Fire(...)
		for _, callback in ipairs(table.clone(listeners)) do callback(...) end
	end
	function signal:Destroy() table.clear(listeners) end
	return signal
end
local service = MapHazardService.new({
	Clock = function() return now end,
	CreateSignal = newSignal,
	IsInstance = function(value) return typeof(value) == "table" and value.ClassName ~= nil end,
})
local zones = Instance.new("Folder")
zones.Name = "HazardZones"
local region = Instance.new("Folder")
region.Name = "REGION_TEST"
region:SetAttribute("RegionId", "REGION_TEST")
region.Parent = zones

local definition = {
	MapId = "ForgottenValley",
	HazardType = "PauseProbe",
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
assert(initialized == true,
	"Hazard service init failed: " .. tostring(initializeReason)
		.. "; zones=" .. tostring(typeof(zones))
		.. "/" .. tostring(zones.ClassName)
		.. "; folder=" .. tostring(zones:IsA("Folder"))
		.. "; version=" .. tostring("FV_PAUSE_TEST_V1"))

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

local cleanupStatus, cleanupReason = service:DestroyMatch("hazard-pause-test", "TestComplete")
assert(cleanupStatus == true, "Hazard match cleanup failed: " .. tostring(cleanupReason))
assert(service:Destroy() == true, "Hazard service cleanup failed")
zones:Destroy()
print("MapHazardPauseTest: physical adapter pause, remaining lifetime and failed-resume retry passed")
