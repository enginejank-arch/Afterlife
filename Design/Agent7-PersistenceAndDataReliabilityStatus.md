# Agent 7 — Persistence and Data Reliability Status

**Repository:** `enginejank-arch/Afterlife`  
**Work branch:** `codex/agent7-durable-result-discovery-20261228`  
**Stacked parent:** Agent 7 PR #80 (`codex/agent7-transfer-attempt-hardening-2026-12-28`), itself stacked on the open MatchPlace port PR #26  
**Scope:** persistence mechanics, transaction identity, attempt correlation, durable recovery, and failure-injection coverage.  
**Status:** implementation is committed to the child branch; not merged, Studio-tested or production-signed-off.

## 1. Ownership boundaries

This branch is intentionally stacked on the current MatchPlace results/return port instead of changing `main` or the other agents' branches.

- **Agent 1:** runtime composition, service lifecycle, shutdown orchestration, and integration of the port.
- **Agent 2:** result/outcome semantics, reward eligibility and reward values, disconnect policy, and related game policy.
- **Agent 7:** durable storage mechanics, lease and transaction identity, idempotency, attempt correlation, persistence failure handling, and failure tests.

No reward amounts, reward eligibility, outcome thresholds, disconnect decisions, destination allowlists, or owner-controlled policy values are introduced in this work. Policy and storage-provider dependencies remain injected. Unknown or conflicting state remains fail-closed.

## 2. Changes in this branch

### 2.1 Transfer attempt correlation

Added `src/server/Services/TransferAttemptCorrelation.lua` and wired it into `MatchBackend` and `MatchArrivalService`.

The source-side teleport payload carries the persisted attempt identity:

- `MatchId`, `LobbyId`, `StartToken`, and `PlaceId`
- `TransferKind` (`Launch` or `Retry`)
- `LaunchAttemptNumber`
- Per-player `PlayerAttemptNumbers`

The payload is a correlation hint, not authority. Before recording a failure or arrival, the server compares it with the current durable match record and verifies roster membership, the exact start token, launch generation, and per-player retry counter. A retry also requires the matching durable retry claim. An arrival is monotonic and dominates a delayed failure for the same attempt. Duplicate arrival acknowledgement remains idempotent after the retry claim has been cleared.

`TeleportInitFailed` now uses the fifth `teleportOptions` argument and reads the associated teleport data. It no longer infers which match failed from a UserId-only process-local mapping. A stale failure cannot reset the whole match to `NotLaunched`; recovery stays attached to the failed participant and the durable retry protocol. The pre-teleport missing-player branch remains a distinct safe case because no teleport call has yet been made.

The destination admission path passes the same attempt data into `RecordArrival`. The backend validates it against the durable record before counting the player as arrived.

A source-side failure acknowledgement retries the same attempt-fenced `UpdateAsync` up to three times with capped exponential backoff and jitter. This is safe to replay because the transform is idempotent for the same attempt; it cannot mutate a later launch/retry generation. If all three attempts fail, the failure remains unconfirmed and is logged as pending.

### 2.2 Unknown-write reconciliation reads

Added cache-bypassing read methods for explicitly uncertain writes:

- `MatchRecordRepository:ReadFresh(lobbyId)`
- `MatchResultsRepository:GetResultFresh(matchId)`

The result finalization path uses the fresh read after a `Pending` or `Unavailable` finalization result before deciding whether the immutable result was committed. Normal read paths retain their normal cache behavior. Fresh reads must remain a recovery-only operation because they consume DataStore request budget.

### 2.3 Reward outbox dispatch and idempotency

The MatchPlace port's `RewardService` file did not implement the methods required by its `MatchService` integration (`SetActiveMatch` and `DeliverPending`). It still contained the earlier direct reward-policy path. This branch restores the durable dispatcher from the result/reward integration source branch. It consumes only the immutable `RewardPlan` already stored with the result; it does not compute reward amounts.

Before delivering, the dispatcher asks the result repository to reconcile the immutable result and its grant/return ledgers. A mismatch blocks profile mutation. Grant delivery is:

