--!strict
-- RUIN SEASON | Match phase safe snapshot projection tests.

local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Provider = require(Services:WaitForChild("MatchPhaseSnapshotProvider"))

local function expect(value: any, expected: any, label: string)
	if value ~= expected then error("MatchPhaseSnapshotProviderTest:" .. label) end
end

local snapshot = {
	MatchId = "match-phase-test",
	MapId = "HollowForest",
	MapVersion = "hollow-v1",
	Phase = "Preparation",
	PhaseRevision = 2,
	PhaseStartedAt = 100,
	PhaseDeadline = 175,
	Outcome = nil,
	ActiveSurvivorCount = 1,
	ExtractionReady = false,
	EscapedCount = 0,
	ThreatUserId = 999,
	RosterUserIds = { 123, 999 },
	Assignments = {
		[123] = { UserId = 123, Role = "Survivor", ThreatRole = nil },
		[999] = { UserId = 999, Role = "Threat", ThreatRole = "Warden" },
	},
}
local matchService = { GetMatchSnapshot = function() return snapshot end }
local provider = Provider.new({ MatchService = matchService })
local context = {
	MatchId = snapshot.MatchId,
	MapId = snapshot.MapId,
	MapVersion = snapshot.MapVersion,
	Phase = snapshot.Phase,
	PhaseRevision = snapshot.PhaseRevision,
}

local survivor, survivorReason = provider:GetSafeSnapshot({ UserId = 123 }, context)
expect(survivorReason, nil, "survivor projection accepted")
expect(survivor.SnapshotType, "MatchPhase", "snapshot type")
expect(survivor.DomainRevision, 2, "phase revision used as domain revision")
expect(survivor.Payload.OwnRole, "Survivor", "survivor receives own role")
expect(survivor.Payload.OwnThreatRole, nil, "survivor does not receive threat archetype")
expect(survivor.Payload.ThreatUserId, nil, "survivor does not receive threat identity")
expect(survivor.Payload.Assignments, nil, "recipient does not receive assignment table")
expect(survivor.Payload.RosterUserIds, nil, "recipient does not receive roster")

local threat = provider:GetSafeSnapshot({ UserId = 999 }, context)
expect(threat.Payload.OwnRole, "Threat", "threat receives own role")
expect(threat.Payload.OwnThreatRole, "Warden", "threat receives own archetype")

local staleContext = table.clone(context)
staleContext.PhaseRevision = 1
local stale, staleReason = provider:GetSafeSnapshot({ UserId = 123 }, staleContext)
expect(stale, nil, "stale context rejected")
expect(staleReason, "MatchSnapshotIdentityMismatch", "stale context reason")

local outsider, outsiderReason = provider:GetSafeSnapshot({ UserId = 456 }, context)
expect(outsider, nil, "non-roster user rejected")
expect(outsiderReason, "ParticipantAssignmentUnavailable", "non-roster reason")

provider:Destroy()
print("MatchPhaseSnapshotProviderTest: passed")
