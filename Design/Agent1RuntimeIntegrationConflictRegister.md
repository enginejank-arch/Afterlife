# Agent 1 Runtime Integration Conflict Register

Review date: 2026-12-28
Owner: Agent 1 — Forward Implementation & Runtime Integration
Status: Active; several P0 interface decisions remain blocked.

This register records source-verified conflicts discovered while integrating the MatchPlace startup lifecycle, Threat runtime and gameplay domain modules. It does not authorize new owner decisions or external configuration. Obsidian remains the design authority; GitHub source and PR heads remain the executable evidence.

## Active PR and branch evidence

| Workstream | PR | Head branch | Observed responsibility | Integration treatment |
|---|---:|---|---|---|
| MatchPlace lifecycle | #67 | codex/afterlife-policy-results-port-v1 @ `ea807782fce530dc68b07cc237c0fe8fe1e78ea6` (base `406e11ce271793bda55422ce1c29f72e78d1bc4f`) | MatchPlaceStartupCoordinator, GameplayRuntimeService, MatchRuntimeService lifecycle and bootstrap fail-closed gate | Parent integration stack |
| Threat and match behavior | #66 | codex/agent2-threat-runtime-match-completion @ `7a03b22056b104a62892b3af734ba2165dc9e7f0` (base `ca01ed6e5611f99b9d2a692c209f85b6ac41da91`) | ThreatAbilityRuntime, ability profiles/target resolution, ThreatMovementService, Combat/Survivor state providers, MatchService and outcome-related modules | Selected Agent 2 modules imported; owner review required |
| Gameplay catalog and resource compiler | #59 | codex/implementation-objective-interaction-matchplace-v1 @ `cfb664eb2c685921d620883d5d4ffd39efa38eb4` (base `9ff27c841b24874ee5f50b936d010570e80cd161`) | GameplayCatalog, MapResourceDefinitionCompiler, ResourceService schema and gameplay tests | Catalog/compiler and ResourceService imported; owner review required |
| Five-map physical content | #63 | agent3/five-map-production-content @ `4e7cb2925a87e91a6c579ca034251b9e194bd291` (base `4859bfeec80ea7dc915451d33913e00634fceddc`) | Physical map authoring, validation and production assets | No map assets copied or promoted; interface questions posted to owner |
| Agent 1 map readiness hardening | #68 | codex/agent1-five-map-catalog-readiness-20261228 @ `9edcd47bdbf40ea16eca5736ffdde974fa80fb55` (base `cfb664eb2c685921d620883d5d4ffd39efa38eb4`) | Exact canonical five-map set and runtime readiness gate | Separate draft PR stacked on #59 |
| Agent 1 per-match factory integration | #69 | codex/agent1-gameplay-runtime-factory-20261228 @ `418c8ea99af0ffd21c4203af14de29ad17320b8d` (base `ea807782fce530dc68b07cc237c0fe8fe1e78ea6`) | Per-match gameplay graph factory and cross-workstream interface reconciliation | Draft, open, unmerged; child of #67 |

The branches above are separate PR heads. Do not infer that one is an ancestor of another except where the PR base explicitly establishes it. The Agent 1 integration branch is based on PR #67's head and selectively ports files from #66 and #59.

## Conflict register

### C1 — Durable transfer identity does not carry pinned map/roster identity

**Competing source:** PR #67 MatchPlace lifecycle and its parent MatchBackend implementation; the intended runtime factory requires pinned identity.

**Files:**
- `src/server/Services/MatchBackend.lua`
- `src/server/Services/MatchRecordRepository.lua`
- `src/server/Services/MatchArrivalService.lua`
- `src/server/Services/MatchService.lua`
- `src/server/Services/GameplayRuntimeFactory.lua`

**Observed source behavior:**
- MatchBackend's prepared record stores MapId, roster and PartyGroups metadata, plus the Phase A LaunchAttemptId / PlayerTransferAttemptIds map; it still does not durably carry MapVersion, MapVersionBundle or RosterRevision.
- GetMatchRecord returns the Phase A per-player attempt map but not the missing map/roster revision fields.
- TeleportData now contains LobbyId, MatchId and LaunchAttemptId. MatchArrivalService requires LaunchAttemptId and MatchBackend.RecordArrival validates it against the durable per-player map; stale attempts are rejected and duplicate current-attempt arrivals are idempotent.
- MatchService snapshots expose MapVersion after loading but do not expose a durable roster revision or pinned bundle.
- The factory therefore rejects records without MapVersion, MapVersionBundle and positive RosterRevision. It does not reconstruct these from current MapCatalog state.