1. Read the immutable grant and its durable outbox entry.
2. Skip already-applied grants and preserve offline/unloaded participants as pending.
3. Claim the grant with a claim identity and lease.
4. Apply the profile delta under the currently loaded profile session.
5. Confirm the durable grant ledger using the same claim identity.
6. Leave uncertain work pending for the injected retry scheduler, or surface a fingerprint mismatch as recovery-required.

`PlayerDataService:ApplyDurableRewardGrant` persists the grant ID and payload fingerprint atomically with the profile delta. A repeated identical grant is a no-op; reusing the grant ID with a different fingerprint is a conflict.

The older `GrantRewardTransaction` API is also hardened. It stores the normalized reward payload with its transaction tombstone and accepts replay only when the exact payload matches. Old tombstones with no payload evidence fail closed rather than being assumed equivalent.

### 2.4 Return transfer event identity

`ReturnTransferBackend:OnTeleportInitFailed` now obtains `ReturnId`, `ReturnAttemptId`, `MatchId`, `ResultId`, and `UserId` from the exact event `TeleportOptions` payload, then checks the matching local attempt snapshot. It no longer chooses an attempt from a mutable current-attempt-by-UserId pointer. The backend exposes the declared `ReconcileReturnAttempt` adapter method, and `ReturnToHubCoordinator` uses that contract to inspect the exact attempt.

When the coordinator sees `NotFound` for a still-claimed attempt, it asks the repository to mark that exact attempt `RecoveryRequired` after the durable claim lease has expired. A missing or malformed claim lease is separately recorded as `ReturnClaimLeaseInvalid`, not treated as proof of expiry. The state change is guarded by MatchId, UserId, ReturnAttemptId, and aggregate revision. It does not retry or relaunch. The recovery reason and attempt ID remain durable for an operator/owner-approved recovery procedure.

### 2.5 Restart-safe discovery of terminal result aggregates

Added `MatchResultsStoreProvider.lua`, `MatchResultsRecoveryWorker.lua`, and `MatchResultsRecoveryScheduler.lua`.

The discovery path does not add a second DataStore index or alter the existing result key/schema contract. It enumerates the same configured result store that owns the immutable result aggregate:

- `ListKeysAsync(ResultKeyPrefix, pageSize, cursor, true)` excludes deleted keys.
- Every returned `DataStoreKey.KeyName` is decoded through the injected `MatchIdFromResultKey` parser and round-tripped through the canonical `KeyBuilder`. Prefix, parser or key mismatches fail closed as `RecoveryRequired`.
- Pages and cursors are bounded. Empty pages with a continuation cursor are valid; the worker continues instead of treating an empty page as end-of-scan.
- The worker reads each aggregate fresh, validates it through `ReconcileAggregate`, and calls the existing idempotent `RewardService:DeliverPending`. Grant claims, profile-side fingerprints and aggregate acknowledgements remain the source of duplicate protection.
- The worker and RewardService/ReturnToHubCoordinator must share the exact same repository instance. Constructor assertions reject competing repository objects.
- Return recovery inspects only existing `Claimed` entries. It can record exact failed attempts or expired ambiguous claims as `RecoveryRequired`; it does not create a new return attempt by default. A new attempt can only be considered when an explicitly injected `BuildReturnContext` reconstructs an authoritative match context and the already-approved return policy accepts it.
- The worker is sequential and bounded by injected `PageSize` and `MaxPagesPerPass`. It preserves the current page cursor when the read/write/list budget is exhausted, then resumes that page.
- `MatchResultsRecoveryScheduler` uses separate injected delays for page continuation, pending/budget recovery, and complete-store sweeps. It does not reuse a finite retry counter for periodic discovery and does not invent cadence values.
- Repository listing, fresh reads, aggregate reconciliation and return reconciliation are protected against adapter exceptions; a failed dependency leaves the worker pending rather than stuck in `_running`. Worker destruction returns an incomplete result while a pass is still yielding. It stops before beginning further reward or return work once shutdown is requested.

