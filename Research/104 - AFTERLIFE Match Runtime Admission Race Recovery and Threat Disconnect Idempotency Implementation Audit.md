# 104 - AFTERLIFE Match Runtime Admission Race Recovery and Threat Disconnect Idempotency Implementation Audit

**Date:** 2026-12-27  
**Branch:** `codex/implementation-objective-interaction-matchplace-v1`  
**Source alignment:** Ported the reviewed runtime change from PR #51 and the dependent disconnect-policy fix from PR #52, then updated the readiness inventory.  
**Review type:** Static GitHub source cross-reference. Tests are registered but not executed.

## 1. Runtime admission race failure modes addressed

The prior MatchRuntimeService had three unsafe behaviours:
- If an admitted roster member left before all profiles loaded, the barrier could remain pending indefinitely.
- If PlayerRemoving fired while InitializeMatch yielded, the departure could be lost because the runtime forwarded departures only after _started.
- Transient startup failures used an unbounded fixed five-second task.delay retry.

The current implementation adds:
- A fail-closed pre-initialization removal ledger. Any departure observed before match initialization invalidates the roster admission and rejects the incomplete roster.
- A pending-removal ledger for departures during the yielding InitializeMatch call. Each pending removal is reconciled through MatchService:HandlePlayerRemoving before StartMatch.
- Immediate removal forwarding after initialization, even while StartMatch has not yet returned.
- A phase check before StartMatch. If departures resolve the match to Results/Returning/Closed during admission, the runtime recognizes the terminal transition and does not attempt an invalid Lobby-only start.
- Retry only for an explicit set of transient role-history/persistence reasons.
- Retry attempt identity and exhaustion delegated to the required MatchStartRetryScheduler. Startup no longer has an unbounded fixed-delay loop.
- Retry cancellation on success and runtime destruction, plus cleanup of pending departure ledgers.

## 2. Bounded MatchStartRetryScheduler

Added `src/server/Services/MatchStartRetryScheduler.lua` as a domain adapter over the existing `BoundedRetryScheduler`.

The scheduler requires injected policy configuration for:
- version;
- retry interval;
- maximum attempts;
- delay scheduling/cancellation dependencies.

No production interval or attempt ceiling was guessed. MatchRuntimeService now requires a StartRetryScheduler with ScheduleStartRetry, GetStatus and CancelMatch methods. The scheduler is also included in MatchPlaceReadinessGate's required module inventory.

**Remaining integration requirement:** MatchPlaceBootstrap does not yet construct MatchRuntimeService or inject MatchStartRetryScheduler. Production configuration for the match-start retry policy remains to be approved and supplied. This increment fixes the runtime service contract; it does not claim that MatchPlace startup now launches matches.

## 3. Threat disconnect idempotency ordering

Ported the PR #52 ordering correction in `MatchService:HandlePlayerRemoving`.

Before the correction, the service committed `DisconnectedUserIds[userId]` before invoking the Threat disconnect policy. If the policy threw or returned an invalid outcome, the method returned failure while leaving the idempotency marker set. A later PlayerRemoving delivery then returned success immediately, permanently suppressing the unresolved Threat disconnect decision.

The marker is now committed only after the injected policy returns one of the allowed match outcomes. A failed/invalid policy result remains retryable. Survivor removal ordering remains unchanged.

This is a correctness fix at the MatchService boundary; it does not approve the actual Threat disconnect/rejoin/AI fallback policy, which remains an owner decision.

## 4. Tests and structural gate

Added and registered:
- `tests/MatchRuntimeServiceTest.server.lua`: verifies a departure during yielding initialization is reconciled before StartMatch and that a pre-initialization departure prevents InitializeMatch.
- `tests/MatchStartRetrySchedulerTest.server.lua`: verifies scheduling, duplicate pending rejection, attempt metadata, callback delivery and attempt-ceiling enforcement.
- Added `MatchStartRetryScheduler` to `MatchPlaceReadinessGate.REQUIRED_MODULES`.

These are authored source tests. They have not been executed in TestEZ/Studio and provide no runtime or multiplayer evidence.

## 5. Cross-reference with current release gates

- Research/67 and PR #50 define MatchPlace startup order, event ownership, one-match-per-reserved-server behaviour and cleanup.
- Research/99 requires complete participant admission, profile barriers, bounded retry, startup rollback and a tested match lifecycle.
- Research/102/103 provide adjacent trusted interaction and gameplay catalog slices; those systems still are not composed by MatchPlaceBootstrap.
- PR #56 provides durable queue and dispatch foundations but has not completed dispatch consumption/composite MatchId creation or production map readiness.
- PR #46 provides results/reward/recovery foundations but does not close service composition, store configuration or client/asset gates.

## 6. Remaining P0 integration work

1. Update MatchPlaceBootstrap to construct all required match services and MatchRuntimeService only after explicit runtime configuration and readiness checks.
2. Supply an approved MatchStartRetryScheduler policy; do not insert provisional production interval/attempt values.
3. Reconcile PR #51 and #52 stacks with the implementation branch and ensure only one authoritative copy of each fix reaches the target branch.
4. Complete MatchPlace composition for MatchService, map loading, role history, hazard/controller, objective, escape, results, rewards, return and shutdown dependencies.
5. Integrate CombatService, SurvivorStateService and ThreatService into the lifecycle; they exist as modules but are not presently owned by MatchService or MatchRuntimeService.
6. Add tests for policy failure retry, participant departure during every lifecycle window, start-retry exhaustion, shutdown during initialization and exact reverse-order cleanup.
7. Execute Luau analysis, TestEZ, Studio and multi-client tests before any readiness gate is marked complete.

## 7. Verification truth

- Runtime admission source: ported to the feature branch.
- Bounded retry adapter: added and registered.
- Threat disconnect idempotency fix: ported.
- MatchPlace readiness inventory: requires the scheduler module.
- JSON: test.project.json parsing and all test path checks are pending final static repository pass after this commit.
- Test execution, Luau parse/type analysis, Roblox Studio, multiplayer, live data/teleport services and deployment: not performed.
- PlaceId sentinels and five-map RuntimeReady=false gates remain unchanged.
