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

local numericVersionState = MatchClientState.new()
local numericVersionAccepted = numericVersionState:ApplySnapshot(snapshot({ MapVersion = 2 }))
expect(numericVersionAccepted and numericVersionState:GetView().MapVersion == 2,
	"preserve numeric map version without coercion")

local numericNotificationAccepted = numericVersionState:ApplyNotification({
	ProtocolVersion = "1", EventId = "numeric-event-1", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = 2, MatchConfigVersion = "config-v1",
	PhaseRevision = 2, DomainType = "Objectives", DomainRevision = 1,
	EventType = "ObjectiveChanged", Payload = {},
})
expect(numericNotificationAccepted, "accept numeric MapVersion in notification envelope")

local state = MatchClientState.new()
local accepted, reason = state:ApplySnapshot(snapshot())
expect(accepted and reason == nil, "accept initial snapshot")
expect(state:GetView().Phase == "Active", "publish phase from server")
local objectiveSnapshot = state:GetDomainSnapshot("Match")
expect(objectiveSnapshot ~= nil and objectiveSnapshot.SnapshotType == "MatchPhase", "expose opaque safe snapshot for presentation")
local frozenPayloadState = MatchClientState.new()
local nestedPayload = { Nested = { Value = 7 } }
frozenPayloadState:ApplySnapshot(snapshot({ DomainType = "Frozen", Payload = nestedPayload }))
local frozenSnapshot = frozenPayloadState:GetDomainSnapshot("Frozen")
expect(table.isfrozen(frozenSnapshot.Payload) and table.isfrozen(frozenSnapshot.Payload.Nested),
	"freeze nested client snapshot payloads")
local preFrozenPayload = { Nested = { Value = 9 } }
table.freeze(preFrozenPayload)
local preFrozenState = MatchClientState.new()
preFrozenState:ApplySnapshot(snapshot({ DomainType = "PreFrozen", Payload = preFrozenPayload }))
local preFrozenSnapshot = preFrozenState:GetDomainSnapshot("PreFrozen")
expect(table.isfrozen(preFrozenSnapshot.Payload.Nested),
	"deep-freeze nested tables even when the root payload is already frozen")

local phaseRefreshState = MatchClientState.new()
phaseRefreshState:ApplySnapshot(snapshot())
accepted, reason = phaseRefreshState:ApplySnapshot(snapshot({ Phase = "Results", PhaseRevision = 3 }))
expect(accepted and phaseRefreshState:GetView().Phase == "Results",
	"advance phase when the domain snapshot revision is unchanged")

accepted, reason = state:ApplySnapshot(snapshot({ PhaseRevision = 1 }))
expect(not accepted and reason == "StalePhaseRevision", "reject stale phase")
accepted, reason = state:ApplySnapshot(snapshot())
expect(accepted and reason == nil, "accept idempotent duplicate domain snapshot")
accepted, reason = state:ApplySnapshot(snapshot({
	DomainType = "Inventory", SnapshotType = "SelfInventory", DomainRevision = 0,
}))
expect(accepted and state:GetDomainSnapshot("Inventory").DomainRevision == 0,
	"accept zero as the initial non-negative domain revision")
accepted, reason = state:ApplySnapshot(snapshot({ Payload = "unsafe-shape" }))
expect(not accepted and reason == "InvalidSnapshotEnvelope", "require table snapshot payload")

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
	PhaseRevision = 2, DomainType = "Objectives", DomainRevision = 3,
	EventType = "ObjectiveChanged", Payload = { ObjectiveId = "HF_GEN_01" },
})
expect(accepted, "accept fresh notification")
expect(state:GetView().LastNotification.EventType == "ObjectiveChanged", "retain safe notification type")
expect(table.isfrozen(state:GetView().LastNotification.Payload),
	"freeze client notification payloads")
accepted, reason = state:ApplySnapshot(snapshot({
	SnapshotType = "ObjectiveSummary", DomainType = "Objectives", DomainRevision = 3,
	Payload = { Completed = 1, Required = 4 },
}))
expect(accepted and state:GetDomainSnapshot("Objectives").DomainRevision == 3,
	"accept snapshot at notification revision when previous snapshot is older")
accepted, reason = state:ApplyNotification({
	ProtocolVersion = "1", EventId = "event-1", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = "map-v1", MatchConfigVersion = "config-v1",
	PhaseRevision = 2, DomainType = "Objectives", DomainRevision = 3,
	EventType = "ObjectiveChanged", Payload = { ObjectiveId = "HF_GEN_01" },
})
expect(not accepted and reason == "DuplicateEvent", "deduplicate event")

accepted, reason = state:ApplyNotification({
	ProtocolVersion = "1", EventId = "event-old", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = "map-v1", MatchConfigVersion = "config-v1",
	PhaseRevision = 2, DomainType = "Objectives", DomainRevision = 2,
	EventType = "ObjectiveChanged", Payload = {},
})
expect(not accepted and reason == "StaleDomainRevision", "reject stale domain revision")

accepted, reason = state:ApplyNotification({
	ProtocolVersion = "1", EventId = "event-phase-old", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = "map-v1", MatchConfigVersion = "config-v1",
	PhaseRevision = 1, DomainType = "Match", DomainRevision = 2,
	EventType = "PhaseChanged", Payload = {},
})
expect(not accepted and reason == "StalePhaseRevision", "reject stale notification phase")

accepted, reason = state:ApplyNotification({
	ProtocolVersion = "1", EventId = "event-map-drift", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = "map-v2", MatchConfigVersion = "config-v1",
	PhaseRevision = 2, DomainType = "Objectives", DomainRevision = 4,
	EventType = "ObjectiveChanged", Payload = {},
})
expect(not accepted and reason == "NotificationIdentityMismatch", "reject notification map version drift")

accepted, reason = state:ApplyNotification({
	ProtocolVersion = "1", EventId = "event-future-phase", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = "map-v1", MatchConfigVersion = "config-v1",
	PhaseRevision = 3, DomainType = "Objectives", DomainRevision = 4,
	EventType = "ObjectiveChanged", Payload = {},
})
expect(not accepted and reason == "FuturePhaseRevision", "reject notification from a phase not yet snapshotted")

accepted, reason = state:ApplyNotification({
	ProtocolVersion = "1", EventId = "event-no-payload", MatchId = "match-1",
	MapId = "HollowForest", MapVersion = "map-v1", MatchConfigVersion = "config-v1",
	PhaseRevision = 2, DomainType = "Objectives", DomainRevision = 4,
	EventType = "ObjectiveChanged",
})
expect(not accepted and reason == "InvalidNotificationEnvelope", "require notification payload table")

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
