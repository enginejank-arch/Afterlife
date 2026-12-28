--!strict
-- Ruin Season | Semantic audio catalog and mix-policy contract test.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local shared = ReplicatedStorage:WaitForChild("RuinSeasonShared")
local audio = shared:WaitForChild("Audio")
local Catalog = require(audio:WaitForChild("AudioCueCatalog"))
local MixPolicy = require(audio:WaitForChild("AudioMixPolicy"))
local AudioVoiceBudget = require(audio:WaitForChild("AudioVoiceBudget"))

local requiredCues = {
	"Map.HollowForest.Ambience.CanopyWind",
	"Map.RookeryFairgrounds.Ambience.RideCreak",
	"Map.AshglassFoundry.Ambience.FurnacePressure",
	"Map.ForgottenValley.Ambience.Rain",
	"Map.CinderlineRidge.Ambience.Fireline",
	"Threat.Warden.Attack.Windup",
	"Threat.Bellman.Attack.Windup",
	"Threat.Breaker.Attack.Windup",
	"Threat.Warden.Ability.Pounce.Windup",
	"Threat.Bellman.Ability.MirrorLure",
	"Threat.Breaker.Ability.RipperCharge.Windup",
	"Disaster.Tempest.Forecast.Warning",
	"Disaster.Tempest.FlashFlood.Forecast",
	"Disaster.Tempest.GridBlackout.Warning",
	"Disaster.Wildfire.Forecast.Warning",
	"Disaster.Wildfire.WindShift.Forecast",
	"Disaster.Wildfire.SpotFire.Warning",
	"Disaster.Wildfire.SmokeSurge.Warning",
	"Disaster.Wildfire.FallingTimber.Warning",
	"Gameplay.Objective.Completed",
	"Gameplay.Extraction.Available",
	"Match.Results.Victory",
}
local allCueIds = Catalog.GetIds()
if #allCueIds < 50 then error("ExpectedExpandedCueCatalog") end
for _, cueId in ipairs(allCueIds) do
	local definition = Catalog.Get(cueId)
	if definition == nil or definition.Intent == "" or definition.CooldownSeconds < 0 then error("IncompleteCueMetadata:" .. cueId) end
	if definition.SpatialMode ~= "2D" or definition.Privacy ~= "RecipientScoped" then error("UnsafeDefaultCuePresentation:" .. cueId) end
	if definition.Bus == "Critical" and (definition.CaptionEnabled ~= true or typeof(definition.VisualEquivalent) ~= "string") then
		error("CriticalCueMissingCrossModalEquivalent:" .. cueId)
	end
end

for _, cueId in ipairs(requiredCues) do
	local definition = Catalog.Get(cueId)
	if definition == nil then error("MissingRequiredCue:" .. cueId) end
	if typeof(definition.Caption) ~= "string" or definition.Caption == "" then error("MissingCaption:" .. cueId) end
	if definition.AssetId ~= nil then error("UnapprovedAssetIdMustRemainUnset:" .. cueId) end
	if definition.AssetStatus ~= "Concept" or definition.PrototypeOnly ~= true then
		error("UnrecordedAssetMustRemainPrototypeOnly:" .. cueId)
	end
end

if Catalog.Get("Threat.Warden.Attack.Windup").AllowsThreatBand == true then
	error("AttackWindupMustNotAcceptCoarsePresenceBand")
end
if Catalog.Get("Threat.Warden.Presence").AllowsThreatBand ~= true then
	error("ThreatPresenceMustSupportCoarseBand")
end
if #MixPolicy.Validate() > 0 then error("MixPolicyConfigurationInvalid") end

for _, profile in ipairs(MixPolicy.GetDeviceProfiles()) do
	for _, intensity in ipairs({ "Calm", "Tension", "Chase", "Critical" }) do
		local gains = MixPolicy.Resolve(profile, { intensity = intensity })
		for _, bus in ipairs({ "Master", "Music", "Ambience", "WorldSFX", "Character", "Threat", "Critical", "UI" }) do
			local value = gains[bus]
			if typeof(value) ~= "number" or value < 0 or value > 1 then
				error(string.format("InvalidGain:%s/%s/%s", profile, intensity, bus))
			end
		end
	end
end

local malformedScaleOk = pcall(function()
	MixPolicy.Resolve("Mobile", { userScale = "not-a-table" } :: any)
end)
if not malformedScaleOk then error("MalformedUserScaleMustNotCrashMixResolution") end

local budget = AudioVoiceBudget.new({ MaxTotal = 2, MaxPerBus = { Ambience = 2, Critical = 2 } })
local firstOk = budget:Commit({ EventId = "amb-1", CueId = "Map.HollowForest.Ambience.CanopyWind", Bus = "Ambience", Priority = 1, DurationSeconds = 8 }, 1)
local secondOk = budget:Commit({ EventId = "amb-2", CueId = "Map.HollowForest.Ambience.ResearchHum", Bus = "Ambience", Priority = 1, DurationSeconds = 8 }, 1.1)
if not firstOk or not secondOk then error("AmbienceBudgetSetupFailed") end
local criticalOk, criticalReason = budget:Commit({ EventId = "critical-1", CueId = "Threat.Warden.Attack.Windup", Bus = "Critical", Priority = 5, DurationSeconds = 2 }, 1.2)
if not criticalOk or criticalReason ~= "PreemptLowerPriority" then error("CriticalCueDidNotPreemptAmbience") end
local snapshot = budget:GetSnapshot(1.3)
if snapshot.ActiveCount ~= 2 or snapshot.ActiveByBus.Critical ~= 1 then error("VoiceBudgetSnapshotInvalid") end
if budget:Release("critical-1") ~= true then error("VoiceBudgetReleaseFailed") end
budget:Destroy()

local mutedCritical = MixPolicy.Resolve("Speakers", { userScale = { Critical = 0 } })
if mutedCritical.Critical ~= 0 then error("CriticalBusMustRespectExplicitUserVolume") end
local mutedMaster = MixPolicy.Resolve("Mobile", { userScale = { Master = 0 } })
if mutedMaster.Master ~= 0 then error("MasterBusMustRespectExplicitUserVolume") end

print("AudioCueCatalogTest: required cue coverage, placeholder truth, privacy metadata and mix bounds passed")