`MatchResultsStoreProvider` preserves Agent 1's lifecycle API (`Open`, `GetReadiness`, `GetRepositoryDependencies`, `GetStoreIdentity`, `Destroy`) and requires the explicit `StoreName`, `Scope`, `KeyPrefix`, `SchemaVersion` and `ClaimLeaseSeconds` values. Recovery additionally requires `MatchIdFromKey` and the deterministic `ReturnFailurePolicy`. The provider must be opened before repository dependencies are retrieved. It derives the canonical key as `KeyPrefix .. MatchId` and injects Roblox's modern `StandardRead`, `StandardWrite` and `StandardList` request-budget queries. No store name, scope, schema, key prefix/parser, claim duration or policy is defaulted.

`MatchResultsRepository` now checks:
- `StandardRead` before `GetAsync`/fresh reads;
- both `StandardRead` and `StandardWrite` before `UpdateAsync`;
- `StandardList` before `ListKeysAsync`.

These are preflight checks, not atomic budget reservations. Other concurrent work can consume budget after a check, and Roblox throttling can still occur. The repository preserves Pending/Unavailable semantics and never reports a deferred write as committed.

The readiness gate now requires `MatchResultsStoreProvider`, `MatchResultsRecoveryWorker`, and `MatchResultsRecoveryScheduler`. The child branch contains the modules and tests, but Agent 1's separate MatchPlace composition branch still needs to construct and start them after the shared result/reward/return services exist and before MatchArrivalService can publish final admission.

## 3. Persisted record contracts found in the port

These describe code currently present in the stacked base/branch. They are not approval to migrate or deploy them to production.

### 3.1 Player profile

- DataStore name: `AFTERLIFE_PlayerProfiles_v1`
- Key: `U_<UserId>`
- Profile `SchemaVersion`: `2` in the port
- Relevant fields: `Revision`, `Currency`, `Experience`, `Stats`, `OwnedCosmetics`, `EquippedCosmetics`, `RewardTransactions`, `DurableRewardGrants`, `Receipts`, `SessionLock`, `LastUpdatedAt`.
- New session locks contain `JobId`, acquisition-specific `LeaseToken`, and `ExpiresAt`.
- Reward tombstones retain the normalized payload or a grant payload fingerprint, so duplicate delivery can distinguish same-payload replay from transaction-ID reuse.

The profile normalizer can read older records and defaults missing fields, but it preserves active legacy locks with no lease token until expiry. It does not infer ownership from `JobId` alone. A schema-2 write in this branch is still a proposed integration change; production rollout needs an approved mixed-version plan and old-server drain.

### 3.2 Match transfer record

- DataStore name: `AFTERLIFE_MatchTransfers_v1`
- Key: `L_<LobbyId>`
- Existing transfer record version: `1`
- Relevant fields: `LobbyId`, `StartToken`, `MatchId`, `PlaceId`, `ReservedServerId`, `MapId`, `RosterUserIds`, `Roster`, `Arrivals`, `FailedUserIds`, `RetryingUserIds`, `RetryAttempts`, `LaunchAttempts`, `State`, timestamps.

The repository preserves the legacy store/key/record shape for this port phase. The launch/retry attempt fields are durable in that record. The new teleport payload binds each failure/arrival to those persisted fields rather than introducing a new DataStore schema.

The current key is lobby-scoped, not match-history-scoped. Reuse of a lobby can replace a terminal transfer record; durable historical retention requires an owner-approved key/index migration.

### 3.3 Immutable match result and transaction aggregate

The result repository receives its `Store`, `KeyBuilder`, `SchemaVersion`, `ClaimLeaseSeconds`, and return-failure policy as injected dependencies. This branch intentionally does not invent the DataStore name, key format, schema version, claim duration, or retry policy.

The aggregate contains:

- `SchemaVersion`, `MatchId`, `RecordRevision`, `CreatedAt`, and `UpdatedAt`
- Immutable `Result` with result identity/fingerprint and definition/revision fields
- Immutable `RewardPlan` with its fingerprint and grant payload fingerprints
- `GrantDeliveryLedger`, indexed by grant ID, with pending/claimed/applied/conflict state and claim metadata
- `ReturnLedger`, indexed by user ID, with return identity, attempt identity, claim metadata, state, and verified arrival metadata
- `FinalizeOperationId`

