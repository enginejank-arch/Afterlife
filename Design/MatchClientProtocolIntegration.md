# Match Client Protocol Integration Guide

**Owner:** Agent 4 — Survivor Gameplay and Client Experience  
**Contract authority:** Obsidian OD-071, Match Client and Remote Protocol API Contract  
**Status:** Implementation handoff. The modules below are committed in draft PR #62 but are not yet composed by MatchPlaceBootstrap.

## Scope

This guide documents the server-owned seam between the MatchPlace composition root, domain services and the client. It does not define per-domain payload schemas, RequestId limits, reason codes, rate limits or new gameplay behavior.

## Remote provisioning

The server composition root calls `MatchRemoteProvisioner.GetOrCreate(ReplicatedStorage)` once during startup, before admitting players.

The provisioner creates or reuses:

- `ReplicatedStorage/RuinedSeasonRemotes/MatchIntent`
- `ReplicatedStorage/RuinedSeasonRemotes/MatchSnapshot`
- `ReplicatedStorage/RuinedSeasonRemotes/MatchNotification`
- `ReplicatedStorage/RuinedSeasonRemotes/MatchStatusRequest`
- `ReplicatedStorage/RuinedSeasonRemotes/MatchStatusResponse`

Every entry must be a RemoteEvent. Existing name/class collisions fail closed. The provisioner validates all names/classes before creating missing remotes, so a collision cannot leave a partially provisioned set.

The client only discovers remotes under this exact folder. It never creates them.

**Important:** MatchIntent and MatchStatusRequest are currently provisioned but not handled. Do not treat them as active request paths or expose UI actions that depend on them until the owning server handlers and contracts are implemented.

## Snapshot publisher composition

Construct `MatchSnapshotPublisher` with:

- `ProtocolVersion`: configured protocol version from the server composition/configuration.
- `MatchSnapshotRemote`: provisioned MatchSnapshot RemoteEvent.
- `MatchNotificationRemote`: provisioned MatchNotification RemoteEvent.
- `GetPlayerMatchContext(player)`: server-owned context resolver.
- `HttpService`: server HttpService for EventId generation.
- Optional `Clock()`: server timestamp source.

The context resolver must return only authoritative envelope identity fields:

```lua
{
    MatchId = "...",
    MapId = "...",
    MapVersion = "...",
    MatchConfigVersion = "...",
    Phase = "...",
    PhaseRevision = 1,
}
```

It must return nil for players who are not admitted to an active match. It must not use client-supplied identity or phase.

The current open service branches disagree on whether MapVersion is represented as a string or number. The publisher and client preserve either finite numeric or non-empty string identity without coercion. This is a temporary compatibility tolerance, not a final schema decision; service owners must canonicalize the field before production contract freeze.

## Live domain publication handoff

The #62 stack's SurvivorStateService and CombatService do not expose change BindableEvents. The MatchPlace composition can use `SurvivorClientPublicationBridge.new({ Publisher, InventoryService, ObjectiveService, ShelterService?, MatchId?, GetPlayerMatchContext, GetPlayersForMatch, IsPlayer? })`. It subscribes to InventoryChanged and ObjectiveChanged, and exposes `PublishAll(player)` for admission/reconnect plus `PublishParticipant(player, "SurvivorState"|"Combat")` for successful participant-state/effect/revive commits. The composition must call `PublishParticipant` from authoritative mutation call sites and publish both domains after completed phase fan-out. Do not assume a generic Changed signal exists.

InventoryService exposes `InventoryChanged:Fire(player, snapshot, operationId, sourceService)`; subscribe and publish the changed player's Inventory domain. ObjectiveService exposes `ObjectiveChanged:Fire(eventType, matchId, objective)`; after constructing the #62 Objective provider, subscribe and publish the Objectives domain to each admitted Survivor in that MatchId. The provider increments its per-match revision from this event, so construct it before the publisher event subscription.

Call `bridge:PublishAll(player)` after initial MatchPlace admission/reconnect only once the player is fully admitted and the server-derived match context is available. Call `bridge:Destroy()` on runtime cleanup. Pass `ShelterService` and its `MatchId` to the bridge only when the optional Shelter provider is registered; pass `GetShelterRegionIds` to `SurvivorClientSnapshotProviders.new` from the map/runtime region contract. The five remotes being provisioned does not itself deliver the initial snapshot.

## Phase revision synchronization

Agent 4's service stack now exposes `SurvivorStateService:ApplyMatchPhase(matchId, phase, phaseRevision)` and `CombatService:ApplyMatchPhase(matchId, phase, phaseRevision)`. Both enforce contiguous PhaseRevision advancement (`incoming == current + 1`), idempotent same-revision/same-phase replay, and conflict on stale, skipped or same-revision/different-phase input. Survivor participant snapshots advance their PhaseRevision; CombatRevision advances on a committed phase change so stale effect envelopes are rejected. CombatService revalidates reviver and target state at CommitRevive and fails closed during Survivor-first phase fan-out.

