# Agent 2 Threat Runtime and Match Completion Integration Contract

**Status:** Source-audited against Agent 2 PR #66 head `c08fd08cb76e2e7d30c71a225172d0866be030db` (2026-12-28).  
**Scope:** Agent 2-owned services and their boundary with Agent 1's MatchPlace composition.  
**Authority:** MatchService remains the only match phase/winner owner. This note does not approve gameplay policy or production tuning.

## Integration delta requiring reconciliation

PR #69 currently describes its Agent 2 import as commit `d6897ccff275330d650ea18e6eaf6c3ad864f9c0`; that is a historical import checkpoint and is now stale. The current PR #66 head is `6e405fbcfe231fb0241a045218e2c45c8568cc66`. The source delta since the import includes:

- Threat controller identity fencing, multi-target effect reconciliation, and reservation conflict preservation.
- Explicit approved ability charge lifecycle handling and reconciliation after uncertain effect commits.
- Individual escape commit ownership in SurvivorStateService and participant phase revision synchronization.
- Canonical participant/result facts and policy-version fencing; candidate victory/disconnect policies remain rejected by production providers.
- Match startup readiness gates for approved outcome policy and validated Threat profiles/targets.
- Reversible Structural Shock hazard ownership and corrected Wildfire environmental hazard routing.
- Pause/resume propagation across ability telegraphs, combat/revive clocks, objective mutations, survivor escape, map hazards and Wildfire spread.
- Retry-safe cleanup, immutable result handoff and additional registered regression suites.

**Required action:** Agent 1 must reconcile the latest PR #66 service source and regression tests into its integration branch before declaring constructor compatibility or lifecycle integration complete. Do not cherry-pick blindly: preserve the PR #69 auxiliary-only GameplayRuntimeFactory ownership split and resolve file-level conflicts against current Agent 2 source.

## MatchService construction contract

Agent 1's MatchPlace composition root must construct exactly one MatchService and provide the following dependencies required by `MatchService.new(dependencies)`:

- `Players`, `Config`, `RoleService`, `MapLoader`
- `MapHazardService`, `WildfireSpreadService`
- `DisasterEffectCatalog`, `MonsterEffectCatalog`
- `ObjectiveService`, `RewardService`, `MatchResultsService`, `ReturnToHubCoordinator`
- `SurvivorStateService`, `CombatService`, `ThreatService`, `MatchOutcomeCoordinator`
- `SurvivorStateConfigProvider.GetConfig`, `CombatConfigProvider.GetConfig`
- `ResultSnapshotBuilder.Build`, `OperationIdFactory`
- `ScheduleDisconnectExpiry`, `ScheduleCleanupRetry`, `ScheduleResultRetry`.
- `ScheduleDisconnectRecoveryRetry` (optional explicit bounded retry injection; if omitted, MatchService uses the cleanup retry adapter as a compatibility fallback).

Optional or pre-initialization injected adapters/services include `DisasterControllerService`, `MonsterControllerService`, `ObjectiveInteractionAdapter`, `EscapeCoordinator`, and `Clock`. The setters for DisasterControllerService, MonsterControllerService, ObjectiveInteractionAdapter and EscapeCoordinator reject replacement after match initialization.

The MatchService constructor validates configuration and owns authoritative phase transitions, canonical state subscriptions, outcome evaluation, terminal snapshot handoff and result retry. Do not create a second phase owner or independent outcome coordinator in GameplayRuntimeFactory.

## Ownership split with PR #69

- MatchService initializes and owns the core per-match Role, SurvivorState, Combat, Threat, Objective, Hazard, Wildfire, controller, Escape and MatchOutcome graph.
- Agent 1's GameplayRuntimeFactory owns only the remaining auxiliary Inventory, Resource, Crafting, Shelter and TrustedInteraction graph.
- GameplayRuntimeFactory must validate the authoritative MatchService snapshot and exact MatchId/MapId/MapVersion/MapVersionBundle/RosterRevision/roster before starting its auxiliary graph.
- Runtime readiness is not equivalent to module presence. It must represent successful construction, validated policy/configuration, exact map bindings and successful service initialization.
- Shutdown/unwind must retain retryable cleanup state on any uncertain destroy result.

