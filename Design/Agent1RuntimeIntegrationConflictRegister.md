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
| Agent 1 per-match factory integration | #69 | codex/agent1-gameplay-runtime-factory-20261228 @ `9ee062f2913adab031228999c79191a9b505e970` (base `ea807782fce530dc68b07cc237c0fe8fe1e78ea6`) | Per-match gameplay graph factory and cross-workstream interface reconciliation | Draft, open, unmerged; child of #67 |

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
- 53 test suites registered in test.project.json; all mapped test paths exist.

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
