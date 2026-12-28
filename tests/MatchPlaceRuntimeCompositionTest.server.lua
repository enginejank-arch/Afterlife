--!strict
-- RUIN SEASON | MatchPlace composition ordering and fail-closed tests.

local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Composition = require(Services:WaitForChild("MatchPlaceRuntimeComposition"))

local function expect(value: any, expected: any, label: string)
	if value ~= expected then error("MatchPlaceRuntimeCompositionTest:" .. label) end
end

local function fakeStart(name: string, order: { string })
	return {
		Start = function()
			table.insert(order, name)
			return true, nil
		end,
	}
end

local function buildGraph(order: { string }, destroyState: { Destroyed: boolean }, readiness: boolean)
	local services = {
		RoleService = {},
		MapLoader = { LoadMap = function() end, GetLoadedMapData = function() end },
		MapHazardService = {},
		WildfireSpreadService = {},
		ObjectiveService = {},
		ObjectiveInteractionAdapter = {},
		EscapeCoordinator = {},
		SurvivorStateService = {},
		CombatService = {},
		ThreatAbilityConfigProvider = {},
		ThreatAbilityTargetResolver = {},
		ThreatAbilityRuntime = {},
		ThreatService = {},
		InventoryServiceFactory = { CreateForMatch = function() end, DestroyMatch = function() end },
		ResourceServiceFactory = { CreateForMatch = function() end, DestroyMatch = function() end },
		CraftingServiceFactory = { CreateForMatch = function() end, DestroyMatch = function() end },
		ShelterServiceFactory = { CreateForMatch = function() end, DestroyMatch = function() end },
		MatchResultsRepository = {},
		RewardService = {},
		MatchResultsService = {},
		ReturnToHubCoordinator = {},
		MatchService = {
			GetMatchSnapshot = function() end,
			InitializeMatch = function() end,
			StartMatch = function() end,
			PhaseChanged = {},
		},
		GameplayRuntimeCoordinator = { Initialize = function() end, DestroyMatch = function() end },
		MatchRuntimeService = { Start = fakeStart("MatchRuntimeService", order).Start, Destroy = function() end },
		MatchPlaceClientRuntime = { Start = fakeStart("MatchPlaceClientRuntime", order).Start, Destroy = function() end },
	}
	return {
		Services = services,
		GetReadiness = function() return readiness, if readiness then nil else "RequiredServiceNotReady" end,
		Destroy = function()
			destroyState.Destroyed = true
			return true, nil
		end,
	}
end

local order = {}
local destroyState = { Destroyed = false }
local graph = buildGraph(order, destroyState, true)
local composition = Composition.new({
	BuildServiceGraph = function() return graph end,
	Config = {},
	ProfileSessionService = fakeStart("ProfileSessionService", order),
	MonetizationService = fakeStart("MonetizationService", order),
	MatchArrivalService = fakeStart("MatchArrivalService", order),
})
local started, startReason = composition:Start()
expect(started, true, "composition starts")
expect(startReason, nil, "no startup reason")
expect(table.concat(order, ","), "ProfileSessionService,MatchRuntimeService,MatchPlaceClientRuntime,MonetizationService,MatchArrivalService", "consumer before arrival order")
local destroyed, destroyReason = composition:Destroy()
expect(destroyed, true, "composition destroys")
expect(destroyReason, nil, "destroy reason")
expect(destroyState.Destroyed, true, "graph destroyed")

local blockedState = { Destroyed = false }
local blockedGraph = buildGraph({}, blockedState, false)
local blockedOk = pcall(function()
	Composition.new({
		BuildServiceGraph = function() return blockedGraph end,
		Config = {},
		ProfileSessionService = {},
		MonetizationService = {},
		MatchArrivalService = {},
	})
end)
expect(blockedOk, false, "unready graph rejected")
expect(blockedState.Destroyed, true, "unready graph unwound")

print("MatchPlaceRuntimeCompositionTest: passed")
