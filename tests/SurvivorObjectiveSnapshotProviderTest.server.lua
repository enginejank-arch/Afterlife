--!strict
-- RUIN SEASON | SurvivorObjectiveSnapshotProvider contract tests.

local Provider = require(game:GetService("ServerScriptService")
	:WaitForChild("RuinedSeasonServices"):WaitForChild("SurvivorObjectiveSnapshotProvider"))

local function expect(condition: boolean, message: string)
	if not condition then error("SurvivorObjectiveSnapshotProviderTest:" .. message) end
end

local survivor = { UserId = 1001 }
local threat = { UserId = 1002 }
local objectiveChanged = Instance.new("BindableEvent")
local objectives = {
	{
		ObjectiveId = "HF_GEN_01",
		MapId = "HollowForest",
		Name = "Restore the Generator",
		Description = "Restore power to the north facility.",
		ObjectiveType = "Primary",
		State = "Available",
		CurrentProgress = 0,
		RequiredProgress = 3,
		RequiredPlayers = 1,
		Dependencies = { "HIDDEN_DEPENDENCY" },
		ContributorUserIds = { 1001, 1002 },
		CreatedAt = 10,
	},
	{
		ObjectiveId = "HF_OPT_01",
		MapId = "HollowForest",
		Name = "Hidden Optional Objective",
		Description = "This must remain hidden.",
		ObjectiveType = "Secondary",
		State = "Locked",
		CurrentProgress = 0,
		RequiredProgress = 1,
		RequiredPlayers = 1,
		Dependencies = {},
	},
	{
		ObjectiveId = "HF_THR_01",
		MapId = "HollowForest",
		Name = "Threat Objective",
		Description = "Threat-only objective.",
		ObjectiveType = "Threat",
		State = "Available",
		CurrentProgress = 0,
		RequiredProgress = 1,
		RequiredPlayers = 1,
		Dependencies = {},
	},
	{
		ObjectiveId = "HF_GEN_00",
		MapId = "HollowForest",
		Name = "Completed Generator",
		Description = "Already restored.",
		ObjectiveType = "Primary",
		State = "Completed",
		CurrentProgress = 2,
		RequiredProgress = 2,
		RequiredPlayers = 1,
		Dependencies = {},
	},
	{
		ObjectiveId = "HF_OPT_02",
		MapId = "HollowForest",
		Name = "Failed Hidden Objective",
		Description = "This also remains hidden.",
		ObjectiveType = "Secondary",
		State = "Failed",
		CurrentProgress = 0,
		RequiredProgress = 1,
		RequiredPlayers = 1,
		Dependencies = {},
	},
}
local objectiveService = {
	ObjectiveChanged = objectiveChanged,
	GetAllObjectiveSnapshots = function(_, matchId)
		expect(matchId == "match-1", "query only the current match")
		return objectives, nil
	end,
}
local roleService = {
	IsSurvivor = function(_, player)
		return player == survivor
	end,
}
local provider = Provider.new({
	ObjectiveService = objectiveService,
	RoleService = roleService,
	IsPlayer = function(player) return player == survivor or player == threat end,
})
local context = {
	MatchId = "match-1",
	MapId = "HollowForest",
	MapVersion = 3,
	MatchConfigVersion = "hollow-v1",
	PhaseRevision = 2,
}

local initial = provider:GetSafeSnapshot(survivor, context)
expect(initial ~= nil and initial.SnapshotType == "SurvivorObjectiveBoard",
	"build the Survivor objective board")
expect(initial.DomainRevision == 0 and initial.Payload.Eligible == true,
	"publish initial board at zero domain revision")
expect(#initial.Payload.Objectives == 2 and initial.Payload.ActiveCount == 1
	and initial.Payload.CompletedCount == 1,
	"include only visible Survivor objectives")
local initialIds = {}
for _, item in ipairs(initial.Payload.Objectives) do initialIds[item.ObjectiveId] = true end
expect(initialIds.HF_GEN_00 == true and initialIds.HF_GEN_01 == true,
	"preserve stable visible objective identities")
for _, item in ipairs(initial.Payload.Objectives) do
	expect(item.Dependencies == nil and item.ContributorUserIds == nil and item.CreatedAt == nil,
		"omit dependency graph, contributor identities and timestamps")
	expect(item.ObjectiveType ~= "Threat" and item.State ~= "Locked",
		"omit Threat-only and locked objectives")
end