**Vault authority:**
- OD-001–OD-007 approve transfer ownership/safety principles, but the exact new transfer schema/API tuple remains pending owner approval.
- The current contract preserves the Phase A store/key/schema and prohibits an unapproved migration or second transfer schema.
- Per-player PlayerTransferAttemptId, monotonic arrival facts and LaunchUnknown semantics are design requirements under reconciliation, not authorization to improvise a new schema.

**Downstream consumers:** MatchArrivalService, MatchRuntimeService, MatchService, MapLoader, GameplayRuntimeFactory, all five map version bundles.

**Required owner decision:** Approve the exact durable MatchRecord/transfer tuple and migration/compatibility strategy before adding MapVersion, MapVersionBundle, RosterRevision, TransferId, LaunchAttemptId or PlayerTransferAttemptId fields. Until then, the runtime factory fails closed.

**Implemented Phase A:** MatchRecordRepository is injected into both WaitingRoomBootstrap and MatchPlaceBootstrap; MatchBackend tracks per-player LaunchAttemptId, correlates TeleportInitFailed against TeleportOptions data, retries only confirmed failed players, and validates the current attempt on arrival. A transfer-attempt test suite is registered.

**Remaining Phase B sequence:** approve the exact durable MatchRecord/transfer tuple and migration/compatibility strategy → add MapVersion/MapVersionBundle/RosterRevision without changing Phase A keys/records in place → propagate the pinned tuple through MatchRecord and arrival data → validate again in MatchService/GameplayRuntimeFactory → add stale/duplicate/late arrival tests. The current factory fails closed until this is complete.

### C2 — MapLoader source folders versus active map clone

**Files:**
- `src/server/Services/MapLoader.lua`
- `src/server/Services/MapResourceDefinitionCompiler.lua`
- `src/server/Services/ResourceService.lua`
- `src/server/Services/ThreatMovementService.lua`

**Conflict:** MapLoader intentionally retains ResourceSpawns and ProtectedVolumes from the immutable ServerStorage template while deleting those folders from the active clone. ResourceService clones authored resource nodes from the source ResourceSpawns folder into the active map. MapResourceDefinitionCompiler requires ResourceSpawns to be a descendant of mapContext.Model.

**Reconciliation:** GameplayRuntimeFactory compiles resource definitions against MapLoader:GetTemplate(mapId), then initializes ResourceService against the loaded map context. MapLoader now validates the exact manifest ProtectedVolumes stable IDs and exposes the server-only folder to runtime services.

**Downstream consumers:** resource node compiler/service, ThreatMovementService and map production validators.

**Remaining owner dependency:** Agent 3 must author exact ProtectedVolumes folders and IDs for the required maps and confirm their use on EnvironmentController maps. No prototype map is promoted.

### C3 — Interaction manifest is not produced by the current manifest compiler

**Files:**
- `src/server/Services/MapManifestCompiler.lua`
- `src/server/Services/TrustedInteractionAdapter.lua`
- `src/server/Services/GameplayRuntimeFactory.lua`

**Conflict:** TrustedInteractionAdapter.Initialize requires manifest.Interactions entries with actual Instance references under the active map clone. MapManifestCompiler currently compiles objectives, hazards, resources, shelters, protected volumes, spawn candidates and ThreatAbilities, but does not emit Interactions.

**Reconciliation:** GameplayRuntimeFactory requires an explicit ResolveInteractionManifest binding. The binding must map Agent 3's stable authored interaction marker IDs to actual instances in the active map clone. The factory will not synthesize marker locations or accept client-provided world instances.

**Required owner coordination:** Agent 3 must provide the stable marker/instance crosswalk; Agent 1 must own the runtime adapter and validate the resolved references. Until this is provided, interaction runtime initialization fails closed.

### C4 — Combat revive validator shape mismatch

**Files:**
- `src/server/Services/CombatConfigProvider.lua`
- `src/server/Services/CombatService.lua`
- `src/server/Services/GameplayRuntimeFactory.lua`

**Conflict:** CombatConfigProvider validates and returns ReviveValidator as a function, while CombatService.Initialize requires a validator object exposing Validate.

**Reconciliation:** The factory adapts the returned function into the exact consumer object at the composition boundary. No revive duration, health or tuning values are introduced. Agent 2 should confirm the canonical contract before the adapter is considered final.

### C5 — Outcome coordinator is not yet the MatchService outcome authority

**Files:**
- `src/server/Services/MatchService.lua`
- `src/server/Services/MatchOutcomeCoordinator.lua`
- `src/server/Services/MatchOutcomePolicyProvider.lua`
- `src/server/Services/SurvivorStateService.lua`
- `src/server/Services/SurvivorVictoryPolicy.lua`
- `src/server/Services/DisconnectPolicy.lua`

**Conflict:** MatchOutcomeCoordinator and policy modules are present in Agent 2's branch, but the currently imported MatchService still evaluates outcomes using legacy ActiveSurvivorCount and ObjectiveService snapshots. The coordinator is not yet wired as the canonical outcome path.