Finalization is atomic for the result, reward plan, and initial grant ledger. Repeated matching finalization is idempotent; a different result or reward-plan fingerprint conflicts and does not overwrite the terminal record.

### 3.4 Matchmaking queue and dispatch outboxes

The port's queue repository uses:

- DataStore name: `RUINED_SEASON_MatchmakingGlobal_v2`
- Key: `Q_GLOBAL`
- Queue-state `SchemaVersion`: `2`
- Fields: `Revision`, `Groups`, `Reservations`, `DispatchOutbox`, `UnlockOutbox`, and `WorkerLease` (`OwnerId`, `Fence`, `LeaseUntil`).

The queue worker is fenced by a durable worker lease. Reservation commits create durable dispatch outbox entries; aborts create durable unlock outbox entries. Acknowledgements are written back to the queue ledger. Messaging is a wake-up signal only; the queue ledger is the source of truth after restart.

Existing bounds in code include 128 queue groups, 32 reservations, 64 dispatch outbox entries, 64 unlock outbox entries, and 24 members per group. The existing 24-hour terminal-retention constant also needs owner confirmation; no retention change is made here.

## 4. Recovery contract

The persistence layer must distinguish business rejection from an unknown or unavailable persistence outcome.

| Outcome | Required handling |
|---|---|
| `Pending` | The write/transport may have committed, but confirmation is incomplete. Preserve the transaction identity, read the authoritative record when appropriate, and reconcile before replay. Never mint a new identity or repeat a non-idempotent side effect just because the response was lost. |
| `Unavailable` | The service or backing store cannot currently be used. Do not clear durable state, acknowledge work, or infer failure. Return/retain pending work for the injected retry policy. |
| `Rejected` | The request violates identity, validation, policy, or state preconditions. Do not retry unchanged input. Preserve the existing record and surface the rejection. |
| `AlreadyApplied` / `AlreadyFinalized` / `AlreadyCompleted` | Verify the stored transaction/result/attempt identity and payload fingerprint. Treat an exact match as successful replay without applying the delta a second time; treat mismatches as conflict/recovery-required. |
| `Conflict` | A revision, claim, result fingerprint, grant fingerprint, or attempt identity no longer matches. Do not overwrite the newer durable state. Re-read and reconcile; do not silently retry the stale transform. |
| `UnsupportedSchema` | Preserve the stored record unchanged and block writes until a migration/compatibility path is approved. |
| `RecoveryRequired` | Durable data is inconsistent or the external side effect cannot safely be determined. Stop automatic mutation and require an explicit recovery policy/operator decision. |

### Crash-point behavior

- **Profile grant before write:** retry under the same grant ID and fingerprint.
- **Profile grant commits but the response is lost:** retrying the same grant is safe because the profile tombstone and delta are written atomically; the existing fingerprint makes the replay a no-op.
- **Profile grant commits but aggregate acknowledgement is lost:** after the outbox claim expires, the same grant is replayed; the profile reports the same fingerprint as already applied, then the aggregate can be acknowledged.
- **Result finalization commits but the response is lost:** use `GetResultFresh` to verify the stored result and reward-plan fingerprints before reporting success.
- **Match transfer request returns an uncertain result:** keep the launch claim in its pending state; use fresh record reads and attempt-scoped arrival/failure reconciliation. Do not infer that an entire match failed from a participant failure callback.
- **Failure callback write is throttled or unavailable:** retry the same durable attempt mutation up to three times with bounded backoff/jitter. If all attempts fail, do not claim the callback was persisted; durable event replay/outbox recovery remains an open integration gate.
- **Late transfer failure after arrival or a newer attempt:** reject it because arrival is monotonic or the attempt generation no longer matches.
- **Return transfer launch is uncertain:** keep the durable return claim while its lease is live. If the transport snapshot is still `NotFound` after claim expiry, persist `RecoveryRequired` for that exact attempt. Do not relaunch solely because the process-local attempt snapshot is missing.

