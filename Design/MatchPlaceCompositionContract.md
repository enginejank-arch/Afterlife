# Ruined Season — MatchPlace Composition Contract

**Status:** P0 implementation contract; not a runtime implementation or readiness approval.  
**Parent source stack:** Afterlife PR #46 → #40 → #37 → #36.  
**Canonical launch gate:** [obsidian-afterlife#105](https://github.com/enginejank-arch/obsidian-afterlife/issues/105).  
**Execution work package:** [Afterlife#47](https://github.com/enginejank-arch/Afterlife/issues/47).

## 1. Non-negotiable startup invariants

1. MatchPlace runs only in the configured MatchPlace and only in a reserved server.
2. Validate configuration, reserved-server identity, one-match-per-server lock and structural module presence before constructing the runtime.
3. Production map readiness is independent of module presence. Every selected map must pass the production MapCatalog and MapManifestCompiler gates.
4. Open and validate durable stores before accepting roster completion.
5. Every admitted participant must have a confirmed durable transfer record and an owned profile session before MatchRuntimeService can initialize the match.
6. Exactly one Threat Controller and 1–11 Survivors are admitted. Group identity is preserved independently of role eligibility.
7. Any missing configuration, adapter, policy or store must fail closed. No guessed defaults or empty placeholder modules.
8. Startup failure unwinds only services successfully constructed, in reverse dependency order, and reports incomplete cleanup.
9. ShutdownCoordinator remains the sole BindToClose owner and applies one global deadline.

## 2. Composition ownership

The composition root is the only owner of construction, dependency injection, start order and teardown. Individual services retain their existing domain ownership:

| Domain | Owning service | Required inputs / boundary |
|---|---|---|
| Transfer admission | MatchBackend + MatchArrivalService | Durable MatchRecord, reserved server identity, exact MapId and roster |
| Profile lease | PlayerDataService + PlayerProfileSessionService | Lease fencing, serialized profile writes, owned session |
| Map | MapCatalog + MapManifestCompiler + MapLoader | Approved immutable version bundle, production template and compiled manifest |
| Role assignment | RoleService | Final admitted roster, MapId/Threat archetype, atomic role-history store |
| Participant state | SurvivorStateService | Exact final roster/role partition; per-UserId state/revisions |
| Combat | CombatService | Server EffectCatalog, source authorization, approved tuning, SurvivorStateService |
| Threat intent | ThreatService | ThreatAbilityCatalog, exact match/map/phase/role context, effect-owner adapters |
| Objectives/escape | ObjectiveService + EscapeCoordinator | Compiled objective DAG, trusted interaction route, durable per-user escape repository |
| Resources/crafting/shelter | InventoryService, ResourceService, CraftingService, ShelterService | Approved item/resource/recipe/buildable catalogs and world/placement adapters |
| Trusted world actions | TrustedInteractionAdapter | Compiled interaction definitions, target registry, distance/LOS, role/phase policy |
| Match phases/outcome | MatchService | Canonical participant snapshots, DisconnectPolicy, approved SurvivorVictoryPolicy |
| Results/rewards | MatchResultsStoreProvider + MatchResultsRepository + MatchResultsService + RewardService | Explicit store/key/schema/claim settings, ResultBuilder/Validator, approved reward definitions and profile grant adapter |
| Return/requeue | ReturnTransferBackend + ReturnArrivalService + ReturnToHubCoordinator | Allowlisted place IDs, PartyContinuityPolicy, ReturnFailurePolicy and bounded retry |
| Recovery | BoundedRetryScheduler adapters + ShutdownCoordinator | Explicit versioned retry policy and one global shutdown budget |

The table is an ownership map, not proof that the listed modules are currently constructed or integrated.

## 3. Required construction sequence

The implementation must encode an explicit dependency order and record each successfully constructed service for rollback.

1. Validate MultiplayerConfig, exact place identity, reserved-server identity and one-match runtime lock.
2. Validate the structural readiness gate. This is necessary but insufficient; separately validate every required configuration schema and adapter contract.
3. Construct the single ShutdownCoordinator and register the owned-runtime drain before creating long-lived services.
4. Construct MatchBackend and MatchArrivalService.
5. Construct PlayerDataService and PlayerProfileSessionService; start profile session observation.
6. Construct and open MatchResultsStoreProvider. Obtain repository dependencies only after provider readiness succeeds.
7. Construct MatchRecordRepository and MatchResultsRepository with the same explicitly approved key/schema/lease contract where required by the canonical persistence design.
8. Construct versioned retry schedulers and policy modules from explicit configuration. Reject absent or invalid configuration.
9. Construct RewardService, ReturnTransferBackend, ReturnArrivalService and ReturnToHubCoordinator.
10. Construct MapLoader and the map/runtime adapters, then RoleService and participant/combat/threat/objective/resource/crafting/shelter/interaction services.
11. Construct MatchService with all required owners and policies. No service may maintain a competing participant-state or outcome authority.
12. Construct MatchRuntimeService with MatchArrivalService, PlayerProfileSessionService, MatchService and RewardService.
13. Start dependent services and event subscriptions in a documented order. Start MatchRuntimeService last.
14. Start MatchArrivalService only after all required consumers are subscribed and stores are ready; otherwise an early arrival can be admitted without an operational match owner.
15. Publish readiness only after all required start calls succeed.

The exact order of store opening, arrival subscription and profile startup must be confirmed against the concrete event/replay semantics in source tests. Do not assume BindableEvent replay.

## 4. Canonical match lifecycle

The target lifecycle is:

`ReservedServer → TransferAdmission → ProfileLease → RosterComplete → MatchInitialization → Preparation → Active → Escalation → FinalObjective → ResultsPending → ResultsCommitted → RewardsPending/Delivered → Returning → Closed`

- MatchRuntimeService is the barrier between durable roster completion, profile ownership and MatchService initialization.
- SurvivorStateService is the sole participant state/revision authority.
- CombatService routes down, revive, elimination and damage through server-owned effect definitions and participant transitions.
- ThreatService validates the controller's ability intent; it must invoke the correct domain effect owner. A catalog entry or telegraph alone is not an applied gameplay effect.
- ObjectiveService owns objective progress. TrustedInteractionAdapter owns client intent validation and routes accepted operations to objective/resource/crafting/shelter owners.
- EscapeCoordinator owns individual escape commits. Extraction readiness never equals an individual escape.
- MatchService owns phase transitions and terminal outcome commitment. It must consume one immutable SurvivorStateService snapshot and the approved versioned victory/disconnect policies; it must not derive victory from a stale team escape flag or mutable duplicate survivor count.
- MatchResultsService owns immutable result finalization and reward-plan persistence. RewardService owns delivery of exact durable GrantIds to the participant's leased profile.
- ReturnToHubCoordinator owns durable return obligations; transport and destination policy remain injected and allowlisted.
- Party continuity is checked against the persisted complete group snapshot; party membership does not disqualify a Threat role.

## 5. Required integration tests

### Composition and admission
- Missing config/store/policy/adapter prevents startup.
- Failure after each construction step unwinds all prior services exactly once and preserves cleanup failures.
- Duplicate bootstrap/runtime lock is rejected.
- Early arrival cannot be lost before MatchRuntimeService subscribes.
- Duplicate/late roster completion cannot initialize a second match.
- Partial roster, duplicate UserId, wrong MapId, wrong place, wrong reserved server and stale transfer revision are rejected.
- Match initialization waits for every exact roster member's owned profile session.

### Gameplay
- One Survivor can complete every required objective in sequence.
- Optional interactions never gate final escape.
- Client-provided damage, resource quantities, world positions, effect magnitudes or role claims are ignored/rejected.
- Threat abilities enforce map/archetype/phase/role/cooldown/resource and idempotent EffectId behavior.
- Combat down/revive/elimination transitions update exactly one canonical participant state.
- Resource, crafting and shelter operations are idempotent, profile-lease-bound and server validated.
- Individual escape is persisted per UserId; extraction readiness alone does not create escape state.

### Terminal lifecycle and recovery
- Outcome evaluation waits for unresolved disconnect/rejoin/infrastructure decisions.
- Exactly one immutable result/reward plan is finalized.
- Duplicate result/reward/return callbacks are idempotent.
- Ambiguous profile writes replay the same GrantId and fingerprint; they never mint a second grant.
- Return attempts use the configured destination policy and preserve full party identity.
- Shutdown drains all registered services under one global deadline and reports unresolved work.

## 6. Configuration still required — never invent

- Actual LobbyPlaceId and MatchPlaceId.
- Results DataStore name, scope, key prefix, schema version and claim lease.
- Role-history store configuration.
- Retry policy version, interval and attempt ceiling for result, reward and return.
- Reward definition version, eligibility, contribution facts, caps and exact grant payloads.
- Disconnect grace policy and server-owned deadline creation.
- Survivor victory threshold approval; the AtLeastOneEscaped implementation remains a candidate until explicitly approved.
- Return failure classification and fallback/requeue behavior.
- Production map versions, asset IDs, numeric gameplay tuning and approved effect definitions.

## 7. Readiness reporting

Maintain separate states for:
- source/module presence;
- dependency construction and service start;
- deterministic automated test execution;
- Luau parse/type/lint/build;
- Roblox Studio place validation;
- live DataStore/TeleportService/MessagingService staging tests;
- multiplayer playtest and device/performance acceptance;
- production configuration and owner release approval.

Passing one layer must never promote another layer implicitly. Until every required layer has evidence, the launch verdict remains **NOT LAUNCH READY**.
