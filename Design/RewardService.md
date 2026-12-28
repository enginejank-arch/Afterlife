# Ruined Season — Durable RewardService

**Status:** Source implementation on PR #46; not yet constructed by MatchPlaceBootstrap or Studio-verified.

## Ownership

- MatchResultsRepository owns the immutable result, immutable reward plan and per-GrantId delivery ledger.
- RewardService orchestrates claim → profile transaction → ledger completion. It does not calculate or modify grant amounts.
- PlayerDataService owns profile loading/lease validation and fingerprint-idempotent durable grant transactions.
- RewardRetryScheduler owns bounded delayed retry callbacks.
- MatchService remains the owner of the match result and calls `SetActiveMatch` followed by `DeliverPending`.

## Delivery transaction

For each immutable plan grant:

1. Read the current aggregate and delivery ledger.
2. Skip Applied entries; stop on Conflict.
3. Resolve the participant from the server Players service. Offline participants remain Pending and receive a bounded per-grant retry.
4. Claim the grant through `MatchResultsRepository:ClaimGrant` using a unique server claim identity and exact RecordRevision.
5. Load the same GrantId and PayloadFingerprint from the immutable RewardPlan; reject any mismatch.
6. Apply the unchanged payload through `PlayerDataService:ApplyDurableRewardGrant(player, envelope)`.
7. Complete the claim using `MarkGrantApplied(..., profileRevision, claimedRecordRevision)`.
8. If profile persistence fails, release only the matching claim through `ReleaseGrantClaim` and schedule a bounded retry. If the profile transaction may already have applied, retain the claim until lease expiry and replay the same fingerprint safely.
9. Fingerprint conflicts become durable Conflict entries, not retryable errors.

The profile-side GrantId/fingerprint makes duplicate delivery idempotent. The repository's claim identity and revision checks prevent a stale worker from releasing or completing another worker's claim.

## Retry contract

RewardService requires:
- a configured ClaimLeaseSeconds;
- a RewardRetryScheduler with explicit version, interval and maximum attempts;
- the retry interval to be greater than or equal to the claim lease interval;
- a working MatchResultsRepository and PlayerDataService.

The scheduler never decides reward eligibility and does not change durable grant state. The service only retries a bounded callback; the ledger is the source of truth.

## Profile reacquisition

`RewardService:OnProfileLoaded(player)` checks active match aggregates and re-drives pending grants for that user. MatchRuntimeService forwards ProfileLoaded events to this hook when the reward service is injected.

## Integration status and limitations

The implementation is not constructed in the current MatchPlaceBootstrap. Production RewardDefinition, store identity, claim lease, retry policy and canonical fingerprint are still unconfigured. MatchPlace composition, shutdown/outbox reconciliation and cross-server outstanding-grant recovery remain outstanding.

Tests are authored and registered; no Roblox Studio, profile DataStore, multiplayer, or deployment result is claimed.
