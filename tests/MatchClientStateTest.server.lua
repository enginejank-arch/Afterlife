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
local accepted, reason = state:ApplySnapshot(snapshot({ Payload = { OwnRole = "Survivor" } }))
expect(accepted and reason == nil, "accept initial snapshot")
expect(state:GetView().Phase == "Active", "publish phase from server")
expect(state:GetView().MapVersion == "map-v1", "publish map version in defensive view")
local matchDomain = state:GetDomainSnapshot("Match")
expect(matchDomain ~= nil and matchDomain.Payload.OwnRole == "Survivor", "read server-owned domain payload")
matchDomain.Payload.OwnRole = "Threat"
expect(state:GetDomainSnapshot("Match").Payload.OwnRole == "Survivor", "domain payload reads are defensive copies")
expect(state:GetDomainSnapshot("Missing") == nil, "missing domain returns nil")

accepted, reason = state:ApplySnapshot(snapshot({ PhaseRevision = 1 }))
expect(not accepted and reason == "StalePhaseRevision", "reject stale phase")
accepted, reason = state:ApplySnapshot(snapshot({ Phase = "InventedPhase", PhaseRevision = 3 }))
expect(not accepted and reason == "InvalidSnapshotEnvelope", "reject unknown authoritative phase")

accepted, reason = state:ApplySnapshot(snapshot({ MapVersion = "map-v2", PhaseRevision = 3 }))
expect(not accepted and reason == "MapIdentityMismatch", "reject map identity drift")

accepted, reason = state:ApplySnapshot(snapshot({ Phase = "Results", PhaseRevision = 2 }))
expect(not accepted and reason == "PhaseRevisionConflict", "reject conflicting phase at same revision")

accepted, reason = state:ApplyNotification({
	ProtocolVersion = "1", EventId = "event-1", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = "map-v1", MatchConfigVersion = "config-v1",
	Phase = "Active", PhaseRevision = 2, DomainType = "Objectives", DomainRevision = 3,
	EventType = "ObjectiveChanged", OperationId = "operation-1", Payload = { ObjectiveId = "objective-1", State = "InProgress" },
	ServerTimestamp = 101,
})
expect(accepted, "accept fresh notification")
local lastNotification = state:GetView().LastNotification
expect(lastNotification.EventType == "ObjectiveChanged" and lastNotification.OperationId == "operation-1"
	and lastNotification.Payload.State == "InProgress", "retain approved event type, operation identity and projected payload")
lastNotification.Payload.State = "LocallyMutated"
expect(state:GetView().LastNotification.Payload.State == "InProgress", "notification view must not expose mutable internal state")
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
	EventType = "ObjectiveChanged", Payload = { ObjectiveId = "objective-1", State = "InProgress" },
	ServerTimestamp = 102,
})
expect(not accepted and reason == "StaleDomainRevision", "reject stale domain revision")

accepted, reason = state:ApplyNotification({
	ProtocolVersion = "1", EventId = "event-phase-old", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = "map-v1", MatchConfigVersion = "config-v1",
	Phase = "Preparation", PhaseRevision = 1, DomainType = "Match", DomainRevision = 2,
	EventType = "MatchPhaseChanged", Payload = { Phase = "Preparation" },
	ServerTimestamp = 103,
})
expect(not accepted and reason == "StalePhaseRevision", "reject stale notification phase")

accepted, reason = state:ApplyResponse({
	ProtocolVersion = "1", RequestId = "request-1", Status = "Succeeded",
	OperationId = "operation-1",
})
expect(accepted, "accept known response status")
accepted, reason = state:ApplyResponse({
	ProtocolVersion = "1", RequestId = "request-2", Status = "Invented",
})
expect(not accepted and reason == "InvalidResponseEnvelope", "reject unknown response status")

local emptyInventoryState = MatchClientState.new()
accepted, reason = emptyInventoryState:ApplySnapshot(snapshot({
	DomainType = "Inventory", DomainRevision = 0, Payload = { Items = {}, CurrentWeight = 0, MaxWeight = 20 },
}))
expect(accepted and reason == nil, "accept initial empty inventory at revision zero")
expect(emptyInventoryState:GetDomainSnapshot("Inventory").DomainRevision == 0, "retain zero domain revision")
accepted, reason = emptyInventoryState:ApplySnapshot(snapshot({ DomainType = "Inventory", DomainRevision = -1 }))
expect(not accepted and reason == "InvalidSnapshotEnvelope", "reject negative snapshot domain revision")