After MatchService commits a phase transition, the composition root must forward that exact phase and revision to SurvivorStateService, CombatService and ThreatService. Do not advance one service before the authoritative MatchService transition commits. The initial authoritative Phase and PhaseRevision should also be passed into service initialization. For each transition, update SurvivorStateService before CombatService; the self-only Combat snapshot getter fails closed if its participant state PhaseRevision has not caught up. Publish client snapshots only after SurvivorStateService, CombatService and ThreatService have all accepted the same committed phase/revision.

**Current integration blocker:** the inspected MatchService on the #37 base changes Phase and fires PhaseChanged but does not yet increment/include PhaseRevision. Agent 1 has been notified. The canonical MatchService must initialize PhaseRevision, increment it once per successful transition, include it in its safe snapshot, then fan out the same committed phase/revision to all three services.

CombatService now exposes `GetParticipantCombatSnapshot(matchId, player)`. It validates the invoking player and returns only that player's Health, MaxHealth, active StatusId/RemainingSeconds, ParticipationState, participant revision, CombatRevision and PhaseRevision. It omits UserId, PolicyVersion and internal SourceEffectId. The service owner must still approve the client display mapping for StatusId values.

Combat effects and new revives are accepted only in Active, Escalation or FinalObjective phases. A committed transition to a non-combat phase cancels in-progress revives; stale-phase effect envelopes are rejected. Existing effect/revive request IDs remain idempotent after a phase transition: a committed effect retry returns AlreadyApplied, and a cancelled revive retry returns its original cancelled operation. New requests are rejected outside combat phases. MatchService must call the phase API after its own transition commits.

## Domain provider contract

Each service owner registers its own stable DomainType exactly once:

```lua
publisher:RegisterDomain("Objectives", objectiveSnapshotProvider)
```

A provider implements:

```lua
function Provider:GetSafeSnapshot(player, matchContext)
    return {
        SnapshotType = "OwnerApprovedSnapshotType",
        DomainRevision = self:GetRevisionFor(player, matchContext.MatchId),
        Payload = self:BuildSafePlayerProjection(player, matchContext),
    }
end
```

The payload must be a per-player safe projection. It must omit hidden Survivor positions, private controller information, server-only objective definitions, internal Instances, profile/lease tokens, transfer credentials, and any field not approved by that domain's owner.

The publisher validates the envelope shape and derives all match identity fields from the server context. It recursively copies and freezes payloads, accepts primitive values and a small allowlist of immutable Roblox value types (Vector2/Vector3, CFrame, Color3, UDim/UDim2, NumberRange, Rect, BrickColor and EnumItem), and rejects Instances, functions, unsupported userdata and cyclic tables. The provider still owns projection safety and must never send hidden positions or private fields.

## Implemented self-only domain providers

`SurvivorClientSnapshotProviders.new({ SurvivorStateService, CombatService, IsPlayer? })` creates two service-owned providers:

- `SurvivorState` / `SelfParticipantState`: calls `SurvivorStateService:GetParticipantSnapshot(matchId, player.UserId)` and projects only the invoking player's server-assigned `Role`, `ParticipationState`, `StateRevision` and `PhaseRevision`. DomainRevision is the participant StateRevision. It omits UserId, timestamps, reconnect eligibility and internal reason codes. Role assignment remains RoleService-owned; the client cannot choose or alter it.
- `Combat` / `SelfCombatStatus`: calls `CombatService:GetParticipantCombatSnapshot(matchId, player)` and projects only Health, MaxHealth, active StatusId/RemainingSeconds, ParticipationState, ParticipantStateRevision, CombatRevision and PhaseRevision. DomainRevision is CombatRevision. It omits UserId, PolicyVersion and SourceEffectId.
- Optional `Inventory` / `SelfInventory`: when InventoryService is supplied, calls `InventoryService:GetInventorySnapshot(player)` and projects only ItemId/Quantity per stack plus CurrentWeight, MaxWeight and Revision. DomainRevision is Inventory.Revision. It omits UserId, UniqueId and all Metadata.

Composition registers them explicitly:

```lua
local providers = SurvivorClientSnapshotProviders.new({
    SurvivorStateService = survivorStateService,
    CombatService = combatService,
    InventoryService = inventoryService, -- optional until inventory service is composed
})
publisher:RegisterDomain("SurvivorState", providers.SurvivorState)
publisher:RegisterDomain("Combat", providers.Combat)
if providers.Inventory then
    publisher:RegisterDomain("Inventory", providers.Inventory)
end
```

Both providers fail closed if their service phase revision does not match the server match context. The client displays only these self projections; it does not query roster-wide outcome snapshots. The status IDs remain stable identifiers; a final human-readable status catalog is a separate approved presentation dependency. The current HUD renders a compact inventory summary from the self-only ItemId/Quantity/weight projection; it does not send equip, unequip, use or drop intents.

## Notification projection

