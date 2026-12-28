# Agent 08 — defect register for run 52281032737

**Run:** [52281032737](https://github.com/enginejank-arch/Afterlife/actions/runs/52281032737)  
**Tested QA head:** `1a68f4d885764f0608c23761eb6861c68fa34e86`  
**Source head:** `68e6f9f6c75071b91ca282c3a8e47ba144ac9af4`  
**Artifact:** `afterlife-qa-lune-tests`, ID `18044166675`  
**Result:** 39 passed / 27 failed / 17 blocked.

All severities are provisional QA risk ratings. Failed emulator tests are observed failures, not automatic proof of a production defect. Each owner must reproduce and classify. Blocked tests are unverified, not defects and not passes.

## 1. Failed tests

| ID | Severity | Affected system / test | Expected / actual evidence | Suspected cause (unconfirmed) | Owner | Status |
|---|---|---|---|---|---|---|
| RS-QA-FAIL-001 | Medium | Gameplay catalog — GameplayCatalogTest | Hollow Forest recipe candidates expected 4, got 6 | Catalog candidate set or fixture drift | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-002 | High | Runtime composition — GameplayRuntimeFactoryTest | `ServerRunServiceRequired` | Missing/injected dependency contract mismatch | Agent 01 | Failed / untriaged |
| RS-QA-FAIL-003 | High | Objective marker identity — MapInteractionManifestResolverTest | `InteractionMapIdentityMismatch` | Map identity/version mismatch | Agent 03 | Failed / untriaged |
| RS-QA-FAIL-004 | High | Map readiness — MapLoaderRuntimeReadinessTest | Expected `MapTemplatesMissing`, got `InvalidMatchId` | Earlier validation masks template readiness reason | Agents 01/03 | Failed / untriaged |
| RS-QA-FAIL-005 | High | Resource compiler — MapResourceDefinitionCompilerTest | `InvalidMapResourceCompileContext` | Compile-context contract mismatch | Agent 03 | Failed / untriaged |
| RS-QA-FAIL-006 | Critical | Transfer retry — MatchBackendTransferAttemptTest | Failed-player retry expected true, got false | Retry/reconciliation transition not initiated | Agent 01 | Failed / untriaged |
| RS-QA-FAIL-007 | Critical | Match outcome — MatchOutcomeCoordinatorTest | Candidate readiness expected true, got false | Outcome prerequisite or fixture readiness mismatch | Agents 01/02 | Failed / untriaged |
| RS-QA-FAIL-008 | High | Result repository — MatchResultsRepositoryTest | Restart/upgrade test indexed nil `ResultFingerprint` at test line 125 | Repository return/commit contract or fixture mismatch | Agent 01 | Failed / untriaged |
| RS-QA-FAIL-009 | Critical | Reward finalization — MatchResultsRewardIntegrationTest | `FinalizationIntentStoreRequired` | Required durable finalization dependency absent | Agents 01/02 | Failed / untriaged |
| RS-QA-FAIL-010 | Critical | Result handoff — MatchServiceResultHandoffTest | Already-finalized result recovery expected true, got false | Recovery/idempotency contract mismatch | Agent 01 | Failed / untriaged |
| RS-QA-FAIL-011 | Critical | Movement security — MovementValidatorTest | Vertical movement expected no error, got `InvalidPosition` | Valid vertical movement rejected or fixture invalid | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-012 | Critical | Reward grant — RewardServiceTest | Expected `Complete`, got `RecoveryRequired` | Durable grant/ledger transition incomplete | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-013 | High | Threat ability reservation — ThreatAbilityAllRoutesTest | HF Echo Howl expected `Succeeded`, got `Rejected` | Target/map eligibility or reservation mismatch | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-014 | High | Threat ability reservation — ThreatAbilityRuntimeTest | Expected `Succeeded`, got `Rejected` / `ThreatTargetNotInActiveMap` | Target/map identity projection mismatch | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-015 | High | Hazard lifecycle — MapHazardPauseTest | `HazardMapContextMissing` | Hazard service composition lacks required map context | Agent 03 | Failed / untriaged |
| RS-QA-FAIL-016 | High | Map interaction compiler — MapManifestCompilerTest | Resource, CraftBegin and ShelterPlace intents not preserved | Compiler schema/allowlist or fixture mismatch | Agent 03 | Failed / untriaged |
| RS-QA-FAIL-017 | Critical | Terminal result snapshot — MatchResultSnapshotBuilderTest | `TerminalThreatSnapshotPhaseMismatch` | Threat snapshot phase and terminal result phase diverge | Agents 01/02 | Failed / untriaged |
| RS-QA-FAIL-018 | Critical | Runtime publication/finalization — MatchRuntimePublicationPreparationTest | `MatchServiceFinalizationRecoveryRequired` | Finalization recovery dependency/contract absent | Agent 01 | Failed / untriaged |
| RS-QA-FAIL-019 | High | Match runtime composition — MatchRuntimeServiceTest | `GameplayRuntimeServiceRequired` | Required runtime service missing from fixture/composition | Agent 01 | Failed / untriaged |
| RS-QA-FAIL-020 | High | Phase revision — MatchServicePhaseRevisionTest | `SurvivorStateServiceRequired` | Required SurvivorStateService dependency not supplied | Agents 01/02 | Failed / untriaged |
| RS-QA-FAIL-021 | High | Client snapshot — MatchSnapshotPublisherTest | Safe immutable spatial value-type contract failed | Snapshot copy/whitelist contract mismatch | Agents 01/04 | Failed / untriaged |
| RS-QA-FAIL-022 | High | Role assignment — RoleServiceAssignmentCoverageTest | Attempted to call nil value | Missing API or stale fixture contract | Agents 01/02 | Failed / untriaged |
| RS-QA-FAIL-023 | Critical | Survivor state — SurvivorStateServiceTest | Valid match initialization failed | Initialization input/state transition incomplete | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-024 | High | Five-map Threat orchestration — ThreatFiveMapOrchestrationTest | `ThreatRuntimeMissing:DestroyMatch` | Threat runtime adapter incomplete or fixture missing method | Agents 02/03 | Failed / untriaged |
| RS-QA-FAIL-025 | High | Threat snapshot — ThreatServiceTest | Snapshot did not retain exact initialized roster revision | Snapshot/revision propagation mismatch | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-026 | High | Combat immutability — CombatServiceTest | Deep-freeze attempted to freeze an already-frozen table | Freeze helper not idempotent | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-027 | High | Reward policy immutability — RewardPolicyTest | `RewardPolicy.lua:92` froze an already-frozen table | Freeze helper not idempotent | Agent 02 | Failed / untriaged |

Evidence for each row is the same-named per-script log inside artifact `18044166675`.

## 2. Blocked suites

### 2.1 Unsupported fake Instance classes

| ID | Test | Missing fake class | Owner |
|---|---|---|---|
| RS-QA-BLOCK-001 | MapLoaderFiveMapTemplateContractTest.server.lua | Configuration | Agent 03 |
| RS-QA-BLOCK-002 | MatchClientPublicationCoordinatorTest.server.lua | BindableEvent | Agent 04 |
| RS-QA-BLOCK-003 | MatchRemoteProvisionerTest.server.lua | StringValue | Agent 01 |
| RS-QA-BLOCK-004 | PartyServiceGroupSnapshotTest.server.lua | BindableEvent | Agent 01 |
| RS-QA-BLOCK-005 | ProximityPromptMovementSecurityTest.server.lua | Humanoid | Agent 02 |
| RS-QA-BLOCK-006 | ReturnArrivalServiceTest.server.lua | BindableEvent | Agent 01 |
| RS-QA-BLOCK-007 | ReturnToHubCoordinatorTest.server.lua | BindableEvent | Agent 01 |
| RS-QA-BLOCK-008 | ReturnTransferBackendTest.server.lua | BindableEvent | Agent 01 |
| RS-QA-BLOCK-009 | SurvivorClientPublicationBridgeTest.server.lua | BindableEvent | Agent 04 |
| RS-QA-BLOCK-010 | SurvivorClientSnapshotProvidersTest.server.lua | BindableEvent | Agent 04 |
| RS-QA-BLOCK-011 | SurvivorObjectiveSnapshotProviderTest.server.lua | BindableEvent | Agent 04 |
| RS-QA-BLOCK-012 | SurvivorShelterSnapshotProviderTest.server.lua | BindableEvent | Agent 04 |
| RS-QA-BLOCK-013 | ThreatEffectCatalogCoverageTest.server.lua | ParticleEmitter | Agent 02 |
| RS-QA-BLOCK-014 | ThreatMovementServiceTest.server.lua | Humanoid | Agent 02 |
| RS-QA-BLOCK-015 | TrustedInteractionAdapterSecurityTest.server.lua | Humanoid | Agent 02 |

Counts: BindableEvent 9, Humanoid 3, Configuration 1, StringValue 1, ParticleEmitter 1.

### 2.2 Scheduler emulation

| ID | Test | Evidence | Owner |
|---|---|---|---|
| RS-QA-BLOCK-016 | MatchmakingQueueAdmissionServiceTest.server.lua | Lune scheduler emulation limitation | Agent 01 |
| RS-QA-BLOCK-017 | MatchmakingQueueMessagingAdapterTest.server.lua | Lune scheduler emulation limitation | Agent 01 |

**Resolution rule:** execute blocked suites in Roblox Studio/Team Test, or add a narrowly scoped emulator capability only if it preserves Roblox semantics. Never convert a block to pass by suppressing the unsupported behavior.

## 3. Verification and closure requirements

For every failed item:
1. Owner reproduces on the exact source SHA and inspects the individual log.
2. Owner classifies implementation defect vs stale test contract vs fixture issue vs emulator limitation.
3. Record a minimal repro and relevant source line.
4. Preserve assertions unless a reviewed owner-approved decision changes the contract.
5. Verify the correction in the target runtime and rerun the full suite.
6. Close only with a passing artifact and exact commit/run provenance.

For every blocked item, retain BLOCKED until Roblox Studio/Team Test or a semantically accurate harness executes it.

## 4. OD-070 focused coverage

The following passed in run 248:
- `MatchServiceInitialRoleEligibilityTest.server.lua`
- `MatchmakingPolicyTest.server.lua`
- `PartyContinuityPolicyTest.server.lua`
- `ResultBuilderValidatorTest.server.lua`, including the explicit two-player premade-party 1v1 result.

The source/vault synchronization gate remains open until Obsidian PR #107 merges.

## 5. Release gate

**NO-GO.** The full suite has 27 failed and 17 blocked tests. Static syntax, project mapping, coverage and Rojo gates pass; Roblox engine, multiplayer, isolated-service, five-map physical content and production readiness remain unverified.
