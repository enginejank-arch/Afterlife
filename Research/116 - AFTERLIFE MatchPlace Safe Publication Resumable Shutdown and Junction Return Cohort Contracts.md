# 116 — AFTERLIFE MatchPlace Safe Publication, Resumable Shutdown and Junction Return Cohort Contracts

Date: 2026-12-28
Owner: Agent 1 — Runtime Integration
Status: Implemented source contracts with remaining production approval gates.
Scope: MatchPlace per-match service/publication lifecycle, domain event publication, cleanup recovery, durable party-group propagation and return-to-Junction arrival composition.

## Executive findings

This research cross-references the current PR #69 integration branch with the latest owner source contracts from PR #62 (client transport/projections), PR #66 (authoritative MatchService and outcome/recovery), PR #70 (map interaction marker resolution), and the current Roblox Creator Hub references.

Verified implementation changes on PR #69:
- A per-match publication lifecycle coordinator composes the Match, SurvivorState, Combat, Objectives and Inventory safe domains only after GameplayRuntimeFactory has created the exact InventoryService for the admitted MatchId.
- Initial safe snapshot publication is a prerequisite of MatchService:StartMatch. Phase changes are published only after MatchService completes SurvivorState → Combat → Threat phase reconciliation and commits the phase revision.
- Participant mutation projections are driven by committed SurvivorStateService.StateChanged and CombatService.ParticipantChanged signals; each event resolves to one admitted participant's filtered self-projection.
- Threat users receive an explicit non-eligible empty inventory view, because the current gameplay factory does not construct Survivor Inventory for Threat. No other player's inventory is queried.
- Domain registrations are reversible by exact provider identity, and the publication coordinator disconnects bridge/provider listeners before GameplayRuntimeService tears down dependencies.
- OwnedServiceCleanup is a resumable, fail-fast dependency teardown owner. It retains the failed service and every dependent service, resumes from the first failed owner on retry, forwards the remaining shutdown budget, and does not clear the runtime lock until all teardown steps succeed.
- WaitingRoomBootstrap now uses the same cleanup primitive against its owned service list; it only removes confirmed-destroyed entries.
- MatchBackend:GetMatchRecord now returns a deep-cloned durable PartyGroups snapshot so MatchResultSnapshotBuilder can preserve source party/solo identity without reading live PartyService state after transfer.
- ReturnArrivalServiceFactory now composes the existing arrival service with the versioned destination adapter and per-player bounded retry adapter. It requires actual source/destination PlaceIds, GameId/JobId, result repository, idempotent continuity owner and bounded retry scheduler.

## Authoritative domain publication contract

Per admitted match:
1. MatchRuntimeService completes MatchService.InitializeMatch.
2. GameplayRuntimeService invokes the injected GameplayRuntimeFactory and starts the remaining per-match domain graph.
3. MatchRuntimeService calls the injected PrepareGameplay callback with the exact durable match record, actual MatchService instance and GameplayRuntimeService instance.
4. MatchClientPublicationCoordinator validates exact MatchId/MapId/MapVersion/RosterRevision/RosterUserIds against MatchService:GetMatchSnapshot.
5. It obtains the owned InventoryService using GameplayRuntimeService:GetService(matchId, "InventoryService").
6. It registers the Match, SurvivorState, Combat, Objectives and Inventory providers once.
7. It creates the publication bridge and subscribes to match phase, profile-loaded, committed participant, combat, objective and inventory event streams.
8. It publishes a full safe projection to every admitted online roster member.
9. Only after the initial publication succeeds may MatchService:StartMatch advance beyond Lobby.

A failed initial projection returns GameplayPublicationPending and a cleanup function. The match-start bounded retry reuses the same session and does not create duplicate provider registrations or subscriptions. A cleanup callback is retained even when setup returns a failure after partial construction.

## Domain event ordering

- MatchService remains the phase owner.
- Its current phase path reconciles SurvivorStateService, CombatService and ThreatService before the phase is published.
- Match-phase and all domain providers use the committed PhaseRevision.
- SurvivorStateService.StateChanged is consumed as an affected-participant signal. A nil user ID match-wide signal is not misinterpreted as a specific participant event.
- CombatService.ParticipantChanged fires only after a successful ApplyEffect or CommitRevive mutation; idempotent duplicate replays do not emit a duplicate committed-change event.
- ObjectiveService.ObjectiveChanged increments the filtered objective provider revision before bridge publication because the provider registers before the bridge.
- InventoryService.InventoryChanged remains the source of committed inventory changes.
- Profile load/reconnect causes only that admitted player's full authoritative snapshot to be republished.

The MatchPhase projection contains phase/timing/outcome, aggregate public counters, extraction readiness, pause state and only the invoking player's OwnRole. It does not contain the full Assignments table, RosterUserIds, another player's role, ThreatRole, private state, server objects or teleport credentials.

## Roblox documentation cross-reference

