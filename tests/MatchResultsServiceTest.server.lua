--!strict
-- Immutable result builder and provisional reward policy tests.

local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local MatchResultsService = require(Services:WaitForChild("MatchResultsService"))
local RewardPolicy = require(Services:WaitForChild("RewardPolicy"))

local captured = nil
local repository = {}
function repository:FinalizeResult(result, plan, operationId, _expectedRevision)
	if captured == nil then
		captured = { Result = result, Plan = plan, OperationId = operationId }
		return "Finalized", { RecordRevision = 1, Result = result, RewardPlan = plan }, nil
	end
	if captured.Result.ResultFingerprint == result.ResultFingerprint
		and captured.Plan.Fingerprint == plan.Fingerprint then
		return "AlreadyFinalized", { RecordRevision = 1, Result = result, RewardPlan = plan }, nil
	end
	return "Conflict", nil, "FingerprintConflict"
end
local service = MatchResultsService.new({
	Repository = repository,
	RewardPolicy = RewardPolicy,
	HttpService = { GenerateGUID = function() return "UNUSED" end },
	Clock = function() return 500 end,
})
local snapshot = {
	MatchId = "MATCH_TEST",
	TransferId = "TRANSFER_TEST",
	MapId = "HollowForest",
	MapVersion = "MAP_V1",
	MatchConfigVersion = "MATCH_CONFIG_V1",
	StartedAt = 100, EndedAt = 500,
	RosterUserIds = { 1001, 1002, 1003, 1004 },
	Assignments = {
		[1001] = { Role = "Threat", ThreatRole = "Warden" },
		[1002] = { Role = "Survivor" },
		[1003] = { Role = "Survivor" },
		[1004] = { Role = "Survivor" },
	},
	EscapedUserIds = { 1002 },
	DisconnectedUserIds = { 1004 },
	PendingDisconnectUserIds = { 1003 },
}
local record = { MatchId = "MATCH_TEST", TransferId = "TRANSFER_TEST", RecordRevision = 8 }
local status, aggregate = service:FinalizeMatch(snapshot, "SurvivorVictory", record)
if status ~= "Finalized" then error("Expected Finalized, got " .. tostring(status)) end
local participants = aggregate.Result.Participants
if participants[1].State ~= "Threat" or participants[2].State ~= "Escaped"
	or participants[3].State ~= "DisconnectedPending" or participants[4].State ~= "Disconnected" then
	error("Participant state projection mismatch")
end
local grants = aggregate.RewardPlan.Grants
if #grants ~= 4 then error("Expected one grant per participant") end
if grants[1].Payload.Currency ~= 20 or grants[1].Payload.Experience ~= 100 then
	error("Threat defeat reward mismatch")
end
if grants[2].Payload.Currency ~= 40 or grants[2].Payload.Experience ~= 200 then
	error("Escaped Survivor victory reward mismatch")
end
if grants[3].Payload.Currency ~= 35 or grants[3].Payload.Experience ~= 175 then
	error("Pending disconnect Survivor victory reward mismatch")
end
if grants[4].Payload.Currency ~= 35 or grants[4].Payload.Experience ~= 175 then
	error("Disconnected Survivor victory reward mismatch")
end
local repeatedStatus, repeated = service:FinalizeMatch(snapshot, "SurvivorVictory", record)
if repeatedStatus ~= "AlreadyFinalized"
	or repeated.Result.ResultFingerprint ~= aggregate.Result.ResultFingerprint then
	error("Result finalization is not deterministic")
end
local failureCapture = nil
local failureRepository = {}
function failureRepository:FinalizeResult(result, plan, operationId, _expectedRevision)
	failureCapture = { Result = result, Plan = plan, OperationId = operationId }
	return "Finalized", { RecordRevision = 1, Result = result, RewardPlan = plan }, nil
end
local failureService = MatchResultsService.new({
	Repository = failureRepository, RewardPolicy = RewardPolicy,
	HttpService = { GenerateGUID = function() return "UNUSED" end },
	Clock = function() return 600 end,
})
local failureStatus, failureAggregate = failureService:FinalizeAdmissionFailure({
	MatchId = "MATCH_FAILED", TransferId = "TRANSFER_FAILED", RecordRevision = 3,
	RosterUserIds = { 2001, 2002, 2003, 2004 },
	MapId = "HollowForest", MapVersion = "MAP_V1", MatchConfigVersion = "MATCH_CONFIG_V1",
}, "MapTemplateMissing")
if failureStatus ~= "Finalized" or failureAggregate.Result.Outcome ~= "InvalidMatch"
	or #failureAggregate.RewardPlan.Grants ~= 0
	or failureAggregate.Result.Participants[1].Role ~= "Unassigned" then
	error("Admission failure must create a zero-grant InvalidMatch result")
end
failureService:Destroy()
service:Destroy()
print("MatchResultsService self-test: 6/6 passed")
