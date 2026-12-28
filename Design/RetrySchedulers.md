# Ruined Season — Bounded Retry Schedulers

**Status:** Implemented as three adapters over a shared injected scheduler core; production policy configuration and runtime composition remain pending.

## Core invariants

- Every scheduler requires a versioned policy, positive interval and explicit maximum retry callback count.
- No attempt ceiling or delay is defaulted.
- The core deduplicates active work by stable key and rejects stale/non-increasing attempt numbers.
- A failed timer creation does not consume the attempt number.
- Cancellation invalidates the callback token before attempting host timer cancellation.
- Destruction suppresses outstanding callbacks and is idempotent.
- Callback failures are recorded as status diagnostics; they do not cause the scheduler to create an unapproved retry.

## Adapters

### ResultRetryScheduler

Matches `MatchService`'s function shape:

`ScheduleResultRetry(matchId, outcome, callback) -> scheduled, reason`

One pending outcome is allowed per MatchId. A conflicting outcome is rejected. `GetCallback()` returns a bound closure suitable for MatchService dependency injection. `CancelMatch()` cancels and clears the retry state.

### RewardRetryScheduler

Uses an independent key for each MatchId + GrantId:

`ScheduleRewardRetry(matchId, grantId, attempt, callback) -> scheduled, reason`

One participant's grant recovery does not block another participant. It exposes per-grant status and cancellation. The eventual reward dispatcher must pass the durable grant's attempt identity and remain the owner of whether a grant is retryable.

### ReturnRetryScheduler

Matches `ReturnToHubCoordinator`'s function shape:

`ScheduleRetry(matchId, attempt, callback) -> scheduled, reason`

The coordinator retains ownership of per-match reconciliation logic and its attempt counter. `GetCallback()` returns a bound closure for injection.

## Configuration

Each adapter receives its own versioned policy config with `IntervalSeconds` and `MaximumAttempts`. These are maximum scheduled callback attempts, not permission to retry unknown transfer outcomes or create a new ReturnAttemptId while the prior attempt is uncertain.

The current configuration marks RewardRecovery/TransferRecovery values provisional and has no separately approved ResultRecovery configuration. The adapters do not silently reuse those provisional values. Runtime composition remains unavailable until the required owner-approved policy config is supplied.

## Verification

Nine deterministic tests use an injected timer queue and cover config validation, asynchronous scheduling, deduplication, stale attempts, schedule failure, adapter signatures, per-grant isolation, cancellation and destruction. They are authored and registered, not executed in Studio.
