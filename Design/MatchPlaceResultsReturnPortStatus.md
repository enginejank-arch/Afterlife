# MatchPlace Results, Rewards and Returns — Port Status

**Source:** Afterlife PR #18 and PR #19, based on the existing MatchPlace composition branch.  
**Target:** This branch extends the five-map loader contract and gameplay transaction service port.  
**Status:** Result/reward/return modules and deterministic tests are present; the runtime is not composed.

## Ported source modules

- `MatchResultsRepository.lua` — immutable Result + RewardPlan aggregate, per-grant delivery ledger, per-player ReturnLedger, deterministic UpdateAsync transforms and explicit claim/retention policies.
- `MatchResultsService.lua` — result candidate validation/finalization, cached immutable candidates and retry reconciliation.
- `RewardService.lua` — ledger-backed grant claims and profile-lease-bound durable grants.
- `ReturnToHubCoordinator.lua` — per-player return obligations, claim/attempt correlation and fail-closed destination policy.
- `ReturnTransferBackend.lua` — allowlisted teleport transport, exact attempt correlation and failure classification.
- `ReturnArrivalService.lua` — source/attempt/destination verification and idempotent arrival acknowledgement.
- `RequeueCoordinator.lua` — requeue only after verified return, with party-leader and full-party-return checks.
- Updated `MatchService.lua`, `PlayerDataService.lua`, `WaitingRoomServer.lua` and `MatchPlaceReadinessGate.lua` from PR #19.

## Ported deterministic suites

- MatchResultsRepositoryTest
- MatchResultsRewardIntegrationTest
- ReturnToHubCoordinatorTest
- ReturnArrivalServiceTest
- RequeueCoordinatorTest
- ReturnTransferBackendTest

The test project includes these suites alongside the existing matchmaking and five-map loader contract tests. They are authored/registered, not executed here.

## Still not production-complete

- No MatchPlace runtime composition root constructs and wires these services.
- ResultBuilder, ResultValidator, RewardPolicy, DisconnectPolicy, SurvivorVictoryPolicy, PartyContinuityPolicy, retry schedulers, StoreProvider, KeyBuilder, schema/key/claim policy and destination configuration remain explicit dependencies.
- MatchRecordRepository, ThreatService, CombatService, SurvivorStateService and other readiness-gate modules remain missing or unresolved.
- Inventory/resource/crafting/shelter/interaction modules are present from the gameplay transaction port but still need approved catalogs, adapters and composition.
- LobbyPlace ReturnArrivalService and WaitingRoomBootstrap are not yet composed with the return and requeue coordinators.
- No live DataStore, TeleportService, MessagingService, Studio or end-to-end test is claimed.

## Source ownership

The original Afterlife PRs #18 and #19 remain the source branches for these revisions. This branch is an integration port and does not modify those source PRs.


## Exact remaining MatchPlace readiness-gate modules
The current structural gate lists 42 required modules. 41 are present on this branch; this 1 remains absent and must be implemented or explicitly reconciled against the runtime architecture:

- `RewardPolicy`
- `ResultRetryScheduler`, `RewardRetryScheduler`, `ReturnRetryScheduler`

These are not to be satisfied with empty placeholder ModuleScripts. Any policy requiring owner decisions, durable key/schema settings, destination allowlists, or bounded retry budgets must remain fail-closed until those values are explicitly approved.


## ShutdownCoordinator implementation
- Adds a process-wide singleton owner for the single BindToClose registration.
- Requires an explicit positive global drain budget, monotonic clock and task scheduler; no budget is invented.
- Registers uniquely named drains with deterministic priority order.
- Uses one global deadline for the entire drain; work not confirmed complete by the deadline remains Pending, exceptions remain Failed, and late completion is never promoted to success.
- Status snapshots are defensive copies.
- Adds a deterministic test for single registration, ordering, deadline exhaustion, exception handling and no success promotion.
- LobbyPlace and MatchPlace bootstraps construct the process singleton, register one owned-service cleanup drain and start it before creating services. The live remaining-budget provider is passed into the PlayerDataService drain.


