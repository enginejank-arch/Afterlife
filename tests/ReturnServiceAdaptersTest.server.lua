--!strict
-- Return service composition adapter contract tests.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local DestinationPolicy = require(Services:WaitForChild("ReturnDestinationPolicy"))
local DestinationAdapter = require(Services:WaitForChild("ReturnDestinationPolicyAdapter"))
local TransferAdapter = require(Services:WaitForChild("ReturnTransferBackendAdapter"))
local ArrivalRetryAdapter = require(Services:WaitForChild("ReturnArrivalRetryAdapter"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual))) end
end

local base = DestinationPolicy.new({ LobbyPlaceId = 100, MatchPlaceId = 200 })
local policy = DestinationAdapter.new(base)
local destination, destinationReason = policy:ResolveDestination(
	{ MatchId = "M1", LobbyPlaceId = 100, MatchPlaceId = 200 },
	{ UserId = 501 },
	{ Result = { MatchId = "M1" } }
)
expect(destinationReason, nil, "destination reason")
expect(destination.Approved, true, "destination approved")
expect(destination.DestinationPlaceId, 100, "destination place")

local context = {
	MatchId = "M1", ResultId = "RES1", ReturnId = "RET1", UserId = 501,
	ReturnAttemptId = "ATT1", DestinationPlaceId = 100,
	DestinationPolicyVersion = policy.Version,
}
local entry = {
	MatchId = "M1", ResultId = "RES1", ReturnId = "RET1", UserId = 501,
	ReturnAttemptId = "ATT1", TargetDestinationPolicyVersion = policy.Version,
}
local aggregate = {
	ReturnPolicyVersion = policy.Version,
	Result = { MatchId = "M1", ResultId = "RES1" },
}
local validArrival, validReason = policy:ValidateArrival(context, entry, aggregate)
expect(validArrival, true, "valid arrival")
expect(validReason, nil, "valid arrival reason")
local staleContext = table.clone(context)
staleContext.ReturnAttemptId = "ATT_OLD"
local staleArrival = policy:ValidateArrival(staleContext, entry, aggregate)
expect(staleArrival, false, "stale arrival")

local backendCalls = {}
local backend = {
	LaunchReturn = function(_, player, snapshot, identity)
		table.insert(backendCalls, "Launch")
		return "TeleportRequested", { ReturnAttemptId = identity.ReturnAttemptId }, nil
	end,
	GetAttemptStatus = function(_, returnId, attemptId)
		table.insert(backendCalls, "Status")
		return "Found", { ReturnId = returnId, ReturnAttemptId = attemptId, State = "LaunchFailed" }, nil
	end,
	Destroy = function() table.insert(backendCalls, "Destroy") return true, nil end,
}
local adaptedBackend = TransferAdapter.new(backend)
local status, attempt = adaptedBackend:ReconcileReturnAttempt("RET1", "ATT1")
expect(status, "Found", "reconciled status")
expect(attempt.ReturnAttemptId, "ATT1", "reconciled attempt")
expect(backendCalls[1], "Status", "backend delegation")

local scheduled = {}
local fakeScheduler = {
	Schedule = function(_, key, attemptNumber, callback)
		table.insert(scheduled, { Key = key, Attempt = attemptNumber, Callback = callback })
		return true, nil
	end,
}
local arrivalRetry = ArrivalRetryAdapter.new(fakeScheduler)
local callback = function() end
local scheduledOne = arrivalRetry:Schedule(501, "ATT1", callback)
local scheduledTwo = arrivalRetry:Schedule(501, "ATT1", callback)
expect(scheduledOne, true, "first retry schedule")
expect(scheduledTwo, true, "second retry schedule")
expect(scheduled[1].Key, "return-arrival:501:ATT1", "arrival retry key")
expect(scheduled[1].Attempt, 1, "first retry attempt")
expect(scheduled[2].Attempt, 2, "second retry attempt")
arrivalRetry:Destroy()

print("[ReturnServiceAdaptersTest] PASS")
