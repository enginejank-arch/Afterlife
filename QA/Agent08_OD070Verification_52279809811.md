# Agent 08 — OD-070 verification and current QA run 52279809811

**Project:** Ruin Season / Afterlife  
**Audit date:** 2026-12-28  
**QA owner:** Agent 08 — QA, Validation & Release Engineering  
**Source integration branch:** `codex/agent1-gameplay-runtime-factory-20261228`  
**Source implementation head:** `c349b3c5ea5cd79c172cc4ab98a1022af726c45d`  
**QA branch head tested:** `5c433b34d6a39faed571d74d5d5c664790bb7e62`  
**Workflow:** [AFTERLIFE QA run 185](https://github.com/enginejank-arch/Afterlife/actions/runs/52279809811)  
**Decision:** **FAIL — OD-070-focused tests pass, but the full QA gate remains NO-GO.**

## 1. Executive result

This run tested the latest Agent 01 source branch including the OD-070 role-independence implementation, plus three QA-owned test updates. The workflow completed with failure because the full Lune suite still contains failed and blocked tests.

| Gate | Result | Evidence |
|---|---|---|
| Rojo project mapping and test inventory | PASS | 82 registered scripts; 82 source scripts; no missing or duplicate paths; required coverage entries all present |
| Luau compilation | PASS | Syntax artifact reports 229/229 files compiled |
| Rojo builds | PASS | Default/Junction, MatchPlace and isolated test projects |
| Advisory lint / format / type diagnostics | Completed | Advisory only |
| Lune script execution | FAIL | 37 passed, 24 failed, 21 blocked; 82 total |
| Roblox Studio / Team Test | NOT RUN | No Roblox engine evidence |
| Isolated-universe service integration | NOT RUN | No live service test evidence |
| Production readiness | NOT READY | External configuration, content and owner-policy gates remain open |

Lune runner: lune-test 0.3.2 / Lune 0.11.2. Execution environment: Lune Roblox-API emulation, not Roblox Studio. Artifact `afterlife-qa-lune-tests`, ID `18043257051`, contains the machine-readable result and per-script logs. Inventory artifact: `18044020982`. Syntax artifact: `18044590167`. Rojo artifact: `18044975031`.

## 2. OD-070 authority and source synchronization

The Project Owner's approved clarification is documented in Obsidian vault PR [#107](https://github.com/enginejank-arch/obsidian-afterlife/pull/107). It establishes:
- Party/group identity remains atomic for admission and continuity.
- Party membership does not exclude any member from selection as the match's sole human Threat Controller.
- If one member is selected as Threat, the other admitted members remain Survivors in the same match.
- Role assignment occurs against the final authoritative roster.
- Existing 2–12 match capacity, exactly one Threat, 1–11 Survivors and whole-group admission remain unchanged.
- OD-070 supersedes only the OD-067 Survivor-only party-role restriction.

The vault PR is still open and the latest vault `main` decision register has not yet incorporated OD-070. The Agent 01 source branch contains implementation changes in `MatchmakingPolicy`, `ResultValidator` and `PartyContinuityPolicy`. Keep this source/vault synchronization item visible until the decision-register PR merges; do not silently treat unrelated open proposals as approved.

## 3. Agent 08 test implementation

Only test files were modified. No application service or production assertion was changed.

### `MatchmakingPolicyTest.server.lua`
- Added a 2-player premade-party 1v1 test, verifying the group normalizes to `ControllerOrSurvivor`.
- Replaced the obsolete all-party/no-controller-candidate expectation with an OD-070 full party roster test.
- Replaced the obsolete reserved-solo-slot rule with a test proving a whole premade party may fill the final roster slots and remain Threat-eligible.
- Retained the legacy `SurvivorOnly` ticket input to verify the policy's normalization behavior.

### `PartyContinuityPolicyTest.server.lua`
- Replaced the obsolete Survivor-only rejection expectation with acceptance of an intact mixed-role party containing the prior Threat.
- Existing generation, membership and verified-return requirements remain asserted.

### `ResultBuilderValidatorTest.server.lua`
- Updated the obsolete OD-067 Threat-in-party rejection to OD-070 acceptance.
- Added an explicit 1v1 case in which a two-member party contains exactly one Threat and one Survivor.

**All three updated test scripts passed in run 185.** This verifies the test expectations against the current implementation in the Lune emulator. It does not prove Roblox engine behavior or full match role assignment.

## 4. Exact Lune classifications

| Classification | Count | Interpretation |
|---|---:|---|
| Passed | 37 | Passed in Lune emulation only |
| Failed — assertion / contract | 12 | Observed mismatches; reconcile source, fixtures and approved contract |
| Failed — runtime | 9 | Runtime exception or missing callable behavior |
| Failed — table freeze / immutability | 3 | Observed immutable-table errors |
| Blocked — unsupported fake Instance class | 17 | Harness cannot model required Roblox class |
| Blocked — scheduler emulation | 4 | Harness scheduler limitation |
| **Total** | **82** | **Full gate fails while any failed or blocked suite remains** |

### 4.1 Assertion / contract failures

- `GameplayCatalogTest.server.lua` — Hollow Forest recipe candidate inventory expected 4, observed 6.
- `GameplayRuntimeFactoryTest.server.lua` — test fixture fails closed with `ServerRunServiceRequired`.
- `MapInteractionManifestResolverTest.server.lua` — marker resolution returned `InteractionMapIdentityMismatch`.
- `MapLoaderRuntimeReadinessTest.server.lua` — template gate expected `MapTemplatesMissing`, received `InvalidMatchId`.
- `MapResourceDefinitionCompilerTest.server.lua` — compiler rejected context with `InvalidMapResourceCompileContext`.
- `MatchBackendTransferAttemptTest.server.lua` — confirmed failed-player retry expected initiation, returned false.
- `MatchOutcomeCoordinatorTest.server.lua` — candidate algorithm test readiness expected true, received false.
- `MatchResultsRewardIntegrationTest.server.lua` — finalization failed closed because `FinalizationIntentStoreRequired`.
- `MovementValidatorTest.server.lua` — vertical movement expected no error, received `InvalidPosition`.
- `RewardServiceTest.server.lua` — durable grant expected `Complete`, received `RecoveryRequired`.
- `ThreatAbilityAllRoutesTest.server.lua` — Hollow Forest Echo Howl reservation expected `Succeeded`, received `Rejected`.
- `ThreatAbilityRuntimeTest.server.lua` — reservation expected `Succeeded`, received `Rejected` with `ThreatTargetNotInActiveMap`.

### 4.2 Runtime failures

- `MapHazardPauseTest.server.lua` — `HazardMapContextMissing`.
- `MapManifestCompilerTest.server.lua` — compiler test reports that Resource, CraftBegin and ShelterPlace interaction intents were not preserved.
- `MatchResultSnapshotBuilderTest.server.lua` — `TerminalThreatSnapshotPhaseMismatch`.
- `MatchRuntimePublicationPreparationTest.server.lua` — `MatchServiceFinalizationRecoveryRequired`.
- `MatchServicePhaseRevisionTest.server.lua` — `SurvivorStateServiceRequired`.
- `MatchSnapshotPublisherTest.server.lua` — safe immutable spatial value-type contract failed.
- `RoleServiceAssignmentCoverageTest.server.lua` — attempted to call a nil value.
- `SurvivorStateServiceTest.server.lua` — valid match initialization failed.
- `ThreatFiveMapOrchestrationTest.server.lua` — Threat runtime missing `DestroyMatch` during Hollow Forest initialization.

### 4.3 Immutability failures

- `CombatServiceTest.server.lua` — `SurvivorStateService.freezeDeep` attempted to freeze an already-frozen table at line 80.
- `RewardPolicyTest.server.lua` — `RewardPolicy.lua:92` attempted to freeze an already-frozen table.
- `ThreatServiceTest.server.lua` — `ThreatService.freezeDeep` attempted to freeze an already-frozen table at line 55.

### 4.4 Emulator-blocked suites

Unsupported fake Instance class (17):
- `MapLoaderFiveMapTemplateContractTest.server.lua`
- `MatchClientPublicationCoordinatorTest.server.lua`
- `MatchRemoteProvisionerTest.server.lua`
- `MatchResultsRepositoryTest.server.lua`
- `MatchServiceDisconnectRecoveryTest.server.lua`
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

The 17 blocks involve 11 `BindableEvent`, 3 `Humanoid`, 1 `Configuration`, 1 `StringValue` and 1 `ParticleEmitter` use.

Scheduler emulation (4):
- `MatchRuntimeServiceTest.server.lua`
- `MatchServiceResultHandoffTest.server.lua`
- `MatchmakingQueueAdmissionServiceTest.server.lua`
- `MatchmakingQueueMessagingAdapterTest.server.lua`

Blocked means **not verified**, never passed.

## 5. Change from the previous completed run

The previous completed run [52279112256](https://github.com/enginejank-arch/Afterlife/actions/runs/52279112256) on source head `f6c7d6d` reported 36 passed, 22 failed and 24 blocked.

Run 185 on the newer OD-070 implementation plus QA test updates reports 37 passed, 24 failed and 21 blocked. Three OD-070-focused tests pass. One formerly blocked MatchService pause-propagation test now passes, while two other formerly blocked tests now expose runtime failures and one scheduler limitation was reclassified. The counts are not a clean pass-rate trend; source and classifications changed.

## 6. Owner routing and remediation

| Owner lane | Findings |
|---|---|
| Agent 01 — runtime, matchmaking, transfer and integration | GameplayRuntimeFactory, MatchBackend retry, MatchRuntime publication preparation, MatchService phase composition, queue scheduler/adapter, result/reward composition |
| Agent 02 — gameplay, Threat, survivor state and outcomes | Combat/Threat immutability, outcome coordinator, result snapshot, SurvivorState initialization, Threat ability reservations and five-map orchestration |
| Agent 03 — maps and authored world | Map interaction resolver, MapLoader readiness/template contract, MapManifestCompiler, resource-definition compiler, hazard context |
| Agent 04 — client experience | Client publication coordinator and snapshot-provider blocked suites; Studio verification of recipient-scoped projections |
| Agent 08 — independent QA | Preserve exact evidence, maintain harness and classification, verify fixes, rerun full gates |

Immediate order:
1. Fix or reconcile the 12 assertion/contract failures against approved design and exact source.
2. Resolve the 9 runtime failures from their individual traces.
3. Fix the three immutable-table errors; do not call them emulator limitations without evidence.
4. Run the 17 unsupported-class tests in Studio/Team Test or implement an accurate narrow emulator extension.
5. Run the four scheduler-blocked tests in Studio or through deterministic injected scheduling that preserves production semantics.
6. Rerun the full 82-script suite after each source correction, retaining exact commit and artifacts.
7. Run Studio, multi-client and isolated-universe service gates under their authorized test environment.

Application-service fixes remain with their owning agents. Agent 08 has not modified gameplay services, deployed, published or touched production services.

## 7. Release decision

**NO-GO.** The OD-070 test updates pass, but the full suite still has 24 failed and 21 blocked tests. Static checks pass. Studio, multi-client, isolated-service, five-map physical content and approved production configuration remain unverified.
