--!strict
-- AFTERLIFE | MatchSnapshotPublisher projection contract test.

local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Publisher = require(Services:WaitForChild("MatchSnapshotPublisher"))

local function expect(condition: boolean, message: string)
	if not condition then error("MatchSnapshotPublisherTest:" .. message) end
end

local publisher = Publisher.new({
	Players = {},
	ReplicatedStorage = {},
	HttpService = {},
	MatchService = {},
	MatchConfigVersion = "match-config.test-v1",
	Clock = function() return 1234 end,
})

local snapshot = {
	MatchId = "match-test",
	MapId = "HollowForest",
	MapVersion = "map-test-v1",
	Phase = "Preparation",
	PhaseRevision = 2,
	PhaseStartedAt = 1200,
	PhaseDeadline = 1275,
	Outcome = nil,
	ActiveSurvivorCount = 3,
	ExtractionReady = false,
	EscapedCount = 0,
	ThreatUserId = 456,
	RosterUserIds = { 123, 456 },
	Assignments = {
		[123] = { UserId = 123, Role = "Survivor", ThreatRole = nil },
		[456] = { UserId = 456, Role = "Threat", ThreatRole = "Warden" },
	},
}

local survivorPlayer = { UserId = 123 } :: any
local threatPlayer = { UserId = 456 } :: any
local survivorEnvelope = publisher:_buildEnvelope(survivorPlayer, snapshot, 9)
expect(survivorEnvelope.ProtocolVersion == "1", "protocol version is explicit")
expect(survivorEnvelope.MatchConfigVersion == "match-config.test-v1", "config version is explicit")
expect(survivorEnvelope.PhaseRevision == 2 and survivorEnvelope.DomainRevision == 9, "revisions are forwarded")
expect(survivorEnvelope.Payload.OwnRole == "Survivor", "recipient receives own role")
expect(survivorEnvelope.Payload.ThreatUserId == nil, "recipient does not receive Threat user identity")
expect(survivorEnvelope.Payload.Assignments == nil, "recipient does not receive the full assignment table")
expect(survivorEnvelope.Payload.RosterUserIds == nil, "recipient does not receive the roster identity list")

local threatEnvelope = publisher:_buildEnvelope(threatPlayer, snapshot, 10)
expect(threatEnvelope.Payload.OwnRole == "Threat", "Threat receives only its own role")
expect(threatEnvelope.Payload.OwnRole ~= survivorEnvelope.Payload.OwnRole, "role projection is recipient-specific")
expect(survivorEnvelope.ServerTimestamp == 1234, "server timestamp is injected")

publisher:Destroy()
print("MatchSnapshotPublisherTest: passed")