## Centralized BindToClose wiring
- LobbyPlace `WaitingRoomBootstrap` and MatchPlace `MatchPlaceBootstrap` now construct the same process-wide ShutdownCoordinator module and register exactly one owned-service cleanup drain each.
- Both bootstraps inject the only `game:BindToClose(callback)` call into the coordinator; direct cleanup registrations were removed.
- `MultiplayerConfig.ShutdownDrainBudgetSeconds` is a centralized provisional 25-second budget, leaving a 5-second margin under Roblox's 30-second BindToClose window. Config validation rejects missing/out-of-range values.
- Cleanup callbacks return explicit success/failure; exceptions and explicit unconfirmed destroys remain incomplete and are logged by ShutdownCoordinator.
- MatchPlace runs its readiness gate before constructing services or registering shutdown ownership. On the bounded-retry-schedulers branch, 1 required module remains missing; even after those source modules exist, all five maps still fail production readiness until their authored manifests and immutable version bundles are approved and compiled.
- The MatchPlace runtime composition root is still absent; centralized shutdown does not imply the match gameplay runtime is complete.


## Profile shutdown failure propagation
- PlayerDataService now accepts the remaining global shutdown budget and caps its own drain to that amount.
- Profile lease release failures are retained as explicit pending outcomes; unresolved mutation queues are not cleared.
- Destroy returns false with a durable reason when any lease release or mutation queue remains unresolved. Repeated Destroy calls return the same incomplete result and cannot promote it to success.
- Local profile authority is revoked even when release is pending; unresolved leases are left to expire naturally.
- PlayerProfileSessionService now only disconnects lifecycle listeners during Destroy. PlayerDataService is the single owner that releases all active profile leases, avoiding duplicate release attempts and swallowed failures.
- Both LobbyPlace and MatchPlace pass the global remaining budget into PlayerDataService.
- Adds PlayerDataServiceShutdownTest for release failure, queue pending, repeated Destroy and successful completion.

- Shutdown drain callbacks receive a live remaining-budget provider, so cleanup services obtain the current global time remaining at the moment their drain begins rather than using a stale snapshot from the start of shutdown.


## ResultBuilder / ResultValidator
- `ResultBuilder.BuildCandidate` requires an authoritative `terminalSnapshot.Result`; it deep-copies and freezes the supplied result and rejects cycles, unsupported values, non-finite numbers and invalid keys. It does not invent ResultId, fingerprint, version, revision, winner or reward policy.
- `ResultValidator.ValidateCandidate` validates required immutable identity/version/revision fields, exact match/outcome/map/Threat identity, unique participant IDs, a contiguous participant array, exactly one Threat Controller and 1–11 Survivors.
- Winner semantics remain the responsibility of the separately approved SurvivorVictoryPolicy; the builder/validator do not infer an outcome.
- Adds ResultBuilderValidatorTest for immutability, cycle rejection, identity mismatches, duplicate/sparse rosters and the approved 1v1-to-1v11 roster envelope.


### Readiness-gate naming correction
The gate now requires `PartyContinuityPolicy`, matching the actual `RequeueCoordinator` constructor dependency. The previous `ReturnContinuityPolicy` name was not consumed by the implementation and would have allowed the real party-continuity dependency to remain untracked.


## ReturnDestinationPolicy
- Provides a deterministic, versioned return destination policy using only the configured LobbyPlaceId.
- Requires configured, distinct LobbyPlaceId and MatchPlaceId values; validates source match identity and rejects any record that attempts to redirect to an unapproved LobbyPlace or claims the wrong MatchPlace source.
- Returns the exact policy version expected by ReturnToHubCoordinator.
- Adds ReturnDestinationPolicyTest for valid, mismatched and unapproved destinations.
- No place IDs are invented; the existing MultiplayerConfig values remain the source of truth.


## Atomic party continuity (OD-070)
- PartyService.GetGroupsForRoster captures all party/solo groups for the final authoritative lobby roster in one non-yielding snapshot. A partial party, duplicate member or cross-lobby group fails match preparation.
- MatchCoordinator now requires PartyService and attaches the group snapshot before MatchBackend preparation.
- MatchBackend validates that groups partition the roster exactly once and persists the group identities, PartyId, membership generation, leader and member IDs in the durable MatchRecord.
- ResultValidator requires the final immutable result to preserve the exact MatchRecord PartyGroups snapshot and verifies the groups partition the participant roster. It does not constrain which party member has which role.
- PartyContinuityPolicy requires the same PartyId, membership generation, leader and exact member set at requeue, and requires every member's return ledger entry to be Completed.
- A party member may be the sole Threat Controller while the other party members are Survivors in the same match. The policy does not filter by Role.
- Tests cover atomic group snapshots, changed membership/generation, complete return and Threat/Survivor mixed-role party continuity.


