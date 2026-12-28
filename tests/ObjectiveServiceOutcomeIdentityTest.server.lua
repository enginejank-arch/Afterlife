--!strict
-- ObjectiveService outcome facts are pinned to the exact map/roster supplied by MatchService.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local ObjectiveService = require(Services:WaitForChild("ObjectiveService"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end

local mapId = "HollowForest"
local matchId = "objective-outcome-identity-test"
local template = Instance.new("Folder")
template.Name = "ObjectiveTemplate"

local definitions = Instance.new("Folder")
definitions.Name = "ObjectiveDefinitions"
definitions.Parent = template

local primary = Instance.new("Folder")
primary.Name = "PrimaryObjective"
primary:SetAttribute("ObjectiveId", "HF_PRIMARY_TEST")
primary:SetAttribute("Name", "Primary Objective")
primary:SetAttribute("Description", "Test primary objective")
primary:SetAttribute("ObjectiveType", "Primary")
primary:SetAttribute("RequiredProgress", 1)
primary:SetAttribute("RequiredPlayers", 1)
primary:SetAttribute("Dependencies", "")
primary.Parent = definitions

local finalEscape = Instance.new("Folder")
finalEscape.Name = "FinalEscape"
finalEscape:SetAttribute("ObjectiveId", "HF_FINAL_ESCAPE_TEST")
finalEscape:SetAttribute("Name", "Final Escape")
finalEscape:SetAttribute("Description", "Test final escape")
finalEscape:SetAttribute("ObjectiveType", "FinalEscape")
finalEscape:SetAttribute("RequiredProgress", 1)
finalEscape:SetAttribute("RequiredPlayers", 1)
finalEscape:SetAttribute("Dependencies", "HF_PRIMARY_TEST")
finalEscape:SetAttribute("IsFinalEscape", true)
finalEscape.Parent = definitions

local mapLoader = {
	GetLoadedMap = function(_self, requestedMatchId: string)
		return if requestedMatchId == matchId then {} else nil, nil
	end,
	GetTemplate = function(_self, requestedMapId: string)
		return if requestedMapId == mapId then template else nil, nil
	end,
}
local service = ObjectiveService.new({
	Players = {},
	MapLoader = mapLoader,
	RoleService = {},
	Clock = function() return 100 end,
})

local initialized, initializeReason = service:InitializeObjectives(mapId, matchId)
expect(initialized, true, "objective initialization")
expect(initializeReason, nil, "objective initialization reason")

local context = {
	MatchId = matchId,
	MapId = mapId,
	MapVersion = "HF_MAP_TEST_1",
	RosterRevision = 8,
	Phase = "Lobby",
	PhaseRevision = 1,
}
local rosterSet, rosterReason = service:SetRoster(matchId, { 1001, 2001 }, { 2001 }, context)
expect(rosterSet, true, "roster setup")
expect(rosterReason, nil, "roster setup reason")

local snapshot, snapshotReason = service:GetOutcomeSnapshot(matchId)
expect(snapshotReason, nil, "outcome snapshot reason")
expect(snapshot.MatchId, matchId, "snapshot match id")
expect(snapshot.MapId, mapId, "snapshot map id")
expect(snapshot.MapVersion, context.MapVersion, "snapshot map version")
expect(snapshot.RosterRevision, context.RosterRevision, "snapshot roster revision")
expect(snapshot.IsPaused, false, "initial pause state")
expect(snapshot.ExtractionReady, false, "initial extraction readiness")

local staleVersionContext = table.clone(context)
staleVersionContext.MapVersion = "HF_STALE_VERSION"
local staleVersionSet, staleVersionReason = service:SetRoster(
	matchId, { 1001, 2001 }, { 2001 }, staleVersionContext
)
expect(staleVersionSet, false, "changed map version rejected")
expect(staleVersionReason, "ObjectiveRosterIdentityConflict", "changed map version reason")

local staleRosterContext = table.clone(context)
staleRosterContext.RosterRevision = context.RosterRevision + 1
local staleRosterSet, staleRosterReason = service:SetRoster(
	matchId, { 1001, 2001 }, { 2001 }, staleRosterContext
)
expect(staleRosterSet, false, "changed roster revision rejected")
expect(staleRosterReason, "ObjectiveRosterIdentityConflict", "changed roster revision reason")

local stalePhaseContext = table.clone(context)
stalePhaseContext.PhaseRevision = context.PhaseRevision + 1
local stalePhaseSet, stalePhaseReason = service:SetRoster(
	matchId, { 1001, 2001 }, { 2001 }, stalePhaseContext
)
expect(stalePhaseSet, false, "changed phase revision rejected")
expect(stalePhaseReason, "ObjectiveRosterPhaseConflict", "changed phase revision reason")

expect(service:SetMatchPaused(matchId, true), true, "pause objectives")
local pausedSnapshot = service:GetOutcomeSnapshot(matchId)
expect(pausedSnapshot.IsPaused, true, "paused outcome snapshot")
expect(service:SetMatchPaused(matchId, false), true, "resume objectives")
local resumedSnapshot = service:GetOutcomeSnapshot(matchId)
expect(resumedSnapshot.IsPaused, false, "resumed outcome snapshot")

expect(service:ClearObjectives(matchId), true, "objective cleanup")
expect(service:Destroy(), true, "service cleanup")
template:Destroy()
print("ObjectiveServiceOutcomeIdentityTest: pinned map/roster identity and pause projection passed")