objectiveChanged:Fire("ProgressUpdated", "other-match", {
	ObjectiveId = "HF_GEN_01", MapId = "HollowForest",
	ObjectiveType = "Primary", State = "InProgress",
})
local otherMatchContext = {
	MatchId = "other-match", MapId = "HollowForest", MapVersion = 3,
	MatchConfigVersion = "hollow-v1", PhaseRevision = 2,
}
expect(provider:GetSafeSnapshot(survivor, otherMatchContext) == nil,
	"scope a provider instance to its first runtime match")
local unchanged = provider:GetSafeSnapshot(survivor, context)
expect(unchanged ~= nil and unchanged.DomainRevision == 0,
	"ignore objective events from another match")

local progressObjective = {
	ObjectiveId = "HF_GEN_01",
	MapId = "HollowForest",
	ObjectiveType = "Primary",
	State = "InProgress",
}
objectiveChanged:Fire("ProgressUpdated", "match-1", progressObjective)
objectives[1].State = "InProgress"
objectives[1].CurrentProgress = 1
local progressed = provider:GetSafeSnapshot(survivor, context)
local progressedValue = nil
if progressed ~= nil then
	for _, item in ipairs(progressed.Payload.Objectives) do
		if item.ObjectiveId == "HF_GEN_01" then progressedValue = item.CurrentProgress end
	end
end
expect(progressed ~= nil and progressed.DomainRevision == 1 and progressedValue == 1,
	"advance board revision on visible objective progress")

local failedVisible = {
	ObjectiveId = "HF_GEN_01",
	MapId = "HollowForest",
	ObjectiveType = "Primary",
	State = "Failed",
}
objectiveChanged:Fire("Failed", "match-1", failedVisible)
objectives[1].State = "Failed"
local failedBoard = provider:GetSafeSnapshot(survivor, context)
expect(failedBoard ~= nil and failedBoard.DomainRevision == 2
	and failedBoard.Payload.FailedCount == 1,
	"advance board revision and count a previously visible objective failure")
local failedVisibleFound = false
for _, item in ipairs(failedBoard.Payload.Objectives) do
	if item.ObjectiveId == "HF_GEN_01" and item.State == "Failed" then
		failedVisibleFound = true
	end
end
expect(failedVisibleFound, "retain a failed objective only after it was previously visible")

objectiveChanged:Fire("Failed", "match-1", {
	ObjectiveId = "HF_OPT_02",
	MapId = "HollowForest",
	ObjectiveType = "Secondary",
	State = "Failed",
})
local afterHiddenFailure = provider:GetSafeSnapshot(survivor, context)
expect(afterHiddenFailure ~= nil and afterHiddenFailure.DomainRevision == 2,
	"do not advance Survivor board revision for a hidden objective failure")

objectiveChanged:Fire("EscapeUpdated", "match-1", {
	UserId = 1002,
	EscapedCount = 1,
	ActiveSurvivorCount = 2,
})
local afterEscapeEvent = provider:GetSafeSnapshot(survivor, context)
expect(afterEscapeEvent ~= nil and afterEscapeEvent.DomainRevision == 2,
	"do not leak per-player escape identities through the objective board")

local threatBoard = provider:GetSafeSnapshot(threat, context)
expect(threatBoard ~= nil and threatBoard.DomainRevision == 0
	and threatBoard.Payload.Eligible == false and #threatBoard.Payload.Objectives == 0,
	"return no Survivor objectives to the Threat role")

local wrongMapContext = {
	MatchId = "match-1", MapId = "ForgottenValley", MapVersion = 3,
	MatchConfigVersion = "hollow-v1", PhaseRevision = 2,
}
expect(provider:GetSafeSnapshot(survivor, wrongMapContext) == nil,
	"fail closed on objective/map identity mismatch")
local wrongMapVersion = table.clone(context)
wrongMapVersion.MapVersion = "4"
expect(provider:GetSafeSnapshot(survivor, wrongMapVersion) == nil,
	"fail closed on pinned MapVersion mismatch")
local wrongConfigVersion = table.clone(context)
wrongConfigVersion.MatchConfigVersion = "hollow-v2"
expect(provider:GetSafeSnapshot(survivor, wrongConfigVersion) == nil,
	"fail closed on pinned MatchConfigVersion mismatch")
expect(provider:DestroyMatch("match-1"), "clear per-match objective visibility state")
expect(provider:Destroy(), "disconnect objective event listener")
expect(provider:GetSafeSnapshot(survivor, context) == nil,
	"reject snapshots after provider destruction")

objectiveChanged:Destroy()
print("SurvivorObjectiveSnapshotProviderTest: passed")
