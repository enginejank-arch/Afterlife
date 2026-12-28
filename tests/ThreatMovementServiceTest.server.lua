--!strict
-- Server-authoritative Threat movement service tests.
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local ThreatMovementService = require(Services:WaitForChild("ThreatMovementService"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end

local players = {}
local player = { UserId = 1001 }
players.GetPlayerByUserId = function(_, userId)
	if userId == player.UserId then return player end
	return nil
end
local roles = {
	IsThreat = function(_, candidate) return candidate.UserId == player.UserId end,
}
local character = Instance.new("Model")
character.Name = "ThreatMovementTestCharacter"
local humanoid = Instance.new("Humanoid")
humanoid.Parent = character
local root = Instance.new("Part")
root.Name = "HumanoidRootPart"
root.Anchored = false
root.CanCollide = true
root.Position = Vector3.new(0, 10, 0)
root.Parent = character
character.PrimaryPart = root
character.Parent = Workspace
player.Character = character

local protectedVolumes = Instance.new("Folder")
protectedVolumes.Name = "ProtectedVolumes"
protectedVolumes.Parent = Workspace
local service = ThreatMovementService.new({
	Players = players,
	RoleService = roles,
	Now = function() return 10 end,
	IsPlayer = function(candidate) return typeof(candidate) == "table" and candidate.UserId ~= nil end,
})
local context = {
	MatchId = "MATCH_MOVEMENT_TEST",
	MapId = "HollowForest",
	MapVersion = "MAP-TEST-1",
	RosterRevision = 1,
	ThreatUserId = player.UserId,
	ControllerMode = "EmbodiedHunter",
}
local mapContext = {
	MapId = context.MapId,
	MapVersion = context.MapVersion,
	ProtectedVolumes = protectedVolumes,
}
local initialized, _, initializeReason = service:InitializeMatch(context, mapContext)
expect(initialized, true, "movement initialization")
expect(initializeReason, nil, "movement initialization reason")
expect(service:GetReadiness(context.MatchId), true, "movement readiness")

local pauseSet, pauseReason = service:SetMatchPaused(context.MatchId, true)
expect(pauseSet, true, "movement pause")
expect(pauseReason, nil, "movement pause reason")
local pausedApply = service:ApplyMovement(
	context.MatchId, context.MapVersion, 1, player,
	"SERVER-MOVE-PAUSED", "FINGERPRINT-PAUSED", Vector3.new(0, 10, 20), {
		Mode = "Pounce", Speed = 50, VerticalSpeed = 15,
		MaxTravelStuds = 100, DirectionMode = "Horizontal",
	}
)
expect(pausedApply, "Rejected", "movement impulse while paused")
local resumeSet, resumeReason = service:SetMatchPaused(context.MatchId, false)
expect(resumeSet, true, "movement resume")
expect(resumeReason, nil, "movement resume reason")

local parameters = {
	Mode = "Pounce",
	Speed = 50,
	VerticalSpeed = 15,
	MaxTravelStuds = 100,
	DirectionMode = "Horizontal",
}
local status, snapshot = service:ApplyMovement(
	context.MatchId, context.MapVersion, 1, player,
	"SERVER-MOVE-1", "FINGERPRINT-1", Vector3.new(0, 10, 50), parameters
)
expect(status, "Succeeded", "movement commit")
expect(snapshot.Mode, "Pounce", "movement mode")
local duplicateStatus = service:ApplyMovement(
	context.MatchId, context.MapVersion, 1, player,
	"SERVER-MOVE-1", "FINGERPRINT-1", Vector3.new(0, 10, 50), parameters
)
expect(duplicateStatus, "AlreadyApplied", "movement idempotency")
local conflictStatus = service:ApplyMovement(
	context.MatchId, context.MapVersion, 1, player,
	"SERVER-MOVE-1", "DIFFERENT-FINGERPRINT", Vector3.new(0, 10, 50), parameters
)
expect(conflictStatus, "Conflict", "movement fingerprint conflict")

local rangeParameters = table.clone(parameters)
rangeParameters.MaxTravelStuds = 1
local rangeStatus = service:ApplyMovement(
	context.MatchId, context.MapVersion, 1, player,
	"SERVER-MOVE-RANGE", "FINGERPRINT-RANGE", Vector3.new(0, 10, 50), rangeParameters
)
expect(rangeStatus, "Rejected", "movement range")

local protected = Instance.new("Part")
protected.Name = "SpawnProtection"
protected.Anchored = true
protected.Size = Vector3.new(12, 12, 12)
protected.Position = Vector3.new(0, 10, 25)
protected.Parent = protectedVolumes
local protectedStatus = service:ApplyMovement(
	context.MatchId, context.MapVersion, 1, player,
	"SERVER-MOVE-PROTECTED", "FINGERPRINT-PROTECTED", Vector3.new(0, 10, 50), parameters
)
expect(protectedStatus, "Rejected", "protected volume traversal")

local movementStatus, movementRecord = service:GetMovementStatus(
	context.MatchId, "SERVER-MOVE-1", "FINGERPRINT-1"
)
expect(movementStatus, "Found", "movement reconciliation")
expect(movementRecord.Status, "Succeeded", "movement reconciliation status")
local destroyed, destroyReason = service:DestroyMatch(context.MatchId)
expect(destroyed, true, "movement cleanup")
expect(destroyReason, nil, "movement cleanup reason")
expect(service:Destroy(), true, "movement service destroy")
protectedVolumes:Destroy()
character:Destroy()

print("ThreatMovementService self-test: passed")