## Fail-closed policy and production boundaries

The following remain unavailable until the canonical owner decision/configuration is present:

1. **Survivor victory threshold:** `AtLeastOneEscaped` is a candidate, not an approved production algorithm. OD-020 does not itself approve that threshold.
2. **Disconnect behavior:** policy revision, implementation version and configured grace duration require owner approval.
3. **Threat ability tuning:** all 21 definitions remain DesignOnly; production resource, cooldown, range, damage, warning and duration values must come from approved map/version-bound profiles.
4. **Rewards:** amounts, contribution weights and eligibility thresholds require approved definitions and exact fingerprints.
5. **Map readiness:** all five maps need physical production assets, exact version-pinned authored references, approved profiles, and Studio validation evidence.

Do not use candidate policies or test fixtures as production defaults. Missing or mismatched approval must keep readiness/finalization Pending or Unavailable and prevent match start/result commitment as appropriate.

## Test and evidence status

PR #66 currently registers 53 server suites and reports all registered source paths present, including `MatchServiceDisconnectRecoveryTest` and Research/113. This is registration/source-presence evidence only. The tests have not been reported as executed. No Luau parse/type check, TestEZ run, Rojo build, Studio session, multi-client run, DataStore/TeleportService integration run, publish or deployment is claimed.

Agent 1's PR #69 reports 63 registered suites with all mapped source paths present, also as source-level evidence only. Re-run the combined suite after reconciling the latest Agent 2 delta; record exact commands, exit codes and artifacts.

## Roblox engineering cross-reference

The current implementation boundaries align with these Roblox Creator Hub requirements:

- Remote requests are untrusted. Validate caller role/state, argument types and bounds, distance/line-of-sight, permission, and server-side rate limits before mutation: https://create.roblox.com/docs/scripting/security/client-server-boundary
- Client-owned physics can be manipulated and client-triggered touch/interaction events are not proof of a valid hit. Keep gameplay-critical decisions server-side and validate movement/physics claims: https://create.roblox.com/docs/scripting/security/network-ownership
- RemoteEvents are asynchronous one-way transport; they do not confer authority. Use server-side validation and explicit response/reconciliation for operations with durable effects: https://create.roblox.com/docs/scripting/events/remote
- Schedule physics-affecting work before simulation and consume post-physics observations after simulation; avoid unnecessary per-frame bindings and measure frame cost: https://create.roblox.com/docs/performance-optimization/microprofiler/task-scheduler

These sources support the security/timing principles; they do not verify that the project has passed runtime tests.

## Open handoffs

- **Agent 1 / PR #69:** reconcile 38-commit Agent 2 delta, verify MatchService constructor dependencies and initialization order, and retain one lifecycle owner.
- **Agent 3 / PR #63:** deliver physical assets and Studio evidence; manifests alone are not production map readiness.
- **Agent 4:** bind survivor warning/counterplay UI to approved disclosure data and server snapshots; do not expose hidden target identity or unauthorized intel.
- **Project owner:** approve the exact victory algorithm, disconnect policy/revision/grace, Threat numeric profiles, reward definition and eligibility rules.

## Latest disconnect-recovery and effect-pause reconciliation — 2026-12-28

**Current implementation checkpoint at time of this update:** Agent 2 PR #66 source head `f286c54d8a604fbd79f3b15316d03e45eaf9fae1` before this documentation commit. The current branch subsequently adds this contract update plus Research/113; always fetch the live head when reconciling.

Agent 1's PR #67 review found that the earlier `HandlePlayerRemoving` path could commit a duplicate-disconnect marker before canonical participant persistence. The current PR #66 source addresses that defect:

