--!strict
-- RUIN SEASON | Per-match gameplay service graph coordinator.
-- The graph builder owns service-specific constructors and policies; this
-- coordinator owns identity, readiness, phase forwarding and unwind.

local Coordinator = {}
Coordinator.__index = Coordinator

local CONSTRUCTION_ORDER = {
	"InventoryService",
	"SurvivorStateService",
	"CombatService",
	"ResourceService",
	"CraftingService",
	"ShelterService",
	"ThreatAbilityConfigProvider",
	"ThreatAbilityTargetResolver",
	"ThreatAbilityRuntime",
	"ThreatService",
}

local function positiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value
		and value > 0 and value < math.huge and value % 1 == 0
end

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function mapsEqual(left: any, right: any): boolean
	if typeof(left) ~= "table" or typeof(right) ~= "table" then return false end
	for key, value in pairs(left) do if right[key] ~= value then return false end end
	for key, value in pairs(right) do if left[key] ~= value then return false end end
	return true
end

local function validateConstructionOrder(order: any): boolean
	if typeof(order) ~= "table" or #order ~= #CONSTRUCTION_ORDER then return false end
	for index, name in ipairs(CONSTRUCTION_ORDER) do
		if order[index] ~= name then return false end
	end
	return true
end

function Coordinator.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.MatchService ~= nil, "MatchServiceRequired")
	assert(dependencies.MapLoader ~= nil, "MapLoaderRequired")
	assert(typeof(dependencies.BuildForMatch) == "function", "PerMatchGameplayGraphBuilderRequired")
	assert(dependencies.MatchService.PhaseChanged ~= nil, "MatchPhaseSignalRequired")
	return setmetatable({
		_matchService = dependencies.MatchService,
		_mapLoader = dependencies.MapLoader,
		_buildForMatch = dependencies.BuildForMatch,
		_activeMatchId = nil,
		_activeGraph = nil,
		_phaseConnection = nil,
		_destroyed = false,
	}, Coordinator)
end

