# AFTERLIFE Reward Outbox Aggregate Integrity and Claim Lease Validation

**Date:** 2026-12-28  
**Workstream:** Agent 2 — results, rewards and recovery  
**Implementation:** `src/server/Services/RewardService.lua`  
**Tests:** `tests/RewardServiceTest.server.lua`, `tests/MatchResultsRewardIntegrationTest.server.lua`

## Source finding

The durable reward dispatcher already guarded grants with claim identities, claim leases, exact payload fingerprints, profile-side idempotent application and a durable ledger. It also deliberately retained ambiguous claims until lease expiry so that a later worker could replay the same GrantId and PayloadFingerprint.

However, `DeliverPending` previously checked only that `RewardPlan.Grants` and `GrantDeliveryLedger` were tables before iterating plan grants. A malformed aggregate could contain a mismatched result/plan identity, missing or orphan ledger entries, duplicate grants, an incorrectly addressed payload, or an incomplete ClaimLease row. Processing only the plan's listed grants could then miss orphaned ledger obligations and report a misleading completion summary.

## Implemented aggregate validation

Before any claim attempt or profile mutation, `RewardService` now validates:

1. Aggregate MatchId and positive RecordRevision.
2. Result identity: MatchId, ResultId, ResultRevision, ResultFingerprint.
3. A dense, bounded 2–12 participant array with unique positive UserIds and canonical Threat/Survivor roles.
4. RewardPlan identity: MatchId, ResultId, ResultRevision and ResultFingerprint must match the immutable Result; plan ID, version and fingerprint must be present.
5. A dense grant array bounded by participant count, with unique GrantIds and one grant per participant under the current RewardPolicy contract.
6. Exact set equality between reward-plan grants and delivery-ledger keys; missing and orphan rows are rejected.
7. Grant identity and payload cross-checks: participant membership, role, MatchId, ResultId, ResultRevision, ResultFingerprint, RewardDefinitionVersion and PayloadFingerprint.
8. Ledger identity/state consistency: Pending has no claim; Claimed has a non-empty claim identity, finite deadline and positive attempt count; Applied has a valid profile revision and no active lease; Conflict has a reason and no active lease.

Malformed aggregates return `RecoveryRequired` before claiming a grant or applying anything to a profile. The validator does not repair or guess at corrupt ledger state.

## Regression coverage and fixture reconciliation

`RewardServiceTest` now verifies:
- RewardPlan/Result identity mismatch is rejected before claim/profile mutation.
- Orphan and missing grant-ledger entries are rejected.
- An incomplete Claimed identity/deadline is rejected rather than silently overwritten.
- Existing lease replay, transient release, ambiguous outcome, profile conflict and reconnect behavior continue to use stable grant identity/fingerprint semantics.

`MatchResultsRewardIntegrationTest` was updated from obsolete constructor and retry fields to the current `RewardRetryScheduler` / `ClaimLeaseSeconds` contract and repository operations (`ClaimGrant`, `MarkGrantApplied`, `MarkGrantConflict`, `ReleaseGrantClaim`). Its assertions now use the current DeliveryPending summary and stable GrantId ledger key.

## Roblox platform cross-reference

- [DataStore best practices](https://create.roblox.com/docs/cloud-services/data-stores/best-practices): use UpdateAsync for shared mutable records, keep operations ordered per key, bound retries with backoff/jitter, and reconcile unknown write outcomes.
- [GlobalDataStore:UpdateAsync](https://create.roblox.com/docs/reference/engine/classes/GlobalDataStore): transform callbacks can be invoked multiple times and cannot yield; transforms must be deterministic and safe under re-execution.
- [Data stores](https://create.roblox.com/docs/cloud-services/data-stores): server-only persistence and pcall-based failure handling.
- [Securing the client-server boundary](https://create.roblox.com/docs/scripting/security/client-server-boundary): client requests cannot dictate progression, outcomes or arbitrary instance mutations. Reward facts must originate from server-owned result and contribution records.
- [Network ownership](https://create.roblox.com/docs/physics/network-ownership): client-controlled physics and touch signals are not authoritative proof of an effect or contribution.

The platform guidance reinforces the existing design; these sources do not replace the need for live DataStore and profile-session tests.

## Verification and remaining boundaries

The branch has a pinned Luau/Rojo GitHub Actions workflow. Its completed runs verify Luau compilation, three Rojo project builds and registered test source paths. The workflow does not execute TestEZ scripts or live Roblox services.

No reward amounts, eligibility thresholds, contribution weights, claim lease durations or retry values are introduced by this change. Those remain injected, versioned and approval-gated. The implementation's single-grant-per-user contract is the current RewardPolicy shape, not an owner-approved economy value.

No Roblox Studio, multiplayer, live DataStore/ProfileSession, TeleportService, publish or deployment evidence is claimed.

## Verification checkpoint — 28 December 2026

This reward outbox hardening is present on Agent 2 source head `6e405fbcfe231fb0241a045218e2c45c8568cc66`. GitHub Actions [run #52271252571](https://github.com/enginejank-arch/Afterlife/actions/runs/52271252571) passed pinned Luau CLI 0.751 compilation, Rojo 7.8.1 builds for all three projects, and registration/path validation for 53 unique server test suites. The workflow is static compilation/build validation; it does not execute TestEZ or Roblox Studio, and it is not production DataStore verification.

## Latest source and validation checkpoint

Agent 2 PR #66 head `c08fd08cb76e2e7d30c71a225172d0866be030db` includes 53 registered server suites. GitHub Actions [run #52271605496](https://github.com/enginejank-arch/Afterlife/actions/runs/52271605496) passed Luau CLI 0.751 compilation, Rojo 7.8.1 builds for default/match/test projects, and unique registration/path validation. The workflow does not execute TestEZ, Studio, or live DataStore operations.