**Owner:** Agent 2 owns outcome policy and match completion behavior. Agent 1 will not independently replace lifecycle policy. Agent 2 must define the final MatchService integration and initialization order; Agent 1 will construct and inject it.

### C6 — Runtime factory versus bootstrap composition root

**Files:**
- `src/match/MatchPlaceBootstrap.server.lua`
- `src/server/Services/MatchPlaceStartupCoordinator.lua`
- `src/server/Services/GameplayRuntimeService.lua`
- `src/server/Services/GameplayRuntimeFactory.lua`

**Conflict:** MatchPlaceStartupCoordinator correctly fails closed, but MatchPlaceBootstrap still does not construct the core MatchService, results/reward/return services, MatchSnapshotPublisher or GameplayRuntimeService. GameplayRuntimeFactory now implements the per-match graph boundary but is not yet wired from the bootstrap.

**Required sequence:** construct core services in dependency order with owner-approved bindings → construct GameplayRuntimeFactory using those exact instances → inject Factory:CreateRuntime into GameplayRuntimeService → construct MatchRuntimeService and publisher → subscribe consumers → start MatchRuntimeService → start MatchArrivalService last.

**Blocker:** production reward, return, map and gameplay configuration remains absent or unapproved. Do not fabricate PlaceIds, DataStore policy, gameplay tuning or catalog approval.

### C7 — Five-map launch readiness

**Files:**
- `src/server/Services/MatchPlaceReadinessGate.lua`
- `src/server/Services/MapLoader.lua`
- `src/server/Services/MapCatalog.lua`
- `src/server/Services/MapManifestCompiler.lua`
- `src/server/Services/GameplayCatalog.lua`
- `src/server/Services/ThreatAbilityCatalog.lua`

**Conflict:** module presence and greybox/manifest existence do not make a map production-ready. GameplayCatalog and ThreatAbilityCatalog remain design-only and their numeric tuning is unapproved. MapCatalog version bundles and physical content remain incomplete.

**Reconciliation:** MatchPlaceReadinessGate requires exactly the canonical five MapIds and all five runtime-ready; unexpected prototype maps, missing maps and partial readiness block startup. The factory independently checks the exact durable MapVersionBundle and approved gameplay catalog before constructing services.

## Current integration branch

