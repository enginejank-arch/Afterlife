--!strict
-- RUIN SEASON | MatchPlace composition boundary.
-- The owner-specific graph builder constructs services; this module validates
-- the complete graph and starts event consumers before arrival production.

local Composition = {}
Composition.__index = Composition

local REQUIRED_SERVICES = {
	"RoleService",
	"MapLoader",
	"MapHazardService",
	"WildfireSpreadService",
	"ObjectiveService",
	"ObjectiveInteractionAdapter",
	"EscapeCoordinator",
	"SurvivorStateService",
	"CombatService",
	"ThreatAbilityConfigProvider",
	"ThreatAbilityTargetResolver",
	"ThreatAbilityRuntime",
	"ThreatService",
	"InventoryServiceFactory",
	"ResourceServiceFactory",
	"CraftingServiceFactory",
	"ShelterServiceFactory",
	"MatchResultsRepository",
	"RewardService",
	"MatchResultsService",
	"ReturnToHubCoordinator",
	"MatchService",
	"GameplayRuntimeCoordinator",
	"MatchRuntimeService",
	"MatchPlaceClientRuntime",
}

local START_ORDER = {
	"ProfileSessionService",
	"MatchRuntimeService",
	"MatchPlaceClientRuntime",
	"MonetizationService",
	"MatchArrivalService",
}

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function validateGraph(graph: any): (boolean, string?)
	if typeof(graph) ~= "table" or typeof(graph.Services) ~= "table"
		or typeof(graph.GetReadiness) ~= "function" or typeof(graph.Destroy) ~= "function" then
		return false, "InvalidMatchPlaceServiceGraph"
	end
	for _, name in ipairs(REQUIRED_SERVICES) do
		if graph.Services[name] == nil then return false, "RequiredServiceMissing:" .. name end
	end
	local services = graph.Services
	if typeof(services.MapLoader.LoadMap) ~= "function"
		or typeof(services.MapLoader.GetLoadedMapData) ~= "function"
		or typeof(services.MatchService.GetMatchSnapshot) ~= "function"
		or typeof(services.MatchService.InitializeMatch) ~= "function"
		or typeof(services.MatchService.StartMatch) ~= "function"
		or services.MatchService.PhaseChanged == nil
		or typeof(services.GameplayRuntimeCoordinator.Initialize) ~= "function"
		or typeof(services.GameplayRuntimeCoordinator.DestroyMatch) ~= "function"
		or typeof(services.MatchRuntimeService.Start) ~= "function"
		or typeof(services.MatchRuntimeService.Destroy) ~= "function"
		or typeof(services.MatchPlaceClientRuntime.Start) ~= "function"
		or typeof(services.MatchPlaceClientRuntime.Destroy) ~= "function" then
		return false, "RequiredServiceInterfaceMissing"
	end
	for _, name in ipairs({ "InventoryServiceFactory", "ResourceServiceFactory", "CraftingServiceFactory", "ShelterServiceFactory" }) do
		local factory = services[name]
		if typeof(factory.CreateForMatch) ~= "function" or typeof(factory.DestroyMatch) ~= "function" then
			return false, "InvalidPerMatchFactory:" .. name
		end
	end
	local ready, readiness = graph:GetReadiness()
	if ready ~= true then
		local reason = if typeof(readiness) == "string" then readiness else "RuntimeServiceGraphNotReady"
		return false, reason
	end
	return true, nil
end

function Composition.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(typeof(dependencies.BuildServiceGraph) == "function", "MatchPlaceRuntimeGraphBuilderRequired")
	assert(dependencies.Config ~= nil, "ConfigRequired")
	assert(dependencies.ProfileSessionService ~= nil, "ProfileSessionServiceRequired")
	assert(dependencies.MatchArrivalService ~= nil, "MatchArrivalServiceRequired")
	assert(dependencies.MonetizationService ~= nil, "MonetizationServiceRequired")

	local ok, graph = pcall(dependencies.BuildServiceGraph, dependencies)
	if not ok then error("MatchPlaceRuntimeGraphConstructionFailed:" .. tostring(graph)) end
	local valid, reason = validateGraph(graph)
	if not valid then
		pcall(function() graph:Destroy() end)
		error("MatchPlaceRuntimeGraphRejected:" .. tostring(reason))
	end

	return setmetatable({
		_graph = graph,
		_services = {
			ProfileSessionService = dependencies.ProfileSessionService,
			MonetizationService = dependencies.MonetizationService,
			MatchArrivalService = dependencies.MatchArrivalService,
			MatchRuntimeService = graph.Services.MatchRuntimeService,
			MatchPlaceClientRuntime = graph.Services.MatchPlaceClientRuntime,
		},
		_started = {},
		_startedFlag = false,
		_destroyed = false,
	}, Composition)
end

function Composition:Start()
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._startedFlag then return false, "AlreadyStarted" end
	self._startedFlag = true
	for _, name in ipairs(START_ORDER) do
		local service = self._services[name]
		if service == nil or typeof(service.Start) ~= "function" then
			return false, "StartupServiceMissing:" .. name
		end
		local ok, started, reason = pcall(function() return service:Start() end)
		if not ok or started == false then
			return false, "StartupFailed:" .. name .. ":" .. tostring(if ok then reason else started)
		end
		table.insert(self._started, name)
	end
	return true, nil
end

function Composition:GetServiceGraph()
	if self._destroyed then return nil end
	return self._graph.Services
end

function Composition:Destroy()
	if self._destroyed then return true, nil end
	self._destroyed = true
	local ok, reason = pcall(function() self._graph:Destroy() end)
	if not ok then return false, tostring(reason) end
	table.clear(self._started)
	return true, nil
end

return Composition
