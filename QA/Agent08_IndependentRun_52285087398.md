# Agent 08 — QA runner classification and current verified baseline

**Project:** Ruin Season / Afterlife  
**Date:** 2026-12-28  
**QA owner:** Agent 08 — QA, Validation & Release Engineering  
**Last successful QA run:** [52285087398](https://github.com/enginejank-arch/Afterlife/actions/runs/52285087398), run 422  
**Tested source head:** `9214a03ec6bf7d4846feb6bc5725ddc7a8e08fba`  
**Tested QA head:** `f9b4066e9b674e1752eef6dc5a02a46f570e0570`  
**Current QA branch:** `qa/agent08-runner-cframe-final-20261228`  
**Decision:** **FAIL / RELEASE NO-GO.**

## 1. Verified baseline

| Gate | Result | Evidence |
|---|---|---|
| Project inventory | PASS | 83 registered scripts = 83 source scripts; 85 project mappings; no missing/duplicate paths |
| Required coverage | PASS | All required coverage entries present |
| Luau syntax | PASS | 230/230 files compiled |
| Rojo builds | PASS | Default/Junction, MatchPlace and isolated test projects |
| Advisory diagnostics | Completed | Advisory only |
| Lune | FAIL | 54 passed, 11 failed, 18 blocked (83 total) |
| Studio / Team Test | NOT RUN | No Roblox engine evidence |
| Isolated-universe service integration | NOT RUN | No live DataStore, MessagingService, MarketplaceService or TeleportService evidence |

Lune runner: lune-test 0.3.2 / Lune 0.11.2; Roblox API emulation, not Studio. Artifact `afterlife-qa-lune-tests`, ID `18046246485`.

## 2. OD-070 focused verification

Owner approval is documented in Obsidian vault PR [#107](https://github.com/enginejank-arch/obsidian-afterlife/pull/107), still open; vault main has not yet incorporated OD-070 into the canonical decision register.

Four focused suites passed:
- `MatchServiceInitialRoleEligibilityTest.server.lua`
- `MatchmakingPolicyTest.server.lua`
- `PartyContinuityPolicyTest.server.lua`
- `ResultBuilderValidatorTest.server.lua`, including the explicit two-member premade-party 1v1 result with exactly one Threat and one Survivor.

Agent 08 changed tests and QA runner only. No gameplay service code was modified.

## 3. QA runner correction

The MapLoader runtime-readiness test now probes the actual CFrame operations it needs: construction, multiplication, Position, LookVector, UpVector and Dot. If the emulator lacks those semantics, it emits an explicit `LUNE_TEST_BLOCKED` marker instead of reporting a false assertion failure.

The runner already recognized explicit block markers, but its reason-capture regex was over-escaped and truncated `CFrame` to `CF`. Agent 08 corrected the expression to capture through the real CR/LF boundaries and changed worker output to print `BLOCKED` instead of `FAIL` for blocked tests.

A local Node regex self-check returns the full CFrame reason. GitHub Actions verification of this runner change is still pending: runs [52285383186](https://github.com/enginejank-arch/Afterlife/actions/runs/52285383186), [52285615941](https://github.com/enginejank-arch/Afterlife/actions/runs/52285615941) and [52285660383](https://github.com/enginejank-arch/Afterlife/actions/runs/52285660383) failed before job steps were initialized. They produced no job logs or artifacts. Do not treat them as code-test results.

## 4. Exact Lune classifications from run 422

| Classification | Count |
|---|---:|
| Passed | 54 |
| Failed — assertion / contract | 6 |
| Failed — runtime | 5 |
| Blocked — unsupported fake Instance class | 14 |
| Blocked — scheduler emulation | 3 |
| Blocked — explicit engine capability | 1 |
| **Total** | **83** |

The explicit engine-capability block is `MapLoaderRuntimeReadinessTest.server.lua`: the Lune emulator cannot perform the required CFrame multiplication/orientation-vector operations. The old runner displayed the reason as `CF`; the current branch fixes the truncation, pending CI confirmation.

### Assertion / contract failures
- `MatchBackendTransferAttemptTest.server.lua` — failed-player retry expected true, got false.
- `MatchResultsRepositoryTest.server.lua` — expected `ReturnObligationMissing`, got `ReturnLedgerCountMismatch`.
- `MatchResultsRewardIntegrationTest.server.lua` — expected `Complete`, got `Unavailable`.
- `MovementValidatorTest.server.lua` — vertical movement expected no error, got `InvalidPosition`.
- `RewardServiceTest.server.lua` — expected `Complete`, got `RecoveryRequired`.
- `ThreatAbilityAllRoutesTest.server.lua` — Hollow Forest Echo Howl expected `Succeeded`, got `Rejected`.

### Runtime failures
- `CombatServiceTest.server.lua` — deep-freeze attempted to freeze an already-frozen table.
- `MatchServiceResultHandoffTest.server.lua` — missing `GetOutcomeSnapshot` method at `MatchService.lua:244`.
- `MatchSnapshotPublisherTest.server.lua` — safe immutable spatial value-type contract failed.
- `SurvivorStateServiceTest.server.lua` — disconnect expiry idempotency assertion failed.
- `ThreatServiceTest.server.lua` — terminal rejection reconciliation must not replay `CommitEffect`.

### Blocked — unsupported fake Instance classes (14)
- `MapLoaderFiveMapTemplateContractTest.server.lua` — Configuration.
- `MatchRemoteProvisionerTest.server.lua` — StringValue.
- `PartyServiceGroupSnapshotTest.server.lua` — BindableEvent.
- `ProximityPromptMovementSecurityTest.server.lua` — Humanoid.
- `ReturnArrivalServiceTest.server.lua` — BindableEvent.
- `ReturnToHubCoordinatorTest.server.lua` — BindableEvent.
- `ReturnTransferBackendTest.server.lua` — BindableEvent.
- `SurvivorClientPublicationBridgeTest.server.lua` — BindableEvent.
- `SurvivorClientSnapshotProvidersTest.server.lua` — BindableEvent.
- `SurvivorObjectiveSnapshotProviderTest.server.lua` — BindableEvent.
- `SurvivorShelterSnapshotProviderTest.server.lua` — BindableEvent.
- `ThreatEffectCatalogCoverageTest.server.lua` — ParticleEmitter.
- `ThreatMovementServiceTest.server.lua` — Humanoid.
- `TrustedInteractionAdapterSecurityTest.server.lua` — Humanoid.

Counts: BindableEvent 8, Humanoid 3, Configuration 1, StringValue 1, ParticleEmitter 1.

### Blocked — scheduler emulation (3)
- `MatchClientPublicationCoordinatorTest.server.lua`
- `MatchmakingQueueAdmissionServiceTest.server.lua`
- `MatchmakingQueueMessagingAdapterTest.server.lua`

Blocked means not verified, never passed.

## 5. Current freshness and release decision

The Agent 01 source branch has advanced beyond the tested SHA. The latest upstream commit is not covered by run 422. The current QA branch is intentionally draft until it is updated and the full suite is rerun successfully on the integration head.

**NO-GO.** The last valid baseline has 11 failed and 18 blocked tests. Studio, multi-client, isolated services, five-map physical content and production readiness remain unverified. No Studio session, live purchase, production DataStore, publish or deployment was performed.
