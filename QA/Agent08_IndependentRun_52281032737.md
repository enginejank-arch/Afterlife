# Agent 08 — current 83-suite independent QA run 52281032737

**Project:** Ruin Season / Afterlife  
**Date:** 2026-12-28  
**QA owner:** Agent 08 — QA, Validation & Release Engineering  
**Source integration head:** `68e6f9f6c75071b91ca282c3a8e47ba144ac9af4`  
**QA head tested:** `1a68f4d885764f0608c23761eb6861c68fa34e86`  
**Workflow:** [AFTERLIFE QA run 248](https://github.com/enginejank-arch/Afterlife/actions/runs/52281032737)  
**Decision:** **FAIL / RELEASE NO-GO.**

## 1. Gate summary

| Gate | Result | Evidence |
|---|---|---|
| Project mapping / inventory | PASS | 83 registered scripts = 83 source scripts; 85 test-project mappings; no duplicate/missing paths |
| Required coverage contracts | PASS | All 13 coverage areas present; no absent suites |
| Luau syntax | PASS | 230/230 files compiled |
| Rojo builds | PASS | default/Junction, MatchPlace and isolated test projects |
| Advisory diagnostics | Completed | Advisory only |
| Lune script execution | FAIL | 39 passed, 27 failed, 17 blocked (83 total) |
| Studio / Team Test | NOT RUN | No Roblox engine evidence |
| Isolated-universe service integration | NOT RUN | No DataStore, MessagingService, MarketplaceService or TeleportService evidence |
| Production readiness | NOT READY | Content, owner configuration and external gates remain open |

Lune runner: lune-test 0.3.2 / Lune 0.11.2. This is Roblox API emulation, not Studio. Per-script result artifact: `afterlife-qa-lune-tests`, ID `18044166675`. Project audit artifact: `18044371290`. Rojo artifact: `18043638143`. Syntax artifact: `18043202855`.

## 2. OD-070 verification

Owner approval is documented in Obsidian vault PR [#107](https://github.com/enginejank-arch/obsidian-afterlife/pull/107). That PR remains open; vault `main` has not yet incorporated OD-070 into the canonical decision register. Keep the vault/source synchronization gate open until it merges.

The tested source branch includes OD-070 behavior:
- party identity and admission remain atomic;
- any one member of an intact party may be selected as the sole Threat Controller;
- remaining party members stay Survivors;
- role assignment is made against the final authoritative roster;
- 2–12 player capacity, exactly one Threat and 1–11 Survivors remain enforced.

Four OD-070-focused suites passed:
- `MatchServiceInitialRoleEligibilityTest.server.lua`
- `MatchmakingPolicyTest.server.lua`
- `PartyContinuityPolicyTest.server.lua`
- `ResultBuilderValidatorTest.server.lua`

Agent 08 added an explicit result-validation case for a two-member premade party forming the minimum 1v1 roster with one Threat and one Survivor. It passed. Only test/documentation code was changed; no application service or unrelated assertion was modified.

## 3. Exact Lune classification

| Classification | Count |
|---|---:|
| Passed | 39 |
| Failed — assertion / contract | 14 |
| Failed — runtime | 11 |
| Failed — table freeze / immutability | 2 |
| Blocked — unsupported fake Instance class | 15 |
| Blocked — scheduler emulation | 2 |
| **Total** | **83** |

### 3.1 Assertion / contract failures

- `GameplayCatalogTest.server.lua`
- `GameplayRuntimeFactoryTest.server.lua`
- `MapInteractionManifestResolverTest.server.lua`
- `MapLoaderRuntimeReadinessTest.server.lua`
- `MapResourceDefinitionCompilerTest.server.lua`
- `MatchBackendTransferAttemptTest.server.lua`
- `MatchOutcomeCoordinatorTest.server.lua`
- `MatchResultsRepositoryTest.server.lua`
- `MatchResultsRewardIntegrationTest.server.lua`
- `MatchServiceResultHandoffTest.server.lua`
- `MovementValidatorTest.server.lua`
- `RewardServiceTest.server.lua`
- `ThreatAbilityAllRoutesTest.server.lua`
- `ThreatAbilityRuntimeTest.server.lua`

Selected signatures:
- GameplayCatalog: Hollow Forest recipe candidates expected 4, observed 6.
- GameplayRuntimeFactory: `ServerRunServiceRequired`.
- MapInteractionManifestResolver: `InteractionMapIdentityMismatch`.
- MapLoaderRuntimeReadiness: expected `MapTemplatesMissing`, got `InvalidMatchId`.
- MapResourceDefinitionCompiler: `InvalidMapResourceCompileContext`.
- MatchBackendTransferAttempt: failed-player retry expected true, got false.
- MatchOutcomeCoordinator: candidate readiness expected true, got false.
- MatchResultsRepository: terminal intent restart/upgrade test attempted to index nil `ResultFingerprint`.
- MatchServiceResultHandoff: already-finalized result recovery expected true, got false.
- MovementValidator: vertical movement expected no error, got `InvalidPosition`.
- RewardService: expected `Complete`, got `RecoveryRequired`.
- Threat abilities: expected `Succeeded`, reservations rejected.

### 3.2 Runtime failures

- `MapHazardPauseTest.server.lua` — `HazardMapContextMissing`.
- `MapManifestCompilerTest.server.lua` — Resource, CraftBegin and ShelterPlace intents not preserved.
- `MatchResultSnapshotBuilderTest.server.lua` — `TerminalThreatSnapshotPhaseMismatch`.
- `MatchRuntimePublicationPreparationTest.server.lua` — `MatchServiceFinalizationRecoveryRequired`.
- `MatchRuntimeServiceTest.server.lua` — `GameplayRuntimeServiceRequired`.
- `MatchServicePhaseRevisionTest.server.lua` — `SurvivorStateServiceRequired`.
- `MatchSnapshotPublisherTest.server.lua` — immutable spatial value-type contract failed.
- `RoleServiceAssignmentCoverageTest.server.lua` — attempted to call a nil value.
- `SurvivorStateServiceTest.server.lua` — valid match initialization failed.
- `ThreatFiveMapOrchestrationTest.server.lua` — `ThreatRuntimeMissing:DestroyMatch`.
- `ThreatServiceTest.server.lua` — Threat outcome snapshot did not retain the initialized roster revision.

### 3.3 Immutability failures

- `CombatServiceTest.server.lua` — deep-freeze attempted to freeze an already-frozen table.
- `RewardPolicyTest.server.lua` — `RewardPolicy.lua:92` attempted to freeze an already-frozen table.

### 3.4 Blocked — unsupported fake Instance classes

| Test | Missing fake class |
|---|---|
| MapLoaderFiveMapTemplateContractTest.server.lua | Configuration |
| MatchClientPublicationCoordinatorTest.server.lua | BindableEvent |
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

Counts: BindableEvent 9, Humanoid 3, Configuration 1, StringValue 1, ParticleEmitter 1.

### 3.5 Blocked — scheduler emulation

- `MatchmakingQueueAdmissionServiceTest.server.lua`
- `MatchmakingQueueMessagingAdapterTest.server.lua`

Blocked means **not verified**, never passed. Run these in Studio/Team Test or provide a semantically accurate deterministic scheduler seam.

## 4. Change from prior runs

| Run | Source/test baseline | Passed | Failed | Blocked |
|---|---|---:|---:|---:|
| 52275567925 | Historical 78 scripts | 33 | 25 | 20 |
| 52279112256 | 82 scripts, pre-OD-070 source | 36 | 22 | 24 |
| 52279809811 | 82 scripts, OD-070 test updates | 37 | 24 | 21 |
| 52281032737 | Current 83 scripts, explicit party 1v1 result test | 39 | 27 | 17 |

These are different source and test baselines; do not interpret raw counts as a simple trend. The latest source branch made additional scheduler tests executable, converting some blocks into actionable failures. The full run still fails.

## 5. Owner routing

| Owner | Current QA handoff |
|---|---|
| Agent 01 — runtime, matchmaking, transfer, results integration | GameplayRuntimeFactory, MatchBackend retry, MatchResultsRepository, MatchServiceResultHandoff, MatchRuntimeService, phase revision, snapshot publication, finalization recovery |
| Agent 02 — gameplay, Threat, Survivor, combat, rewards | GameplayCatalog, outcome coordinator, movement validation, RewardService, Threat abilities, SurvivorState, Threat orchestration, Combat/Reward immutability |
| Agent 03 — maps and authored world | Map interaction resolver, MapLoader readiness/template, resource compiler, MapManifestCompiler, MapHazardPause |
| Agent 04 — client experience | MatchClientPublicationCoordinator and survivor client snapshot/publication blocks |
| Agent 08 — independent QA | Maintain exact evidence, classify failures/blocks, verify owner fixes, preserve release gates |

No autonomous agent launch is claimed. These are owner routing lanes, not fabricated delegated execution.

## 6. Release decision

**NO-GO.** Static gates pass and the OD-070-focused tests pass. The full suite still has 27 failed and 17 blocked tests. Studio, multi-client, isolated-service, five-map physical content and production configuration remain unverified. No Studio session, live purchase, production DataStore, publish or deployment was performed.
