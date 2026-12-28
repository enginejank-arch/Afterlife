# Agent 08 — defect and verification register

**Evidence run:** [52279809811](https://github.com/enginejank-arch/Afterlife/actions/runs/52279809811)  
**Tested QA head:** `5c433b34d6a39faed571d74d5d5c664790bb7e62`  
**Source integration head:** `c349b3c5ea5cd79c172cc4ab98a1022af726c45d`  
**Lune artifact:** `afterlife-qa-lune-tests` / `18043257051`  
**Result:** 37 passed / 24 failed / 21 blocked.  
**Classification rule:** A failed emulator assertion is an observed test failure, not automatic proof of a live production defect. Every item below requires owner triage. A blocked test is unverified, not passed.

## 1. Failed tests — actionable defects or contract mismatches

All severities are provisional QA risk ratings pending owner triage. Evidence is in the per-script log named after each test in artifact 18043257051.

| ID | Severity | Test / affected system | Expected / actual evidence | Suspected cause (unconfirmed) | Owner | Status |
|---|---|---|---|---|---|---|
| RS-QA-FAIL-001 | Medium | GameplayCatalogTest — gameplay catalog | Hollow Forest recipes: expected 4, got 6 | Candidate inventory or test fixture drift | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-002 | High | GameplayRuntimeFactoryTest — MatchPlace runtime composition | Factory fails closed with `ServerRunServiceRequired` in test setup | Missing or incorrectly injected server-run dependency | Agent 01 | Failed / untriaged |
| RS-QA-FAIL-003 | High | MapInteractionManifestResolverTest — objective marker resolution | Expected no error; got `InteractionMapIdentityMismatch` | Map identity/version mismatch in manifest fixture or resolver | Agent 03 | Failed / untriaged |
| RS-QA-FAIL-004 | High | MapLoaderRuntimeReadinessTest — map readiness | Expected `MapTemplatesMissing`; got `InvalidMatchId` | Earlier input validation masks the intended template gate | Agent 03 / Agent 01 | Failed / untriaged |
| RS-QA-FAIL-005 | High | MapResourceDefinitionCompilerTest — resource compiler | Expected no error; got `InvalidMapResourceCompileContext` | Compile-context contract mismatch | Agent 03 | Failed / untriaged |
| RS-QA-FAIL-006 | Critical | MatchBackendTransferAttemptTest — reserved-server transfer retry | Confirmed failed-player retries expected true; got false | Per-player retry scheduling/reconciliation contract mismatch | Agent 01 | Failed / untriaged |
| RS-QA-FAIL-007 | Critical | MatchOutcomeCoordinatorTest — match outcome readiness | Candidate algorithm readiness expected true; got false | Outcome prerequisites or fixture readiness mismatch | Agent 01 / Agent 02 | Failed / untriaged |
| RS-QA-FAIL-008 | Critical | MatchResultsRewardIntegrationTest — result/reward atomic finalization | `FinalizationIntentStoreRequired` | Required durable finalization dependency absent from fixture/composition | Agent 01 / Agent 02 | Failed / untriaged |
| RS-QA-FAIL-009 | High | MovementValidatorTest — movement validation/security | Vertical movement expected no error; got `InvalidPosition` | Position validation rejects a valid vertical-only movement case | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-010 | Critical | RewardServiceTest — durable reward ledger | Expected `Complete`; got `RecoveryRequired` | Durable grant/ledger state transition not completing | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-011 | High | ThreatAbilityAllRoutesTest — ability reservation | HF Echo Howl expected `Succeeded`; got `Rejected` | Ability target/map eligibility or reservation context mismatch | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-012 | High | ThreatAbilityRuntimeTest — ability reservation | Expected `Succeeded`; got `Rejected` with `ThreatTargetNotInActiveMap` | Target/map identity or active-map projection mismatch | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-013 | High | MapHazardPauseTest — map hazard lifecycle | `HazardMapContextMissing` | Hazard service test composition lacks required map context | Agent 03 | Failed / untriaged |
| RS-QA-FAIL-014 | High | MapManifestCompilerTest — authored interaction intents | Compiler did not preserve Resource, CraftBegin and ShelterPlace intents | Compiler allowlist/schema or test fixture mismatch | Agent 03 | Failed / untriaged |
| RS-QA-FAIL-015 | Critical | MatchResultSnapshotBuilderTest — terminal result snapshot | `TerminalThreatSnapshotPhaseMismatch` | Threat snapshot phase and terminal result phase diverge | Agent 01 / Agent 02 | Failed / untriaged |
| RS-QA-FAIL-016 | Critical | MatchRuntimePublicationPreparationTest — runtime finalization | `MatchServiceFinalizationRecoveryRequired` | Required finalization recovery dependency/contract absent | Agent 01 | Failed / untriaged |
| RS-QA-FAIL-017 | High | MatchServicePhaseRevisionTest — match phase composition | `SurvivorStateServiceRequired` | Required SurvivorStateService dependency not supplied | Agent 01 / Agent 02 | Failed / untriaged |
| RS-QA-FAIL-018 | High | MatchSnapshotPublisherTest — immutable client snapshot | Safe immutable spatial value-type assertion failed | Snapshot whitelist/copy contract mismatch | Agent 01 / Agent 04 | Failed / untriaged |
| RS-QA-FAIL-019 | High | RoleServiceAssignmentCoverageTest — role assignment | Attempted to call a nil value at test line 12 | Missing API/fixture dependency or stale method contract | Agent 01 / Agent 02 | Failed / untriaged |
| RS-QA-FAIL-020 | Critical | SurvivorStateServiceTest — survivor state initialization | Valid match initialization failed | Required initialization inputs or state transition missing | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-021 | High | ThreatFiveMapOrchestrationTest — five-map Threat runtime | `ThreatRuntimeMissing:DestroyMatch` during Hollow Forest initialization | Threat runtime adapter incomplete or fixture missing method | Agent 02 / Agent 03 | Failed / untriaged |
| RS-QA-FAIL-022 | High | CombatServiceTest — SurvivorState deep immutability | `SurvivorStateService.freezeDeep` froze an already-frozen table at line 80 | Deep-freeze helper is not idempotent | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-023 | High | RewardPolicyTest — immutable reward envelopes | `RewardPolicy.lua:92` froze an already-frozen table | Deep-freeze helper is not idempotent | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-024 | High | ThreatServiceTest — Threat snapshot immutability | `ThreatService.freezeDeep` froze an already-frozen table at line 55 | Deep-freeze helper is not idempotent | Agent 02 | Failed / untriaged |

### Required defect workflow

For every failed item:
1. Owner reproduces against the exact tested SHA and reads the per-script log.
2. Owner determines whether the failure is a real implementation defect, stale test contract, incomplete fixture or unsupported emulator behavior.
3. Record the source line and a minimal reproduction.
4. Preserve the assertion unless a changed owner-approved contract requires a reviewed test update.
5. Verify the fix in the target runtime and rerun the full suite.
6. Close only with a passing artifact and exact commit/run provenance.

## 2. Blocked suites — not defects and not passes

### 2.1 Unsupported fake Instance classes

The following 17 tests could not execute because the Lune fake DataModel does not support a Roblox class they instantiate:

| ID | Test | Unsupported class | Owner |
|---|---|---|---|
| RS-QA-BLOCK-001 | MapLoaderFiveMapTemplateContractTest.server.lua | Configuration | Agent 03 |
| RS-QA-BLOCK-002 | MatchClientPublicationCoordinatorTest.server.lua | BindableEvent | Agent 04 |
| RS-QA-BLOCK-003 | MatchRemoteProvisionerTest.server.lua | StringValue | Agent 01 |
| RS-QA-BLOCK-004 | MatchResultsRepositoryTest.server.lua | BindableEvent | Agent 01 |
| RS-QA-BLOCK-005 | MatchServiceDisconnectRecoveryTest.server.lua | BindableEvent | Agent 01 |
| RS-QA-BLOCK-006 | PartyServiceGroupSnapshotTest.server.lua | BindableEvent | Agent 01 |
| RS-QA-BLOCK-007 | ProximityPromptMovementSecurityTest.server.lua | Humanoid | Agent 02 |
| RS-QA-BLOCK-008 | ReturnArrivalServiceTest.server.lua | BindableEvent | Agent 01 |
| RS-QA-BLOCK-009 | ReturnToHubCoordinatorTest.server.lua | BindableEvent | Agent 01 |
| RS-QA-BLOCK-010 | ReturnTransferBackendTest.server.lua | BindableEvent | Agent 01 |
| RS-QA-BLOCK-011 | SurvivorClientPublicationBridgeTest.server.lua | BindableEvent | Agent 04 |
| RS-QA-BLOCK-012 | SurvivorClientSnapshotProvidersTest.server.lua | BindableEvent | Agent 04 |
| RS-QA-BLOCK-013 | SurvivorObjectiveSnapshotProviderTest.server.lua | BindableEvent | Agent 04 |
| RS-QA-BLOCK-014 | SurvivorShelterSnapshotProviderTest.server.lua | BindableEvent | Agent 04 |
| RS-QA-BLOCK-015 | ThreatEffectCatalogCoverageTest.server.lua | ParticleEmitter | Agent 02 |
| RS-QA-BLOCK-016 | ThreatMovementServiceTest.server.lua | Humanoid | Agent 02 |
| RS-QA-BLOCK-017 | TrustedInteractionAdapterSecurityTest.server.lua | Humanoid | Agent 02 |

Counts: BindableEvent 11, Humanoid 3, Configuration 1, StringValue 1, ParticleEmitter 1.

**Verification required:** run in Roblox Studio/Team Test or implement a narrowly scoped fake class only if its semantics are sufficiently faithful. Do not add a fake class that merely suppresses the error.

### 2.2 Scheduler emulation

| ID | Test | Evidence | Owner |
|---|---|---|---|
| RS-QA-BLOCK-018 | MatchRuntimeServiceTest.server.lua | Lune managed-thread/yield restriction | Agent 01 |
| RS-QA-BLOCK-019 | MatchServiceResultHandoffTest.server.lua | Top-level execution yielded while waiting | Agent 01 |
| RS-QA-BLOCK-020 | MatchmakingQueueAdmissionServiceTest.server.lua | Lune scheduler emulation limitation | Agent 01 |
| RS-QA-BLOCK-021 | MatchmakingQueueMessagingAdapterTest.server.lua | Lune scheduler emulation limitation | Agent 01 |

**Verification required:** Studio/Team Test or deterministic scheduler injection preserving production ordering, cancellation and yield semantics.

## 3. OD-070 test coverage

The following tests were updated by Agent 08 and all passed in run 185:
- MatchmakingPolicyTest: 2-player party 1v1, all-party full roster, whole-party final-slot append and legacy role-eligibility normalization.
- PartyContinuityPolicyTest: mixed-role party continuity after every member's verified return.
- ResultBuilderValidatorTest: Threat inside intact party and two-player Threat/Survivor 1v1 party result.

No application service source was changed. The source/vault synchronization remains open because Obsidian PR #107 has not merged into vault main.

## 4. Release gate

**NO-GO.** 24 failed and 21 blocked suites remain. Passing static gates and the three OD-070-focused tests do not prove full gameplay correctness, Roblox engine behavior or production readiness.