## Active MapLoader manifest integration
- MatchPlaceReadinessGate now requires MapManifestCatalog and MapManifestCompiler.
- MapLoader performs the canonical MapCatalog RuntimeReady check, then requires a successful `Purpose="Production"` manifest compile before template cloning.
- The compiled immutable manifest is attached to MapData for runtime consumers.
- Test seams inject a compiler stub only in structural MapLoader tests; production uses the real compiler.
- Current manifests remain DesignOnly/RuntimeReady=false, so no map can pass the production compile gate.


## SurvivorStateService implementation
- Adds a roster-scoped, MatchId/UserId participant state machine with explicit state revisions and one match-level snapshot revision.
- Initializes from the final roster and RoleService assignment map; rejects incomplete, duplicate or role-inconsistent rosters.
- Tracks Active, Downed, Revived, Escaped, Eliminated, Disconnected and ReconnectPending states; escaped/eliminated participants cannot return to active play.
- Individual escape is recorded per UserId and remains distinct from final objective completion.
- Mutations use stable operation IDs and canonical payload fingerprints: duplicate same-payload calls are idempotent; changed payloads conflict.
- Outcome snapshots derive active/downed/escaped/eliminated/disconnected counts from canonical participant state. MatchService must not keep a duplicate ActiveSurvivorCount.
- Downed/revive and reconnect are explicit config gates. No numeric bleed-out/revive values or reconnect policy are invented; reconnect requires an injected validator and exact MatchId/TransferId/RosterRevision/MapVersion identity.
- RoleService now returns an assignment for every final roster member, including any explicitly SurvivorOnly eligibility entries, while only eligible candidates participate in Threat selection. Party membership is not used to exclude a Threat candidate.
- The service is not yet composed into MatchPlace runtime; its module and tests do not imply live gameplay readiness.


## CombatService implementation
- Adds server-authoritative ApplyEffect, GetEffectStatus, BeginRevive, CommitRevive and CancelRevive operations.
- Effect magnitude and status behavior are read only from a versioned server EffectCatalog; client-supplied Damage/Amount fields are rejected.
- Effect application validates target role/state, match/map/phase identity, and an injected source authorization policy before changing health.
- Damage reaching zero invokes SurvivorStateService.MarkDowned or MarkEliminated according to explicit DownedEnabled configuration; participant state and combat health commit together.
- Status effects use explicit duration and stack policy from the catalog, with a required per-player capacity.
- Revive requires explicit ReviveEnabled, configured duration/health, a server ReviveValidator, and a server OperationIdFactory. No numeric revive/health defaults are embedded.
- Effect and revive operations have stable IDs, payload conflict detection and idempotent completion/cancellation.
- The service is not yet constructed by MatchPlace runtime composition; no live combat or revive experience is claimed.


## ThreatService facade implementation

- Adds `ThreatService.lua` as the single five-map facade over the archetype-specific MonsterControllerService and DisasterControllerService.
- The MapCatalog controller mode is authoritative: Hollow Forest / Warden, Rookery Fairgrounds / Bellman and Ashglass Foundry / Breaker route to the embodied Monster controller; Forgotten Valley / Tempest and Cinderline Ridge / Wildfire route to the environment Disaster controller.
- Requires the exact map version to match the runtime catalog and `MapCatalog.IsRuntimeReady(mapId) == true`; DesignOnly/TBD maps fail closed before controller initialization.
- Validates one Threat plus at least one Survivor, the expected ThreatRole, and equality with the authoritative RoleService assignment snapshot.
- Exposes GetArchetype, GetAbilitySnapshot, RequestAbility, ApplyMatchPhase, GetReadiness, GetThreatSnapshot, DestroyMatch and retryable Destroy.
- Ability intent forwards only the approved region identifier and request ID. Target user, damage, timing and effect values in client data are ignored; the lower-level controller independently validates phase, map, role, region, cooldown and effect policy.
- MatchService remains the owner of phase transitions and outcomes. ThreatService verifies phase against MatchService rather than maintaining a parallel phase source.
- Cleanup failures retain service context and can be retried; failed whole-service destruction is not promoted to success.
- Adds 14 deterministic facade test cases across controller routing, all five pairings, readiness/version/roster guards, role gating, sanitized client intent, phase revision and retryable cleanup.

