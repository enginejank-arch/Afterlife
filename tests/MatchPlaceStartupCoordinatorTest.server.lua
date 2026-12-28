--!strict
-- AFTERLIFE | MatchPlaceStartupCoordinator contract tests.

local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Coordinator = require(Services:WaitForChild("MatchPlaceStartupCoordinator"))

local function expect(condition: boolean, message: string)
	if not condition then error("MatchPlaceStartupCoordinatorTest:" .. message) end
end

local REQUIRED = {
	"MatchService",
	"MatchRuntimeService",
	"MatchSnapshotPublisher",
	"MatchResultsService",
	"RewardService",
	"ReturnToHubCoordinator",
	"GameplayRuntimeService",
}
local ORDER = {
	"ProfileSessionService",
	"MatchRuntimeService",
	"MatchSnapshotPublisher",
	"MonetizationService",
	"MatchArrivalService",
}

local function makeService(name: string, events: {string}, shouldFail: boolean?)
	return {
		Start = function()
			table.insert(events, "start:" .. name)
			if shouldFail then return false, "InjectedFailure" end
			return true, nil
		end,
		Destroy = function()
			table.insert(events, "destroy:" .. name)
			return true, nil
		end,
	}
end

local missingEvents = {}
local missingCoordinator = Coordinator.new({
	Services = {
		ProfileSessionService = makeService("ProfileSessionService", missingEvents),
		MonetizationService = makeService("MonetizationService", missingEvents),
		MatchArrivalService = makeService("MatchArrivalService", missingEvents),
	},
	RequiredServiceNames = REQUIRED,
	AdmissionProducerName = "MatchArrivalService",
	StartOrder = ORDER,
})
local missingStarted, missingReason = missingCoordinator:Start()
expect(not missingStarted, "missing composition must block startup")
expect(string.find(missingReason, "RequiredCompositionServicesMissing:", 1, true) == 1, "missing dependency reason is explicit")
expect(#missingEvents == 0, "no producer or consumer starts before composition validation")

local events = {}
local services = {
	MatchService = {},
	MatchResultsService = {},
	RewardService = {},
	ReturnToHubCoordinator = {},
	GameplayRuntimeService = {},
	ProfileSessionService = makeService("ProfileSessionService", events),
	MatchRuntimeService = makeService("MatchRuntimeService", events),
	MatchSnapshotPublisher = makeService("MatchSnapshotPublisher", events),
	MonetizationService = makeService("MonetizationService", events),
	MatchArrivalService = makeService("MatchArrivalService", events),
}
local coordinator = Coordinator.new({
	Services = services,
	RequiredServiceNames = REQUIRED,
	StartOrder = ORDER,
})
local started, reason = coordinator:Start()
expect(started and reason == nil, "complete graph starts")
local startedNames = coordinator:GetStartedServiceNames()
expect(#startedNames == #ORDER, "all startup consumers are recorded")
for index, name in ipairs(ORDER) do
	expect(startedNames[index] == name, "startup order " .. tostring(index))
end

local destroyed, destroyReason = coordinator:Destroy()
expect(destroyed and destroyReason == nil, "destroy succeeds")
for index, name in ipairs({ "MatchArrivalService", "MonetizationService", "MatchSnapshotPublisher", "MatchRuntimeService", "ProfileSessionService" }) do
	expect(events[#ORDER + index] == "destroy:" .. name, "reverse cleanup order " .. tostring(index))
end

local failedEvents = {}
local failedServices = {
	MatchService = {},
	MatchResultsService = {},
	RewardService = {},
	ReturnToHubCoordinator = {},
	GameplayRuntimeService = {},
	ProfileSessionService = makeService("ProfileSessionService", failedEvents),
	MatchRuntimeService = makeService("MatchRuntimeService", failedEvents),
	MatchSnapshotPublisher = makeService("MatchSnapshotPublisher", failedEvents),
	MonetizationService = makeService("MonetizationService", failedEvents, true),
	MatchArrivalService = makeService("MatchArrivalService", failedEvents),
}
local failedCoordinator = Coordinator.new({
	Services = failedServices,
	RequiredServiceNames = REQUIRED,
	StartOrder = ORDER,
})
local failedStarted, failedReason = failedCoordinator:Start()
expect(not failedStarted, "service start failure blocks admission")
expect(string.find(failedReason, "StartupServiceRejected:MonetizationService", 1, true) == 1, "failed startup service is named")
expect(#failedEvents == 4 and failedEvents[4] == "start:MonetizationService", "MatchArrivalService never starts after consumer failure")

local invalidOrderOk = pcall(function()
	Coordinator.new({
		Services = {},
		RequiredServiceNames = {},
		AdmissionProducerName = "MatchArrivalService",
		StartOrder = { "MatchArrivalService", "ProfileSessionService" },
	})
end)
expect(not invalidOrderOk, "admission producer must be last in the startup order")

print("MatchPlaceStartupCoordinatorTest: passed")
