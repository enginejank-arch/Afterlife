# Agent 08 — independent QA run 52279112256

**Project:** Ruin Season / Afterlife  
**Audit date:** 2026-12-28  
**QA owner:** Agent 08 — QA, Validation & Release Engineering  
**Source branch:** `codex/agent1-gameplay-runtime-factory-20261228`  
**Source head:** `f6c7d6d6051048f984cbdfa2e2ea3cf70debe5be`  
**Workflow:** [AFTERLIFE QA run 123](https://github.com/enginejank-arch/Afterlife/actions/runs/52279112256)  
**Decision:** **FAIL — do not promote QA or release status.**

## 1. Executive result

The run completed against the current 82-script test corpus. Static gates passed; Lune execution failed.

| Gate | Result | Evidence |
|---|---|---|
| Rojo project mapping and test inventory | PASS | 82 registered scripts; 82 source scripts; no duplicate or missing paths; required coverage entries all present |
| Luau compilation | PASS | 229 files compiled |
| Rojo builds | PASS | Default/Junction, MatchPlace and isolated test projects |
| Lune script execution | FAIL | 36 passed, 22 failed, 24 blocked; 82 total |
| Advisory lint / format / type diagnostics | Completed | Advisory only; not a regression-gate pass |
| Roblox Studio / Team Test | NOT RUN | No Roblox engine evidence |
| Isolated-universe service integration | NOT RUN | No live DataStore, MessagingService, MarketplaceService or TeleportService test evidence |
| Production readiness | NOT READY | External config, content and owner-policy gates remain open |

The machine-readable test result artifact is `afterlife-qa-lune-tests`, artifact ID `18041434560`. It contains one result per registered script and per-script logs. Runner: lune-test 0.3.2 / Lune 0.11.2. Environment: Lune Roblox-API emulation, not Roblox Studio.

## 2. Exact Lune classifications

| Classification | Count | Interpretation |
|---|---:|---|
| Passed | 36 | Passed in this Lune emulator run only |
| Failed — assertion / contract | 12 | Observed mismatches; reconcile tests, source and canonical contract |
| Failed — runtime | 7 | Runtime exception or missing callable behavior; inspect per-script traces |
| Failed — table freeze / immutability | 3 | Observed immutable-table errors; do not dismiss as emulator limitations |
| Blocked — unsupported fake Instance class | 21 | Harness cannot model required Roblox class; not verified |
| Blocked — scheduler emulation | 3 | Harness scheduler limitation; not verified |
| **Total** | **82** | **Gate fails while any failed or blocked suite remains** |

The 21 unsupported-class blocks involve:
- `BindableEvent`: 15 suites
- `Humanoid`: 3 suites
- `Configuration`: 1 suite
- `StringValue`: 1 suite
- `ParticleEmitter`: 1 suite

The three scheduler-blocked suites are `MatchRuntimeServiceTest.server.lua`, `MatchmakingQueueAdmissionServiceTest.server.lua` and `MatchmakingQueueMessagingAdapterTest.server.lua`.

### 2.1 Assertion / contract failures

- `GameplayCatalogTest.server.lua` — Hollow Forest recipe candidate inventory expected 4, observed 6.
- `GameplayRuntimeFactoryTest.server.lua` — test fixture fails closed with `ServerRunServiceRequired`.
- `MapInteractionManifestResolverTest.server.lua` — marker resolution returned `InteractionMapIdentityMismatch`.
- `MapLoaderRuntimeReadinessTest.server.lua` — template gate expected `MapTemplatesMissing`, received `InvalidMatchId`.
- `MapResourceDefinitionCompilerTest.server.lua` — compiler rejected the test context with `InvalidMapResourceCompileContext`.
- `MatchBackendTransferAttemptTest.server.lua` — confirmed failed-player retry expected initiation, returned false.
- `MatchOutcomeCoordinatorTest.server.lua` — candidate algorithm test readiness expected true, received false.
- `MatchResultsRewardIntegrationTest.server.lua` — finalization failed closed because `FinalizationIntentStoreRequired`.
- `MovementValidatorTest.server.lua` — vertical movement test expected no error, received `InvalidPosition`.
- `RewardServiceTest.server.lua` — durable grant expected `Complete`, received `RecoveryRequired`.
- `ThreatAbilityAllRoutesTest.server.lua` — Hollow Forest Echo Howl reservation expected `Succeeded`, received `Rejected`.
- `ThreatAbilityRuntimeTest.server.lua` — target validation returned `ThreatTargetNotInActiveMap` and reservation was rejected.

These are observed test outcomes, not automatic proof of production defects. Check whether each fixture is stale, whether the source contract changed, or whether an actual implementation defect exists. Do not weaken assertions to make the run green.

### 2.2 Runtime failures

- `MapManifestCompilerTest.server.lua` — required Resource, CraftBegin and ShelterPlace interaction intents were not preserved by the compiler test.
- `MatchResultSnapshotBuilderTest.server.lua` — `TerminalThreatSnapshotPhaseMismatch`.
- `MatchRuntimePublicationPreparationTest.server.lua` — `MatchServiceFinalizationRecoveryRequired`.
- `MatchSnapshotPublisherTest.server.lua` — safe immutable spatial value-type contract failed.
- `RoleServiceAssignmentCoverageTest.server.lua` — attempted to call a nil value.
- `SurvivorStateServiceTest.server.lua` — valid match initialization failed.
- `ThreatFiveMapOrchestrationTest.server.lua` — Threat runtime missing `DestroyMatch` during Hollow Forest initialization.

### 2.3 Immutability failures

- `CombatServiceTest.server.lua` — `SurvivorStateService.freezeDeep` attempted to freeze an already-frozen table at line 80.
- `RewardPolicyTest.server.lua` — `RewardPolicy.lua:92` attempted to freeze an already-frozen table.
- `ThreatServiceTest.server.lua` — `ThreatService.freezeDeep` attempted to freeze an already-frozen table at line 55.

These remain failed until verified and fixed against the target Luau/Roblox runtime. Do not reclassify them as emulator blocks without evidence.

### 2.4 Emulator-blocked suites

Unsupported fake Instance class:
- `MapHazardPauseTest.server.lua`
- `MapLoaderFiveMapTemplateContractTest.server.lua`
- `MatchClientPublicationCoordinatorTest.server.lua`
- `MatchRemoteProvisionerTest.server.lua`
- `MatchResultsRepositoryTest.server.lua`
- `MatchServiceDisconnectRecoveryTest.server.lua`
- `MatchServicePausePropagationTest.server.lua`
- `MatchServicePhaseRevisionTest.server.lua`
- `MatchServiceResultHandoffTest.server.lua`
- `PartyServiceGroupSnapshotTest.server.lua`
- `ProximityPromptMovementSecurityTest.server.lua`
- `ReturnArrivalServiceTest.server.lua`
- `ReturnToHubCoordinatorTest.server.lua`
- `ReturnTransferBackendTest.server.lua`
- `SurvivorClientPublicationBridgeTest.server.lua`
- `SurvivorClientSnapshotProvidersTest.server.lua`
- `SurvivorObjectiveSnapshotProviderTest.server.lua`
- `SurvivorShelterSnapshotProviderTest.server.lua`
- `ThreatEffectCatalogCoverageTest.server.lua`
- `ThreatMovementServiceTest.server.lua`
- `TrustedInteractionAdapterSecurityTest.server.lua`

Scheduler emulation:
- `MatchRuntimeServiceTest.server.lua`
- `MatchmakingQueueAdmissionServiceTest.server.lua`
- `MatchmakingQueueMessagingAdapterTest.server.lua`

Blocked means **not verified**, not passed. Prefer a narrow emulator implementation only if it accurately reproduces the Roblox behavior being tested. Otherwise execute these suites in Roblox Studio / Team Test and retain the engine evidence.

## 3. Static project and coverage audit

The inventory artifact `afterlife-qa-project-audit`, ID `18043251915`, records:
- 82 registered test paths and 82 source test scripts;
- 84 mappings in `test.project.json`;
- no duplicate Rojo mappings;
- no missing or unregistered test scripts;
- no absent required coverage entries.

All required coverage contracts were present for runtime integration, admission/transfer, gameplay/Threat, maps/world content, results/rewards, persistence/recovery, client state, security/trust and the cross-agent integration lanes.

The Luau syntax artifact `afterlife-qa-luau-syntax`, ID `18042754992`, records 229 files compiled and 229 passed. The Rojo artifact `afterlife-qa-rojo-builds`, ID `18043003311`, contains the three built projects.

A passing inventory proves that test files are registered and present. It does not prove the tests execute successfully or that runtime composition works.

## 4. Owner routing

| Owner lane | Findings |
|---|---|
| Agent 01 — runtime, matchmaking, transfer and integration | GameplayRuntimeFactory, MatchBackend retry, MatchRuntime publication preparation, snapshot publisher, queue scheduler/adapter, result/reward composition |
| Agent 02 — gameplay, Threat, survivor state and outcomes | Combat/Threat immutability, outcome coordinator, result snapshot, SurvivorState initialization, Threat ability reservations and five-map orchestration |
| Agent 03 — maps and authored world | Map interaction resolver, MapLoader readiness/template contract, MapManifestCompiler, resource-definition compiler |
| Agent 04 — client experience | Client publication coordinator and snapshot-provider blocked suites; Studio verification of recipient-scoped projections |
| Agent 08 — independent QA | Preserve this result, maintain harness evidence, classify blocks/failures, verify fixes and rerun without weakening contracts |

No source service was modified by this audit. Application-service fixes remain with their owners. No autonomous agent launch is claimed.

## 5. Remediation order

1. Agent 01/02/03 owners reconcile the 12 assertion/contract failures against the exact `f6c7d6d` source and canonical vault contracts.
2. Investigate the seven runtime failures from their individual logs and current source. Assign one owner and defect ID per root cause; do not collapse unrelated symptoms.
3. Resolve the three immutable-table errors in source or prove a target-runtime compatibility issue. Keep the current failures visible.
4. Route the 21 unsupported-class tests to Studio unless an accurate fake implementation is available. The current unsupported classes are concrete and limited; avoid a broad fake-engine rewrite.
5. Route the three scheduler tests to Studio or replace only the fake scheduler seam with deterministic injected scheduling while preserving production semantics.
6. Rerun the full 82-script suite after source/fixture changes. Retain per-script artifacts and exact commit provenance.
7. Run Studio Play/Run and multi-client Team Test in a dedicated test place/universe, then isolated-service validation under the applicable project authorization.

## 6. Historical comparison

The earlier run [52275567925](https://github.com/enginejank-arch/Afterlife/actions/runs/52275567925) used a 78-script test corpus and reported 33 passed, 25 failed and 20 blocked. The current run uses 82 scripts and reports 36 passed, 22 failed and 24 blocked.

The counts are not a direct pass-rate trend: the test corpus and source head changed. Compare only stable test identities with their exact source revisions and inspect individual logs.

## 7. Release decision

**NO-GO.** Static syntax, Rojo and registration gates pass. Lune execution still has 22 failed and 24 blocked suites. Studio, multi-client, isolated service, five-map physical content and approved production configuration remain unverified.

No Studio session, production DataStore, live purchase, publish, deployment or release action was performed.
