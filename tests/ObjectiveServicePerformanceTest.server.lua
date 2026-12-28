--!strict
-- Stress-oriented ObjectiveService test:
-- * unlock a 128-node dependency chain without rescanning the whole graph;
-- * preserve dedupe and per-player interaction caps;
-- * report elapsed Studio time without asserting machine-dependent thresholds.
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("Afterlife"):WaitForChild("Services")
local ObjectiveService = require(Services:WaitForChild("ObjectiveService"))
local Diagnostics = require(Services:WaitForChild("PerformanceDiagnostics"))

local player = Players:GetPlayers()[1]
assert(player ~= nil, "Run this server test with at least one connected test player")

local objectiveCount = 128
local matchId = "agent8-objective-stress"
local template = Instance.new("Model")
local definitions = Instance.new("Folder")
definitions.Name = "ObjectiveDefinitions"
definitions.Parent = template

local function addDefinition(objectiveId: string, dependency: string?, requiredProgress: number)
	local definition = Instance.new("Configuration")
	definition.Name = objectiveId
	definition:SetAttribute("ObjectiveId", objectiveId)
	definition:SetAttribute("Name", objectiveId)
	definition:SetAttribute("Description", "")
	definition:SetAttribute("ObjectiveType", "Primary")
	definition:SetAttribute("RequiredProgress", requiredProgress)
	definition:SetAttribute("RequiredPlayers", 1)
	if dependency ~= nil then
		definition:SetAttribute("Dependencies", dependency)
	end
	definition.Parent = definitions
end

for index = 1, objectiveCount do
	local objectiveId = string.format("Chain%03d", index)
	local dependency = if index > 1 then string.format("Chain%03d", index - 1) else nil
	addDefinition(objectiveId, dependency, 1)
end
addDefinition("LedgerObjective", nil, 1000)
addDefinition("FanoutRoot", nil, 1)
local fanoutCount = 64
for index = 1, fanoutCount do
	addDefinition(
		string.format("Fanout%03d", index),
		"FanoutRoot",
		1
	)
end

local mapLoader = {}
function mapLoader:GetLoadedMap(_requestedMatchId: string)
	return { MatchId = _requestedMatchId }, nil
end
function mapLoader:GetTemplate(_mapId: string)
	return template, nil
end

local roleService = {}
function roleService:IsSurvivor(_player: Player): boolean return true end
function roleService:IsThreat(_player: Player): boolean return true end

local service = ObjectiveService.new({
	Players = Players,
	MapLoader = mapLoader,
	RoleService = roleService,
	Clock = os.time,
})

local diagnosticsWasEnabled = Diagnostics.Enabled
Diagnostics.Reset()
Diagnostics.Enabled = true

local startedAt = os.clock()
local initialized, initializeReason = service:InitializeObjectives("ForgottenValley", matchId)
assert(initialized, "Objective initialization failed: " .. tostring(initializeReason))
local rosterSet, rosterReason = service:SetRoster(matchId, { player.UserId })
assert(rosterSet, "Roster setup failed: " .. tostring(rosterReason))

for index = 1, objectiveCount do
	local objectiveId = string.format("Chain%03d", index)
	local applied, snapshot, reason = service:UpdateProgress(
		player,
		objectiveId,
		1,
		"chain-interaction-" .. tostring(index),
		matchId
	)
	assert(applied, "Dependency chain update failed at " .. objectiveId .. ": " .. tostring(reason))
	assert(snapshot.State == "Completed", "Chain objective did not complete: " .. objectiveId)
end
local chainElapsedMs = (os.clock() - startedAt) * 1000

local firstApplied, _, firstReason = service:UpdateProgress(
	player, "LedgerObjective", 1, "ledger-interaction-1", matchId
)
assert(firstApplied, "First ledger interaction failed: " .. tostring(firstReason))
local duplicateApplied, _, duplicateReason = service:UpdateProgress(
	player, "LedgerObjective", 1, "ledger-interaction-1", matchId
)
assert(not duplicateApplied and duplicateReason == "DuplicateInteraction", "Duplicate interaction must remain idempotently rejected")

for index = 2, 256 do
	local applied, _, reason = service:UpdateProgress(
		player,
		"LedgerObjective",
		1,
		"ledger-interaction-" .. tostring(index),
		matchId
	)
	assert(applied, "Interaction ledger rejected valid entry " .. tostring(index) .. ": " .. tostring(reason))
end
local overflowApplied, _, overflowReason = service:UpdateProgress(
	player, "LedgerObjective", 1, "ledger-interaction-257", matchId
)
assert(not overflowApplied and overflowReason == "InteractionLedgerFull", "Per-player ledger cap must remain enforced")

local rootApplied, rootSnapshot, rootReason = service:UpdateProgress(
	player, "FanoutRoot", 1, "fanout-root-interaction", matchId
)
assert(rootApplied and rootSnapshot.State == "Completed", "Fanout root failed: " .. tostring(rootReason))
for index = 1, fanoutCount do
	local fanoutObjective = service:GetObjectiveSnapshot(matchId, string.format("Fanout%03d", index))
	assert(fanoutObjective ~= nil and fanoutObjective.State == "Available",
		"Direct dependent failed to unlock: " .. tostring(index))
end

local snapshots, snapshotReason = service:GetAllObjectiveSnapshots(matchId)
assert(snapshots ~= nil and #snapshots == objectiveCount + fanoutCount + 2,
	"Unexpected snapshot count: " .. tostring(snapshotReason))
local lastChainObjective = service:GetObjectiveSnapshot(matchId, string.format("Chain%03d", objectiveCount))
assert(lastChainObjective ~= nil and lastChainObjective.State == "Completed", "Final chain objective missing")
local ledgerObjective = service:GetObjectiveSnapshot(matchId, "LedgerObjective")
assert(ledgerObjective ~= nil and ledgerObjective.CurrentProgress == 256, "Ledger progress must not include duplicate/overflow attempts")

local metrics = Diagnostics.GetSnapshot().Metrics
local updateMetric = metrics["ObjectiveService.UpdateProgress"]
assert(updateMetric ~= nil and updateMetric.Count == objectiveCount + 258, "Expected update calls were not measured")
local unlockMetric = metrics["ObjectiveService.UnlockDependents"]
assert(unlockMetric ~= nil and unlockMetric.Count == objectiveCount - 1, "Reverse dependency fanout count mismatch")

service:ClearObjectives(matchId)
service:Destroy()
template:Destroy()
Diagnostics.Reset()
Diagnostics.Enabled = diagnosticsWasEnabled

print(string.format(
	"ObjectiveServicePerformanceTest: %d dependency-chain completions, %d direct fanout unlocks and 256 accepted ledger interactions passed; chain_ms=%.3f",
	objectiveCount,
	fanoutCount,
	chainElapsedMs
))