## 5. Failure-injection tests added or extended

Registered in `test.project.json`:

- `TransferAttemptCorrelationTest.server.lua`: current and stale full-launch/retry identities, roster membership, start/match identity, duplicate arrival, arrival-over-failure ordering, terminal-state rejection, missing record fields.
- `MatchBackendFailurePersistenceTest.server.lua`: two injected write failures followed by successful attempt-fenced failure acknowledgement.
- `PlayerDataServiceRewardIdempotencyTest.server.lua`: first application, exact replay, changed-payload reuse of a transaction ID, legacy tombstone without payload evidence, and injected bounded UpdateAsync retry.
- `MatchRecordRepositoryTest.server.lua`: pre-commit failure, commit-then-lost-response, no blind second write, and cache-bypassing reconciliation.
- `MatchResultsRepositoryTest.server.lua`: commit-then-lost-response, fresh read, idempotent re-finalization, no duplicate revision, expired return claim, and malformed claim-lease recovery.
- `MatchResultsRewardIntegrationTest.server.lua`: invalid aggregate blocks profile mutation before grant delivery; reward dispatcher uses fresh aggregate reads.
- `MatchResultsKeyDiscoveryTest.server.lua`: multi-page canonical key discovery, deleted-key exclusion, and StandardList/Read/Write budget gates.
- `MatchResultsStoreProviderTest.server.lua`: provider lifecycle compatibility, explicit store identity, parser/policy requirements, and modern request-budget adapters.
- `MatchResultsRecoverySchedulerTest.server.lua`: separately injected full-sweep/page/pending cadence, single callback, cancellation, synchronous callback and unknown-reason behavior.
- `MatchResultsRecoveryWorkerTest.server.lua`: bounded paging, pending return visibility, shared repository assertions, budget cursor preservation, shutdown draining, and throwing adapter containment.
- `ReturnTransferBackendTest.server.lua`: mismatched return attempt data is ignored; existing stale-event test remains.

Existing repository, return, queue, matchmaking, and readiness-gate suites are retained. These tests are authored and registered; they have **not** been executed in Roblox Studio or against live Roblox DataStores/TeleportService in this work session. A registered Rojo project is not proof of an executed test run.

## 6. Open reliability gates — fail closed

The work order is not complete until these are resolved:

