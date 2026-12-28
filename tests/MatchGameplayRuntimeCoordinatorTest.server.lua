--!strict
-- RUIN SEASON | Per-match gameplay graph identity, readiness and lifecycle tests.

local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Coordinator = require(Services:WaitForChild("MatchGameplayRuntimeCoordinator"))

local function expect(value: any, expected: any, label: string)
	if value ~= expected then error("MatchGameplayRuntimeCoordinatorTest:" .. label) end
end

local order = {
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
local bundle = {
	MapVersion = "hollow-v1",
	ContentRevision = "content-v1",
	ObjectiveGraphVersion = "objectives-v1",
	ItemCatalogVersion = "items-v1",
	ResourceNodeSetVersion = "resources-v1",
	RecipeCatalogVersion = "recipes-v1",
	ShelterRegionSetVersion = "shelters-v1",
	ThreatAbilityCatalogVersion = "threats-v1",
	AccessibilityProfileVersion = "accessibility-v1",
}
local record = {
	MatchId = "gameplay-coordinator-match",
	MapId = "HollowForest",
	MapVersion = "hollow-v1",
	MapVersionBundle = bundle,
	RosterRevision = 3,
	RosterUserIds = { 1001, 1002 },
}
local snapshot = {
	MatchId = record.MatchId,
	MapId = record.MapId,
	MapVersion = record.MapVersion,
	MapVersionBundle = table.clone(bundle),
	RosterRevision = record.RosterRevision,
	Phase = "Lobby",
	PhaseRevision = 1,
	Assignments = {
		[1001] = { UserId = 1001, Role = "Threat", ThreatRole = "Warden" },
		[1002] = { UserId = 1002, Role = "Survivor" },
	},
}
local mapData = {
	MapId = record.MapId,
	MapVersion = record.MapVersion,
	VersionBundle = table.clone(bundle),
	Pillar = "Monster",
	SurvivalPillar = "MonsterSurvival",
	ThreatArchetypeId = "Warden",
	ControllerMode = "EmbodiedHunter",
}
local phaseChanged = Instance.new("BindableEvent")
local matchService = {
	PhaseChanged = phaseChanged.Event,
	GetMatchSnapshot = function() return snapshot end,
}
local mapLoader = { GetLoadedMapData = function(_, matchId)
	if matchId ~= record.MatchId then return nil end
	return mapData
end }
local builtContext = nil
local appliedPhase = nil
local destroyed = false
local graph = {
	ConstructionOrder = order,
	Services = {},
	GetReadiness = function() return true, nil end,
	ApplyMatchPhase = function(_, phase, nextSnapshot)
		appliedPhase = phase .. ":" .. tostring(nextSnapshot.PhaseRevision)
		return true, nil
	end,
	Destroy = function() destroyed = true; return true, nil end,
}
for _, name in ipairs(order) do graph.Services[name] = {} end
local coordinator = Coordinator.new({
	MatchService = matchService,
	MapLoader = mapLoader,
	BuildForMatch = function(context)
		builtContext = context
		return graph
	end,
})
local initialized, result, initializeReason = coordinator:Initialize(record)
expect(initialized, true, "valid graph initialized")
expect(initializeReason, nil, "no initialization reason")
expect(result.MapVersion, record.MapVersion, "map version preserved")
expect(result.RosterRevision, record.RosterRevision, "roster revision preserved")
expect(builtContext.Pillar, "Monster", "canonical pillar preserved")
expect(builtContext.SurvivalPillar, "MonsterSurvival", "canonical survival pillar preserved")
expect(builtContext.ControllerMode, "EmbodiedHunter", "controller mode preserved")

snapshot = table.clone(snapshot)
snapshot.Phase = "Active"
snapshot.PhaseRevision = 2
phaseChanged:Fire("Active", snapshot)
task.wait(0.05)
expect(appliedPhase, "Active:2", "phase revision forwarded")

local destroyedOk = coordinator:DestroyMatch(record.MatchId, "TestComplete")
expect(destroyedOk, true, "match graph destroyed")
expect(destroyed, true, "graph teardown invoked")
coordinator:Destroy()
phaseChanged:Destroy()

local mismatchSnapshot = table.clone(snapshot)
mismatchSnapshot.MapVersion = "wrong-map-version"
local mismatchEvent = Instance.new("BindableEvent")
local mismatchCoordinator = Coordinator.new({
	MatchService = {
		PhaseChanged = mismatchEvent.Event,
		GetMatchSnapshot = function() return mismatchSnapshot end,
	},
	MapLoader = mapLoader,
	BuildForMatch = function() error("Builder must not run for stale map identity") end,
})
local mismatchOk, _, mismatchReason = mismatchCoordinator:Initialize(record)
expect(mismatchOk, false, "map mismatch rejected")
expect(mismatchReason, "MatchSnapshotIdentityMismatch", "map mismatch reason")
mismatchCoordinator:Destroy()
mismatchEvent:Destroy()

local readinessEvent = Instance.new("BindableEvent")
local unreadyDestroyed = false
local unreadyGraph = {
	ConstructionOrder = order,
	Services = graph.Services,
	GetReadiness = function() return false, "ThreatRuntimeNotReady" end,
	ApplyMatchPhase = function() return true end,
	Destroy = function() unreadyDestroyed = true; return true end,
}
local unreadyCoordinator = Coordinator.new({
	MatchService = {
		PhaseChanged = readinessEvent.Event,
		GetMatchSnapshot = function() return snapshot end,
	},
	MapLoader = mapLoader,
	BuildForMatch = function() return unreadyGraph end,
})
local unreadyOk, _, unreadyReason = unreadyCoordinator:Initialize(record)
expect(unreadyOk, false, "unready graph rejected")
expect(string.find(tostring(unreadyReason), "GameplayGraphNotReady", 1, true) ~= nil, true, "unready graph reason")
expect(unreadyDestroyed, true, "unready graph unwound")
unreadyCoordinator:Destroy()
readinessEvent:Destroy()

print("MatchGameplayRuntimeCoordinatorTest: passed")
