# 109 - AFTERLIFE Git Branch Stack Reconciliation, Composition Dependencies and Integration Safety Audit

**Date:** 2026-12-28  
**Scope:** Reconcile active implementation branches before composing the production MatchPlace runtime.  
**Method:** GitHub branch-to-branch commit comparisons, source fetches of MatchPlaceBootstrap, MatchPlaceReadinessGate, MatchService, MatchRuntimeService and service constructors.  
**Execution boundary:** Repository/source audit only. No branch merge, rebase, cherry-pick, Studio deployment, Luau analysis or runtime verification performed.

## 1. Executive finding

The implementation work is distributed across parallel feature stacks with material divergence. The repository has useful completed modules, but there is no single validated integration head containing all required P0 result/reward/return policies, current MatchPlace/client work and the later gameplay service implementations.

Do not merge the parallel stacks blindly and do not start production MatchPlace composition against a partial dependency graph.

## 2. Branch comparison evidence

### 2.1 MatchPlace client stack versus policy/results stack

Compared:
- `codex/rs-survivor-client-experience`
- `codex/rs-policy-results-stack-on-threat-orchestrator`

GitHub comparison reported **diverged**:
- 72 commits ahead on the policy/results branch relative to the comparison base;
- 34 commits behind relative to the other branch;
- a shared merge base exists, but the branch tips contain distinct changes.

The policy/results branch contains important modules/changes absent from the inspected client-stack snapshot, including:
- RewardPolicy;
- DisconnectPolicy;
- SurvivorVictoryPolicy;
- MatchResultsStoreProvider;
- ResultRetryScheduler, RewardRetryScheduler and ReturnRetryScheduler;
- ReturnFailurePolicy;
- BoundedRetryScheduler;
- ThreatService and ThreatAbilityCatalog;
- MatchResultsRepository/Service and RewardService corrections.

This is not a safe fast-forward. File-level and API-level reconciliation is required.

### 2.2 Manifest compiler stack versus client stack

Compared:
- `codex/rs-survivor-client-experience`
- `codex/rs-matchplace-manifest-compiler-integration`

GitHub comparison reported the manifest-compiler branch is **53 commits behind** the client stack with no ahead commits. The client branch therefore contains later history relative to that branch, including later ports/fixes. Do not reapply the old manifest branch wholesale.

### 2.3 Shelter/gameplay stack versus manifest compiler stack

Compared:
- `codex/rs-matchplace-manifest-compiler-integration`
- `codex/afterlife-shelter-service-f3`

GitHub comparison reported **diverged**:
- 69 commits ahead on the Shelter branch;
- 324 commits behind relative to the manifest compiler branch.

The Shelter branch contains substantial gameplay source and Research/104–107, but its history is not a simple child of the current manifest/compiler head. Port by module/API ownership and reconcile duplicated fixes; do not merge the branch tip blindly.

### 2.4 Snapshot publisher branch versus moving client base

Compared:
- base `codex/rs-survivor-client-experience`
- head `codex/afterlife-match-snapshot-publisher-v1`

At audit time GitHub reported:
- snapshot publisher branch: 23 commits ahead;
- 22 commits behind the current base;
- diverged status because the base branch moved after the feature branch was created.

PR #65 remains a draft child of PR #62. It must be rebased/reconciled against the current parent head before merge. Do not force-merge it.

## 3. Concrete composition blockers

### 3.1 Readiness inventory versus available source

The inspected MatchPlaceReadinessGate requires a large module inventory, including MatchResultsStoreProvider and multiple result/reward/return policy modules.

The inspected client branch did not contain `MatchResultsStoreProvider.lua` at the required path, while the policy/results branch does. The gate correctly fails closed when required modules are absent. Module names in a gate are not proof the module source exists or is constructed.

### 3.2 MatchService dependency contract

The current MatchService constructor requires, at minimum:
- Players and validated Config;
- RoleService and MapLoader;
- MapHazardService and WildfireSpreadService;
- DisasterEffectCatalog and MonsterEffectCatalog;
- ObjectiveService and RewardService;
- MatchResultsService and ReturnToHubCoordinator;
- ResultRetry scheduling function;
- DisconnectPolicy function.

