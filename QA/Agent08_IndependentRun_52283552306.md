# Agent 08 — independent QA run 52283552306

**Project:** Ruin Season / Afterlife  
**Date:** 2026-12-28  
**QA owner:** Agent 08 — QA, Validation & Release Engineering  
**Source integration head:** `bf07114fc4321769acb75017489cfd4249b243c6`  
**QA head tested:** `21b7dd2789abdff94a74c9ebcd8f6546069558bb`  
**Workflow:** [AFTERLIFE QA run 357](https://github.com/enginejank-arch/Afterlife/actions/runs/52283552306)  
**Decision:** **FAIL / RELEASE NO-GO.**

## 1. Gate summary

| Gate | Result | Evidence |
|---|---|---|
| Project mapping / inventory | PASS | 83 registered scripts = 83 source scripts; 85 test-project mappings; no duplicates/missing paths |
| Required coverage contracts | PASS | All required coverage entries present |
| Luau syntax | FAIL | 229/230 files compiled; `MapResourceDefinitionCompiler.lua` has a syntax error at line 30 |
| Rojo builds | PASS | Default/Junction, MatchPlace and isolated test projects |
| Advisory diagnostics | Completed | Advisory only |
| Lune execution | FAIL | 50 passed, 17 failed, 16 blocked (83 total) |
| Studio / Team Test | NOT RUN | No Roblox engine evidence |
| Isolated-universe services | NOT RUN | No DataStore, MessagingService, MarketplaceService or TeleportService evidence |
| Production readiness | NOT READY | External configuration, content and owner-policy gates remain open |

Lune runner: lune-test 0.3.2 / Lune 0.11.2. It uses Roblox API emulation, not Studio. Test artifact `afterlife-qa-lune-tests`, ID `18043219284`. Inventory artifact: `18044414400`. Syntax artifact: `18045136644`. Rojo builds passed in job `161688...` of run 357.

## 2. OD-070 focused verification

Owner approval is documented in Obsidian vault PR [#107](https://github.com/enginejank-arch/obsidian-afterlife/pull/107). The PR remains open; vault `main` has not yet incorporated OD-070 into the canonical decision register. Keep source/vault synchronization open until it merges.

The tested source includes role-independent party eligibility:
- party admission and identity remain atomic;
- any party member may be selected as the sole human Threat Controller;
- other party members remain Survivors;
- final authoritative roster determines role assignment;
- 2–12 total players, exactly one Threat and 1–11 Survivors remain enforced.

Four OD-070-focused tests passed:
- `MatchServiceInitialRoleEligibilityTest.server.lua`
- `MatchmakingPolicyTest.server.lua`
- `PartyContinuityPolicyTest.server.lua`
- `ResultBuilderValidatorTest.server.lua`, including Agent 08's explicit two-member premade-party 1v1 result with one Threat and one Survivor.

Only test/documentation code was modified by Agent 08. No gameplay service was changed.

## 3. Luau syntax blocker

The official compiler attempted 230 files; 229 passed and one failed:

`src/server/Services/MapResourceDefinitionCompiler.lua:30`

The continuation line `is confined to server-authored map contexts...` is missing its `--` comment prefix. The compiler parses it as code and reports multiple SyntaxErrors, including “Incomplete statement” and “Expected identifier”.

This was routed to the map owner in a comment on [PR #79](https://github.com/enginejank-arch/Afterlife/pull/79), with exact run/job evidence. It remains unresolved in this run. A syntax failure is a hard release blocker even if the Lune runner executes other suites.

## 4. Exact Lune classifications

| Classification | Count |
|---|---:|
| Passed | 50 |
| Failed — source syntax | 1 |
| Failed — assertion / contract | 10 |
| Failed — runtime | 5 |
| Failed — table freeze / immutability | 1 |
| Blocked — unsupported fake Instance class | 14 |
| Blocked — scheduler emulation | 2 |
| **Total** | **83** |

### 4.1 Assertion / contract failures

- `GameplayRuntimeFactoryTest.server.lua` — auxiliary service creation failed because `MapTemplateUnavailableForResourceCompilation`.
- `MapInteractionManifestResolverTest.server.lua` — fake instance lacked `IsDescendantOf`.
- `MapLoaderRuntimeReadinessTest.server.lua` — spawn placement test attempted to call a nil value.
- `MatchBackendTransferAttemptTest.server.lua` — failed-player retries expected true, got false.
- `MatchResultsRepositoryTest.server.lua` — expected `UnexpectedGrantLedgerEntry`, got `GrantLedgerSetMismatch`.
- `MatchResultsRewardIntegrationTest.server.lua` — durable reward delivery expected `Complete`, got `Unavailable`.
- `MovementValidatorTest.server.lua` — vertical movement expected no error, got `InvalidPosition`.
- `RewardPolicyTest.server.lua` — expected `ContributionMetricOutOfRange:ObjectivesCompleted`, got `ContributionMetricOutOfRange:ObjectiveContributions`.
- `RewardServiceTest.server.lua` — expected `Complete`, got `RecoveryRequired`.
- `ThreatAbilityAllRoutesTest.server.lua` — Hollow Forest Echo Howl reservation expected `Succeeded`, got `Rejected`.

### 4.2 Runtime failures

- `MatchClientPublicationCoordinatorTest.server.lua` — attempted to index nil with `Connect` at line 431.
- `MatchServiceResultHandoffTest.server.lua` — missing `GetOutcomeSnapshot` method at `MatchService.lua:244`.
- `MatchSnapshotPublisherTest.server.lua` — immutable spatial value-type contract failed.
- `SurvivorStateServiceTest.server.lua` — disconnect expiry idempotency assertion failed.
- `ThreatServiceTest.server.lua` — terminal rejection reconciliation must not replay `CommitEffect`.

### 4.3 Immutability failure

- `CombatServiceTest.server.lua` — deep-freeze attempted to freeze an already-frozen table.

### 4.4 Blocked — unsupported fake Instance classes

| Test | Missing fake class |
|---|---|
| MapLoaderFiveMapTemplateContractTest.server.lua | Configuration |
| MatchRemoteProvisionerTest.server.lua | StringValue |
| PartyServiceGroupSnapshotTest.server.lua | BindableEvent |
| ProximityPromptMovementSecurityTest.server.lua | Humanoid |
| ReturnArrivalServiceTest.server.lua | BindableEvent |
| ReturnToHubCoordinatorTest.server.lua | BindableEvent |
| ReturnTransferBackendTest.server.lua | BindableEvent |
| SurvivorClientPublicationBridgeTest.server.lua | BindableEvent |
| SurvivorClientSnapshotProvidersTest.server.lua | BindableEvent |
| SurvivorObjectiveSnapshotProviderTest.server.lua | BindableEvent |
| SurvivorShelterSnapshotProviderTest.server.lua | BindableEvent |
| ThreatEffectCatalogCoverageTest.server.lua | ParticleEmitter |
| ThreatMovementServiceTest.server.lua | Humanoid |
| TrustedInteractionAdapterSecurityTest.server.lua | Humanoid |

Counts: BindableEvent 8, Humanoid 3, Configuration 1, StringValue 1, ParticleEmitter 1.

### 4.5 Blocked — scheduler emulation

- `MatchmakingQueueAdmissionServiceTest.server.lua`
- `MatchmakingQueueMessagingAdapterTest.server.lua`

Blocked means not verified, never passed. Execute in Roblox Studio/Team Test or use an accurate scheduler abstraction.

## 5. Owner routing

| Owner | QA handoff |
|---|---|
| Agent 01 — runtime, matchmaking, transfer and results | GameplayRuntimeFactory, MatchBackend retry, MatchResultsRepository, MatchResultsRewardIntegration, MatchServiceResultHandoff, client publication coordinator, snapshot publisher |
| Agent 02 — gameplay, Threat, Survivor, combat, rewards | MovementValidator, RewardPolicy, RewardService, Threat abilities, SurvivorStateService, ThreatService, CombatService immutability |
| Agent 03 — maps and authored world | MapResourceDefinitionCompiler syntax blocker, MapInteractionManifestResolver, MapLoader readiness and map content |
| Agent 04 — client experience | MatchClientPublicationCoordinator and Survivor client publication/snapshot blocks |
| Agent 08 — independent QA | Evidence integrity, defect register, harness classification, retest and release gates |

## 6. Comparison and release decision

Run [52283552306](https://github.com/enginejank-arch/Afterlife/actions/runs/52283552306) reported 50/17/16. The latest upstream run [52283572491](https://github.com/enginejank-arch/Afterlife/actions/runs/52283572491) on the next source commit reported the same counts, corroborating the baseline while not including Agent 08's explicit two-player result test.

**NO-GO.** Syntax compilation has one failure, Lune has 17 failed and 16 blocked suites, and Studio/Team Test/isolated-service/five-map physical content/production configuration remain unverified. No Studio session, live purchase, production DataStore, publish or deployment was performed.
