# Agent 08 — current-head QA and release evidence

**Project:** Ruin Season  
**Repository:** `enginejank-arch/Afterlife`  
**Audit date:** 2026-12-28  
**QA owner:** Agent 08 — QA, Validation & Release Engineering  
**Source PR:** [#69 — MatchPlace gameplay runtime factory](https://github.com/enginejank-arch/Afterlife/pull/69)  
**Source head:** `0e601e88c214f9ae856d8a317976f22c1573200c`  
**Static workflow checkout:** `c49f70103bc1891e4770951b9af71019d348180b` (merge of source head into base `ea807782fce530dc68b07cc237c0fe8fe1e78ea6`)  
**Decision:** **STATIC GATES PASS; AUTOMATED SCRIPT EXECUTION UNVERIFIED; RELEASE NO-GO.**

## 1. Why this audit supersedes the earlier 78-suite result

The earlier independent QA run [52275567925](https://github.com/enginejank-arch/Afterlife/actions/runs/52275567925) checked out merge SHA `8f9f50e7a5e5417f6f45955e7e99404fe0178c20`, with a 78-script test corpus. That run reported 33 passed, 25 failed and 20 blocked.

The current Agent 1 branch has advanced to `0e601e88c214f9ae856d8a317976f22c1573200c` and its test project now registers **82 unique test paths**. The old 78-script result is retained as historical evidence only. Its individual outcomes must not be copied onto the newer source baseline without a fresh execution.

## 2. Current static validation

GitHub Actions [run 52278964265](https://github.com/enginejank-arch/Afterlife/actions/runs/52278964265), workflow run number 515, completed successfully against merge checkout `c49f70103bc1891e4770951b9af71019d348180b`.

| Gate | Result | Evidence |
|---|---|---|
| Default Rojo build | PASS | `default.project.json` built |
| MatchPlace Rojo build | PASS | `match.project.json` built |
| Isolated test Rojo build | PASS | `test.project.json` built |
| Luau compilation | PASS | 192 source/test Luau files compiled with pinned Luau CLI 0.751 |
| Test registration/path audit | PASS | 82 unique registered test paths; no duplicates or missing mapped paths |
| Lune execution | NOT VERIFIED | The separate AFTERLIFE QA workflow runs were cancelled before producing a test result |
| Roblox Studio / Team Test | NOT RUN | No Studio evidence attached |
| Staging service integration | NOT RUN | No isolated-universe DataStore, MessagingService, MarketplaceService or TeleportService evidence attached |

The static workflow's successful conclusion is a syntax/build/manifest pass. It is not a runtime or gameplay pass.

## 3. QA workflow execution state

The AFTERLIFE QA workflow runs associated with this source head were cancelled:

- [Run 52278955458](https://github.com/enginejank-arch/Afterlife/actions/runs/52278955458) — push run 109; cancelled.
- [Run 52278964181](https://github.com/enginejank-arch/Afterlife/actions/runs/52278964181) — pull-request run 110; cancelled.
- [Run 52278986721](https://github.com/enginejank-arch/Afterlife/actions/runs/52278986721) — push run 112; cancelled.

The run artifacts endpoint for run 109 returned no artifacts. The Lune job in run 112 was explicitly retried through GitHub Actions, but no successful replacement execution or result artifact was available in the subsequent run lookup. Therefore **the current 82-script Lune outcome is unknown**. Do not infer that cancellation means pass or fail.

The repeated cancellation is an execution reliability issue for the QA pipeline. Investigate the workflow concurrency/cancellation behavior and produce one stable, completed QA run on the final source head. Do not weaken or skip the Lune gate to obtain a green status.

## 4. Scope and ownership routing

Agent 08 owns:
- test inventory and project mapping validation;
- pinned QA toolchain and CI evidence;
- test classification and reproducibility;
- independent defect records and release gates;
- Studio/Team Test runbooks and evidence integrity.

Application-service fixes remain with their designated owners. Current workstreams identified from the live PR/issue state:

| Workstream | Owner lane | QA handoff |
|---|---|---|
| MatchPlace composition, matchmaking, transfer and lifecycle integration | Agent 01 | Verify dependency order, exact roster/map identity, fail-closed startup and recovery |
| Threat, combat, survivor state, disconnect and match outcomes | Agent 02 | Verify server authority, participant transitions, ability/effect lifecycle and immutable outcomes |
| Five-map content, manifests, authored world references and readiness | Agent 03 | Verify five-map parity, content/version bundles and fail-closed readiness |
| Survivor/Threat client experience and accessibility | Agent 04 | Verify recipient-scoped state, role UI, input modes, recovery and truthful pending/unavailable states |
| QA runner, test harness and release gates | Agent 08 | Own execution evidence and classification only |

No independent autonomous agents were launched by this audit. These are explicit parallel ownership lanes, not a claim of delegated agent execution.

## 5. Canonical decision and safety constraints

The canonical Obsidian decision register on its latest inspected main revision lists OD-001 through OD-069. OD-070 is present in an open PR chain but is not yet in the canonical main decision register. Agent 08 does not promote that proposal into accepted policy.

Preserve the following:
- the five stable MapIds and the Monster/Disaster pillar distinction;
- one human Threat Controller and at least one Survivor in a valid match;
- server authority over role, map, objectives, hazards, combat, economy and match outcomes;
- solo-completable required objectives for 1v1;
- map fail-closed behavior until templates, manifests, tuning, content and runtime dependencies are approved;
- real Creator Hub IDs, prices, grants, asset rights and owner-approved policy values must not be fabricated.

No source gameplay service was modified by this audit. No Studio session, live service, purchase, production DataStore, publish, deployment or merge was performed.

## 6. Immediate next QA actions

1. Obtain one completed AFTERLIFE QA run on the current 82-test source baseline, with artifacts for inventory, syntax, builds and per-script Lune results.
2. Compare the new per-script results to the historical 78-script run only by stable test identity and exact source SHA.
3. Triage genuine assertion/runtime/immutability failures with the owning agent; retain all assertions unless the owner proves the test contract itself is stale against canonical design.
4. Keep unsupported fake-engine and scheduler cases BLOCKED until either a semantically accurate harness exists or they are executed in Roblox Studio.
5. Execute Studio Play/Run and multi-client Team Test only in the dedicated authorized test environment. Keep production services and commerce out of scope.
6. Re-run all static and execution gates after any source change; attach exact commit, run ID, artifacts and environment.

## 7. Release decision

**NO-GO.** Current evidence proves that the three Rojo projects build, 192 Luau files compile and 82 test paths are uniquely registered. It does not prove that those 82 tests execute successfully, that the complete MatchPlace runtime starts, that the five maps are playable, or that external services and the player journey work.

A missing, cancelled, skipped or artifact-free run is unverified, never a pass.
