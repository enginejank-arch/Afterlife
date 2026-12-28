--!strict
-- MatchPhaseSnapshotProvider self-only projection contract tests.
local Provider = require(game:GetService("ServerScriptService")
	:WaitForChild("RuinedSeasonServices"):WaitForChild("MatchPhaseSnapshotProvider"))

local snapshot = {
	MatchId = "phase-projection-match",
	MapId = "HollowForest",
	MapVersion = "HOLLOW-FOREST-V1",
	RosterRevision = 7,
	RosterUserIds = { 1001, 2001 },
	Assignments = {
		[1001] = { UserId = 1001, Role = "Threat", ThreatRole = "Monster" },
		[2001] = { UserId = 2001, Role = "Survivor", ThreatRole = nil },
	},
	Phase = "Active",
	PhaseRevision = 3,
	PhaseStartedAt = 900,
	PhaseDeadline = 1620,
	Outcome = nil,
	ActiveSurvivorCount = 1,
	ExtractionReady = false,
	EscapedCount = 0,
	IsPaused = false,
}
local service = { GetMatchSnapshot = function() return snapshot end }
local provider = Provider.new({
	MatchService = service,
	MatchId = snapshot.MatchId,
	MapId = snapshot.MapId,
	MapVersion = snapshot.MapVersion,
	RosterRevision = snapshot.RosterRevision,
	IsPlayer = function(value) return typeof(value) == "table" and typeof(value.UserId) == "number" end,
})
local context = {
	MatchId = snapshot.MatchId,
	MapId = snapshot.MapId,
	MapVersion = snapshot.MapVersion,
	MatchConfigVersion = "match-config.v1",
	Phase = "Active",
	PhaseRevision = 3,
}
local projection = provider:GetSafeSnapshot({ UserId = 1001 }, context)
assert(typeof(projection) == "table", "admitted participant should receive phase projection")
assert(projection.SnapshotType == "MatchPhase" and projection.DomainRevision == 3,
	"phase snapshot must use committed phase revision")
assert(projection.Payload.OwnRole == "Threat", "projection includes invoking player's role only")
assert(projection.Payload.ActiveSurvivorCount == 1 and projection.Payload.EscapedCount == 0,
	"projection includes aggregate public counters")
assert(projection.Payload.Assignments == nil and projection.Payload.RosterUserIds == nil
	and projection.Payload.ThreatUserId == nil and projection.Payload.ThreatRole == nil,
	"projection must not expose the full role roster or controller subtype")
local survivorProjection = provider:GetSafeSnapshot({ UserId = 2001 }, context)
assert(survivorProjection.Payload.OwnRole == "Survivor", "other participant receives only their own role")
local outsider = provider:GetSafeSnapshot({ UserId = 9999 }, context)
assert(outsider == nil, "non-roster player cannot receive match phase projection")
local staleContext = table.clone(context)
staleContext.PhaseRevision = 2
assert(provider:GetSafeSnapshot({ UserId = 1001 }, staleContext) == nil,
	"phase revision mismatch must fail closed")
local changedMap = table.clone(context)
changedMap.MapVersion = "HOLLOW-FOREST-V2"
assert(provider:GetSafeSnapshot({ UserId = 1001 }, changedMap) == nil,
	"map version mismatch must fail closed")
snapshot.Assignments[1001].Role = "UnknownRole"
assert(provider:GetSafeSnapshot({ UserId = 1001 }, context) == nil,
	"unknown authoritative role must fail closed")
assert(provider:Destroy() == true and provider:GetSafeSnapshot({ UserId = 1001 }, context) == nil,
	"Destroy must permanently disable projection")
print("MatchPhaseSnapshotProviderTest: passed")
