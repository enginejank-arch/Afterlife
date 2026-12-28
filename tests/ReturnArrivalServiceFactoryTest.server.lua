--!strict
-- ReturnArrivalServiceFactory composition and ownership tests.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Factory = require(Services:WaitForChild("ReturnArrivalServiceFactory"))
local DestinationAdapter = require(Services:WaitForChild("ReturnDestinationPolicyAdapter"))
local RetryAdapter = require(Services:WaitForChild("ReturnArrivalRetryAdapter"))

local trace = {}
local scheduled = {}
local scheduleCallback = nil
local scheduler = {
	Schedule = function(_, key, attempt, callback)
		table.insert(scheduled, { Key = key, Attempt = attempt })
		scheduleCallback = callback
		return true, nil
	end,
}
local basePolicy = {
	Version = "RETURN_POLICY_APPROVED_V1",
	Deterministic = true,
	_LobbyPlaceId = 200,
	_MatchPlaceId = 100,
	ResolveDestination = function(self, matchRecord, participant, aggregate)
		if matchRecord.MatchId ~= aggregate.Result.MatchId or not participant.UserId then
			return nil, "InvalidDestinationContext"
		end
		return {
			DestinationPlaceId = self._LobbyPlaceId,
			PolicyVersion = self.Version,
		}, nil
	end,
}
local continuity = {
	Idempotent = true,
	Restore = function() return "Restored", nil end,
}
local repository = {
	GetResult = function() return "Found", {}, nil end,
	RecordReturnArrival = function() return "Completed", {}, nil end,
}
local capturedDependencies
local service = {
	PlayerReturned = {},
	Start = function()
		table.insert(trace, "service-start")
		return true, nil
	end,
	Destroy = function()
		table.insert(trace, "service-destroy")
		return true, nil
	end,
}
local modules = {
	ReturnArrivalService = {
		new = function(dependencies)
			capturedDependencies = dependencies
			table.insert(trace, "service-create")
			return service
		end,
	},
	ReturnArrivalRetryAdapter = RetryAdapter,
	ReturnDestinationPolicyAdapter = DestinationAdapter,
}
local dependencies = {
	Modules = modules,
	Players = {},
	Repository = repository,
	DestinationPolicy = basePolicy,
	ContinuityPolicy = continuity,
	RetryScheduler = scheduler,
	PlaceId = 200,
	ExpectedMatchPlaceId = 100,
	GameId = 1234,
	JobId = "JUNCTION_JOB",
}
local factory, createReason = Factory.new(dependencies)
assert(factory ~= nil and createReason == nil, "factory should construct with complete approved contracts")
assert(trace[1] == "service-create", "service should be constructed after adapter setup")
assert(capturedDependencies.Repository == repository
	and capturedDependencies.PlaceId == 200
	and capturedDependencies.ExpectedMatchPlaceId == 100
	and capturedDependencies.GameId == 1234
	and capturedDependencies.JobId == "JUNCTION_JOB",
	"exact durable repository and trusted server identities must be injected")
assert(capturedDependencies.DestinationPolicy.Version == basePolicy.Version
	and typeof(capturedDependencies.DestinationPolicy.ValidateArrival) == "function",
	"destination adapter must expose the versioned arrival validator")
assert(capturedDependencies.ContinuityPolicy == continuity and continuity.Idempotent == true,
	"the factory must pass the approved idempotent continuity owner unchanged")

local schedule = capturedDependencies.ScheduleRetry
assert(typeof(schedule) == "function", "arrival scheduler callback must be bound")
assert(schedule(501, "RETURN_ATTEMPT_1", function() end) == true,
	"per-player attempt-scoped retry should be delegated")
assert(scheduled[1].Key == "return-arrival:501:RETURN_ATTEMPT_1" and scheduled[1].Attempt == 1,
	"retry identity must include user and exact return attempt")

assert(factory:Start() == true, "factory starts the return arrival listener")
assert(trace[#trace] == "service-start", "service listener starts only after construction")
assert(factory:GetService() == service, "factory exposes the owned service while active")
assert(factory:Destroy() == true, "factory destroys successfully")
assert(trace[#trace] == "service-destroy", "arrival listener stops before retry adapter")
assert(factory:GetService() == nil and factory:Destroy() == true,
	"service lookup closes and Destroy remains idempotent")
assert(scheduler ~= nil and scheduleCallback ~= nil,
	"factory borrows but must not destroy the caller-owned retry scheduler")

local noContinuity = table.clone(dependencies)
noContinuity.ContinuityPolicy = nil
local missingOk, missingReason = pcall(function() Factory.new(noContinuity) end)
assert(missingOk == false and string.find(tostring(missingReason), "IdempotentReturnContinuityPolicyRequired") ~= nil,
	"missing continuity policy must fail closed")

local zeroPlace = table.clone(dependencies)
zeroPlace.PlaceId = 0
local zeroOk, zeroReason = pcall(function() Factory.new(zeroPlace) end)
assert(zeroOk == false and string.find(tostring(zeroReason), "LobbyDestinationPlaceIdRequired") ~= nil,
	"zero PlaceId sentinel must fail closed")

local samePlace = table.clone(dependencies)
samePlace.ExpectedMatchPlaceId = 200
local sameOk, sameReason = pcall(function() Factory.new(samePlace) end)
assert(sameOk == false and string.find(tostring(sameReason), "ReturnPlaceIdsMustDiffer") ~= nil,
	"same source/destination PlaceId must fail closed")

print("ReturnArrivalServiceFactoryTest: passed")