- Per-user pending requests retain one DisconnectId, OccurredAt, policy revision and grace deadline while canonical participant state is Pending.
- The duplicate marker is committed only after the policy/participant transition is accepted.
- `RetryPendingDisconnects()` drains pending per-user transitions, Threat pause propagation, unscheduled expiry timers and pending grace-expiry terminal actions.
- Grace expiry is replayable after a timer callback has been consumed; an early `StaleOrEarlyGraceExpiry` response re-arms the same deadline instead of completing the event.
- Retry exhaustion preserves pending state and exposes a manual/supervisor recovery entry point. No retry interval, grace duration or attempt ceiling is invented.
- Regression suite `MatchServiceDisconnectRecoveryTest` covers stable identity, automatic retry, exhaustion/manual recovery, terminal expiry retry and early timer re-arm.

**Required Agent 1 composition injection:** `ScheduleDisconnectRecoveryRetry(retryKey, attempt, callback)` should be adapted from the existing BoundedRetryScheduler/cleanup retry owner and supplied to `MatchService.new`. The retry key is `disconnect-recovery:<MatchId>`. Do not introduce a private unbounded retry loop or second scheduler. The fallback to `ScheduleCleanupRetry` is for compatibility, not an instruction to create a second retry owner.

The Monster and Disaster effect adapters now export Pause/Resume hooks as well as Apply/Clear. MapHazardService coordinates those hooks with hazard expiry freezing, and the Root Snare adapter unregisters/re-registers touch connections while restoring only the movement state it owns. Catalog coverage now asserts that all five-map effect adapters expose the pause/resume contract and that active map hazard effects can pause and resume.

