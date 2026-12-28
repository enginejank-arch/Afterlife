# 111 - AFTERLIFE MatchPlace Startup Composition Gate and Admission Producer Ordering

**Date:** 2026-12-28  
**Branch:** `codex/afterlife-policy-results-port-v1`  
**Scope:** Prevent a partial MatchPlace bootstrap from admitting players before gameplay/runtime consumers exist.  
**Verification:** Source fetched back; test project JSON parsed and the startup coordinator suite registered. No TestEZ, Luau analysis, Rojo build, Studio or runtime execution is claimed.

## 1. Defect identified

The inspected MatchPlaceBootstrap constructed and started:
- PlayerDataService;
- MatchArrivalService;
- PlayerProfileSessionService;
- MonetizationService.

It then started MatchArrivalService without constructing MatchService, MatchRuntimeService or MatchSnapshotPublisher. MatchArrivalService can emit RosterCompleted, but there was no complete consumer chain to initialize the match or publish authoritative client state. This is a composition defect, not merely a missing UI.

## 2. Implemented safety boundary

Added `MatchPlaceStartupCoordinator.lua`:
- validates the complete required service set before starting any service;
- enforces that the configured admission producer (MatchArrivalService) is the final startup step;
- starts consumers before the producer that can emit final roster admission;
- records successful starts;
- stops at the first failed service and returns a named failure reason;
- supports reverse-order cleanup of started services.

The fixed startup order is:
1. PlayerProfileSessionService;
2. MatchRuntimeService;
3. MatchSnapshotPublisher;
4. MonetizationService;
5. MatchArrivalService.

The required composition set additionally includes MatchService, MatchResultsService, RewardService, ReturnToHubCoordinator and GameplayRuntimeService. These are dependencies that must exist before admission is allowed even though they do not all expose a Start method.

## 3. MatchPlaceBootstrap change

The bootstrap now delegates lifecycle startup to MatchPlaceStartupCoordinator instead of starting ProfileSessionService, MonetizationService and MatchArrivalService independently.

The inspected bootstrap does not yet construct MatchService, MatchRuntimeService, MatchSnapshotPublisher, MatchResultsService, RewardService, ReturnToHubCoordinator or GameplayRuntimeService. Therefore the coordinator intentionally returns `RequiredCompositionServicesMissing` before starting any of the currently constructed profile, monetization or arrival services.

This is a deliberate fail-closed state. It prevents a partial reserved server from appearing operational or admitting a roster that has no gameplay runtime consumer.

Cleanup order was also corrected to destroy MatchArrivalService before its upstream profile/session dependencies, and to destroy any future runtime/publisher/gameplay services before their dependencies.

## 4. Regression coverage

Added `MatchPlaceStartupCoordinatorTest.server.lua` and registered it in `test.project.json`. The suite covers:
- missing composition dependencies block all startup side effects;
- complete graph starts consumers in the prescribed order;
- Destroy reverses the successful start order;
- a failed consumer prevents MatchArrivalService from starting.

The readiness gate now requires MatchPlaceStartupCoordinator, and its structural test asserts that requirement. The coordinator contract suite also verifies that the admission producer cannot be configured anywhere except the final startup position.

## 5. Remaining implementation work

This coordinator does not construct the service graph. The next task remains the real composition root:
- build MatchResultsStoreProvider from explicit store configuration;
- build MatchResultsRepository and policy adapters;
- build RewardPolicy/RewardService/MatchResultsService and retry schedulers;
- build ReturnTransferBackend/ReturnToHubCoordinator;
- build map, role, objective, hazard, combat, survivor and threat services;
- construct MatchService with its exact dependencies;
- construct MatchRuntimeService with MatchStartRetryScheduler and RewardService;
- construct MatchSnapshotPublisher with explicit MatchConfigVersion;
- construct GameplayRuntimeService for per-match inventory/resource/crafting/shelter/threat graph;
- inject all services into the coordinator;
- keep MatchArrivalService last.

No placeholder store names, lease durations, reward values, policy approvals, map versions or PlaceIds are introduced.

## 6. Owner/configuration blockers

- LobbyPlaceId/MatchPlaceId remain zero sentinels. The two place IDs previously identified as Rookery Fairgrounds and The Hollow Forest are map-place references, not an explicit LobbyPlace/MatchPlace mapping.
- MatchResultsStore configuration is absent.
- RewardDefinition and numeric grant rules are absent/unapproved.
- DisconnectPolicy/SurvivorVictoryPolicy candidate versions require owner approval.
- Return failure classifications, retry intervals/ceilings and destination allowlist require explicit configuration.
- All five map bundles remain RuntimeReady=false.

## 7. Cross-reference

- Research/50 and Research/67: MatchPlace service graph, event ordering, shutdown and lifecycle contract.
- Research/86 and Research/88: profile/reward/result/return recovery.
- Research/99: ordered release gates.
- Research/109: branch divergence and safe integration stack.
- Research/110: ported policy/results modules and bounded admission recovery.
- Roblox Creator Hub RemoteEvents and client-server security: server-owned state and server-side validation remain mandatory.
  https://create.roblox.com/docs/scripting/events/remote
  https://create.roblox.com/docs/scripting/security/client-server-boundary

## 8. Verification truth

The bootstrap and coordinator source are committed on this feature branch. The test project JSON parses, and the new test is registered. Tests have not been executed. No claim of a successful MatchPlace runtime, Studio deployment, published experience, multiplayer test or human playtest is made.
