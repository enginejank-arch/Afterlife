# 112 - AFTERLIFE Per-Match Gameplay Runtime Ownership and Admission Barrier

**Date:** 2026-12-28  
**Branch:** `codex/afterlife-policy-results-port-v1`  
**Scope:** Add a lifecycle owner for the per-match gameplay service graph and make MatchRuntimeService wait for it before starting the match.  
**Verification:** Source fetched back; test project JSON parsed and new suites registered. No test execution, Luau analysis, Rojo build, Studio or runtime verification is claimed.

## 1. Architectural gap

The MatchPlace bootstrap had no concrete owner for per-match gameplay services. Several domains (InventoryService, ResourceService, CraftingService, ShelterService, CombatService, ThreatService and map-specific adapters) require the final MatchId, MapId and MapVersion. These values are not available until MatchService.InitializeMatch has validated the durable roster and loaded the selected map.

Constructing these services at server boot would either invent a MatchId or create unscoped shared state. Constructing them after StartMatch would allow active gameplay before its required systems exist.

## 2. Implemented GameplayRuntimeService

Added `src/server/Services/GameplayRuntimeService.lua`:

- Requires an explicit `CreateRuntime` factory; no default gameplay graph is fabricated.
- Validates the match record against the authoritative MatchService snapshot (MatchId, MapId, Lobby phase and MapVersion).
- Creates exactly one per-match runtime per reserved server.
- Starts the returned runtime before reporting readiness.
- Treats duplicate initialization for the same MatchId as idempotent.
- Rejects a second MatchId in the same reserved server, including after the first graph has been destroyed.
- Unwinds partially created runtimes when Start fails.
- Retains the runtime if Destroy fails, allowing cleanup retry.
- Exposes GetReadiness and DestroyMatch.

The factory must return a runtime with explicit Start and Destroy methods. It will be responsible for constructing the actual Inventory/Resource/Crafting/Shelter/Combat/Threat/map-adapter graph from the validated manifest and approved configuration.

## 3. MatchRuntimeService integration

MatchRuntimeService now:
- Requires GameplayRuntimeService.InitializeMatch and DestroyMatch.
- Initializes the gameplay graph after MatchService.InitializeMatch and before StartMatch.
- Treats an explicit GameplayRuntimePending result as retryable through the bounded MatchStartRetryScheduler.
- Tracks gameplay initialization separately from MatchService initialization.
- Queues player departures while either match initialization or gameplay graph initialization is in flight, then reconciles departures before StartMatch.
- Destroys the per-match gameplay graph during MatchRuntimeService cleanup.

This prevents the match from entering its active phase before the per-match gameplay dependencies are ready.

## 4. Readiness and tests

- Added GameplayRuntimeService to MatchPlaceReadinessGate's required module inventory.
- Registered GameplayRuntimeServiceTest for authoritative context validation, one-match ownership, idempotent initialization, readiness, cleanup and partial-start unwind.
- Updated MatchRuntimeServiceTest fixtures to provide the required gameplay runtime dependency, including a departure during a yielding gameplay graph initialization.
- Updated readiness tests to require the new module.

## 5. Remaining factory/composition work

The actual `CreateRuntime` factory is not yet implemented or wired in MatchPlaceBootstrap. It must:
- read the selected map's compiled, version-pinned manifest;
- validate all item/resource/recipe/shelter/threat catalogs against the same MapVersion bundle;
- construct InventoryService with explicit weight/ledger limits and role eligibility;
- construct ResourceService with trusted collector validation and node definitions;
- construct CraftingService with phase/station/player validation and the compiled recipe catalog;
- construct ShelterService with validated build zones, placement/repair/damage policies and compensation adapter;
- construct CombatService and SurvivorStateService with explicit approved tuning;
- construct ThreatService and map-specific hazard/controller adapters;
- connect trusted interaction adapters to ObjectiveService without allowing client-owned progress;
- start services in dependency order and destroy them in reverse order;
- return a readiness report that records exact catalog versions and constructed domains.

No item weights, yields, crafting costs, shelter health, damage, cooldowns, range, resource caps or map coordinates are invented in this lifecycle wrapper.

## 6. Current bootstrap state

MatchPlaceBootstrap now requires a complete runtime composition set before it starts ProfileSessionService, MatchRuntimeService, MatchSnapshotPublisher, MonetizationService or MatchArrivalService. GameplayRuntimeService is a required runtime instance but the bootstrap does not yet construct it because the CreateRuntime factory is missing. Startup therefore remains deliberately blocked before MatchArrivalService starts.

## 7. Cross-reference

- Research/50 and Research/67: service graph ownership, startup/cleanup order and match lifecycle.
- Research/56, Research/57 and Research/69: objective, inventory/resource/crafting/shelter transaction boundaries.
- Research/89: trusted interaction and atomic domain transaction contract.
- Research/104–107: movement validation, resource collection, crafting and shelter implementations.
- Research/109–111: branch reconciliation, policy/results port and MatchPlace startup gate.
- Roblox Creator Hub client/server security and server authority:
  https://create.roblox.com/docs/scripting/security/client-server-boundary
  https://create.roblox.com/docs/projects/server-authority

## 8. Verification truth

The lifecycle wrapper, MatchRuntimeService integration, test source and Rojo registration are committed. The test project JSON parses and the test is registered. No tests have been executed; no successful gameplay graph construction, MatchPlace runtime, Studio deployment, multiplayer, publishing or human playtest is claimed.
