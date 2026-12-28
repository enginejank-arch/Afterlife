--!strict
-- Ruin Season | Server audio cue privacy/map-scope policy test.
local ServerScriptService = game:GetService("ServerScriptService")
local AudioCueService = require(ServerScriptService:WaitForChild("RuinedSeasonServices"):WaitForChild("AudioCueService"))

local function expectRejected(mapId: string, cueId: string, options: any, expectedReason: string)
	local accepted, reason = AudioCueService.ValidateCueRequest(mapId, cueId, options)
	if accepted or reason ~= expectedReason then
		error(string.format("ExpectedReject:%s/%s/%s got accepted=%s reason=%s", mapId, cueId, expectedReason, tostring(accepted), tostring(reason)))
	end
end

local accepted, reason, definition, intensity, threatBand = AudioCueService.ValidateCueRequest(
	"HollowForest",
	"Threat.Warden.Presence",
	{ Intensity = "Tension", ThreatBand = "Nearby" }
)
if not accepted or reason ~= nil or definition == nil or intensity ~= "Tension" or threatBand ~= "Nearby" then
	error("ValidCoarseThreatPresenceRejected")
end

expectRejected("HollowForest", "Threat.Bellman.Presence", nil, "CueMapMismatch")
expectRejected("RookeryFairgrounds", "Threat.Warden.Presence", { ThreatBand = "Immediate" }, "CueMapMismatch")
expectRejected("HollowForest", "Threat.Warden.Attack.Windup", { ThreatBand = "Nearby" }, "InvalidThreatBand")
expectRejected("HollowForest", "Threat.Warden.Presence", { Position = Vector3.new(1, 2, 3) }, "PrivateSpatialDataForbidden")
expectRejected("HollowForest", "Threat.Warden.Presence", { Distance = 12 }, "PrivateSpatialDataForbidden")
expectRejected("HollowForest", "Threat.Warden.Presence", { TargetUserId = 12345 }, "PrivateSpatialDataForbidden")
expectRejected("HollowForest", "Threat.Warden.Presence", { Bearing = 90 }, "PrivateSpatialDataForbidden")
expectRejected("UnknownMap", "Gameplay.Objective.Completed", nil, "InvalidMapId")
expectRejected("HollowForest", "Threat.NotAThreat.Presence", nil, "UnknownCue")
expectRejected("HollowForest", "Gameplay.Objective.Completed", { Intensity = "Impossible" }, "InvalidIntensity")

local genericAccepted = AudioCueService.ValidateCueRequest("CinderlineRidge", "Gameplay.Objective.Completed", nil)
if not genericAccepted then error("GenericGameplayCueShouldBeMapAgnostic") end

print("AudioCueServicePolicyTest: map scoping, coarse threat bands and private-data rejection passed")
