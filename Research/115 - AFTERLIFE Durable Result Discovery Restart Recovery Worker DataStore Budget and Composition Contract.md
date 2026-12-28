# 115 — AFTERLIFE Durable Result Discovery, Restart Recovery Worker, DataStore Budget and Composition Contract

**Date:** 28 December 2026  
**Workstream:** Agent 7 — Persistence and Data Reliability  
**Implementation branch:** `codex/agent7-durable-result-discovery-20261228`  
**Parent:** Agent 7 PR #80, `codex/agent7-transfer-attempt-hardening-2026-12-28`  
**Stacked PR:** [#85 — Agent 7 durable result discovery and restart recovery](https://github.com/enginejank-arch/Afterlife/pull/85)  
**Status:** source implementation and deterministic failure tests committed to the child branch; not merged, Studio-tested, or production-verified.

This is a continuation of Research/114 and cross-references Research/51, /52, /55, /65, /66, /67, /84, /85, /86 and /88, plus the current Agent 1 composition work in Research/109, /111 and /112. It does not authorize a new DataStore schema, reward policy, return retry policy, migration or retention rule.

## 1. Original recovery gap

The immutable MatchResults aggregate already stores the terminal result, reward plan/fingerprint, grant-delivery ledger and per-player return ledger. However, all live dispatch scheduling was tied to process-local service state. After the match server exited, there was no implemented code path to discover all existing result aggregates by MatchId and replay unfinished durable work.

A separate, transactionally dual-written index was not introduced. The result aggregate and its existing DataStore key remain the source of truth.

## 2. Durable key discovery

Added `MatchResultsRepository:ListMatchIds(cursor, pageSize)` using the same DataStore instance that stores the result aggregate.

The method:
1. requires an explicit result-key prefix, reverse-key parser and StandardList budget provider;
2. checks the `StandardList` budget before calling Roblox;
3. calls `ListKeysAsync(prefix, pageSize, cursor, true)`, excluding deleted keys;
4. obtains the current page of `DataStoreKey` instances and reads each `KeyName`;
5. validates that each key starts with the configured prefix;
6. converts the key to a MatchId through the injected parser;
7. round-trips that ID through the canonical configured key builder;
8. fails closed with `RecoveryRequired` on unparseable, wrong-prefix or non-canonical keys;
9. returns MatchIds, the exact next cursor and the `IsFinished` flag.

Roblox documents `ListKeysAsync` as returning `DataStoreKeyPages` whose pages contain `DataStoreKey` Instances. With `excludeDeleted=true`, a page can be empty while still carrying a cursor if deleted keys were skipped; the worker treats this as a continuation page, not end-of-scan.

The cursor is deliberately process-local. A restarted worker starts from the first page again. Re-scanning completed entries is safe because result finalization, reward claims, profile grant fingerprints and return claims are idempotent. This avoids persisting a separate cursor/index that could get out of step with result finalization.

## 3. Explicit results store provider

Added/extended `MatchResultsStoreProvider.lua` to preserve Agent 1's lifecycle contract (`Open`, `GetReadiness`, `GetRepositoryDependencies`, `GetStoreIdentity`, `Destroy`) while adding discovery and budget support. It does not choose store names, scopes, key formats, schema versions or claim lease durations. It requires the composition root to provide the existing Agent 1 fields:
- `StoreName` and `Scope`;
- `KeyPrefix`;
- `SchemaVersion`;
- `ClaimLeaseSeconds`;

and these recovery-specific dependencies:
- `MatchIdFromKey(key)`, the canonical reverse-key parser;
- the existing deterministic `ReturnFailurePolicy`.

The composition root calls `Open()` before using `GetRepositoryDependencies()`. The provider obtains the configured store once, validates GetAsync/UpdateAsync/ListKeysAsync, and returns a repository dependency table with that exact Store instance. It also supplies budget callbacks using the modern enum members:
- `Enum.DataStoreRequestType.StandardRead`;
- `Enum.DataStoreRequestType.StandardWrite`;
- `Enum.DataStoreRequestType.StandardList`.

The provider is deliberately fail-closed if any persistent contract is absent or the store cannot be obtained. No default store, scope, key prefix, parser, schema or lease duration is inserted. Its lifecycle API is compatible with the `Open()/GetReadiness()` provider introduced independently in Agent 1's parallel branch; this child adds the missing reverse-key parser and budget dependencies required for recovery scanning.

## 4. DataStore budget admission

`MatchResultsRepository` now performs the following preflight checks when the provider supplies its budget adapters:
- `GetAsync` and cache-bypassing reads require StandardRead budget;
- `UpdateAsync` requires both StandardRead and StandardWrite budget, because Roblox charges the operation against both categories;
- `ListKeysAsync` requires StandardList budget.

A zero/unavailable budget returns Pending/Unavailable without calling the operation. Non-finite budget values are rejected. Unknown writes remain pending and are reconciled through fresh reads; no successful acknowledgement is fabricated.

These are request-budget snapshots, not reservations. Another coroutine/server-local request can consume budget after the preflight, and Roblox throttling can still happen. The existing pcall and pending/retry behavior remains required. Equivalent admission/observability is still needed for MatchRecordRepository, PlayerDataService and the matchmaking queue repository.

## 5. Recovery worker

Added `MatchResultsRecoveryWorker.lua`.

Constructor contracts:
- one `MatchResultsRepository`;
- the matching `RewardService`;
- optional matching `ReturnToHubCoordinator`;
- injected `ScheduleNextPass(cursor, reasonCode, callback)`;
- explicit bounded page size (1–50) and pages-per-pass (1–20);
- optional, explicit `BuildReturnContext(aggregate)`.

The worker rejects a RewardService or ReturnToHubCoordinator that does not use the exact same repository instance. It scans sequentially and for each aggregate:
1. performs a fresh result read;
2. calls repository aggregate reconciliation;
3. invokes `RewardService:DeliverPending(matchId)`, which consumes the immutable stored RewardPlan and uses durable grant claims/profile fingerprints;
4. if return obligations exist, calls `RecoverClaimedAttempts(matchId)` to reconcile only existing Claimed attempts;
5. optionally invokes `ReconcileReturn` only when a server-side BuildReturnContext adapter has been explicitly injected and returns a context for the exact MatchId.

Without BuildReturnContext, the worker does not construct a new destination context or launch new returns. Pending obligations remain durable. This is important because a restarted server does not hold the prior in-memory MatchRecord and must not invent destination policy or map context.

On StandardRead/StandardWrite/StandardList budget exhaustion, the current page cursor is retained and the worker schedules a pending-recovery pass instead of advancing beyond unprocessed result records. Completed passes schedule a fresh full sweep. Each pass is bounded and sequential. The worker exposes a status snapshot. Repository listing, fresh-read, aggregate-reconciliation and return-reconciliation calls are protected by `pcall`; adapter exceptions become Pending states instead of leaving the worker's `_running` flag stuck. The dispatcher protects reward delivery too. Destruction is checked after yielding adapter boundaries before the next side effect begins.

Worker Destroy returns false with `RecoveryPassStillRunning` while a repository operation is yielding. Once the pass observes shutdown and stops before starting further reward/return mutations, a repeated Destroy returns success. This allows the single shutdown owner to report incomplete work instead of destroying the repository underneath an active worker.

## 6. Recovery scheduler

Added `MatchResultsRecoveryScheduler.lua`. This is intentionally not the finite retry counter used for one specific game operation. The global discovery worker needs two persistent behaviors: page continuation and repeated full-store sweeps.

It requires an explicit versioned config:
- `PageContinuationDelaySeconds`;
- `PendingRecoveryIntervalSeconds`;
- `FullSweepIntervalSeconds`.

The actual delay function and optional cancellation function are injected. Unknown schedule reasons fail closed. At most one callback can be pending per scheduler instance. Destroy cancels the pending callback when possible, and any callback that still fires after destruction is fenced from entering the worker.

No cadence or retry maximum is defaulted in this module.

## 7. Readiness and lifecycle contract

The child branch adds `MatchResultsStoreProvider`, `MatchResultsRecoveryWorker` and `MatchResultsRecoveryScheduler` to MatchPlaceReadinessGate's required module list.

Agent 1's latest PR #69 branch has a deliberately fail-closed MatchPlace startup coordinator. Its current bootstrap still does not construct the full MatchResults/Reward/Return/Gameplay service graph, and it must not start MatchArrivalService while required consumers are missing. This Agent 7 branch does not alter that branch or bypass the gate.

Required composition order when Agent 1 completes the graph:
1. create the explicit MatchResultsStoreProvider;
2. call `provider:Open()`, obtain dependencies through `GetRepositoryDependencies()`, and construct exactly one MatchResultsRepository;
3. inject that same repository instance into MatchResultsService, RewardService, ReturnToHubCoordinator and MatchResultsRecoveryWorker;
4. create MatchResultsRecoveryScheduler from approved versioned cadence configuration;
5. inject `ScheduleNextPass = scheduler:GetCallback()` into the worker;
6. optionally inject BuildReturnContext only when the canonical server-side match/destination context can be safely reconstructed under the already-approved policies;
7. start the recovery worker after its repository/reward/return dependencies are constructed and before MatchArrivalService emits roster completion;
8. register shutdown ownership so the recovery worker stops before its scheduler, then before the shared result repository and dependent services.

The worker and scheduler are not started by this branch's MatchPlaceBootstrap because the full composition root and approved store/return configuration are not present on this branch. This is an integration gate, not permission to use placeholder values.

## 8. Distributed scanning and scaling

Multiple servers may scan the same result store. This can duplicate reads and page enumeration, but it does not duplicate reward effects because each grant is guarded by the durable aggregate claim and the profile-side fingerprint receipt. Return attempts are similarly guarded by ReturnLedger claims and attempt identity.

This implementation does not introduce a global worker lease or global cursor record. Such a lease could reduce redundant scanning at scale, but would itself require an owner-approved store/key/schema/lease contract and recovery behavior. Do not introduce MemoryStore or MessagingService as the durable work index: those mechanisms can be used as wake-up optimizations only, with the DataStore aggregates remaining authoritative.

## 9. Failure-injection coverage

Added/registered:
- `MatchResultsKeyDiscoveryTest.server.lua`: multi-page cursor enumeration, canonical key parsing, deleted-key exclusion, empty StandardList budget, empty StandardRead budget and empty StandardWrite budget.
- `MatchResultsStoreProviderTest.server.lua`: explicit store name/scope/schema/key/lease/failure-policy binding, modern budget enum use, missing config and DataStore acquisition failures.
- `MatchResultsRecoverySchedulerTest.server.lua`: full-sweep/page-continuation/pending intervals, one pending callback, cancellation, synchronous scheduler reentrancy, invalid cadence and unknown reason rejection.
- `MatchResultsRecoveryWorkerTest.server.lua`: bounded paging, fresh aggregate dispatch, return-claim reconciliation without new transfers, same-repository enforcement for reward and return services, budget exhaustion cursor preservation, shutdown during a yielding fresh read, and recovery from throwing list/read adapters without a stuck worker.
- `MatchPlaceReadinessGateTest.server.lua`: provider, worker and scheduler are part of the required module inventory.

Existing MatchResultsRepository and RewardService suites cover commit-then-response-loss, fresh result reconciliation, immutable fingerprints, outbox idempotency and aggregate consistency. The results-reward integration suite now asserts the reward dispatcher uses fresh aggregate reads instead of stale cached snapshots.

## 10. Remaining gates

1. Agent 1 must integrate the provider, single shared repository, worker, scheduler and cleanup order into the real MatchPlace composition root. The current bootstrap remains deliberately blocked.
2. Owner-approved ResultStore name, scope, key prefix/builder/parser, schema version, claim lease, return-failure policy and recovery scheduler cadence must be supplied; this branch does not invent them.
3. Return recovery only reconciles existing claims by default. Any BuildReturnContext and new return dispatch must use the approved destination policy and a canonical, versioned match context.
4. A distributed worker lease/cursor may be needed to limit redundant scans when server counts grow; add only with approved persistent identity/lease policy.
5. The source-side `TeleportInitFailed` path still lacks a durable pre-created failure-event journal. If all bounded failure-record writes fail and the source exits, the callback may not be replayed. A new attempt journal/receipt is a separate persistent schema and must be approved before implementation.
6. Profile v1→v2 rollout, LobbyId-scoped match record history, legacy reward tombstone reconciliation, broad request-budget admission and unified retry policy remain open.
7. Agent 1 owns centralized shutdown. Register worker shutdown before scheduler/repository cleanup. The worker refuses to confirm destruction while a pass remains active.
8. Registered tests have not been executed in Roblox Studio or against live services in this session. A Rojo JSON parse is not execution proof.

## 11. Roblox platform references

- [DataStore: ListKeysAsync](https://create.roblox.com/docs/reference/engine/classes/DataStore) — prefix listing, page size/cursor, deleted-key exclusion and DataStoreKeyPages return type.
- [DataStoreKeyPages](https://create.roblox.com/docs/reference/engine/classes/DataStoreKeyPages) — current page and cursor semantics.
- [DataStoreService](https://create.roblox.com/docs/reference/engine/classes/DataStoreService) — GetRequestBudgetForRequestType.
- [DataStoreRequestType](https://create.roblox.com/docs/reference/engine/enums/DataStoreRequestType) — modern StandardRead, StandardWrite and StandardList request categories.
- [GlobalDataStore:UpdateAsync](https://create.roblox.com/docs/reference/engine/classes/GlobalDataStore) — UpdateAsync read/write budget behavior.
- [DataStore best practices](https://create.roblox.com/docs/cloud-services/data-stores/best-practices) — idempotency, request ordering and retry handling.
- [MemoryStoreService](https://create.roblox.com/docs/cloud-services/memory-stores) — ephemeral, expiring coordination; not the durable result ledger.
- [MessagingService](https://create.roblox.com/docs/cloud-services/cross-server-messaging) — cross-server wake-up/message transport; not a durable work queue.
- [DataModel:BindToClose](https://create.roblox.com/docs/reference/engine/classes/DataModel) — shutdown deadline and parallel callback behavior.

## 12. Related research

- Research/51: durable reward outbox and MatchPlace lifecycle reconciliation.
- Research/84: profile leases, ordered queues, receipt/reward idempotency and shutdown.
- Research/85: MatchBackend single-writer persistence and transfer attempt correlation.
- Research/88: immutable result, reward outbox and per-player return ledger.
- Research/109–112: branch stack reconciliation, startup ordering and per-match runtime composition.
- Research/114: first Agent 7 profile/transfer idempotency and failure-injection implementation.
- Design/Agent7-PersistenceAndDataReliabilityStatus.md: current schemas, recovery semantics and approval gates.
