# AFTERLIFE Immutable Result Candidate Retry Fencing and Roblox Persistence Reliability

**Date:** 2026-12-28  
**Workstream:** Agent 2 — Threat gameplay and match completion  
**Implementation branch:** `codex/agent2-threat-runtime-match-completion`  
**Primary source:** `src/server/Services/MatchResultsService.lua`  
**Regression source:** `tests/MatchResultsServiceTest.server.lua`

## Finding: reward-policy readiness must not cause result recomputation

The prior MatchResultsService built a result candidate and immediately asked RewardPolicy to build a reward plan. If the reward policy returned Pending or Unavailable, the candidate was not retained in `_pendingByMatch`. A later FinalizeMatch retry therefore called the builder again with the retry's supplied match record and terminal facts.

MatchService already retains `match.TerminalSnapshot` before calling FinalizeMatch and does not re-evaluate the result after the terminal snapshot is created. That reduces the current integration risk, but the MatchResultsService contract should enforce the same invariant independently: one match ID has one validated terminal request identity, one candidate and one eventual reward plan.

## Implemented change

MatchResultsService now:

1. Canonically encodes the supplied match record, outcome and terminal snapshot using deterministic key ordering; non-finite numbers, unsupported runtime values, invalid keys and cyclic tables are rejected.
2. Builds and validates the candidate once.
3. Retains that validated candidate and the canonical request identity **before** attempting reward-plan construction.
4. Returns Pending/Unavailable without dropping the candidate when reward configuration or eligibility facts are not ready.
5. Rejects any retry for the same MatchId whose match record, outcome or terminal snapshot differs from the original captured request.
6. Retains the first validated reward plan and operation ID once available.
7. Verifies that the plan's MatchId, ResultId, ResultRevision and ResultFingerprint identify the exact candidate before repository finalization.
8. Reuses the same candidate, plan and operation ID during persistence retries.

The retention is process-local until the repository durably commits the result aggregate. This change does **not** solve process termination before the first durable result write; that still requires the MatchService / MatchPlace recovery owner to reconstruct only from durable, versioned terminal facts rather than fresh mutable gameplay state.

## Regression coverage

New registered suite `MatchResultsServiceTest.server.lua` covers:

- Reward-policy Pending followed by recovery: builder and validator are each called once; the original candidate is reused.
- Semantically equal match-record/terminal tables with different key insertion order retry successfully.
- Changed result facts, changed match-record identity and changed outcome are rejected with `FinalizationRequestIdentityConflict`.
- Cyclic structures and unsupported runtime Instances fail closed before candidate construction.
- Reward operation identity and repository writes occur only after a valid, candidate-bound plan is available.

The existing `MatchResultsRewardIntegrationTest` conflicting-result fixture was updated to return a fully candidate-bound reward plan, matching the production RewardPolicy envelope.

Current source registration check: `test.project.json` contains 53 suites and all 52 registered source paths are present in the Agent 2 branch tree. This is not evidence that the TestEZ scripts have executed.

## Roblox Creator Hub cross-reference

- [Securing the client-server boundary](https://create.roblox.com/docs/scripting/security/client-server-boundary): validate every client-triggered action on the server; check context/permissions and expected instance class/location. This reinforces the rule that neither a client-reported outcome nor a client-provided effect target can become a terminal result fact.
- [Network ownership](https://create.roblox.com/docs/physics/network-ownership): client-owned physics can be manipulated and client-fired Touched events are not proof of a valid hit. Threat movement/combat must validate server-observed state and cannot treat local collision claims as authoritative.
- [Data stores](https://create.roblox.com/docs/cloud-services/data-stores): DataStore access is server-side, UpdateAsync callbacks cannot yield, and multi-server updates should use current stored state rather than unconditional SetAsync overwrites.
- [GlobalDataStore:UpdateAsync](https://create.roblox.com/docs/reference/engine/classes/GlobalDataStore): the transform callback may be invoked more than once and must remain deterministic/non-yielding; returning nil cancels the write.
- [Data store best practices](https://create.roblox.com/docs/cloud-services/data-stores/best-practices): retry transient failures with bounded backoff and jitter, serialize operations per key, and account for writes whose outcome is unknown. This supports the existing durable repository's per-MatchId serialized operation queue, immutable fingerprints and read-after-unknown-write verification.
- [Task scheduler](https://create.roblox.com/docs/performance-optimization/microprofiler/task-scheduler): use PreSimulation for physics changes and PostSimulation for observations; do not add avoidable per-frame work while reconciling effect clocks and threat movement.

These are platform design references, not runtime verification of this game.

## Next dependency / work backwards

1. **Results recovery:** verify that startup recovery can discover a persisted aggregate after an unknown finalization write and that duplicate finalization cannot mint a different result or grant plan.
2. **Per-player rewards:** verify claim lease expiry, profile fingerprint application and ledger replay remain idempotent under reconnect and shutdown.
3. **Return ledger:** Agent 1 owns arrival/return composition. Preserve durable per-player return obligations and do not move match phase to Closed until all required obligations are reconciled according to approved policy.
4. **Canonical outcome:** MatchService owns the winner. Candidate victory and disconnect policies must remain rejected by the production policy provider until the owner decision register has explicit approval.
5. **Threat and maps:** no production ability profiles or RuntimeReady map state may be invented to bypass missing approvals/assets/Studio evidence.

## Verification status

- Static source: changed source and test registration are committed.
- GitHub Actions: pinned Luau CLI/Rojo validation workflow passed on source head `c08fd08cb76e2e7d30c71a225172d0866be030db` in [GitHub Actions run #52271252571](https://github.com/enginejank-arch/Afterlife/actions/runs/52271252571). The job compiled every Luau source/test file, built all three Rojo projects and validated the 53 unique registered test paths.
- Not claimed unless independently evidenced: TestEZ execution, Roblox Studio execution, multiplayer test, DataStore/TeleportService live test, publish or deployment.
- Obsidian vault: repository research index is the synchronized source available in this workflow. A live Obsidian connector is not exposed in this session, so do not report direct vault synchronization.

## Current combined verification checkpoint

The later pinned Luau/Rojo run supersedes the earlier source checkpoint above. GitHub Actions [run #52271252571](https://github.com/enginejank-arch/Afterlife/actions/runs/52271252571) passed on PR #66 source head `6e405fbcfe231fb0241a045218e2c45c8568cc66`: Luau CLI 0.751 compiled every source and test file; Rojo 7.8.1 built default, match and test projects; test registry validation found 52 unique registered test paths and no missing files. It does not execute TestEZ or Studio.

## Updated source checkpoint

The latest PR #66 head `c08fd08cb76e2e7d30c71a225172d0866be030db` registers 53 server suites, including `ObjectiveServiceOutcomeIdentityTest`. GitHub Actions [run #52271605496](https://github.com/enginejank-arch/Afterlife/actions/runs/52271605496) passed Luau CLI 0.751 compilation, all three Rojo 7.8.1 project builds, and 53 unique test-registration/path checks. TestEZ and Roblox Studio are not run by this workflow.
