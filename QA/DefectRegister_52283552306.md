# Agent 08 — defect register for run 52283552306

**Run:** [52283552306](https://github.com/enginejank-arch/Afterlife/actions/runs/52283552306)  
**Source head:** `bf07114fc4321769acb75017489cfd4249b243c6`  
**QA head:** `21b7dd2789abdff94a74c9ebcd8f6546069558bb`  
**Lune artifact:** `18043219284`  
**Overall:** 50 passed / 17 failed / 16 blocked.

Severities are provisional. Emulator failures require owner triage and reproduction; they are not automatic proof of production defects. Blocks are unverified, not passed.

## 1. Failed items

| ID | Severity | Test / system | Expected / actual or evidence | Suspected cause (unconfirmed) | Owner | Status |
|---|---|---|---|---|---|---|
| RS-QA-FAIL-001 | Critical | MapResourceDefinitionCompiler / Luau syntax | Official Luau compiler: 229/230 passed; source line 30 parsed as code due missing `--` | Malformed comment in source | Agent 03 | Failed / source blocker |
| RS-QA-FAIL-002 | High | GameplayRuntimeFactoryTest — runtime composition | `MapTemplateUnavailableForResourceCompilation` | Missing map template or fixture readiness | Agent 01 / Agent 03 | Failed / untriaged |
| RS-QA-FAIL-003 | High | MapInteractionManifestResolverTest — marker identity | Fake instance lacks `IsDescendantOf` | Lune fake-instance contract incomplete or resolver needs a narrow adapter | Agent 03 | Failed / untriaged |
| RS-QA-FAIL-004 | High | MapLoaderRuntimeReadinessTest — spawn placement | Nil call in spawn placement test | Test fixture or spawn placement dependency incomplete | Agent 03 | Failed / untriaged |
| RS-QA-FAIL-005 | Critical | MatchBackendTransferAttemptTest — per-player retry | Expected retry initiation true; got false | Retry/reconciliation transition not initiated | Agent 01 | Failed / untriaged |
| RS-QA-FAIL-006 | High | MatchResultsRepositoryTest — grant ledger reconciliation | Expected `UnexpectedGrantLedgerEntry`, got `GrantLedgerSetMismatch` | Validation reason contract changed or fixture mismatch | Agent 01 | Failed / untriaged |
| RS-QA-FAIL-007 | Critical | MatchResultsRewardIntegrationTest — durable reward delivery | Expected `Complete`, got `Unavailable` | Profile/reward adapter unavailable or fixture contract mismatch | Agents 01/02 | Failed / untriaged |
| RS-QA-FAIL-008 | Critical | MovementValidatorTest — movement validation/security | Vertical movement expected no error; got `InvalidPosition` | Valid vertical movement rejected or invalid test position | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-009 | High | RewardPolicyTest — contribution metrics | Expected `ContributionMetricOutOfRange:ObjectivesCompleted`, got `ContributionMetricOutOfRange:ObjectiveContributions` | Canonical metric name changed without matching test contract | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-010 | Critical | RewardServiceTest — durable reward grant | Expected `Complete`, got `RecoveryRequired` | Durable grant/ledger transition incomplete | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-011 | High | ThreatAbilityAllRoutesTest — ability reservation | HF Echo Howl expected `Succeeded`, got `Rejected` | Target/map eligibility or reservation mismatch | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-012 | High | MatchClientPublicationCoordinatorTest — client publication | Nil `Connect` at line 431 | Event signal not supplied by fixture | Agent 04 / Agent 01 | Failed / untriaged |
| RS-QA-FAIL-013 | High | MatchServiceResultHandoffTest — result handoff | Missing `GetOutcomeSnapshot` at `MatchService.lua:244` | MatchService contract and injected service adapter mismatch | Agent 01 | Failed / untriaged |
| RS-QA-FAIL-014 | High | MatchSnapshotPublisherTest — immutable snapshots | Safe immutable spatial value-type assertion failed | Snapshot whitelist/copy contract mismatch | Agents 01/04 | Failed / untriaged |
| RS-QA-FAIL-015 | High | SurvivorStateServiceTest — disconnect recovery | Disconnect expiry idempotency assertion failed | Expiry/recovery state transition not idempotent | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-016 | High | ThreatServiceTest — Threat effect idempotency | Terminal rejection reconciliation must not replay `CommitEffect` | Effect reservation/commit reconciliation replays a terminal effect | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-017 | High | CombatServiceTest — deep immutability | Deep-freeze attempted to freeze an already-frozen table | Freeze helper not idempotent | Agent 02 | Failed / untriaged |

Per-script evidence is in the same-named log in artifact `18043219284`. Syntax evidence is in artifact `18045136644`.

## 2. Blocked suites

### 2.1 Unsupported fake Instance classes

| ID | Test | Missing class | Owner |
|---|---|---|---|
| RS-QA-BLOCK-001 | MapLoaderFiveMapTemplateContractTest.server.lua | Configuration | Agent 03 |
| RS-QA-BLOCK-002 | MatchRemoteProvisionerTest.server.lua | StringValue | Agent 01 |
| RS-QA-BLOCK-003 | PartyServiceGroupSnapshotTest.server.lua | BindableEvent | Agent 01 |
| RS-QA-BLOCK-004 | ProximityPromptMovementSecurityTest.server.lua | Humanoid | Agent 02 |
| RS-QA-BLOCK-005 | ReturnArrivalServiceTest.server.lua | BindableEvent | Agent 01 |
| RS-QA-BLOCK-006 | ReturnToHubCoordinatorTest.server.lua | BindableEvent | Agent 01 |
| RS-QA-BLOCK-007 | ReturnTransferBackendTest.server.lua | BindableEvent | Agent 01 |
| RS-QA-BLOCK-008 | SurvivorClientPublicationBridgeTest.server.lua | BindableEvent | Agent 04 |
| RS-QA-BLOCK-009 | SurvivorClientSnapshotProvidersTest.server.lua | BindableEvent | Agent 04 |
| RS-QA-BLOCK-010 | SurvivorObjectiveSnapshotProviderTest.server.lua | BindableEvent | Agent 04 |
| RS-QA-BLOCK-011 | SurvivorShelterSnapshotProviderTest.server.lua | BindableEvent | Agent 04 |
| RS-QA-BLOCK-012 | ThreatEffectCatalogCoverageTest.server.lua | ParticleEmitter | Agent 02 |
| RS-QA-BLOCK-013 | ThreatMovementServiceTest.server.lua | Humanoid | Agent 02 |
| RS-QA-BLOCK-014 | TrustedInteractionAdapterSecurityTest.server.lua | Humanoid | Agent 02 |

Counts: BindableEvent 8, Humanoid 3, Configuration 1, StringValue 1, ParticleEmitter 1.

### 2.2 Scheduler emulation

| ID | Test | Owner |
|---|---|---|
| RS-QA-BLOCK-015 | MatchmakingQueueAdmissionServiceTest.server.lua | Agent 01 |
| RS-QA-BLOCK-016 | MatchmakingQueueMessagingAdapterTest.server.lua | Agent 01 |

Run blocked suites in Studio/Team Test or implement accurate fake semantics. Do not suppress unsupported behavior to manufacture passes.

## 3. OD-070 focused tests

All four passed:
- MatchServiceInitialRoleEligibilityTest
- MatchmakingPolicyTest
- PartyContinuityPolicyTest
- ResultBuilderValidatorTest, including the explicit two-member party 1v1 result with one Threat and one Survivor.

Owner approval is documented in Obsidian PR #107, still open. Vault main still needs synchronization.

## 4. Closure criteria

For failed items: owner reproduction on exact SHA, root-cause classification, minimal repro, reviewed correction, target-runtime verification, then full-suite rerun with artifact provenance.

For blocked items: retain BLOCKED until Studio/Team Test or a semantically accurate emulator executes them.

## 5. Release gate

**NO-GO.** The source syntax gate has one failure, Lune has 17 failed and 16 blocked tests. Studio, multiplayer, isolated services, five-map physical content and production readiness remain unverified.
