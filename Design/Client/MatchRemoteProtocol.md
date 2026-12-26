# AFTERLIFE Match Remote Protocol — Design Draft

**Status:** Design-only. No MatchPlace remotes or client controllers exist.

## Proposed remotes
ReplicatedStorage/AfterlifeRemotes:
- MatchIntent (RemoteEvent, client -> server)
- MatchSnapshot (RemoteEvent, server -> client)
- MatchNotification (RemoteEvent, server -> client)
- MatchStatusRequest (RemoteEvent, client -> server)
- MatchStatusResponse (RemoteEvent, server -> client)

Existing LobbyRequest/LobbyNotification remain compatible until separately approved migration.

## Intent
ProtocolVersion, RequestId, IntentType, MatchId, TargetStableId, bounded intent options. Server derives UserId, role, state, phase, map version, location, range, LOS, costs, progress, damage and success.

Intent routes:
- Interact -> TrustedInteractionAdapter
- Craft -> CraftingService
- Place/repair -> ShelterService
- ThreatAbility -> ThreatService
- AttemptEscape -> EscapeCoordinator
- Ping -> PingService
- ItemUse -> approved UseItemCoordinator

## Response
ProtocolVersion, RequestId, OperationId, Status, ReasonCode, safe snapshot type/revision, RetryHint. Status: Accepted, Succeeded, AlreadyApplied, Rejected, Conflict, Pending, Unavailable.

Pending/Unavailable reuses the same OperationId. Never generate a second request for the same uncertain action.

## Snapshot
MatchId, MapId, MapVersion, Phase, PhaseRevision, DomainType, DomainRevision, safe payload, server timestamp. Reject stale revisions and mismatched match/map versions.

## Forbidden client authority
No remote may set UserId, role, health, damage, inventory, item count, progress delta, objective completion, resource yield, placement transform, escape success, winner, reward, profile or lease state. No hidden positions, reserved server credentials or private operation ledger is replicated.

## Security
Validate schemas, enums, lengths, finite numbers, rate limits, roster, role, phase, map instance, distance/LOS and cooldown on the server. Do not trust ProximityPrompt events or client Instance references. Do not return arbitrary server errors or internal DataStore details.