accepted, reason = state:ApplyNotification({
	ProtocolVersion = "1", EventId = "event-invalid-phase", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = "map-v1", MatchConfigVersion = "config-v1",
	Phase = "Unknown", PhaseRevision = 3, DomainType = "Match", DomainRevision = 3, EventType = "MatchPhaseChanged", Payload = {}, ServerTimestamp = 104,
})
expect(not accepted and reason == "InvalidNotificationEnvelope", "reject unknown notification phase")

local malformedNotificationState = MatchClientState.new()
accepted, reason = malformedNotificationState:ApplySnapshot(snapshot())
expect(accepted, "initialize malformed notification test state")
accepted, reason = malformedNotificationState:ApplyNotification({
	ProtocolVersion = "1", EventId = "event-no-payload", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = "map-v1", MatchConfigVersion = "config-v1",
	Phase = "Active", PhaseRevision = 2, DomainType = "Objectives", DomainRevision = 1, ServerTimestamp = 107,
})
expect(not accepted and reason == "InvalidNotificationEnvelope", "reject notifications without approved event type and payload")

local partialState = MatchClientState.new()
accepted, reason = partialState:ApplySnapshot(snapshot({ Payload = { OwnRole = "Survivor" } }))
expect(accepted, "accept match identity while other domains are pending")
expect(partialState:GetDomainSnapshot("Inventory") == nil, "keep unpublished domains explicitly absent")
accepted, reason = partialState:ApplySnapshot(snapshot({
	DomainType = "Inventory", DomainRevision = 0, Payload = { Items = {}, CurrentWeight = 0, MaxWeight = 20 },
}))
expect(accepted and partialState:GetDomainSnapshot("Inventory") ~= nil, "accept late independent domain publication")

accepted, reason = state:ApplyNotification({
	ProtocolVersion = "1", EventId = "event-results", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = "map-v1", MatchConfigVersion = "config-v1",
	Phase = "Results", PhaseRevision = 3, DomainType = "Match", DomainRevision = 3, EventType = "MatchPhaseChanged", Payload = { Phase = "Results" }, ServerTimestamp = 105,
})
expect(accepted and state:GetView().Phase == "Results", "apply terminal phase notification for immediate render")

accepted, reason = state:ApplyNotification({
	ProtocolVersion = "1", EventId = "event-backward", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = "map-v1", MatchConfigVersion = "config-v1",
	Phase = "Active", PhaseRevision = 4, DomainType = "Match", DomainRevision = 4, EventType = "MatchPhaseChanged", Payload = { Phase = "Active" }, ServerTimestamp = 106,
})
expect(not accepted and reason == "InvalidPhaseTransition", "reject backward notification phase")
accepted, reason = state:ApplySnapshot(snapshot({ Phase = "Active", PhaseRevision = 4, DomainRevision = 4 }))
expect(not accepted and reason == "InvalidPhaseTransition", "reject backward snapshot phase")

local skippedPhaseState = MatchClientState.new()
accepted, reason = skippedPhaseState:ApplySnapshot(snapshot({ Phase = "Active", PhaseRevision = 2 }))
expect(accepted, "initialize independent phase transition state")
accepted, reason = skippedPhaseState:ApplySnapshot(snapshot({ Phase = "FinalObjective", PhaseRevision = 4 }))
expect(accepted and skippedPhaseState:GetView().Phase == "FinalObjective", "accept forward phase snapshot when skipped phases form a legal server path")

local impossiblePhaseState = MatchClientState.new()
accepted, reason = impossiblePhaseState:ApplySnapshot(snapshot({ Phase = "Active", PhaseRevision = 2 }))
expect(accepted, "initialize impossible transition state")
accepted, reason = impossiblePhaseState:ApplySnapshot(snapshot({ Phase = "Preparation", PhaseRevision = 3 }))
expect(not accepted and reason == "InvalidPhaseTransition", "reject impossible backward transition")

print("MatchClientStateTest: passed")