The facade closes one structural readiness requirement. The MatchPlace runtime composition still does not construct and start the required gameplay graph, and the remaining six source modules are not placeholders. The five map catalogs remain RuntimeReady=false, so this source addition does not make any map or MatchPlace launch-ready. Tests are authored and registered, not executed in Roblox Studio.


## MatchResultsStoreProvider implementation

- Adds an explicitly configured MatchResultsStoreProvider that opens exactly the configured DataStore name and scope.
- Requires an explicit key prefix, schema version and positive claim-lease duration; none are defaulted or taken from unapproved constants.
- Exposes a repository dependency bundle containing the configured DataStore handle, collision-namespaced MatchId key builder, schema version and claim lease duration expected by MatchResultsRepository.
- Rejects missing configuration before calling DataStoreService and rejects a returned store without GetAsync/UpdateAsync.
- Caches a successful store handle; acquisition failures remain retryable; Destroy is idempotent and does not pretend to destroy the platform DataStore.
- Adds 7 deterministic tests using an injected fake DataStoreService. They test missing/partial config, acquisition failures, caching, repository dependency construction, key validation, diagnostics and cleanup.
- Production MatchResultsStoreName, scope, key prefix, schema version and claim-lease values remain unset in current MultiplayerConfig; the module therefore remains unready until those approved settings are supplied. The module does not select or invent a production store.


## ReturnFailurePolicy implementation

- Adds a pure, deterministic evaluator for MatchResultsRepository.RecordReturnFailure.
- The policy copies and freezes an explicit versioned failure-class rule set at construction time; it does not read services or mutate the supplied record during DataStore UpdateAsync.
- Every configured class must explicitly state Retryable and MaximumAttempts. Retry eligibility is calculated against the current claimed ledger entry's exact AttemptCount.
- Unknown failure classes, stale attempt context and non-Claimed records return an unclassified/pending result rather than being silently marked failed or retried.
- No failure classes or retry limits are defaulted. The current Config still needs owner-approved failure mappings before this evaluator can be constructed.
- Adds 8 deterministic tests and registers the suite.

This satisfies the pure function interface required by MatchResultsRepository once the evaluator is constructed from the approved rule catalog. The repository/return coordinator still require their complete runtime composition and platform verification.


## Bounded retry scheduler implementation

- Adds one BoundedRetryScheduler core and the three required ResultRetryScheduler, RewardRetryScheduler and ReturnRetryScheduler adapters.
- Every scheduler requires an explicit policy version, positive interval and positive maximum retry callback count. No delay or attempt ceiling is defaulted.
- Result adapter matches MatchService's `ScheduleResultRetry(matchId, outcome, callback)` shape and prevents a conflicting pending outcome.
- Return adapter matches ReturnToHubCoordinator's `ScheduleRetry(matchId, attempt, callback)` shape.
- Reward adapter schedules independently by MatchId + GrantId and exposes attempt-scoped status/cancel methods.
- The core deduplicates active schedules, rejects stale attempt numbers, restores attempt state when timer creation fails, suppresses callbacks after cancellation/destruction, and records callback errors without crashing the scheduler.
- Exposes bound callback functions for injection into service constructors.
- Adds 9 deterministic tests with an injected timer queue; no wall-clock sleeps are used.

The production configuration sections for result, reward and return retry policy are not yet approved/populated. These modules validate and enforce supplied policy only; MatchPlace runtime composition must continue to fail closed until exact configs are supplied. No provisional TransferRecovery or RewardRecovery values are silently reused.


## RewardPolicy implementation