function Coordinator:Initialize(matchRecord: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if self._activeGraph ~= nil then return false, nil, "GameplayGraphAlreadyInitialized" end
	if typeof(matchRecord) ~= "table" or not nonEmpty(matchRecord.MatchId)
		or not nonEmpty(matchRecord.MapId) or not nonEmpty(matchRecord.MapVersion)
		or typeof(matchRecord.MapVersionBundle) ~= "table"
		or not positiveInteger(matchRecord.RosterRevision)
		or typeof(matchRecord.RosterUserIds) ~= "table" then
		return false, nil, "InvalidMatchRecordIdentity"
	end

	local snapshotOk, snapshot = pcall(function()
		return self._matchService:GetMatchSnapshot()
	end)
	if not snapshotOk or typeof(snapshot) ~= "table"
		or snapshot.MatchId ~= matchRecord.MatchId
		or snapshot.MapId ~= matchRecord.MapId
		or snapshot.MapVersion ~= matchRecord.MapVersion
		or not mapsEqual(snapshot.MapVersionBundle, matchRecord.MapVersionBundle)
		or snapshot.RosterRevision ~= matchRecord.RosterRevision
		or not positiveInteger(snapshot.PhaseRevision)
		or typeof(snapshot.Assignments) ~= "table" then
		return false, nil, "MatchSnapshotIdentityMismatch"
	end

	local mapOk, mapData = pcall(function()
		return self._mapLoader:GetLoadedMapData(matchRecord.MatchId)
	end)
	if not mapOk or typeof(mapData) ~= "table"
		or mapData.MapId ~= matchRecord.MapId
		or mapData.MapVersion ~= matchRecord.MapVersion
		or not mapsEqual(mapData.VersionBundle, matchRecord.MapVersionBundle) then
		return false, nil, "LoadedMapVersionIdentityMismatch"
	end

	local context = {
		MatchId = matchRecord.MatchId,
		MapId = matchRecord.MapId,
		MapVersion = matchRecord.MapVersion,
		MapVersionBundle = table.clone(matchRecord.MapVersionBundle),
		RosterRevision = matchRecord.RosterRevision,
		Phase = snapshot.Phase,
		PhaseRevision = snapshot.PhaseRevision,
		Pillar = mapData.Pillar,
		SurvivalPillar = mapData.SurvivalPillar,
		ThreatArchetypeId = mapData.ThreatArchetypeId,
		ControllerMode = mapData.ControllerMode,
		RosterUserIds = table.clone(matchRecord.RosterUserIds),
		Assignments = table.clone(snapshot.Assignments),
	}

	local buildOk, graph, buildReason = pcall(self._buildForMatch, context, mapData, matchRecord)
	if not buildOk or typeof(graph) ~= "table" then
		return false, nil, "GameplayGraphConstructionFailed:" .. tostring(if buildOk then buildReason else graph)
	end
	if not validateConstructionOrder(graph.ConstructionOrder)
		or typeof(graph.Services) ~= "table"
		or typeof(graph.GetReadiness) ~= "function"
		or typeof(graph.ApplyMatchPhase) ~= "function"
		or typeof(graph.Destroy) ~= "function" then
		pcall(function() graph:Destroy() end)
		return false, nil, "GameplayGraphContractInvalid"
	end
	for _, name in ipairs(CONSTRUCTION_ORDER) do
		if graph.Services[name] == nil then
			pcall(function() graph:Destroy() end)
			return false, nil, "GameplayServiceMissing:" .. name
		end
	end
	local readyOk, ready, readinessReason = pcall(function()
		return graph:GetReadiness(matchRecord.MatchId, context)
	end)
	if not readyOk or ready ~= true then
		pcall(function() graph:Destroy() end)
		return false, nil, "GameplayGraphNotReady:" .. tostring(if readyOk then readinessReason else ready)
	end

	self._activeMatchId = matchRecord.MatchId
	self._activeGraph = graph
	self._phaseConnection = self._matchService.PhaseChanged:Connect(function(phase, nextSnapshot)
		if self._destroyed or self._activeGraph ~= graph then return end
		if typeof(nextSnapshot) ~= "table" or nextSnapshot.MatchId ~= self._activeMatchId
			or not positiveInteger(nextSnapshot.PhaseRevision) then return end
		local ok, applied, reason = pcall(function()
			return graph:ApplyMatchPhase(phase, nextSnapshot, context)
		end)
		if not ok or applied == false then
			warn("RuinedSeason gameplay phase propagation failed: " .. tostring(if ok then reason else applied))
		end
		if phase == "Closed" then
			self:DestroyMatch(self._activeMatchId, "MatchClosed")
		end
	end)

	return true, {
		MatchId = matchRecord.MatchId,
		MapId = matchRecord.MapId,
		MapVersion = matchRecord.MapVersion,
		RosterRevision = matchRecord.RosterRevision,
		ServiceCount = #CONSTRUCTION_ORDER,
	}, nil
end

function Coordinator:DestroyMatch(matchId: string, reason: string?)
	if self._activeGraph == nil then return true, nil end
	if matchId ~= self._activeMatchId then return false, "MatchIdentityMismatch" end
	local graph = self._activeGraph
	self._activeGraph = nil
	self._activeMatchId = nil
	if self._phaseConnection ~= nil then
		pcall(function() self._phaseConnection:Disconnect() end)
		self._phaseConnection = nil
	end
	local ok, result, destroyReason = pcall(function()
		return graph:Destroy(reason or "MatchRuntimeDestroyed")
	end)
	if not ok or result == false then
		return false, tostring(if ok then destroyReason else result)
	end
	return true, nil
end

function Coordinator:Destroy()
	if self._destroyed then return true, nil end
	self._destroyed = true
	if self._activeGraph ~= nil then
		return self:DestroyMatch(self._activeMatchId, "CoordinatorShutdown")
	end
	return true, nil
end

return Coordinator