Notifications must pass through a provider-owned projection. A provider may implement:

```lua
function Provider:ProjectSafeNotification(player, matchContext, internalEvent)
    return {
        EventType = "OwnerApprovedEventType",
        DomainRevision = self:GetRevisionFor(player, matchContext.MatchId),
        OperationId = self:GetSafeOperationId(internalEvent),
        Payload = self:BuildSafeEventProjection(player, matchContext, internalEvent),
    }
end
```

The publisher generates EventId and supplies ProtocolVersion, MatchId, MapId, MapVersion, MatchConfigVersion and PhaseRevision from server context. The raw event is never copied into the client envelope by the publisher. The client validates the complete pinned match/map identity on every notification; numeric and string MapVersion values remain type-preserving.

## Lifecycle and publication order

1. Validate configuration and the MatchPlace readiness gate.
2. Provision the remote set.
3. Construct the publisher with the authoritative context resolver.
4. Register domain providers only after their owning services are constructed and ready.
5. Subscribe to player/match lifecycle and domain revision events.
6. After a player is admitted and match context is initialized, call `PublishAll(player)`.
7. On an approved domain change, call `PublishDomain(player, domainType)`; send notifications only through `PublishNotification(player, domainType, internalEvent)`.

`PublishAll` is best-effort per domain: one unavailable provider is reported in the aggregate failure string, but does not prevent other safe domain snapshots from being sent. The caller must log/reconcile partial publication and retry missing domains after their providers become ready.
8. On reconnect, publish fresh safe snapshots; do not recreate unresolved RequestId/OperationId identities.
9. Destroy the publisher during the MatchPlace-owned shutdown drain.

The publisher uses per-player `FireClient` delivery. Do not replace this with a broadcast unless every payload is proven identical and safe for every recipient.

## Current domain blockers

Implemented safe projections:
- SurvivorState: invoking player's own Role, ParticipationState, StateRevision and PhaseRevision only. The client uses the role to render a one-time reveal card and to gate Survivor-only panels.
- Objectives: filtered per-match Survivor board. Only unlocked/visible Primary, Secondary, Preparation and FinalEscape tasks (plus previously visible failures) are projected. Locked nodes, Threat objectives, dependencies, contributors, timestamps and EscapeUpdated user identities are omitted. Owner review is pending on PR #59.
- Shelters: optional self-owned structures board. `SurvivorShelterSnapshotProvider` calls a server-owned dense array of stable region IDs from `GetShelterRegionIds(player, matchContext)`, queries `ShelterService:GetStructuresInRegion(regionId)`, filters `OwnerUserId == player.UserId`, and projects only BuildableId, RegionId, Health, MaximumHealth, State and per-structure Revision. StructureId, OwnerUserId, Transform, CreatedAt, DefinitionVersion and Instance are omitted. DomainRevision is per owner and advances only on committed/damaged/repaired events. Agent 3 review of the map region resolver and allowlist is pending on PR #61.
- Combat: invoking player's Health/MaxHealth, allowlisted active StatusId/RemainingSeconds, participant state/revision and CombatRevision. It fails closed while Survivor/Combat phase fan-out is inconsistent. The client additionally renders health/status only when Combat.ParticipantStateRevision matches the self SurvivorState.StateRevision and both phase revisions match the current Match phase.
- Inventory: optional invoking-player ItemId/Quantity and carry-weight/revision projection; UniqueId, UserId and Metadata are omitted. InventoryService initializes Revision at 0; snapshots accept a non-negative integer DomainRevision, so the initial empty inventory is published at revision 0 without changing InventoryService. The client exposes a read-only inventory detail screen; equip/unequip/use/drop remain disabled pending transaction contracts. Mutation notifications remain positive-revision events.

Still gated on owner contracts:
- Objective progress and extraction readiness.
- Resource collection and resource-node feedback.
- Crafting recipes/station availability/results.
- Shelter placement, repair and damage.
- Map hazards and Controller telegraphs.
- Per-player escape state, results and rewards.

DomainRevision is a non-negative integer for snapshots; zero represents the initial state before the first mutation. Notifications represent committed events and therefore require a positive DomainRevision. The client state reducer reconciles a snapshot that arrives at the same domain revision as a previously accepted notification when its stored snapshot is older. A same-revision duplicate snapshot remains idempotent. Notifications require the full pinned match/map identity and the current PhaseRevision; future-phase notifications are rejected. Client-cached snapshot and notification payloads are recursively frozen to prevent local UI code from mutating the presentation cache.

Do not fabricate these payloads to make the HUD appear complete. The five maps also have unresolved resource/catalog/manifest parity issues, so the client must not present guessed item names, quantities, recipes, shelter footprints or objective requirements.

## Verification

The PR adds registered contract tests for remote provisioning, safe snapshot projection, notification projection, client revision fencing and local accessibility preference validation. They have not been executed in Roblox Studio or another Luau test runner. This guide is not evidence of runtime composition or live client data flow.
