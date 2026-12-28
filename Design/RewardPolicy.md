# Ruined Season — Versioned RewardPolicy

**Status:** Source implementation exists; production reward definition and authoritative input producer are not configured. No reward amounts are approved by this code.

## Contract

The policy implements:
- `Calculate(finalizedResult, rewardDefinitionVersion) -> status, rewardPlanOrNil, reason`
- `BuildRewardPlan(candidate) -> rewardPlanOrNil, reason, status` for MatchResultsService.

It returns Calculated, Rejected, Conflict, Pending or Unavailable. Missing owner policy or incomplete authoritative result facts do not generate a plan.

## Required versioned definition

Construction requires a complete server-only `Config`:

- `Version`
- `BaseParticipationByRole.Threat/Survivor`: currency and experience amounts.
- `OutcomeBonusesByRole.Threat/Survivor`: amount pair for every supported individual participant outcome.
- `ContributionWeightsByRole.Threat/Survivor`: for each allowed metric, currency/experience per unit and maximum units.
- `MaximumGrantByRole.Threat/Survivor`: maximum currency and experience per participant grant.

No values are defaulted. All nested settings are copied and frozen. Invalid/partial configuration leaves the provider unready.

## Required immutable result facts

Before ordinary rewards can be calculated, the finalized result must carry:

- `ReachedActive`: authoritative boolean. False yields an empty ordinary-grant plan (no consolation). Missing remains Pending.
- A locked roster of exactly one Threat and one to eleven Survivors.
- Per participant: `UserId`, `Role`, `Outcome`, `RewardEligible` (server-validated boolean), `RewardEligibilityReason`, and `ValidatedContribution` metric map.
- Result identity: `MatchId`, `ResultId`, `ResultRevision`, `ResultFingerprint`.

An AFK/meaningful-participation decision is not invented by RewardPolicy. An authoritative eligibility producer must set RewardEligible and explain the decision.

## Deterministic formula

For an eligible participant:

`grant = base participation(role) + individual outcome bonus(role, outcome) + sum(validated metric units × configured role/metric weights)`

The total must stay within the configured per-role caps, and every contribution metric must be explicitly allowed and remain within its configured maximum.

Disconnected participants use the same rules as connected participants; only their immutable individual outcome and validated participation inputs matter. There is no blanket disconnect penalty.

## Grant and plan identity

- GrantId: `MatchId:UserId:RewardDefinitionVersion`.
- Each immutable envelope includes ResultId, ResultRevision, ResultFingerprint, role, individual outcome, eligibility reason, reward definition version and currency/experience deltas.
- An injected deterministic fingerprint function fingerprints each payload and the complete plan. If fingerprint generation is unavailable, calculation is Unavailable.
- Plan grants are sorted by UserId for deterministic ordering, and returned nested tables are frozen.

The policy does not mutate profiles or deliver grants. MatchResultsRepository stores immutable RewardPlan/grant envelopes; RewardService/dispatcher owns delivery and per-grant ledger reconciliation.

## MatchResultsService integration

MatchResultsService calls `BuildRewardPlan(candidate)`. It now distinguishes Pending/Unavailable from invalid plan data and returns without writing the result aggregate when eligibility or result facts are unresolved.

## Outstanding production dependencies

1. Approve and provide reward amounts, outcome bonuses, contribution weights, metric caps and grant caps.
2. Implement authoritative participation/AFK eligibility and immutable contribution snapshots.
3. Extend the final result composition to populate all fields listed above.
4. Provide a stable canonical fingerprint function.
5. Compose RewardPolicy with MatchResultsService and the durable MatchResultsRepository in MatchPlaceBootstrap.
6. Connect durable per-GrantId delivery and profile fingerprint replay, then test reconnect/restart/replay/conflict paths.

## Verification

Twelve deterministic policy test cases and an additional MatchResultsService Pending-status integration test are authored and registered. They have not been executed in Roblox Studio or a live profile/DataStore environment.