### TeleportService and transfer correlation
- [TeleportService API](https://create.roblox.com/docs/reference/engine/classes/TeleportService): TeleportAsync is server-only. TeleportInitFailed provides the failed player, result, target place and retry TeleportOptions. A group failure may surface per player.
- [Teleport between places](https://create.roblox.com/docs/projects/teleport): initial TeleportAsync calls should be protected; a call returning normally does not prove final arrival, because a late failure can trigger TeleportInitFailed.
- [TeleportOptions API](https://create.roblox.com/docs/reference/engine/classes/TeleportOptions): TeleportData should carry plain values, not Instance references, functions or connections. It is input for transport context, not a replacement for durable server-side verification.
- [TeleportService security note](https://create.roblox.com/docs/reference/engine/classes/TeleportService): client GetLocalPlayerTeleportData is spoofable; secure values must be validated by a server-side service such as DataStoreService.

Integration consequence: MatchBackend correlates a late TeleportInitFailed against the actual retry options and durable per-player current attempt ID. Unknown transport state remains LaunchUnknown; only positively correlated failed players may be retried individually. A successful teleport API response is not treated as a durable arrival record.

### DataStore persistence and retry ordering
- [DataStore best practices](https://create.roblox.com/docs/cloud-services/data-stores/best-practices): use UpdateAsync when a mutation depends on the current value or multiple servers may write the same key; use protected calls; apply bounded exponential backoff with jitter; process retries in key order; recognize uncertain writes that may have committed.
- [DataStore API](https://create.roblox.com/docs/cloud-services/data-stores): UpdateAsync's transform is non-yielding and may be called more than once by the platform. Transforms must remain deterministic and non-yielding.

Integration consequence: retry scheduler policy values stay injected, UpdateAsync transforms do not yield, one-key mutation sequences stay serialized and ambiguous writes remain pending until reconciled. No guessed claim lease, attempt budget, store name, scope or key prefix is added.

### Client/server boundary and remotes
- [Securing the client-server boundary](https://create.roblox.com/docs/scripting/security/client-server-boundary): validate every client-supplied value on the server and verify context/permission for state-changing actions.
- [Remote events and callbacks](https://create.roblox.com/docs/scripting/events/remote): RemoteEvents are asynchronous one-way messages; the Player argument is server-provided for client-originated events. Server code must validate types, value ranges, permissions and NaN/infinite values. Queued event delivery is finite and recipient disconnect can lose messages.
- [Security and cheat mitigation tactics](https://create.roblox.com/docs/scripting/security/security-tactics): the server is the source of truth for simulation, progression and critical decisions; client data and client-triggered interactions are untrusted.

Integration consequence: snapshots are filtered safe projections; client state is never accepted as authoritative. OD-071 request mutations remain handler-disabled until exact schemas, rate limits and idempotency retention are approved.

### Shutdown
- [DataModel:BindToClose](https://create.roblox.com/docs/reference/engine/classes/DataModel): Roblox waits up to 30 seconds for bound shutdown callbacks and invokes multiple BindToClose functions in parallel.

Integration consequence: the existing ShutdownCoordinator's budget is finite and shared. Cleanup must be bounded, ordered, idempotent and resumable; dependent services cannot be destroyed after an owner fails to confirm its own teardown.

## Junction return: what is solved and what is not

The latest source exposes:
- MatchResultsRepository's durable per-player ReturnLedger and atomic RecordReturnArrival.
- ReturnToHubCoordinator's bounded per-participant launch/reconciliation.
- ReturnTransferBackendAdapter, ReturnDestinationPolicyAdapter and ReturnArrivalRetryAdapter.
- ReturnArrivalService's source-game/place verification, result/return/attempt identity checks, policy version checks, idempotent continuity hook and durable arrival ledger commit.
- ReturnArrivalServiceFactory, which enforces all constructor inputs and adapter wiring.

The return factory is not the continuity policy. It does not implement a party reunion protocol.

The immutable Result now carries PartyGroups, and MatchBackend:GetMatchRecord now supplies a cloned durable PartyGroups snapshot. However, the current LobbyService/PartyService are process-local and no idempotent API reconstructs a party across destination server jobs. Return teleports target a PlaceId rather than an approved cohort-specific reserved destination. A returning premade group may therefore be split across different Junction jobs; the source lobby can also have been closed.

Required owner decisions before activation:
1. Whether a premade return cohort must reunite or may return independently.
2. How the destination server for the exact cohort is selected and shared, including a reserved-server handoff if required.
3. The durable restoration claim identity, lease, idempotency and generation fencing.
4. Partial arrivals, timeout and reconnect behavior for party members who arrive in different jobs.
5. Fallback behavior when the source lobby no longer exists.
6. Whether restoration should preserve exact PartyId/Generation or create a new continuity generation.

Do not mark a ReturnLedger entry Completed until an approved idempotent continuity operation has succeeded. Do not treat creating a solo lobby as equivalent to restoring a premade party.

## Verification truth

- GitHub workflow #336 on PR #69: all three Rojo projects built; 186 Luau files compiled; 78 unique registered paths validated.
- ReturnArrivalServiceFactory and its newly registered test were added after that workflow. A new workflow must validate the current branch head before treating those additions as compiled.
- The registered tests are authored and compiled by CI, but no TestEZ execution is claimed.
- No Roblox Studio execution, reserved-server transfer test, DataStore live test, MessagingService test, multi-client test, publish or production deployment is claimed.

## Remaining blockers

P0:
- Complete MatchPlace dependency graph is not constructed in MatchPlaceBootstrap; the startup coordinator must remain fail-closed.
- Phase B durable match record identity (MapVersion, MapVersionBundle, RosterRevision, exact per-player transfer attempt identity) and migration remain pending canonical approval.
- MatchResultsStore configuration, RewardPolicy and retry lease configuration remain unapproved.
- Return PlaceIds are sentinel zero in current config.
- Junction idempotent party continuity/cohort destination contract remains unresolved.
- The matchmaking durable dispatch outbox still has no cross-lobby dispatch consumer and queue admission remains disabled.
- All five production maps and Gameplay/Threat numeric profiles remain DesignOnly/not RuntimeReady.
- Agent 2/3/4 source interfaces are selectively integrated; owner reviews and current-head verification remain required.

Next highest priority: compose the ReturnArrival factory only behind a required approved bindings provider, close the return cohort design decision, then resume full MatchPlace constructor graph work from owner contracts.
