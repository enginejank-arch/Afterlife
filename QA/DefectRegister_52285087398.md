# Agent 08 — defect register for verified baseline 52285087398

**Run:** [52285087398](https://github.com/enginejank-arch/Afterlife/actions/runs/52285087398)  
**Tested source head:** `9214a03ec6bf7d4846feb6bc5725ddc7a8e08fba`  
**QA head:** `f9b4066e9b674e1752eef6dc5a02a46f570e0570`  
**Artifact:** `18046246485`  
**Result:** 54 passed / 11 failed / 18 blocked.

Severities are provisional. Failed emulator tests require owner triage; they are not automatic proof of a live defect. Blocked tests are unverified, not passed.

## 1. Failed tests

| ID | Severity | Test / affected system | Expected / actual evidence | Suspected cause (unconfirmed) | Owner | Status |
|---|---|---|---|---|---|---|
| RS-QA-FAIL-001 | Critical | MatchBackendTransferAttemptTest — transfer retry | Confirmed failed-player retry expected true, got false | Retry/reconciliation transition not initiated | Agent 01 | Failed / untriaged |
| RS-QA-FAIL-002 | High | MatchResultsRepositoryTest — return/grant ledger validation | Expected `ReturnObligationMissing`, got `ReturnLedgerCountMismatch` | Return-ledger validation order or fixture contract mismatch | Agent 01 | Failed / untriaged |
| RS-QA-FAIL-003 | Critical | MatchResultsRewardIntegrationTest — durable reward delivery | Expected `Complete`, got `Unavailable` | Profile/reward adapter unavailable or fixture contract mismatch | Agents 01/02 | Failed / untriaged |
| RS-QA-FAIL-004 | Critical | MovementValidatorTest — movement validation/security | Vertical movement expected no error, got `InvalidPosition` | Valid vertical movement rejected or fixture position invalid | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-005 | Critical | RewardServiceTest — durable reward grant | Expected `Complete`, got `RecoveryRequired` | Durable grant/ledger transition incomplete | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-006 | High | ThreatAbilityAllRoutesTest — ability reservation | Hollow Forest Echo Howl expected `Succeeded`, got `Rejected` | Target/map eligibility or reservation context mismatch | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-007 | High | CombatServiceTest — deep immutability | Deep-freeze attempted to freeze an already-frozen table | Freeze helper is not idempotent | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-008 | High | MatchServiceResultHandoffTest — result handoff | Missing `GetOutcomeSnapshot` at `MatchService.lua:244` | Service adapter/MatchService contract mismatch | Agent 01 | Failed / untriaged |
| RS-QA-FAIL-009 | High | MatchSnapshotPublisherTest — immutable snapshots | Safe immutable spatial value-type contract failed | Snapshot whitelist/copy contract mismatch | Agents 01/04 | Failed / untriaged |
| RS-QA-FAIL-010 | High | SurvivorStateServiceTest — disconnect recovery | Disconnect expiry idempotency assertion failed | Expiry/recovery state transition not idempotent | Agent 02 | Failed / untriaged |
| RS-QA-FAIL-011 | High | ThreatServiceTest — Threat effect idempotency | Terminal rejection reconciliation must not replay `CommitEffect` | Effect reservation/commit reconciliation replays a terminal effect | Agent 02 | Failed / untriaged |

Evidence: same-named test log inside artifact `18046246485`.

## 2. Blocked tests

### 2.1 Explicit engine capability

| ID | Test | Missing capability | Owner |
|---|---|---|---|
| RS-QA-BLOCK-001 | MapLoaderRuntimeReadinessTest.server.lua | CFrame multiplication, orientation vectors and Dot behavior in Lune | Agent 03 / Agent 08 |

The test now probes the full required operation and emits an explicit `LUNE_TEST_BLOCKED` marker. The old runner regex truncated the reason to `CF`; the current QA branch fixes this, but CI verification of that runner change is pending.

### 2.2 Unsupported fake Instance classes

| ID | Test | Missing class | Owner |
|---|---|---|---|
| RS-QA-BLOCK-002 | MapLoaderFiveMapTemplateContractTest.server.lua | Configuration | Agent 03 |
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

Counts: BindableEvent 8, Humanoid 3, Configuration 1, StringValue 1, ParticleEmitter 1.

### 2.3 Scheduler emulation

| ID | Test | Owner |
|---|---|---|
| RS-QA-BLOCK-016 | MatchClientPublicationCoordinatorTest.server.lua | Agent 04 / Agent 01 |
| RS-QA-BLOCK-017 | MatchmakingQueueAdmissionServiceTest.server.lua | Agent 01 |
| RS-QA-BLOCK-018 | MatchmakingQueueMessagingAdapterTest.server.lua | Agent 01 |

Blocked means not verified, never passed. Use Studio/Team Test or a semantically accurate scheduler seam.

## 3. OD-070 focused tests

All four passed, including the explicit two-member party 1v1 result case:
- MatchServiceInitialRoleEligibilityTest
- MatchmakingPolicyTest
- PartyContinuityPolicyTest
- ResultBuilderValidatorTest

Owner approval remains documented in Obsidian PR #107, which is still open.

## 4. Closure requirements

For failed items: reproduce on exact SHA, classify implementation vs fixture vs contract vs emulator issue, record a minimal repro and source line, preserve assertions unless an approved decision changes the contract, verify in target runtime and rerun the full suite.

For blocked items: retain BLOCKED until Studio/Team Test or a semantically accurate emulator executes them.

## 5. Release gate

**NO-GO.** The last successful baseline has 11 failed and 18 blocked tests. Runner regex changes remain unverified by GitHub Actions because subsequent workflow attempts failed before any job steps or artifacts were produced.
