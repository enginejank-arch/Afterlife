--!strict
-- RUIN SEASON | MatchClientState contract tests.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MatchClientState = require(ReplicatedStorage:WaitForChild("MatchClientState"))

local function expect(condition: boolean, message: string)
	if not condition then error("MatchClientStateTest:" .. message) end
end

local function snapshot(overrides: any?)
	local value = {
		ProtocolVersion = "1",
		SnapshotType = "MatchPhase",
		MatchId = "match-1",
		MapId = "HollowForest",
		MapVersion = "map-v1",
		MatchConfigVersion = "config-v1",
		Phase = "Active",
		PhaseRevision = 2,
		DomainType = "Match",
		DomainRevision = 2,
		ServerTimestamp = 100,
		Payload = {},
	}
	for key, item in pairs(overrides or {}) do value[key] = item end
	return value
end

local state = MatchClientState.new()
local accepted, reason = state:ApplySnapshot(snapshot())
expect(accepted and reason == nil, "accept initial snapshot")
expect(state:GetView().Phase == "Active", "publish phase from server")

accepted, reason = state:ApplySnapshot(snapshot({ PhaseRevision = 1 }))
expect(not accepted and reason == "StalePhaseRevision", "reject stale phase")

accepted, reason = state:ApplySnapshot(snapshot({ MapVersion = "map-v2", PhaseRevision = 3 }))
expect(not accepted and reason == "MapIdentityMismatch", "reject map identity drift")

accepted, reason = state:ApplySnapshot(snapshot({ Phase = "Results", PhaseRevision = 2 }))
expect(not accepted and reason == "PhaseRevisionConflict", "reject conflicting phase at same revision")

accepted, reason = state:ApplySnapshot(snapshot({ MatchId = "match-2", PhaseRevision = 3 }))
expect(not accepted and reason == "MatchIdentityMismatch", "reject cross-match snapshot")

accepted, reason = state:ApplySnapshot(snapshot({ ProtocolVersion = "2", PhaseRevision = 3 }))
expect(not accepted and reason == "ProtocolOrConfigMismatch", "reject protocol version drift")

accepted, reason = state:ApplyNotification({
	ProtocolVersion = "1", EventId = "event-1", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = "map-v1", MatchConfigVersion = "config-v1",
	Phase = "Active", PhaseRevision = 2, DomainType = "Objectives", DomainRevision = 3,
	ServerTimestamp = 101,
})
expect(accepted, "accept fresh notification")
accepted, reason = state:ApplyNotification({
	ProtocolVersion = "1", EventId = "event-1", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = "map-v1", MatchConfigVersion = "config-v1",
	Phase = "Active", PhaseRevision = 2, DomainType = "Objectives", DomainRevision = 3,
	ServerTimestamp = 101,
})
expect(not accepted and reason == "DuplicateEvent", "deduplicate event")

accepted, reason = state:ApplyNotification({
	ProtocolVersion = "1", EventId = "event-old", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = "map-v1", MatchConfigVersion = "config-v1",
	Phase = "Active", PhaseRevision = 2, DomainType = "Objectives", DomainRevision = 2,
	ServerTimestamp = 102,
})
expect(not accepted and reason == "StaleDomainRevision", "reject stale domain revision")

accepted, reason = state:ApplyNotification({
	ProtocolVersion = "1", EventId = "event-phase-old", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = "map-v1", MatchConfigVersion = "config-v1",
	Phase = "Preparation", PhaseRevision = 1, DomainType = "Match", DomainRevision = 2,
	ServerTimestamp = 103,
})
expect(not accepted and reason == "StalePhaseRevision", "reject stale notification phase")

accepted, reason = state:ApplyNotification({
	ProtocolVersion = "1", EventId = "event-config-drift", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = "map-v1", MatchConfigVersion = "config-v2",
	Phase = "Active", PhaseRevision = 2, DomainType = "Objectives", DomainRevision = 4,
	ServerTimestamp = 104,
})
expect(not accepted and reason == "NotificationIdentityMismatch", "reject notification config drift")

accepted, reason = state:ApplyResponse({
	ProtocolVersion = "1", RequestId = "request-1", Status = "Succeeded",
	OperationId = "operation-1",
})
expect(accepted, "accept known response status")
accepted, reason = state:ApplyResponse({
	ProtocolVersion = "1", RequestId = "request-2", Status = "Invented",
})
expect(not accepted and reason == "InvalidResponseEnvelope", "reject unknown response status")

print("MatchClientStateTest: passed")