- Adds `RewardPolicy.lua` with both the `Calculate(finalizedResult, rewardDefinitionVersion)` contract and the exact `BuildRewardPlan(candidate)` interface consumed by MatchResultsService.
- Uses an explicitly versioned definition with per-role base participation values, per-role individual-outcome bonuses, per-role contribution metric weights/maximum units, and per-role maximum grant caps.
- Requires the finalized result to state whether the match reached Active. Pre-start abort/no-contest yields an empty ordinary-grant plan; no consolation reward is invented.
- Requires each active-match participant to have a server-authored RewardEligible boolean, auditable eligibility reason, individual outcome and validated contribution summary. Missing eligibility/contribution/outcome data returns Pending and MatchResultsService now preserves that Pending/Unavailable status without writing the result aggregate.
- Applies the same configured rule set to disconnected participants; there is no separate connectivity penalty or shortcut.
- Builds deterministic `GrantId = MatchId:UserId:RewardDefinitionVersion`, immutable payload envelopes, payload fingerprints and a fingerprinted RewardPlan. Fingerprinting is injected as a deterministic function; no weak/random fingerprint is generated by the module.
- Rejects invalid role roster, duplicate user IDs, unknown metrics, metrics above configured bounds and grants above configured maximum caps.
- Adds 12 policy tests and one MatchResultsService integration test for Pending propagation; registers the suite.

### Exact configuration still required

The structural gate is now 43/43 on this branch, but production use remains blocked until the owner-approved configuration supplies:
- Reward definition version;
- currency/experience participation values;
- outcome bonuses for each role and individual outcome;
- validated contribution metric names and per-unit weights;
- metric maximums and per-role grant caps;
- an authoritative eligibility producer/AFK rule;
- a deterministic canonical fingerprint implementation;
- result candidate fields `ReachedActive`, `RewardEligible`, `RewardEligibilityReason`, `ValidatedContribution` and individual participant `Outcome`.

These are inputs to the versioned policy, not inferred defaults. The present MatchService/MatchPlace composition has not yet been updated to produce them, and no production reward config is active. A structural 43/43 result does not mean MatchPlace starts or a reward can be granted.


## Threat ability catalog/orchestrator integration

This branch is based on PR #40 and preserves its server-authoritative `ThreatService`, 21-ability five-map `ThreatAbilityCatalog`, effect/telegraph orchestration, request idempotency and phase-revision recovery. It does not replace that implementation with a thinner facade.

The gate therefore includes the additional required `ThreatAbilityCatalog` module and is measured as 43 required modules. The branch is structurally complete at 43/43 source-module presence; the ability catalog and all five map runtime bundles remain DesignOnly until numeric tuning, assets, counterplay and complete production bundles are approved and built.


## Durable RewardService/outbox integration — source follow-up

- Replaces the legacy direct `AwardMatchRewards` calculation path with the `SetActiveMatch` / `DeliverPending` interface already called by MatchService.
- RewardService reads the immutable plan and per-GrantId delivery ledger from MatchResultsRepository; it never recalculates amounts.
- Each grant is claimed with a fresh claim identity and exact aggregate revision, applied through `PlayerDataService:ApplyDurableRewardGrant` using the unchanged PayloadFingerprint, then completed with `MarkGrantApplied`.
- Adds `MatchResultsRepository:ReleaseGrantClaim`, guarded by both claim identity and expected record revision. Transient profile failures release only the matching claim back to Pending.
- The reward retry schedule is required to have an interval at least as long as ClaimLeaseSeconds, so another worker does not repeatedly collide with an active lease.
- Immutable fingerprint conflicts move the grant to Conflict; profile acquisition after reconnect invokes `RewardService:OnProfileLoaded` through MatchRuntimeService when the optional reward dispatcher is supplied.
- Adds a deterministic RewardService suite covering the durable profile/outbox flow, offline delivery, release/retry, fingerprint conflict, active lease safety and profile reacquisition.
- RewardService source is implemented, but the full bootstrap does not yet construct/inject it. No production reward, datastore or retry configuration has been added.

## Remaining MatchPlace source integration

The 43/43 readiness count is only structural module presence. The current MatchPlaceBootstrap still constructs/starts backend, PlayerDataService, arrival, profile sessions and monetization, but does not construct/start MatchRuntimeService or the complete match domain graph.

MatchService also still has the legacy team-escape flag and mutable ActiveSurvivorCount outcome/disconnect path. The new pure DisconnectPolicy, SurvivorVictoryPolicy and canonical SurvivorStateService are not yet integrated into that owner. They remain fail-closed foundations; no candidate escape threshold is activated.

Consequently no claim is made that the lobby-to-match-to-results-to-reward-to-return journey is playable.
