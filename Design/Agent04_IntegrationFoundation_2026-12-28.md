# Agent 04 — Integration Foundation and Conflict Register

**Project:** Ruin Season  
**Repository:** `enginejank-arch/Afterlife`  
**Branch:** `agent04/ruin-season-integration-foundation-2026-12-28`  
**Baseline:** PR #31 head `874b35b86c0ddb2922689d86fcd0ad2b9dcf469b`  
**Created:** 2026-12-28  
**Status:** Active engineering foundation; not launch-ready.

## 1. Scope and evidence boundary

This branch is deliberately isolated from `main` and starts from the latest inspected coherent MatchPlace results/return chain through PR #31. Existing draft branches are preserved. This document records source-backed findings and does not claim runtime execution.

Inspected:
- Canonical vault entrypoint and implementation roadmap.
- Canonical live repository state and final report checklist.
- GitHub PR metadata for #5, #7, #10, #13, #14, #17–#19, #24–#34.
- Changed-file inventories for #13, #14, #17, #24, #25, #26 and #34.
- MatchPlace bootstrap, readiness gate, MatchService, MapLoader, MultiplayerConfig, MatchRuntimeService and test.project.json at the PR #31 stack.
- PR descriptions and selected patch content for independent runtime, results, shutdown, map and compiler work.

No Luau analyzer, Rojo build, automated test suite, Roblox Studio session, DataStore operation, TeleportService operation or multiplayer test was run in this pass.

## 2. Selected integration baseline

The integration branch is based on PR #31 head:
`874b35b86c0ddb2922689d86fcd0ad2b9dcf469b`.

Reason:
- It is the latest inspected sequential MatchPlace branch before the unverified OD-070 party-continuity change.
- It includes the PR #17/#24/#25/#26/#27/#28/#29/#30/#31 ancestry.
- It contains the fail-closed readiness boundary, five-map runtime identity contract, gameplay transaction foundations, durable result/reward/return services, shutdown coordinator wiring, profile shutdown propagation, result builder/validator and destination policy.
- It avoids treating PR #32's OD-070 premise as approved without a current canonical decision.

This is a working base, not a claim that the stack is conflict-free or launch-ready.

## 3. Branch conflicts requiring explicit resolution

### C-01 — Independent MatchPlace runtime implementation

**Sources:** PR #14 branch `implementation/five-map-runtime-registration`; PR #17/#24/#25+ stack.

**Overlap:** PR #14 modifies MatchPlaceBootstrap, MapCatalog, MapLoader, MatchService, MultiplayerConfig and gameplay modules also touched by the later stack.

**Evidence:** PR #14 changed-file inventory includes:
- `src/match/MatchPlaceBootstrap.server.lua`
- `src/server/Services/MapCatalog.lua`
- `src/server/Services/MapLoader.lua`
- `src/server/Services/MatchService.lua`
- `src/server/Services/MultiplayerConfig.lua`
- threat, objective, escape and controller services.

**Resolution direction:** Keep the PR #17+ composition/readiness ancestry as the integration baseline. Port only unique PR #14 functionality after file-by-file contract review. Do not merge PR #14 wholesale.

**Risk:** Duplicate constructors, divergent map identity, incompatible lifecycle wiring, or loss of newer fail-closed behavior.

### C-02 — Results/reward/return duplication

**Sources:** PR #18/#19 and PR #26.

**Resolution direction:** PR #26 is the selected port on the PR #24/#25 lineage and includes the durable aggregate and lifecycle modules. Do not add a second result repository, return ledger, reward dispatcher or requeue coordinator from PR #19. Compare any unique behavior before porting.

**Risk:** Two sources of truth for immutable results, grants, return attempts or participant obligations.

### C-03 — Controller identity enum

**Values:** earlier lobby draft `EmbodiedMonster`; newer runtime/map parity `EmbodiedHunter`; Disaster mode `EnvironmentController`.

**Resolution direction:** Treat the newer pair `EmbodiedHunter` / `EnvironmentController` as the integration target, then reconcile all lobby, map catalog, manifest, loader, controller and test consumers. Do not retain an alias that conceals drift.

**Risk:** Incorrect controller presentation, map routing or spawn behavior.

### C-04 — OD-070 party continuity approval

**Source:** PR #32 asserts OD-070 approval and implements atomic party/group identity through role assignment and requeue.

**Canonical evidence:** The currently retrieved vault decision-register snapshot records approved OD-001–OD-068 and explicitly warns that OD-070 was not present. The latest retrieved entrypoint says to re-check the live owner register and not assume the snapshot is current.

**Resolution direction:** Do not integrate PR #32's policy-dependent behavior until the live canonical register or owner confirms OD-070. Continue unrelated work. Preserve PR #32 unchanged.

**Smallest owner decision needed:** Confirm whether OD-070 is approved, and whether its exact role-eligibility and party continuity semantics are canonical.

### C-05 — Map compiler versus runtime loader

**Sources:** PR #34 compiler chain; PR #24 MapLoader.