1. **Runtime integration of durable result discovery.** The child branch now enumerates the existing result store through `ListKeysAsync`, with canonical key parsing, cursor paging, request-budget gates, an explicit store provider, recovery worker and injected sweep scheduler. No second index DataStore or schema migration is introduced. Agent 1 must wire one provider/repository instance into MatchResultsService, RewardService, ReturnToHubCoordinator and the worker; add the worker/scheduler to bootstrap ownership and shutdown order; and supply the owner-approved store/key/schema/claim/retry configuration. Until that composition is complete, no automatic cross-server replay is running. Per-grant and per-return claims preserve correctness if multiple servers scan simultaneously, but duplicate scan cost is not coordinated by a global worker lease.
2. **Return attempt recovery after process loss.** The ReturnLedger persists the return attempt and claim lease, while ReturnTransferBackend's detailed launch/failure snapshot is process-local. After a restart, `GetAttemptStatus` can return `NotFound`; this branch now persists `RecoveryRequired` once that exact attempt's claim lease expires, and separately flags a missing/invalid lease as `ReturnClaimLeaseInvalid`. An owner-approved policy is still required to decide whether/when to issue another attempt and how to reconcile possible late arrival. Do not change this into automatic relaunch without approval.
3. **Profile schema rollout.** Schema version 2 is present in the stacked port but not released on `main`. Approve the migration plan, mixed-version compatibility window, old-server drain, and rollback behavior before production rollout.
4. **Match record history.** The transfer store remains one record per LobbyId. Approve a versioned MatchId-keyed history/index and retention policy before changing the existing key contract.
5. **Legacy reward records.** Old `RewardTransactions` entries without payload evidence are now treated as ambiguous by the legacy grant API. Decide whether/how to reconcile known historical records; do not infer their original payloads.
6. **Retry policy and cross-repository DataStore budget controls.** `PlayerDataService` currently has three UpdateAsync attempts with jittered waits bounded by the existing one- and two-second backoff slots, a 32-waiter per-user queue, a 120-second profile lease, and an eight-pass profile acquisition loop. The new results provider supplies `StandardRead`, `StandardWrite` and `StandardList` budget callbacks; `MatchResultsRepository` preflights read, write and key-list requests and returns Pending when the corresponding budget is empty. Those checks are not reservations and do not replace pcall/retry/error handling. `MatchRecordRepository`, queue storage and all profile operations still need a consistent measured budget-admission review. Approve retry counts, backoff/jitter, queue limits, and per-key ordering consistently before changing their constants.
7. **Queue retention and schema changes.** The matchmaking queue is already version 2 and uses a durable outbox/worker fence; confirm its existing retention and capacity constants, schema compatibility, and recovery worker behavior before changing these persistent contracts.
8. **Shutdown orchestration.** The port's PlayerDataService waits for a bounded drain but its return value does not prove every queued persistence operation was drained. PlayerProfileSessionService also has its own release lifecycle. Agent 1 owns the single shutdown coordinator and integration with the separate profile-shutdown work; Agent 7 should not create a competing lifecycle owner.
9. **DataStore queue behavior under production load.** Roblox DataStore request queues are finite; UpdateAsync consumes read and write request budget. The result repository now performs budget preflight for standard reads, writes and key listing, but the checks are snapshots rather than reservations. Extend measured admission/observability to the other repositories without turning throttling into successful acknowledgements.
10. **Transfer failure callback durability after exhausted retries.** The source-side `TeleportInitFailed` handler retries its attempt-fenced failure write three times with jitter. If every attempt fails before commit and the source process exits, the callback itself has no separate durable event outbox and may not be replayed. Similarly, an ambiguous synchronous `TeleportAsync` exception can leave the transfer state pending without a durable per-player failure receipt. An owner-approved attempt-expiry/reconciliation policy or durable failure-event receipt is still required; never infer full-match failure or automatically relaunch from an absent callback.
11. **Studio and live-service verification.** Run the registered suites in the actual Rojo/Studio test environment, then run staged DataStore and TeleportService integration tests. No live-service or Studio pass is claimed here.

## 7. Roblox platform constraints to preserve

- Keep `UpdateAsync` transforms deterministic, non-yielding, and safe if Roblox invokes them again.
- Preserve per-key operation ordering. A delayed older retry must not overwrite a newer state.
- Use cache-bypassing reads only when resolving an uncertain write; they spend request budget.
- Treat TeleportData as untrusted input. Compare it with server-side durable records and validate source/destination/roster identity.
- A successful TeleportAsync request is not the same as a verified destination arrival.
- Keep shutdown work within Roblox's bounded BindToClose window and coordinate it centrally rather than starting competing service shutdown loops.

## 8. Related work and handoff

- PR #18 is the durable immutable result repository source.
- PR #19 is the result/reward/return integration source; its durable RewardService is restored into this branch.
- PR #26 is the MatchPlace results/return port and the base of this stacked change.
- PR #29 is a separate profile shutdown/failure-propagation effort. It needs Agent 1's lifecycle coordination before integration.
- `Research/114 - AFTERLIFE Persistence Reliability Implementation Transaction Recovery and Failure Injection Update.md` records the initial transfer/profile hardening phase.
- [PR #85](https://github.com/enginejank-arch/Afterlife/pull/85) contains the durable result discovery/recovery worker continuation, stacked on Agent 7 PR #80.
- `Research/115 - AFTERLIFE Durable Result Discovery Restart Recovery Worker DataStore Budget and Composition Contract.md` records the global result discovery implementation and its remaining runtime composition gates.

This branch does not merge or rewrite those PRs. The next merge target is the MatchPlace port branch; production/main integration remains dependent on the open approval and verification gates above.