**Current verification status:** 53 test suites are registered and all mapped file paths exist. GitHub Actions run [#52271605496](https://github.com/enginejank-arch/Afterlife/actions/runs/52271605496) passed pinned Luau CLI 0.751 compilation, Rojo 7.8.1 builds of all three projects, and unique registration/path validation for 52 tests on head `6e405fbcfe231fb0241a045218e2c45c8568cc66`. TestEZ, Studio, multiplayer, DataStore/Teleport, publish and deployment are not executed or claimed. Candidate policy versions remain rejected by the production provider.

## Integration action from PR #69 source audit

The PR #67 BoundedRetryScheduler currently exposes Schedule(key, attempt, callback) and requires injected Config.Version, IntervalSeconds and MaximumAttempts. It clears the active scheduled token before invoking the callback, while preserving the last attempt number. This matches the disconnect retry adapter shape. Agent 1 should inject the adapter from the existing scheduler owner, not create a second bounded scheduler.

After the injected maximum is exhausted, MatchService intentionally retains pending request/event state and exposes RetryPendingDisconnects() for an explicit supervisor/manual call. This direct recovery call does not reset or bypass the configured automatic retry ceiling; it only allows an operator to retry the canonical transition after fixing the underlying cause.


## Result-finalization retry hardening — 2026-12-28

The Agent 2 result pipeline was re-audited from the Results/reward boundary backwards. A source gap was found in `MatchResultsService`: when RewardPolicy returned Pending/Unavailable, the service had not yet retained its validated candidate. A later retry could therefore rebuild that candidate. Although MatchService retains its terminal snapshot, the result service now independently enforces the boundary.

Implemented on the Agent 2 branch:
- Retain the first validated result candidate before reward-plan construction.
- Bind the per-MatchId pending result to a stable canonical encoding of MatchRecord + outcome + terminal snapshot.
- Reject changed retries as `FinalizationRequestIdentityConflict`.
- Retain the first candidate-bound reward plan and finalization operation ID once available.
- Verify the reward plan references the exact candidate MatchId, ResultId, ResultRevision and ResultFingerprint.
- Register `tests/MatchResultsServiceTest.server.lua`; align `MatchResultsRewardIntegrationTest` to the candidate-bound plan contract.

The new test project registers 52 server suites; every registered test source path is present. A pinned GitHub Actions workflow was added to compile every Luau source/test file, build `default.project.json`, `match.project.json`, and `test.project.json` with Rojo 7.8.1, and validate unique registered test paths.

**CI evidence:** workflow `Luau syntax and project validation` passed on latest code head `f8af93441747c7a5529a7753523f3317522f5c73` and on later research/index heads `6308c6ac53455d79fdf410f9088c74f0acae46b9` and `db8b060f39ce8e70a1ca8d749a0974d778bbfc65`. See https://github.com/enginejank-arch/Afterlife/actions/runs/52269849276.

The workflow does not execute TestEZ, Roblox Studio, multiplayer, live DataStore/TeleportService, publish or deployment. No such execution is claimed.

Related research: [[114 - AFTERLIFE Immutable Result Candidate Retry Fencing and Roblox Persistence Reliability]].


## Reward outbox aggregate validation — 2026-12-28

Backward audit of the durable reward dispatcher found that `RewardService:DeliverPending` checked only for the presence of Grant and Ledger tables before iterating the plan. It now calls a fail-closed aggregate validator before any claim or profile mutation. The validator cross-checks:
- Aggregate MatchId and RecordRevision.
- Immutable Result identity and bounded dense participant roster.
- RewardPlan MatchId/ResultId/ResultRevision/ResultFingerprint.
- Dense unique grant identities and their participant/role/result/reward-version/payload identities.
- Exact equality of grant IDs and delivery-ledger keys (no missing or orphan ledger rows).
- Pending, Claimed, Applied and Conflict ledger fields, including claim lease identity/deadline.

Malformed aggregates return RecoveryRequired before any grant claim. The dispatcher does not repair corrupted ledgers or recalculate reward values.

`RewardServiceTest` adds regressions for mismatched result-plan identity, orphan/missing ledger entries and incomplete claimed lease identity. `MatchResultsRewardIntegrationTest` was updated to the current bounded `RewardRetryScheduler` / `ClaimLeaseSeconds` constructor and repository claim/release API; its offline assertion now uses the canonical Pending summary.

**Current branch evidence:** 52 registered server suites, all 53 source paths present. GitHub Actions pinned Luau 0.751 compilation, Rojo 7.8.1 builds for default/match/test projects, and test-path validation passed on head `c3889c3b08164961a5211654dba20b1a91ae7d16`: https://github.com/enginejank-arch/Afterlife/actions/runs/52270395374. TestEZ, Roblox Studio and live service execution remain unclaimed.

Related research: [[115 - AFTERLIFE Reward Outbox Aggregate Integrity and Claim Lease Validation]].

## Authoritative latest validation — source head `6e405fbcfe231fb0241a045218e2c45c8568cc66`

GitHub Actions [run #52271252571](https://github.com/enginejank-arch/Afterlife/actions/runs/52271252571) completed successfully on the exact PR head. It installed pinned Luau CLI 0.751 and Rojo 7.8.1, compiled every Luau source/test file, built default/match/test projects, and validated 53 unique registered test paths. The pull-request workflow is also running for this same source head. No TestEZ, Studio, multiplayer, DataStore/Teleport, publish or deployment outcome is claimed.

## Latest exact-head validation

The latest Agent 2 branch head `c08fd08cb76e2e7d30c71a225172d0866be030db` registers 53 unique server test paths, including `ObjectiveServiceOutcomeIdentityTest`. GitHub Actions [run #52271605496](https://github.com/enginejank-arch/Afterlife/actions/runs/52271605496) completed successfully on that exact PR head: pinned Luau CLI 0.751 compilation, all three Rojo 7.8.1 builds, and test registration/path validation passed. TestEZ, Roblox Studio, multiplayer, DataStore/Teleport, publish and deployment remain unverified.


## Cross-domain result identity fence — 2026-12-28

The current Agent 2 source now makes all terminal facts agree on one MatchId / MapId / MapVersion / RosterRevision before outcome or result construction:

- `ObjectiveService:SetRoster(matchId, userIds, survivorUserIds, matchContext)` now requires the exact MatchService `baseContext`, pins MapVersion and RosterRevision, and rejects attempts to replace the pinned identity. Its `GetOutcomeSnapshot` includes MatchId, MapId, MapVersion, RosterRevision and IsPaused.
- `MatchService.InitializeMatch` passes `baseContext` into ObjectiveService.SetRoster.
- `ThreatService:GetThreatSnapshot` exposes RosterRevision in addition to its existing MatchId/MapId/MapVersion/ThreatUserId/phase/pause facts.
- `MatchOutcomeCoordinator` verifies its initialized context against the request context, validates SurvivorStateService identity/phase/pause and ObjectiveService identity/pause, and returns Pending for stale phase/pause projections rather than evaluating them.
- `MatchResultSnapshotBuilder` validates MatchService, SurvivorStateService, ObjectiveService and ThreatService snapshots against exact map/roster identity; participant, Threat phase and pause projections must agree with MatchService at terminal freeze.
- New `tests/ObjectiveServiceOutcomeIdentityTest.server.lua` covers pinned ObjectiveService identity, rejected replacement context and pause projection. Coordinator, builder and ThreatService suites cover cross-domain stale identity cases.

**Agent 1 port requirement:** the current PR #69 `MatchService.lua` still calls ObjectiveService.SetRoster without the new `baseContext` argument. Port the current PR #66 `ObjectiveService.lua` + callsite together; otherwise ObjectiveService fails closed with `ObjectiveRosterContextRequired` and the canonical outcome readiness gate cannot pass. Also port the current Coordinator/Builder/ThreatService identity checks and their matching test fixtures. Do not weaken the new validators to accommodate the old callsite.

Current PR #66 registers 52 server suites with all 52 source paths present. GitHub Actions pinned Luau/Rojo validation passed on head `aba224c64002afcabdd27273b715f2c52b894907`: https://github.com/enginejank-arch/Afterlife/actions/runs/52271719544. This is static compilation/build/registration evidence only; it does not execute TestEZ or Roblox Studio.


## Durable terminal intent and MatchPlace restart recovery — 2026-12-28

The result pipeline now has a durable pre-finalization state. The complete latest source APIs are:

### MatchResultsRepository
- `StoreFinalizationIntent(candidate, operationId)`: idempotently writes the validated immutable terminal candidate + stable operation ID before reward-plan construction.
- `GetFinalizationIntent(matchId)`: returns `Found` for a pending intent, `AlreadyFinalized` for a committed result aggregate, `NotFound`, or a fail-closed uncertainty/recovery status.
- `FinalizeResult(candidate, rewardPlan, operationId, 0)`: atomically upgrades the matching intent into Result + RewardPlan + grant ledger, clearing the intent in the same UpdateAsync write.
- `GetResult`: returns Pending while an intent exists without a finalized reward plan.

### MatchResultsService
- Constructor now requires Repository.StoreFinalizationIntent and Repository.GetFinalizationIntent.
- `FinalizeMatch` stores the candidate/operation identity durably before asking RewardPolicy to calculate the immutable plan.
- `ResumeFinalization(matchRecord)` loads the candidate and original operation ID from storage, validates the candidate against the reconstructed match record, and continues without calling BuildCandidate.
- `GetFinalizationIntent(matchId)` exposes the repository recovery status to MatchService.

### MatchOutcomeCoordinator
- `ValidateStoredCandidate(matchContext, candidate)` checks exact MatchId/MapId/MapVersion/RosterRevision and current approved PolicyRevision/SurvivorVictoryPolicyVersion/DisconnectPolicyVersion/ResultDefinitionVersion.
- This strict approval check applies to an unfinalized intent only. A fully finalized Result + RewardPlan aggregate is immutable and must still be delivered if the canonical policy register advances after commit; MatchService validates exact runtime map/roster identity but does not discard the already committed aggregate.

### MatchService
- `ResumePendingFinalization()` is the Agent 1 integration hook. Call it only after MatchService's core match runtime is initialized with the exact durable match record and the corresponding map/participant/objective/Threat services, and **before normal gameplay StartMatch / MatchRuntimeService startup**.
- `true, "NotFound"`: no pending/finalized result is present; proceed with ordinary startup.
- `true, nil`: the prior durable result was resumed and MatchService has moved into its existing Results phase. Do not launch Preparation/Active gameplay.
- `false, <pending/uncertainty>`: keep gameplay start disabled, leave the runtime and persistence obligations alive, and retry via the configured bounded result recovery scheduler.
- `false, <RecoveryRequired/identity/policy>`: remain fail-closed and surface the reason for explicit recovery/owner decision.
- The method pauses Threat, Objective, Escape, Combat/revive, SurvivorState, map hazard and Wildfire systems through the existing pause fan-out before finishing a pending intent.
- It preserves the one MatchService lifecycle/phase owner and the existing reward-outbox/Results handoff.

### Direct phase recovery contract

`MatchService` permits Lobby → Results. SurvivorStateService and CombatService accept the next monotonically increasing PhaseRevision; ThreatService applies the same phase revision and cancels incompatible in-flight operations. This allows a recovered committed result to enter Results directly without replaying Preparation or Active. The core services remain the only consumers of the phase fan-out; no second match phase owner is introduced.

### Agent 1 / PR #69 mandatory port list

The current PR #69 branch (last source refresh) is older than the Agent 2 code on these interfaces. Port the latest PR #66 sources/tests as a coherent set:

- `MatchResultsRepository.lua`, `MatchResultsService.lua`, `MatchOutcomeCoordinator.lua`, `MatchService.lua`
- `ObjectiveService.lua` plus the fourth `baseContext` argument at `ObjectiveService:SetRoster(matchId, rosterUserIds, survivorUserIds, baseContext)`
- `ThreatService.lua`, `MatchResultSnapshotBuilder.lua`, `ResultValidator.lua`
- `MatchResultsServiceTest`, `MatchResultsRepositoryTest`, `MatchServiceResultHandoffTest`, `MatchOutcomeCoordinatorTest`, `ObjectiveServiceOutcomeIdentityTest`, `ThreatServiceTest`, `ResultBuilderValidatorTest`, `test.project.json`

The current PR #69 MatchService callsite still omits ObjectiveService's required context argument and its result/MatchService modules do not yet expose durable intent recovery. Do not weaken the new interfaces to keep the older factory compiling.

The correct startup ordering is:
1. Reconstruct/validate the exact MatchRecord and pinned map template/version bundle.
2. Construct and initialize core MatchService-owned services (Role, SurvivorState, Combat, Threat, Objective, Hazard, Wildfire, controllers, Escape and Outcome).
3. Invoke `MatchService:ResumePendingFinalization()`.
4. If `true, "NotFound"`, proceed with the normal runtime start/readiness gates.
5. If it commits/resumes a result and enters Results, do not start gameplay.
6. If Pending/Unavailable/false, do not start gameplay; schedule bounded reconciliation.
7. If RecoveryRequired, keep closed and report the decision or identity blocker.

Do not build a fresh terminal candidate, re-evaluate the winner, or issue a second result/reward plan during recovery. The first durable FinalizationIntent is the recovery source.

## Latest CI evidence — 2026-12-28

Agent 2 head `f5a5d1fd4f389f0e8c092b32c0cf7265a4d949e0` passed the pinned workflow twice:
- https://github.com/enginejank-arch/Afterlife/actions/runs/52273971038
- https://github.com/enginejank-arch/Afterlife/actions/runs/52273961745

The workflow compiles Luau sources and tests, builds all three Rojo projects, and validates unique registered test paths. `test.project.json` has 52 registered suites and all 52 mapped test source paths exist. It does not execute TestEZ or Roblox Studio. The direct phase recovery behavior is source-reviewed and service-double tested; no live Roblox phase/runtime claim is made.

Related research: [[117 - AFTERLIFE Durable Terminal Intent Process Restart Recovery and DataStore Read Consistency]].


## Environmental cleanup adapter invariant — 2026-12-28

`MapHazardService:ClearHazard` and `DestroyMatch` now require a live authored effect definition with a callable Clear function and a still-parented authored region. A protected Clear callback must not throw or explicitly return false. Missing references, errors and explicit undo failure retain the active effect and cleanup obligation; DestroyMatch returns false until every reversible active effect is successfully cleared. A retry after repairing the authored reference remains idempotent.

The registered `MapHazardPauseTest` covers missing definition, missing region, explicit undo failure, no false Cleared state and successful retry. This change does not forcibly remove the authored region or synthesize an undo. Agent 3's stable map/region identities remain a dependency; Studio physical validation is still required.

Research: [[118 - AFTERLIFE Environmental Effect Cleanup Requires Verified Authored References]].