**Evidence:** PR #34 states that its compiler is authoring-only and not wired into the active PR #24 MapLoader/MatchPlace stack. All five manifests remain DesignOnly, RuntimeReady=false, and NumericTuningApproved=false.

**Resolution direction:** Preserve compiler as authoring validation. Design a narrow production compile/definition handoff only after manifest approval, complete version bundle, production template and numeric tuning approval. Runtime must remain fail-closed.

**Risk:** Treating successful authoring compilation as production map readiness.

### C-06 — Test project registration

**Sources:** #13, #17, #24, #26, #27–#31, #34.

**Resolution direction:** Consolidate mappings by exact test path, register each intended test exactly once, and ensure project root mapping resolves to the same service folder expected by test scripts. Existing test files are authored/registered evidence only until executed.

## 4. Verified architecture observations at selected baseline

### MatchPlace startup

The inspected bootstrap:
- Validates configuration and PlaceId.
- Requires a reserved server.
- Runs MatchPlaceReadinessGate before service construction.
- Requires all structural modules and at least one RuntimeReady map.
- Uses a single ShutdownCoordinator.
- Constructs backend, player data, arrival, profile and monetization services.

The inspected bootstrap does not yet construct the complete gameplay/result/return runtime. The structural readiness gate is therefore an admission barrier, not proof of a fully composed runtime.

### Readiness gate

The inspected gate requires 40 module names, including:
- Map and role systems.
- Objective, inventory, resource, crafting and shelter systems.
- Threat, combat and survivor-state systems.
- Result, reward, retry, return and disconnect policies.
- Match runtime and shutdown coordination.

Presence of a ModuleScript is necessary but insufficient. Constructor contracts, runtime wiring, approved policy configuration and live evidence remain separate requirements.

### Map loader

The inspected MapLoader:
- Rejects unsupported or non-ready map IDs before template lookup.
- Rejects PrototypeOnly templates.
- Verifies MapVersion and complete version-bundle attributes.
- Requires 11 distinct Survivor spawn markers.
- Separates EmbodiedHunter ThreatSpawn from EnvironmentController ControllerAnchor.
- Validates required folders before cloning.

This is a useful contract boundary; it does not establish that production map templates exist or are approved.

### Configuration

The inspected MultiplayerConfig has zero PlaceId sentinels and provisional values. Startup must remain blocked until real place IDs and required policy/configuration values are supplied and approved. Do not replace sentinels with guessed values.

## 5. P0 engineering sequence

1. Reconcile source branches and map the full changed-file overlap.
2. Verify canonical owner decisions and role semantics.
3. Establish one MatchPlace composition root with explicit dependency ownership and reverse-order cleanup.
4. Implement or port missing gameplay services only where contracts are approved and testable.
5. Integrate manifest compiler through a production-safe handoff without promoting design-only maps.
6. Connect objective interactions, combat, participant state, threat controllers and per-player escape.
7. Connect the single durable results/reward/return aggregate.
8. Consolidate test mappings and establish executable local/CI verification.
9. Update repository status and vault traceability from actual integrated evidence.

## 6. Hard constraints

- Never modify `main` directly.
- Never delete or overwrite existing draft branches.
- Never invent place IDs, DataStore names/scopes/keys/schemas, claim leases, reward amounts, retry budgets, disconnect grace, asset IDs, SKU prices or product grants.
- Never enable a map or commerce based on source presence alone.
- Never treat test registration as test execution.
- Never treat a draft PR's description as canonical owner approval.
- Never silently resolve a policy or schema conflict.

## 7. Verification ledger

| Item | State | Evidence |
|---|---|---|
| Integration branch created | DONE | Branch created from PR #31 head |
| Canonical entrypoint/roadmap inspected | DONE | Obsidian retrieval |
| Relevant PR ancestry inspected | DONE | GitHub PR metadata |
| Changed-file overlap inventory inspected | DONE | GitHub changed-file lists |
| MatchPlace bootstrap/readiness source inspected | DONE | PR #31 baseline files |
| OD-070 reconciled | BLOCKED | Latest retrieved register snapshot does not contain OD-070 |
| PR #14 port/reconciliation | NOT TESTED | Requires path-level source comparison |
| PR #34 compiler integration | NOT TESTED | Requires manifest/catalog/loader contract review |
| MatchPlace full composition | BLOCKED | Missing services/policies/configuration and wiring |
| Automated tests | NOT TESTED | No test execution in this pass |
| Luau/Rojo/Studio | NOT TESTED | No authorized runtime execution performed |
| Production readiness | BLOCKED | Maps and runtime gates remain closed |

## 8. Next owner/orchestrator actions

- Agent 01: confirm priority and provide owner decisions for unresolved policy conflicts.
- Agent 02: verify latest OD register, especially OD-069/OD-070 and any newer decisions.
- Agent 03: review branch DAG, commit ancestry and exact PR overlap before any merge/port.
- Agents 05–08: provide approved gameplay, art, audio and QA contracts needed to close runtime readiness.

**Status statement:** This branch is an integration foundation and evidence ledger. It does not claim a playable or launch-ready Ruin Season build.
