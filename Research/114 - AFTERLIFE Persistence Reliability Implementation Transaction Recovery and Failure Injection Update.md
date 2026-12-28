# 114 — AFTERLIFE Persistence Reliability Implementation, Transaction Recovery and Failure-Injection Update

**Date:** 28 December 2026  
**Workstream:** Agent 7 — Persistence and Data Reliability  
**Repository:** `enginejank-arch/Afterlife`  
**Implementation branch:** `codex/agent7-transfer-attempt-hardening-2026-12-28`  
**Stacked PR:** [#80 — Agent 7 persistence hardening](https://github.com/enginejank-arch/Afterlife/pull/80)  
**Base:** PR #26, `codex/rs-matchplace-results-return-port`  
**Status:** implementation proposed in a draft PR; not merged, Studio-tested or production-verified.

This entry records source-aligned persistence implementation. It does not approve reward formulas, match outcomes, disconnect policy, destination policy, retention periods, or persisted schema migrations.

## 1. Scope and ownership

Agent 7 owns storage mechanics and durable transaction behavior. Agent 1 retains service composition, startup/shutdown lifecycle and integration with the profile-session coordinator. Agent 2 retains match outcome and reward policy semantics. This branch does not change policy values or infer missing owner decisions.

The branch is stacked on the MatchPlace results/return port. It does not alter `main` or rewrite the parallel agents' branches.

## 2. Source findings and implementation

### 2.1 Profile sessions and ordered writes

The stacked port already contains the core profile reliability mechanism:
- one per-UserId FIFO mutation queue;
- one acquisition-specific `LeaseToken` stored with `JobId` and `ExpiresAt`;
- stable lease token reuse across UpdateAsync callback retries;
- lease-token checks on owned mutations, renewal and release;
- old locks without a token treated as legacy occupied locks until expiry, not ownership inferred from JobId;
- bounded profile UpdateAsync retry (three attempts) and a bounded queue.

This branch adds jitter to the existing one-/two-second backoff slots without changing the attempt count, lease duration, queue cap or schema. A deterministic test injects two UpdateAsync errors and confirms the same operation succeeds on the third attempt.

The legacy `GrantRewardTransaction` path previously stored a transaction tombstone without the grant payload. It now stores a normalized payload (`Currency`, `Experience`, `CosmeticId`, and `Stats`) alongside the transaction ID. Exact payload replay is accepted without a second delta. Reuse with a changed payload is a conflict. Historical tombstones without payload evidence fail closed because their original grant cannot safely be inferred.

### 2.2 Match launch, retry, failure and arrival correlation

Added `TransferAttemptCorrelation.lua`. The teleport payload binds a transfer to:
- MatchId, LobbyId, StartToken and PlaceId;
- full-launch generation;
- transfer kind (Launch/Retry);
- per-player retry generation.

Source-side `TeleportInitFailed` reads the fifth event argument, the exact `TeleportOptions`, and verifies its data against the durable transfer record. It does not infer event identity from a current UserId-to-match map.

Destination admission passes the same teleport data to `RecordArrival`. The backend validates the exact identity, roster membership and current attempt counters before persisting arrival. Retry arrivals/failures additionally require the current durable retry claim. Arrival is monotonic; a delayed failure for an arrived participant is rejected. A stale launch/retry callback cannot change a newer attempt.

A participant failure no longer marks the entire match `NotLaunched` merely because every currently observed player failure flag is true. This avoids reopening a full-roster teleport after some players may already have arrived. A verified arrival can restore the launched state for a legacy record that was previously marked `NotLaunched`.

When a source-side failure callback write is pending, the same attempt-fenced UpdateAsync mutation is retried at most three times with capped exponential delay and jitter. Exhaustion is logged as unconfirmed; the code does not claim persistence succeeded.

### 2.3 Unknown-write reconciliation and cache discipline

Added:
- `MatchRecordRepository:ReadFresh(lobbyId)`;
- `MatchResultsRepository:GetResultFresh(matchId)`.

These methods use `DataStoreGetOptions.UseCache = false` and are reserved for uncertain-write recovery. Normal reads remain cache-backed. Match result finalization uses an uncached verification read when an update outcome is pending/unavailable, then compares the durable result and reward-plan identity before treating it as committed.

The repository tests inject both a failure before commit and a commit followed by a lost response. The latter proves that a fresh read can recover the stored record without blindly replaying the write.

### 2.4 Immutable result and reward outbox integration

The existing result aggregate stores an immutable terminal result, reward plan/fingerprint, per-grant delivery ledger and per-player return ledger. The RewardService file in the MatchPlace port did not satisfy the `MatchService` interface (`SetActiveMatch` and `DeliverPending`). This branch restores the durable dispatcher from the result/reward integration source and adds a `ReconcileAggregate` gate before player profile mutation.

The dispatcher consumes the persisted reward plan; it does not calculate reward values or eligibility. A grant claim, profile-side durable fingerprint receipt and aggregate-side acknowledgement use the same stable grant identity. An already-applied grant is not applied a second time. Offline/unloaded players remain pending. A corrupted grant/return ledger blocks profile mutation.

### 2.5 Return transfer reconciliation

The return transport adapter now implements the declared `ReconcileReturnAttempt` contract. `TeleportInitFailed` correlates from the exact event `TeleportOptions` payload (`MatchId`, `ResultId`, `ReturnId`, `ReturnAttemptId`, `UserId`) and then validates against the local attempt snapshot.

The source-side transport snapshot is process-local, while the ReturnLedger claim is durable. When a restart causes the exact claimed attempt to return `NotFound`, the coordinator asks the repository to mark that same attempt `RecoveryRequired` only after its lease has expired. A missing or malformed lease is separately stored as `ReturnClaimLeaseInvalid`. A live lease remains pending. Neither branch automatically re-teleports the participant.

## 3. Persisted contracts inherited from the stacked port

| Record | Existing contract | Reliability properties |
|---|---|---|
| Player profile | DataStore `AFTERLIFE_PlayerProfiles_v1`, key `U_<UserId>`, schema 2 in the stacked port | Revision, profile data, session lock with acquisition token, reward/purchase receipt ledgers |
| Match transfer | DataStore `AFTERLIFE_MatchTransfers_v1`, key `L_<LobbyId>`, record version 1 | StartToken, MatchId, reserved server, roster, per-user arrivals/failures/retry attempts, full-launch attempt counter |
| Result aggregate | Store/key/schema injected through repository dependencies | Immutable result and RewardPlan, GrantDeliveryLedger, ReturnLedger, operation identity and revision |
| Global matchmaking queue | DataStore `RUINED_SEASON_MatchmakingGlobal_v2`, key `Q_GLOBAL`, schema 2 | Worker fence, groups, reservations, durable dispatch outbox and unlock outbox |

The result-store identifier/key/schema, return claim lease, retry schedulers and destination policy are injected. This branch intentionally does not invent them.

The match-transfer record remains LobbyId-keyed and can be replaced when a lobby begins a later match. Durable MatchId-keyed historical retention is not implemented here.

## 4. Recovery semantics

| Observed result | Persistence interpretation |
|---|---|
| Pending | Commit/side-effect outcome is uncertain. Keep the same operation identity and reconcile before replay. |
| Unavailable | Storage or service unavailable. Preserve pending state; do not acknowledge or clear a claim. |
| Rejected | Validation/policy/state precondition failed. Do not retry unchanged input. |
| AlreadyApplied / AlreadyFinalized / AlreadyCompleted | Verify the persisted identity/fingerprint; exact replay is a no-op. Mismatch is conflict/recovery. |
| Conflict | Revision, claim, transaction or attempt changed. Re-read and do not overwrite newer durable state. |
| UnsupportedSchema | Preserve the record and block writes pending an approved migration path. |
| RecoveryRequired | State cannot be automatically resolved without a policy/operator decision. Do not fabricate success or initiate a potentially duplicating side effect. |

## 5. Failure-injection suites

Registered in `test.project.json`:
- `TransferAttemptCorrelationTest.server.lua`: stale/current launch and retry IDs, user roster, duplicate arrival, arrival/failure ordering and terminal-state rejection.
- `MatchBackendFailurePersistenceTest.server.lua`: two injected persistence failures followed by success on the third same-attempt write.
- `PlayerDataServiceRewardIdempotencyTest.server.lua`: bounded profile retry, first grant, exact replay, changed-payload transaction-ID reuse and legacy tombstone without payload evidence.
- `MatchRecordRepositoryTest.server.lua`: pre-commit failure, commit/lost response, no blind write replay and cache-bypassing reconciliation.
- `MatchResultsRepositoryTest.server.lua`: commit/lost response, fresh-read recovery, idempotent finalization, expired return claim and malformed return-claim lease.
- `MatchResultsRewardIntegrationTest.server.lua`: invalid aggregate prevents profile mutation.
- `ReturnTransferBackendTest.server.lua`: exact return-attempt options correlation and mismatched payload rejection.
- `ReturnToHubCoordinatorTest.server.lua`: post-restart `NotFound` with expired claim is durably recovery-required and is not relaunched.

**Execution status:** the Rojo test project parses as valid JSON and includes the test scripts. No GitHub Actions run/status is reported for the PR head. No Studio execution or live DataStore/TeleportService integration pass is claimed.

## 6. Outstanding gates — do not silently automate

1. Add an owner-approved durable global work index/worker to discover unfinished result, reward and return aggregates after their originating match server exits. The current active-match pointer/retry scheduler is process-local.
2. A source-side TeleportInitFailed callback still has no separate durable event outbox. If all three bounded record writes fail before commit and the source process exits, the callback itself may not be replayed. An ambiguous synchronous TeleportAsync exception can similarly leave Pending without a per-player durable failure receipt. Define a bounded reconciliation horizon/attempt expiry contract or durable event-receipt mechanism.
3. Owner-approved recovery policy for `RecoveryRequired` return claims, including late arrival reconciliation and when a new attempt is safe. No automatic relaunch is permitted by this branch.
4. Approve the profile v1-to-v2 rollout, mixed-version compatibility window, old-server drain and rollback procedure before deployment.
5. Approve MatchId-keyed transfer history/index and retention before replacing the current LobbyId record key.
6. Decide how historical reward tombstones without payload evidence are reconciled. Never invent their old grant content.
7. Confirm/approve queue bounds, retry schedules, jitter ranges, retention, DataStore budget admission and per-key ordering across every repository.
8. Agent 1 must integrate the single shutdown coordinator and reconcile this branch with the separate profile shutdown/failure-propagation work (PR #29).
9. Run all registered tests in the actual Studio/Rojo test environment, then stage DataStore and TeleportService crash/failure integration tests.

## 7. Roblox platform references

- [DataStore caching and versioning](https://create.roblox.com/docs/cloud-services/data-stores/versioning-listing-and-caching) — `GetAsync` local cache behavior and `UseCache = false`.
- [DataStore best practices](https://create.roblox.com/docs/cloud-services/data-stores/best-practices) — ordered operations, idempotency and UpdateAsync transform constraints.
- [DataStore errors and limits](https://create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits) — request budget and queue/throttling behavior.
- [TeleportService API](https://create.roblox.com/docs/reference/engine/classes/TeleportService) — TeleportAsync and TeleportInitFailed.
- [TeleportOptions API](https://create.roblox.com/docs/reference/engine/classes/TeleportOptions) — attempt TeleportData retrieval.
- [DataModel API](https://create.roblox.com/docs/reference/engine/classes/DataModel) — bounded shutdown/BindToClose constraints.

## 8. Related work

- PR #18: durable immutable result repository source.
- PR #19: result/reward/return integration source.
- PR #26: MatchPlace results/return port; parent of this stacked PR.
- PR #29: profile shutdown/failure propagation, requiring Agent 1 lifecycle coordination.
- [Design/Agent7-PersistenceAndDataReliabilityStatus.md](../Design/Agent7-PersistenceAndDataReliabilityStatus.md): implementation inventory, record schemas and detailed recovery matrix.
