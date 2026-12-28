# Ruined Season — ReturnFailurePolicy

**Status:** Implemented as a versioned, configuration-driven pure evaluator; production failure classes are not yet configured or verified.

## Purpose

MatchResultsRepository invokes the return failure policy inside its DataStore UpdateAsync transform. The evaluator therefore must be deterministic, pure, non-yielding and stable for the lifetime of the repository instance.

## Configuration

The module requires an explicit configuration:

- `Version`: non-empty policy version.
- `Rules`: a non-empty map keyed by approved failure class.
- Each rule must state `Retryable` and positive-integer `MaximumAttempts`.

No failure class or retry ceiling is assumed by the implementation. Missing rules are not guessed.

## API

`ReturnFailurePolicy.CreateEvaluator(config)` returns `evaluator, nil` or `nil, reason`.

The evaluator accepts `(failureClass, attemptCount, claimedEntry)`:

- Explicit terminal class -> `false, nil`.
- Explicit retryable class below its configured attempt ceiling -> `true, nil`.
- Explicit retryable class at/above its ceiling -> `false, nil`.
- Unknown class or mismatched/non-Claimed ledger attempt -> `nil, stableReason`.

The repository treats a non-boolean policy result as Pending, preserving the ledger rather than guessing.

## Verification

Eight deterministic tests are authored and registered. They cover explicit rules, retry ceilings, terminal classes, unclassified errors, stale attempts, immutable rule snapshots and validation. They have not been executed in Roblox Studio or against a live DataStore.

## Integration

Pass the evaluator returned by CreateEvaluator as MatchResultsRepository's ReturnFailurePolicy constructor dependency. Current server configuration does not yet contain the approved failure-class rules, so production construction remains intentionally blocked.
