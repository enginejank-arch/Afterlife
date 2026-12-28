# Independent QA audit — workflow run 52275567925

**Project:** Ruin Season / Afterlife  
**Audit date:** 2026-12-28  
**PR:** [#78 — test(qa): add reproducible validation and release gates](https://github.com/enginejank-arch/Afterlife/pull/78)  
**QA head:** `d12a889975602c9aaa1ae8dfa7e1a5bbe92c1cc2`  
**PR merge-checkout SHA:** `8f9f50e7a5e5417f6f45955e7e99404fe0178c20`  
**Base SHA recorded by merge checkout:** `6d7d574b84f4e5498f3ebae63b2e6e4cdf818563`  
**Workflow:** AFTERLIFE QA / run 7 / [run details](https://github.com/enginejank-arch/Afterlife/actions/runs/52275567925)  
**Decision:** **FAIL — do not promote the QA gate or release status.**

## Executive result

The run validates important parts of the QA implementation, but the complete gate correctly remains failed.

| Gate | Result | Evidence |
|---|---|---|
| Rojo mapping and registered-test inventory | PASS | 78 registered server scripts; inventory job completed successfully |
| Luau syntax | PASS | Official compiler compiled 223 Luau files |
| Rojo builds | PASS | Junction/default, MatchPlace, and isolated test projects built |
| Lune script execution | FAIL | 33 passed, 25 failed, 20 blocked; 78 total |
| Advisory lint/format/type diagnostics | Job completed | Advisory only; not a release gate pass |
| Roblox Studio / live-platform validation | NOT RUN | External engine and isolated-universe gates remain open |

The run's merge checkout is not the QA head SHA. Evidence is attached to the exact merge commit above and the recorded base. Re-run against the latest PR head/base before treating these results as current.

## Lune result classification

Runner: lune-test 0.3.2 on Lune 0.11.2. Environment: Lune Roblox-API emulation, **not Roblox Studio**.

| Classification | Count | QA interpretation |
|---|---:|---|
| Passed | 33 | Passed in this emulator run only |
| Failed — assertion/contract | 16 | Actual observed mismatches requiring owner triage |
| Failed — runtime | 6 | Runtime exceptions or missing callable behavior; inspect individually |
| Failed — table freeze/immutability | 3 | Observed immutability errors; not dismissed as emulator blocks |
| Blocked — unsupported fake Instance class | 17 | Harness limitation; must be run in Roblox Studio or supported emulator |
| Blocked — scheduler emulation | 3 | Harness limitation; must be run in an engine-compatible environment |
| **Total** | **78** | **Gate fails while any failure or block remains** |

### Assertion / contract failures

- `GameplayCatalogTest.server.lua` — Hollow Forest recipe candidate count expected 4, got 6.
- `GameplayRuntimeFactoryTest.server.lua` — auxiliary gameplay service construction contract failed.
- `MapInteractionManifestResolverTest.server.lua` — objective marker resolution / returned role-phase contract failed.
- `MapLoaderFiveMapTemplateContractTest.server.lua` — map version mismatch expected rejection, got acceptance.
- `MapLoaderRuntimeReadinessTest.server.lua` — ready-map template validation returned an unexpected reason.
- `MapResourceDefinitionCompilerTest.server.lua` — authoring compiler resource tuple / item canonicalization assertion failed.
- `MatchBackendTransferAttemptTest.server.lua` — nil call in `MatchBackend.lua:717` during uncertain-launch retry scenario.
- `MatchOutcomeCoordinatorTest.server.lua` — candidate algorithm readiness expected true, got false.
- `MatchResultsRewardIntegrationTest.server.lua` — result/reward aggregate did not reach expected Finalized status.
- `MatchmakingPolicyTest.server.lua` — whole-party deferral behavior mismatched expected result.
- `MatchmakingQueueMessagingAdapterTest.server.lua` — source JobId topic / worker fencing contract failed.
- `ReturnFailurePolicyTest.server.lua` — malformed failure rule set was not rejected with expected reason.
- `ReturnToHubCoordinatorTest.server.lua` — return transfer reconciliation dependency missing/invalid.
- `RewardServiceTest.server.lua` — durable grant ledger did not reach expected Complete status.
- `ThreatAbilityAllRoutesTest.server.lua` — Hollow Forest Echo Howl reservation rejected unexpectedly.
- `ThreatAbilityRuntimeTest.server.lua` — ability reservation rejected unexpectedly.

These are not automatically proven production defects: some may be stale tests or intentional policy gates. They require source/test/canon reconciliation. Do not weaken assertions to obtain a green run.

### Runtime failures

- `GameplayRuntimeServiceTest.server.lua`
- `MatchSnapshotPublisherTest.server.lua`
- `RoleServiceAssignmentCoverageTest.server.lua`
- `SurvivorStateServiceTest.server.lua`
- `ThreatFiveMapOrchestrationTest.server.lua`
- `ThreatServiceTest.server.lua`

The per-script logs are retained in artifact `afterlife-qa-lune-tests` (artifact ID `18040224733`). Inspect each log before assigning a root cause.

### Immutability failures

- `CombatServiceTest.server.lua` — `SurvivorStateService.freezeDeep` attempted to freeze a table that was already frozen.
- `ReturnServiceAdaptersTest.server.lua` — `ReturnArrivalRetryAdapter.lua:41` attempted to modify a readonly table.
- `RewardPolicyTest.server.lua` — `RewardPolicy.lua:92` attempted to freeze an already-frozen table.

These should be treated as code/test compatibility failures until verified in the target Luau/Roblox runtime. Do not classify them as passed.

### Emulator-blocked suites

Unsupported fake Instance classes:

- `MapHazardPauseTest.server.lua`
- `MatchClientPublicationCoordinatorTest.server.lua`
- `MatchRemoteProvisionerTest.server.lua`
- `MatchResultsRepositoryTest.server.lua`
- `MatchServiceDisconnectRecoveryTest.server.lua`
- `MatchServicePausePropagationTest.server.lua`
- `MatchServicePhaseRevisionTest.server.lua`
- `MatchServiceResultHandoffTest.server.lua`
- `PartyServiceGroupSnapshotTest.server.lua`
- `ReturnArrivalServiceTest.server.lua`
- `ReturnTransferBackendTest.server.lua`
- `SurvivorClientPublicationBridgeTest.server.lua`
- `SurvivorClientSnapshotProvidersTest.server.lua`
- `SurvivorObjectiveSnapshotProviderTest.server.lua`
- `SurvivorShelterSnapshotProviderTest.server.lua`
- `ThreatEffectCatalogCoverageTest.server.lua`
- `ThreatMovementServiceTest.server.lua`

Scheduler emulation:

- `MatchRuntimePublicationPreparationTest.server.lua`
- `MatchRuntimeServiceTest.server.lua`
- `MatchmakingQueueAdmissionServiceTest.server.lua`

Blocked means **not verified**, not passed. Prefer adding narrowly scoped fake-engine support only when it accurately models the needed Roblox semantics. Otherwise route these suites to Studio engine execution.

## Static and project audit

The following gates passed in this run:

1. Exact project mapping and test registration audit.
2. Official Luau parser/bytecode compilation: 223 files.
3. Three Rojo project builds.

This proves the checked-out source parses and the Rojo project mappings build. It does not prove runtime service composition, real replication, scheduler behavior, physics, DataStore semantics, TeleportService, or gameplay.

## Owner routing

| Owner | Findings to triage |
|---|---|
| Agent 01 | Confirm latest integration base/head and coordinate fixes without collapsing branch ownership |
| Agent 02 | Confirm current canonical policy/decision status for candidate recipes, reward policies, and outcome algorithms |
| Agent 03 | Map manifest/version/interaction/resource compiler and MapLoader contract mismatches |
| Agent 04 | MatchBackend retry nil call, result/reward/return/persistence, service runtime failures, server-authority issues |
| Agent 05 | QA runner ownership, test harness emulator limitations, gameplay acceptance/test expectation reconciliation |
| Agent 06 | Map physical/runtime evidence and map-content blockers |
| Agent 07 | Audio verification remains external and unverified |

## Immediate remediation order

1. Fix or reconcile the 16 assertion/contract failures against current canonical requirements. Keep tests strict.
2. Investigate the six runtime failures and three immutability failures from exact logs and source at the audited merge SHA.
3. Add emulator support for the 17 unsupported classes only if the fake implementation preserves relevant Roblox behavior; otherwise move those tests to Studio.
4. Replace or supplement the three scheduler-dependent tests with deterministic injected schedulers where that preserves the production contract; retain Studio verification for actual scheduler semantics.
5. Re-run all three static gates and the complete 78-script suite against the latest merge ref.
6. Execute Studio/Team Test and isolated-universe integration only under the applicable owner authorization and test-universe safeguards.
7. Keep release NO-GO until failures, blocks, and external gates have acceptable evidence.

## Authorization and boundaries

This audit inspected repository source, GitHub Actions metadata/logs and downloaded CI artifacts. It did not edit gameplay services, alter canonical decisions, execute Roblox Studio, use production services, publish, deploy, or merge a PR.

No test was upgraded from blocked/failed to passed. No numeric gameplay tuning, reward policy, map readiness or product configuration was invented.

## Evidence retention

- Workflow run: [52275567925](https://github.com/enginejank-arch/Afterlife/actions/runs/52275567925)
- QA PR: [#78](https://github.com/enginejank-arch/Afterlife/pull/78)
- QA head: [d12a889](https://github.com/enginejank-arch/Afterlife/commit/d12a889975602c9aaa1ae8dfa7e1a5bbe92c1cc2)
- Merge checkout: [8f9f50e](https://github.com/enginejank-arch/Afterlife/commit/8f9f50e7a5e5417f6f45955e7e99404fe0178c20)
- Lune artifact: `afterlife-qa-lune-tests` / `18040224733`
- Syntax artifact: `afterlife-qa-luau-syntax` / `18040792919`
- Rojo artifact: `afterlife-qa-rojo-builds` / `18039969432`
- Project audit artifact: `afterlife-qa-project-audit` / `18041322734`
