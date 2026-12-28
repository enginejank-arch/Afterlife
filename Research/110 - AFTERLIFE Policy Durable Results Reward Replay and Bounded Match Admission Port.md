# 110 - AFTERLIFE Policy, Durable Results, Reward Replay and Bounded Match Admission Port

**Date:** 2026-12-28  
**Branch:** `codex/afterlife-policy-results-port-v1`  
**Source stacks reconciled:** `codex/rs-policy-results-stack-on-threat-orchestrator` (PR #46 stack) and `codex/rs-match-runtime-admission-race` (PR #51 stack), ported onto the MatchPlace/client snapshot branch.  
**Verification boundary:** GitHub source fetched back and statically reviewed. Tests are authored/registered, not executed. No Luau type analysis, TestEZ, Rojo build, Studio/runtime, multiplayer, live DataStore/Teleport, publish or deployment success is claimed.

## 1. Purpose

Research/109 established that the MatchPlace client/gameplay stack and policy/results stack had diverged. This tranche ports missing P0 policy/results modules into a child integration branch while preserving the newer MatchRuntimeService admission-race fixes from PR #51. It is a source reconciliation step, not a completed composition root.

## 2. Source modules ported

New source modules from the policy/results stack:

- `BoundedRetryScheduler.lua`
- `DisconnectPolicy.lua`
- `MatchResultsStoreProvider.lua`
- `ResultRetryScheduler.lua`
- `ReturnFailurePolicy.lua`
- `ReturnRetryScheduler.lua`
- `RewardPolicy.lua`
- `RewardRetryScheduler.lua`
- `SurvivorVictoryPolicy.lua`
- `ThreatAbilityCatalog.lua`
- `ThreatService.lua`

Updated source modules:

- `MatchResultsRepository.lua` — adds claim-identity and expected-revision guarded `ReleaseGrantClaim`, allowing only a matching transiently failed claim to return to Pending.
- `MatchResultsService.lua` — preserves Pending/Unavailable when RewardPolicy cannot yet build a complete reward plan; it does not falsely classify incomplete reward facts as a permanent invalid result.
- `RewardService.lua` — ports the durable RewardPlan outbox dispatcher. It claims immutable GrantId, applies the exact PayloadFingerprint through the active profile session, completes the durable grant ledger, and retains ambiguous outcomes for lease-safe replay.
- `SurvivorStateService.lua` — adds explicit pending and terminal disconnect transitions.
- `MatchRuntimeService.lua` — ports PR #51 bounded match-start retries, pre-start roster-loss abort, in-flight departure reconciliation and phase revalidation; retains profile-load-triggered reward replay through `RewardService:OnProfileLoaded`.
- `MatchStartRetryScheduler.lua` — bounded retry adapter over BoundedRetryScheduler.
- `MatchPlaceReadinessGate.lua` — requires BoundedRetryScheduler, MatchStartRetryScheduler and ThreatAbilityCatalog in addition to the previously required modules.

## 3. Tests ported and registered

New suites:
- DisconnectPolicyTest
- MatchResultsStoreProviderTest
- RetrySchedulersTest
- ReturnFailurePolicyTest
- RewardPolicyTest
- RewardServiceTest
- SurvivorVictoryPolicyTest
- ThreatAbilityCatalogTest
- ThreatServiceTest
- MatchRuntimeServiceTest
- MatchStartRetrySchedulerTest

Updated suites:
- MatchResultsRepositoryTest
- MatchResultsRewardIntegrationTest
- SurvivorStateServiceTest
- MatchPlaceReadinessGateTest

The Rojo test project JSON parses and registers the new suites. This is source registration only; no suite has been run in Roblox Studio/TestEZ.

## 4. Cross-reference and implementation rationale

- PR #46 introduced the durable RewardPlan outbox, immutable result/reward foundation, versioned policies and ThreatService.
- PR #51 fixed MatchRuntimeService admission races and replaced unbounded fixed-delay retry with a bounded scheduler adapter.
- PR #59 contains later objective/resource compiler and match-admission fixes that must be reconciled with these ports rather than overwritten.
- PR #65 contains the server MatchSnapshotPublisher, monotonic PhaseRevision and client defensive domain snapshot reader; it remains a draft child in the client stack.
- Research/86 defines consumer-before-producer startup and pre-start roster-loss recovery.
- Research/88 defines immutable result, reward outbox and per-player return ledger.
- Research/99 defines release gates and owner approval boundaries.
- Research/109 records the branch divergence and safe integration order.

## 5. Safety and owner decision boundaries

The port does not activate unapproved policy values. The following remain explicit and fail-closed:
- RewardPolicy numeric grants, contribution caps and eligibility definitions;
- DisconnectPolicy and SurvivorVictoryPolicy owner approval and version selection;
- result store name/scope/key prefix/schema/claim lease;
- retry versions, intervals and attempt ceilings;
- return destination allowlist and failure-class mapping;
- threat ability cooldown/range/resource/effect tuning and asset bundles.

ThreatAbilityCatalog entries remain DesignOnly / NumericTuningApproved=false until owner approval and map/version bundle readiness. The presence of ThreatService does not make any map runtime-ready.

## 6. Remaining integration blockers

1. MatchPlaceBootstrap still does not construct the complete MatchService/MatchRuntimeService/results/reward/return graph.
2. The bootstrap must inject the new MatchStartRetryScheduler and RewardService into MatchRuntimeService, and start MatchRuntimeService and MatchSnapshotPublisher before MatchArrivalService.
3. MatchService still requires explicit adapters/catalogs and owner-approved policies; SurvivorStateService must become the canonical participant/outcome owner rather than maintaining duplicate mutable survivor counts.
4. MatchResultsStoreProvider still needs explicit production/test store configuration; no store identity or lease values are invented.
5. The MatchRecordRepository / MatchBackend migration boundary and composite MatchId phase gate remain governed by the approved migration plan; do not improvise Phase B.
6. All five maps remain RuntimeReady=false; production PlaceIds remain zero sentinels.
7. Full client intent routing and domain snapshot publication remain gated on domain-owned payload schemas.

## 7. Next work order

1. Reconcile MatchService and MatchRuntimeService exact constructor contracts against the new policy/results modules and the latest objective/resource/shelter stack.
2. Build the MatchPlace composition root with explicit injected config and reverse-order cleanup.
3. Start RewardService/MatchResultsService/ReturnToHubCoordinator and publisher before admission production; keep MatchArrivalService last.
4. Wire SurvivorStateService and DisconnectPolicy into one canonical participant lifecycle; remove duplicate ActiveSurvivorCount ownership.
5. Integrate approved map manifest and server interaction/resource/craft/shelter adapters.
6. Add a source inventory check for every readiness-gate module and every Rojo mapping.
7. Proceed to map assets and domain client UX only after composition and owner decisions are resolved.

## 8. Verification truth

The source files were copied/updated through GitHub and fetched back for static presence/contract checks. `test.project.json` parses and the new test paths are registered. No tests were executed; no Luau parser/typecheck, Rojo build, Studio execution, live service, multiplayer, publish or deployment is claimed.