The branch is PR [#69](https://github.com/enginejank-arch/Afterlife/pull/69), draft/open/unmerged, and contains:
- Agent 2 Threat runtime and config provider modules needed by the per-match factory.
- Agent 2 outcome-related modules, pending canonical MatchService integration by Agent 2.
- Agent 2 ProtectedVolumes MapLoader validation.
- Agent 3-facing GameplayCatalog and MapResourceDefinitionCompiler modules from PR #59.
- ResourceService and tests from the PR #59 schema branch.
- GameplayRuntimeFactory with explicit injected configuration and reverse-order cleanup.
- MatchPlaceReadinessGate requiring the exact five-map catalog, all five maps runtime-ready and all required gameplay modules.
- 63 test suites registered in test.project.json; all mapped test paths exist.

## Verification state

- Authored: yes.
- Registered: 50 test suites.
- Static source review: performed.
- JSON project mapping parse: passed.
- Test execution: not performed; no Luau/TestEZ runner or GitHub Actions workflow was available on the inspected branch.
- Roblox Studio verification: not performed.
- Multiplayer verification: not performed.
- Human playtesting: not performed.

No production-ready map or complete runtime is claimed.


### C8 — Results/return constructors and retry interfaces are not mutually constructible

**Files:**
- `src/server/Services/ReturnDestinationPolicy.lua`
- `src/server/Services/ReturnTransferBackend.lua`
- `src/server/Services/ReturnArrivalService.lua`
- `src/server/Services/ReturnToHubCoordinator.lua`
- `src/server/Services/ReturnRetryScheduler.lua`
- `src/server/Services/MatchService.lua`

**Observed mismatches:**
- ReturnToHubCoordinator.new requires TransferBackend.ReconcileReturnAttempt, but ReturnTransferBackend currently exposes LaunchReturn/GetAttemptStatus/OnTeleportInitFailed/Destroy and has no ReconcileReturnAttempt method.
- ReturnArrivalService.new requires DestinationPolicy.ValidateArrival, while ReturnDestinationPolicy currently exposes ResolveDestination and does not implement ValidateArrival.
- ReturnArrivalService passes a per-player user ID and return-attempt identity to ScheduleRetry; ReturnRetryScheduler.GetCallback exposes the match-scoped (matchId, numeric attempt, callback) signature. The argument types and retry key are incompatible.
- MatchService construction depends on ReturnToHubCoordinator, so this interface mismatch blocks the full MatchService graph even when the individual modules are present.

**Downstream consumers:** MatchService, MatchPlaceStartupCoordinator, return-arrival handling, result completion and shutdown.

**Safest reconciliation:** Agent 1 to reconcile one canonical return attempt record and scheduler interface against the existing durable result/return contracts. Add the missing backend reconciliation method only after defining its durable/ambiguous outcome semantics; implement arrival validation on the approved destination policy boundary; align retry key/attempt types without creating a parallel retry service. Preserve bounded retries and idempotent completion. Agent 2 owns match completion policy; Agent 1 owns composition and adapter wiring.

**Status:** P0 composition blocker. No speculative return policy or PlaceId values have been added.


### C9 — Unsupported OD-070 claim in party-continuity PR #32

**Source:** PR #32, head `510bda2d865aefd7ba7022af30d57ab0e0520a05`, base `874b35b86c0ddb2922689d86fcd0ad2b9dcf469b`.

**Claim:** PR #32 describes its PartyGroups/MemberGeneration/ResultValidator/RequeueCoordinator work as an owner-approved OD-070 contract.

**Design-authority check:** The current canonical Obsidian owner-decision register contains approved decisions through OD-069; a vault search did not locate an approved OD-070 entry. The PR claim is therefore unsupported by the authoritative vault. The owner has already approved OD-065, OD-067 and OD-068; those remain binding.

**Affected files/consumers:** MatchCoordinator, MatchBackend, MatchRecordRepository, ResultValidator, PartyContinuityPolicy, RequeueCoordinator, MatchArrivalService and result/return ledgers.

**Required action:** PR #32 owner must provide the exact approved vault decision path and commit or revise the OD-070 claim. Until that happens, Agent 1 will not import the additional PartyGroups/MemberGeneration schema or treat any new behavior as OD-070-authorized. Existing party continuity work will be reconciled against OD-065/067/068 without discarding useful implementation.

**Coordination:** A clarification comment was posted on PR #32. No owner decision has been fabricated or added to the vault.


### C10 — OD-069 durable queue worker has no dispatch consumer

**Source:** PR #56, head `cdfa90de93f3c36d15178ba38322b97917b91886`, base `7f4d6a68d8c8c4db8f7ef34b9e1a4a3c7f7a0e4d`.

**Imported work:** MatchmakingPolicy.SelectExistingFormingMatch, MatchmakingQueueRepository.OpenFormingReservation/AppendReservationGroups, MatchmakingQueueWorker, MatchmakingQueueMessagingAdapter and their tests. The policy selects existing Forming reservations before new reservations, enforces whole-party fit, reserves the Controller slot for solo-eligible groups, and preserves Survivor-only party groups.

**Blocker:** MatchmakingQueueWorker writes durable dispatch-outbox entries but does not consume them or invoke MatchCoordinator/MatchBackend. The current MatchCoordinator is lobby-scoped and the Phase B composite MatchId/transfer schema is not approved. Starting the worker would commit reservations and lock groups without a production dispatch path.

**Safest treatment:** Keep the worker and its deterministic tests registered, but do not start it from WaitingRoomBootstrap until a single approved dispatch consumer and transfer schema exist. MatchmakingQueueAdmissionService now requires DispatchConsumerReady; WaitingRoomBootstrap explicitly passes false, so Enqueue fails closed with MatchmakingDispatchConsumerUnavailable and does not create source or durable tickets. Cancel remains available for existing tickets. Do not improvise a composite MatchId, second transfer record or cross-lobby teleport contract.

### C11 — ResultValidator still encodes the unsupported OD-070 party-role rule

**Files:** `src/server/Services/ResultValidator.lua`, `src/server/Services/PartyContinuityPolicy.lua`, `src/server/Services/MatchmakingPolicy.lua`.

**Conflict:** ResultValidator contains a comment and invariant allowing a party group to contain the Threat Controller. The canonical vault has OD-067 Survivor-only premade parties and no approved OD-070. PR #32's OD-070 claim is unsupported.

**Agent 1 action:** PartyContinuityPolicy now uses version `RS_PARTY_CONTINUITY_V2` and rejects intact-party requeue unless every member has Role == `Survivor`; solo requeue remains independent. MatchmakingPolicy from PR #56 enforces `SurvivorOnly` for premade groups and `ControllerOrSurvivor` for solo groups.

**Owner:** Agent 2 owns ResultValidator/result semantics. A clarification request was posted on PR #66. Agent 1 has not modified ResultValidator; Agent 2 must align the result invariant with OD-067 before this stack is canonical.


### C12 — Pending disconnect policy can be permanently suppressed

**File:** `src/server/Services/MatchService.lua`; downstream `MatchOutcomeCoordinator.HandleDisconnect` and `SurvivorStateService`.

**Observed behavior:** Latest Agent 2 MatchService sets `match.DisconnectedUserIds[userId] = true` before calling `MatchOutcomeCoordinator.HandleDisconnect`. That coordinator can return `Pending` when outcome policies, canonical snapshot retrieval or participant persistence are unavailable. MatchService then returns false and sets `InfrastructureRecoveryPending`, but a subsequent HandlePlayerRemoving call short-circuits on DisconnectedUserIds. No pending disconnect record or bounded retry is visible in this path.

**Owner:** Agent 2 owns MatchService outcome policy and disconnect lifecycle. Agent 1 posted a review comment on PR #66 asking for the replay path or a corrected commit point/bounded per-player retry. Agent 1 has not modified this code.

**Status:** Open P0 recovery question. Do not claim disconnect recovery complete until a retry/replay path is verified and tested.


### C13 — MatchPlace constructor dependency graph is still not composed

**Current source inspected:** PR #69 branch `codex/agent1-gameplay-runtime-factory-20261228`; current MatchPlace bootstrap and constructor implementations were fetched from GitHub on 2026-12-28.

**Verified bootstrap state:** `MatchPlaceBootstrap.server.lua` declares the gameplay service locals, but the startup block never assigns `matchService`, `matchRuntimeService`, `matchSnapshotPublisher`, `matchResultsService`, `rewardService`, `returnCoordinator`, or `gameplayRuntimeService`. It passes those nil values into `MatchPlaceStartupCoordinator.new`. The coordinator correctly rejects the missing required services. The current code is fail-closed, not constructible.

**Verified MatchService constructor contract:** `MatchService.new` requires:
- Platform/context: `Players`, `Config`, `MapLoader`, `OperationIdFactory`, `Clock`.
- Core services: `RoleService`, `MapHazardService`, `WildfireSpreadService`, `ObjectiveService`, `SurvivorStateService`, `CombatService`, `ThreatService`, `MatchOutcomeCoordinator`.
- Controller/effect/escape adapters: `DisasterEffectCatalog`, `MonsterEffectCatalog`, optional-at-construction controller references with explicit setters, `ObjectiveInteractionAdapter`, `EscapeCoordinator`.
- Durable completion: `RewardService`, `MatchResultsService`, `ReturnToHubCoordinator`, `ResultSnapshotBuilder`.
- Configuration/policies: `SurvivorStateConfigProvider`, `CombatConfigProvider`, `ScheduleDisconnectExpiry`, `ScheduleCleanupRetry`, `ScheduleResultRetry` (and optional `ScheduleDisconnectRecoveryRetry`).

**Verified downstream constructors:**
- `GameplayRuntimeService.new` requires `CreateRuntime`; this must be a closure over the actual `GameplayRuntimeFactory:CreateRuntime`, not a placeholder.
- `MatchRuntimeService.new` requires Players, MatchArrivalService, ProfileSessionService, MatchService, GameplayRuntimeService and a bounded StartRetryScheduler implementing ScheduleStartRetry/GetStatus/CancelMatch.
- `MatchSnapshotPublisher.new` requires Players, ReplicatedStorage, HttpService, MatchService and a non-empty MatchConfigVersion.
- `MatchResultsService.new` requires the durable result repository, BuildCandidate, ValidateCandidate, RewardPolicy.BuildRewardPlan and OperationIdFactory.
- `RewardService.new` requires the same durable results repository, PlayerDataService.ApplyDurableRewardGrant, Players, HttpService, RewardRetryScheduler and an approved positive ClaimLeaseSeconds. Its retry interval must cover the claim lease.
- `ReturnToHubCoordinator.new` requires the results repository, Players, HttpService, deterministic/versioned destination policy, transfer backend with LaunchReturn and ReconcileReturnAttempt, and bounded retry callback.
- `ReturnArrivalService.new` additionally requires actual destination PlaceIds, GameId, JobId, an arrival-validating destination policy, idempotent continuity policy and per-player retry callback.

**Composition consequence:** The graph cannot be honestly constructed from current bootstrap dependencies alone. MatchService's required core graph, config providers, bounded schedulers, result/reward policy and return continuity/configuration need explicit composition bindings. No constructor arguments should be filled with empty tables, no-op callbacks, fabricated IDs, candidate policies or guessed numeric tuning.

**Required implementation order:** instantiate durable result repository and bounded schedulers/policy providers → instantiate return backend and its adapters → instantiate result/reward services → instantiate core MatchService-owned service graph and outcome coordinator with owner-supplied contracts → inject the actual GameplayRuntimeFactory into GameplayRuntimeService → instantiate MatchRuntimeService and MatchSnapshotPublisher → bind profile/result/return events and publication fan-out → start all consumers → start MatchArrivalService last. Bootstrap owns and retries reverse-order cleanup for every constructed object, including partially constructed dependencies.

**Status:** P0 remains open. This source inspection supersedes any implication that merely declaring the locals or constructing the startup coordinator completes composition.

### C14 — Phase B transfer identity proposal for owner approval (not activated)

**Existing Phase A facts:** MatchBackend persists a batch LaunchAttemptId and a PlayerTransferAttemptIds map keyed by stringified UserId. TeleportData carries LobbyId, MatchId and LaunchAttemptId. The current factory additionally requires MapVersion, MapVersionBundle and positive RosterRevision, which the durable MatchRecord does not supply.

**Exact proposed identity tuple to take to the canonical decision register:**
- `MatchId`: immutable match aggregate identity.
- `LobbyId`: source lobby identity already carried by the Phase A transfer context.
- `MapId`: stable canonical map identity.
- `MapVersion`: exact authored map version selected for this match.
- `MapVersionBundle`: complete immutable version bundle used to validate every map dependency.
- `RosterRevision`: positive monotonic revision of the exact admitted roster.
- `RosterUserIds`: canonical sorted roster for that revision.
- `PartyGroups`: source-group boundaries used for whole-party admission and continuity.
- `LaunchAttemptId`: existing batch launch/retry correlation identity; retain its current meaning unless the owner explicitly changes it.
- `PlayerTransferAttemptIds`: required per-player attempt identity map, keyed by stringified UserId, with exact uniqueness/scope and rotation semantics to be approved rather than inferred from the current shared-value implementation.
- `Arrivals`: durable per-player arrival facts bound to the current attempt identity; stale attempts cannot overwrite a newer attempt or a confirmed arrival.

**Required invariants:** the pinned map tuple and roster revision are immutable for a launched match; each arrival must match the durable current attempt for that user and the exact MatchId/MapId/MapVersion/RosterRevision; retries rotate only the intended player's attempt identity and cannot silently re-admit stale arrivals; uncertain TeleportService outcomes remain LaunchUnknown until reconciled.

**Migration boundary:** preserve the current Phase A store name, key builder, schema and existing records. The owner must approve the versioned schema/API change, compatibility behavior for old records, migration/read strategy and whether the per-player IDs are distinct from or aliases of LaunchAttemptId. No production writes or activation of this proposal until the canonical Afterlife decision register explicitly approves it.

**Status:** Proposal only; approval and migration strategy remain external gates. The GameplayRuntimeFactory must continue rejecting records without the complete pinned tuple.

### C15 — Return adapters now exist, but composition and executable semantics remain unverified

**Source files now present on PR #69:**
- `ReturnTransferBackendAdapter.lua` exposes `ReconcileReturnAttempt` by delegating to the existing backend's `GetAttemptStatus`, preserving the same ReturnId/ReturnAttemptId identity.
- `ReturnDestinationPolicyAdapter.lua` bridges deterministic `ResolveDestination` to `ValidateArrival`, verifies policy version, destination PlaceId and result/return/user attempt identity.
- `ReturnArrivalRetryAdapter.lua` adapts `(userId, ReturnAttemptId, callback)` to the shared bounded scheduler using a stable per-player/per-attempt key.

**Correction to C8:** The three shape adapters have been authored; it is no longer accurate to say the methods are wholly absent. However, the bootstrap does not construct or inject them. The adapter test suite is registered but has not been executed. Return destination PlaceIds, continuity policy, scheduler bounds and approved policy version remain required inputs. Delegating reconciliation to GetAttemptStatus is safe only if the backend's status semantics distinguish confirmed completion, confirmed failure and ambiguous/in-flight outcomes without converting uncertainty into a retryable failure. That semantic equivalence still requires source-level test coverage and owner review.

**Status:** Interface adaptation partially implemented; production return path remains blocked pending composition, approved configuration and executed regression tests.


### C16 — MatchPlace safe client publication is composed at the per-match lifecycle boundary

**Source-owned contracts reconciled:**
- PR #62 supplies the provider-registered `MatchSnapshotPublisher`, `SurvivorClientPublicationBridge`, remote provisioner, filtered objective/shelter providers and safe self-only Survivor/Combat/Inventory projections.
- PR #66 supplies the authoritative MatchService phase transition and the core SurvivorState/Combat/Threat domain owners.
- PR #69 owns the composition boundary and per-match GameplayRuntimeFactory services.
- PR #70 supplies the stable interaction marker resolver. It does not yet supply an approved shelter region resolver or complete production markers.

**Implemented in this PR #69 head:**
- `MatchSnapshotPublisherLifecycleAdapter` wraps the pure publisher in the Start/Destroy lifecycle expected by MatchPlaceStartupCoordinator. It also forwards provider registration and reversible exact-instance unregistration.
- `MatchPhaseSnapshotProvider` publishes only public phase fields, aggregate public counters and the invoking player's own role. Its domain revision is the committed MatchService PhaseRevision.
- `MatchClientPublicationCoordinator` constructs the Inventory-bound provider set only after the auxiliary gameplay factory is ready; registers the five domains `Match`, `SurvivorState`, `Combat`, `Objectives` and `Inventory`; constructs the bridge; publishes initial/reconnect snapshots; republishes after authoritative phase fan-out; and performs retryable reverse cleanup.
- `GameplayRuntimeFactory:GetService` and `GameplayRuntimeService:GetService` expose an owned per-match service only after exact MatchId validation.
- `MatchRuntimeService.PrepareGameplay` gates MatchService.StartMatch on successful initial publication. A pending partial setup can return a cleanup callback; MatchRuntimeService preserves and retries that cleanup before it destroys gameplay dependencies.
- `SurvivorStateService.StateChanged` is consumed for committed per-user state mutations. `CombatService.ParticipantChanged` is emitted only after a successful effect or revive commit. The bridge publishes only the affected user's safe domain.
- The Inventory provider emits a non-eligible empty self-projection for a Threat participant, because the factory intentionally creates Inventory only for Survivors. It does not query another participant's inventory.
- Domain provider rollback, initial publication retry reuse, phase publication and cleanup ordering have dedicated registered tests.

**Safe-domain boundary:** No Shelter provider is registered until a verified map-owned region resolver is present. No result/reward projection is enabled. MatchIntent and MatchStatusRequest remotes remain provisioned-only until OD-071 schemas and rate/idempotency contracts are approved. No hidden roles of other participants, internal server objects, transfer credentials, inventory metadata, structure ownership IDs or controller intelligence are included.

**Remaining publication blockers:**
1. The bootstrap still does not construct the complete MatchService/results/reward/return graph or instantiate this coordinator with the exact owner-approved production configuration.
2. Post-start snapshot retry requires a bounded scheduler supplied through `SchedulePublicationRetry`. No unapproved retry budget is invented.
3. Agent 3 must approve a stable region resolver and authored shelter markers before Shelter snapshots can be registered.
4. Publication tests are authored/registered; they have not yet been executed in Roblox Studio/TestEZ.

**Status:** The publication composition module and lifecycle tests are implemented; end-to-end MatchPlace bootstrap activation remains blocked by the separate C13/C14/P0 construction and approval gates.


### C17 — Durable source PartyGroups were omitted from the MatchBackend admitted-record projection

**Observed defect:** The prepared durable lobby match record already stores validated, cloned `PartyGroups` and preserves them through the transfer reservation. However, `MatchBackend:GetMatchRecord()` returned MatchId/LobbyId/MapId/roster/arrival state without returning PartyGroups. The immutable `MatchResultSnapshotBuilder.Build()` explicitly rejects a missing `matchRecord.PartyGroups` with `AuthoritativePartyGroupSnapshotRequired`; reconstructing from the current live PartyService after teleport would not be authoritative.

**Fix committed on PR #69:** `GetMatchRecord()` now includes `PartyGroups = copyPartyGroups(record.PartyGroups)`, preserving the durable party/solo source grouping and deep-copying the nested MemberUserIds arrays. The implementation does not derive group membership from current lobby state.

**Regression coverage:** `MatchBackendTransferAttemptTest.server.lua` now mutates the returned group copy and asserts that the stored durable group and nested member array remain unchanged.

**Verification:** PR #69 workflow run #336 (commit `bae21b108bdc4ad4876609089b2e65045b5ea699`) completed successfully: all three Rojo projects built; 186 Luau files compiled; 78 registered test paths validated. Tests were compiled, not executed in Roblox/TestEZ.

**Status:** The admitted-record PartyGroups omission is fixed. It does not resolve the separate Phase B pinned map/roster tuple decision in C14.

### C18 — Lobby return-arrival service can now be composed, but Junction continuity has no approved restoration contract

**Implemented composition boundary:** `ReturnArrivalServiceFactory.lua` composes the existing `ReturnArrivalService`, `ReturnDestinationPolicyAdapter` and per-player `ReturnArrivalRetryAdapter`. It requires an explicit durable results repository, base deterministic destination policy, idempotent continuity owner, shared bounded scheduler, actual Lobby/Match PlaceIds, GameId and JobId. It validates the adapter contracts, starts the service, and destroys the arrival listener before the adapter. The scheduler/repository/policies remain caller-owned.

**Regression coverage:** `ReturnArrivalServiceFactoryTest.server.lua` verifies exact dependency injection, per-player/per-attempt retry identity, lifecycle ordering, caller-owned scheduler semantics and fail-closed behavior for missing continuity policy, invalid/zero place identity and identical source/destination PlaceIds.

**Current WaitingRoom state:** `WaitingRoomBootstrap.server.lua` still does not construct or start the return-arrival factory. This is intentional until there is a real continuity policy and durable result-store binding; leaving the service silently absent would acknowledge Teleport arrival at the platform layer without reconciling the durable ReturnLedger.

**Missing canonical Junction continuity behavior:** `ReturnArrivalService:HandleTransfer()` invokes `ContinuityPolicy.Restore(player, context, entry, aggregate)` before `RecordReturnArrival`. The current `LobbyService` exposes local-server CreateLobby/JoinLobby/LeaveLobby operations, while `PartyService` exposes create/invite/join/leave and durable source-group snapshots. Neither service exposes an idempotent restore operation that safely reconstructs the exact result's `PartyGroups` across a returning cohort. Return teleports currently resolve to the configured LobbyPlaceId, not to a reserved cohort server. Players may therefore arrive in different Junction jobs, where their original party members may not be present. The source lobby itself may no longer exist.

**Do not invent a continuity success:** Automatically creating a solo lobby, marking the return completed, or recreating partial premade parties would alter the approved meaning of party continuity and could split an intact group. A safe implementation needs a canonical decision on (1) whether returning premade parties must reunite, (2) how a cohort destination is selected/shared across jobs, (3) durable restoration claim/idempotency identity and lease, (4) partial member arrival/timeout semantics, and (5) fallback behavior for a closed/missing source lobby. The existing `ReturnLedger` and immutable `Result.PartyGroups` are the source facts; live PartyService state is not a substitute.

**Status:** The ReturnArrival constructor/adapter integration is implementable and tested at source level; Junction continuity and approved return repository/PlaceId/retry configuration remain P0 production gates. Do not activate ReturnToHubCoordinator return dispatch or mark a player returned until these contracts are supplied.


### C17 — OD-070 party role eligibility supersedes the initial Survivor-only party restriction

**Owner decision evidence verified:** Obsidian mirror PR #107 updates the canonical consolidated approval register at `ac5218eba130ebb28716e499c685a9725c507a12`; the register states OD-070 is Approved. Obsidian mirror PR #109 (`b418f0c1d66d40f2721562cd2d68bbd47cad7de9`) provides the source implementation crosswalk.

**Implemented in PR #69:**
- PartyService queue snapshots now emit `ControllerOrSurvivor`.
- MatchmakingPolicy accepts legacy Party `SurvivorOnly` tickets and normalizes them before initial whole-group selection.
- MatchService validates atomic group identity/size and normalizes every member of the admitted initial roster through `ResolveInitialRoleEligibility`. RoleService chooses the sole Threat from the completed authoritative candidate set using its existing persistent fairness store; all others are Survivors.
- ResultValidator preserves exact PartyGroups identity but permits one Threat member inside the intact group, subject to the global one-Threat/1–11-Survivor constraints.
- PartyContinuityPolicy preserves a returned original group regardless of whether one member held Threat, while retaining exact membership/generation and requiring each member's ReturnLedger entry to be Completed.

**Compatibility:** Legacy `SurvivorOnly` party transfer/queue metadata is accepted and normalized for initial formation. Invalid role-choice strings, client preferences, group splitting, incomplete admission and more than one Threat remain rejected.

**Unchanged OD-067 active-backfill rule:** OD-070 does not make active backfill party-role neutral. Active public backfill remains Survivor-only and requires explicit server-owned `BackfillOpen` and exactly one existing Threat. The current selector targets `Forming` matches; it is not an Active backfill worker.

**Regression coverage:** MatchmakingPolicyTest, PartyServiceGroupSnapshotTest, MatchServiceInitialRoleEligibilityTest, ResultBuilderValidatorTest and PartyContinuityPolicyTest are registered in the test project and QA coverage contract.

**Remaining verification:** Workflow status must be refreshed against the current branch head; TestEZ and multiplayer role-selection/party-continuity tests have not been run in Studio. OD-070 does not clear separate transfer, queue dispatch, MatchPlace composition, map production, PlaceId, role-history store, or external configuration gates.


### C23 — Durable result-key discovery and DataStore budget gates

The MatchResultsRepository now enumerates aggregate keys from the same DataStore that stores FinalizationIntent, Result and delivery ledgers. Discovery requires an explicit prefix and reverse MatchId parser, validates every decoded identifier through the canonical KeyBuilder round-trip, excludes deleted keys, and preserves a continuation cursor even when a page is empty.

GetAsync is preflight-gated by StandardRead; UpdateAsync by StandardRead and StandardWrite; ListKeysAsync by StandardList. Budget reads are observations rather than reservations, so backend throttling and error handling remain in place. The provider supplies the key parser and modern budget callbacks. Current Agent 2 aggregate/finalization logic is preserved. No second index or dual-write is introduced.