It also subscribes to ReturnReady and ReturnCompleted signals during construction. A partial constructor call cannot be safely patched by adding only the missing publisher.

### 3.3 MatchRuntimeService event ordering

MatchRuntimeService depends on Players, MatchArrivalService, ProfileSessionService and MatchService. The approved lifecycle contract requires consumers to subscribe to RosterCompleted, ProfileLoaded and PlayerRemoving before MatchArrivalService starts producing final admission events.

The snapshot publisher must also start before admission can reach match start. MatchArrivalService remains the final producer in the startup order.

### 3.4 Owner/configuration gates

The following must remain explicit inputs and must not be fabricated:
- production LobbyPlaceId and MatchPlaceId;
- MatchResultsStoreProvider store/key/schema/claim lease;
- RewardPolicy values and definition version;
- DisconnectPolicy and SurvivorVictoryPolicy approvals;
- result/reward/return retry intervals and attempt ceilings;
- return destination allowlist/configuration;
- all five map version bundles and RuntimeReady promotion.

The five map catalog entries remain design-only/runtime-not-ready. A complete code graph must continue to fail closed until approved maps and production configuration exist.

## 4. Integration order selected

1. Freeze source ownership for the MatchPlace service graph and identify canonical source commit per module.
2. Reconcile the policy/results branch into the current client/manifest stack at file/API level; specifically resolve MatchService, MatchRuntimeService, SurvivorStateService, RewardService, MatchResultsRepository and readiness gate changes.
3. Reconcile gameplay PR #54/#57/#58/#59/#60/#61 stacks. Port the newest reviewed module versions and avoid duplicate application of PR #51/#52/#53 fixes already ported in PR #59.
4. Build one integration branch from the reconciled head; do not merge any child PR independently of its parent.
5. Implement a MatchPlace composition root that constructs every required service, starts consumers before MatchArrivalService, and unwinds in reverse order through the single ShutdownCoordinator.
6. Start MatchSnapshotPublisher after MatchService exists but before MatchArrivalService can admit the final roster.
7. Verify all required module presence, constructor contracts, startup subscriptions, reverse-order cleanup and failure propagation.
8. Only then proceed to production map assets and domain snapshot/intent wiring.

## 5. Next concrete implementation task

The next coding task is a **canonical MatchPlace integration branch**, not another isolated gameplay service:

- identify exact parent/base commits for PR #46 and PR #62;
- reconcile their overlapping MatchService/MatchRuntimeService/readiness/config/test changes;
- carry forward PR #65's phase revision and publisher without losing policy/results functionality;
- incorporate the latest Research/102–107 gameplay modules after API reconciliation;
- add a source inventory script/report so readiness requirements are checked against actual tracked ModuleScripts;
- retain fail-closed startup until production PlaceIds and all map version bundles are approved.

No owner policy value is to be inferred merely to make the bootstrap start.

## 6. Roblox platform cross-reference

The composition plan remains aligned with official Roblox platform boundaries:

- RemoteEvents are server/client communication primitives, not authorization. Server-side validation remains mandatory. https://create.roblox.com/docs/scripting/events/remote
- The server remains authoritative for match state; clients consume server snapshots and submit only validated inputs. https://create.roblox.com/docs/projects/server-authority
- DataStores are durable persistence; MemoryStores are the appropriate temporary cross-server substrate for high-throughput matchmaking state. https://create.roblox.com/docs/cloud-services/data-stores-vs-memory-stores
- TeleportAsync is the server-side place transfer API; transfer uncertainty and admission are still handled by the durable backend/arrival state machine. https://create.roblox.com/docs/projects/teleport

## 7. Evidence limits

Branch comparisons prove commit graph divergence and changed-file sets, not that any code compiles or works. Source fetches establish presence and visible constructor contracts only. No tests, Luau analysis, Studio execution, live service calls, multiplayer tests, publish, deployment or human playtesting were performed in this audit.
