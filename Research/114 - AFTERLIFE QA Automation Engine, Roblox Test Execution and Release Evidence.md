# 114 — AFTERLIFE QA Automation Engine, Roblox Test Execution and Release Evidence

**Date:** 2026-12-28  
**Owner:** Agent 5 — QA, Automation and Release Verification  
**Baseline:** Agent 1 integration head `84e195bc227afca2d49cbc7d8237f7f70a92d588`  
**QA implementation:** PR #78, branch `qa/agent5-release-validation-20261228`  
**Status:** Automated pipeline authored; latest-head CI evidence pending; Roblox engine and external service gates remain open.

## 1. Objective and source-of-truth

This document operationalizes the test and release-evidence gap identified in Research/38, Research/48 and Research/99. It supersedes their historical statement that no automated test infrastructure exists, but does not change their product/release gates.

Current baseline audit:
- Three independent Rojo mappings: Junction/default, MatchPlace, and test-only.
- 78 server-side `.server.lua` test Scripts.
- 78 test Scripts registered by `test.project.json`.
- Registration and source sets match exactly at Agent 1 head `84e195bc227afca2d49cbc7d8237f7f70a92d588`.
- Regression coverage includes MatchPlace composition, admission/transfer, party continuity, gameplay and Threat routes, map identity/readiness, map interaction marker resolution, results/rewards, persistence/recovery, and client snapshot revisions.

A file existing in Git is not test execution. A mapping audit, parser result, Rojo build, Lune run, Studio run, published test-universe result and production verification are distinct evidence levels.

## 2. Current test architecture and runner decision

### Existing shape
The current tests are self-executing Roblox server Scripts. They obtain Roblox services through `game:GetService`, require service ModuleScripts mounted below `ServerScriptService.RuinedSeasonServices`, run assertions immediately, and emit completion output. They are not:
- TestEZ suites;
- `TestService:RegisterTest` callback suites;
- ordinary pure-Lua functions with injected-only dependencies.

No TestEZ dependency or TestEZ suite registry exists in the inspected repository baseline.

### Why Lune is the CI emulator
The QA pipeline uses the upstream `lune-test` runner (0.3.2) on Lune (0.11.2). Its documented capabilities include fake Roblox globals/instances/services, Instance-based and path-based requires, sandboxed execution, and deriving mounted services from Rojo project files. The QA manifest points to `test.project.json`, so the test runner consumes the same project mapping audited and built by Rojo.

Every registered server Script is launched as a separate sandbox selection. Four isolated workers run concurrently by default (configurable from 1–8). A per-script result and log is retained. A failed, timed-out, or unspawnable script is failed; a missing or empty inventory is a hard failure.

Lune is intentionally an intermediate gate. It cannot prove Roblox physics, replication, production scheduler timing, real DataStore atomicity, MessagingService delivery, reserved-server topology, actual TeleportAsync, avatar/device behavior or authored 3D map readiness.

### Native engine route
The test project maps the scripts under ServerScriptService.Tests as Scripts. In Studio Play/Run or Team Test, Roblox executes those Scripts in the server process. Server Output must be captured and every mapped Script must be observed as executed. Do not label this engine execution simply because Rojo created an `.rbxlx`.

Roblox TestService is a different callback-oriented test API. Its RegisterSuite/RegisterTest/RunTestsAsync APIs are enabled only while TestService.Enabled is true in Studio Play/Run or Team Test; they are disabled in Edit mode and published live servers. The present Script-based corpus does not use TestService registration, so the QA runner does not claim TestService execution.

Roblox StudioTestService is a Studio-only plugin API for automating Play/Run and multiplayer tests. It supports plugin-launched multiplayer scenarios and is suitable for repeatable join/leave and client-state test orchestration once the Studio automation integration is available.

## 3. Toolchain and gate design

The CI toolchain is pinned and downloads are SHA-256 verified:
- Rojo 7.8.1 — project mapping validation and three place builds.
- Lune 0.11.2 — local Luau execution environment.
- Luau 0.751 — official Luau syntax/bytecode compiler.
- lune-test 0.3.2 — fake-Roblox sandbox runner.
- Selene 0.33.0 — static lint diagnostics.
- StyLua 2.7.0 — formatting diagnostics.
- luau-analyze — advisory static type diagnostics when available; Roblox API definition files are not yet pinned.

Five independent Actions jobs now report:
1. Rojo mapping + inventory/coverage audit.
2. Luau syntax compilation.
3. Rojo builds for default, MatchPlace and test projects.
4. Lune execution of every registered Script.
5. Advisory lint, format and type diagnostics.

Independent jobs are important: a parser failure should fail the parser gate without erasing build or sandbox-test evidence. Jobs upload artifacts even on failure. The workflow is triggered on pushes and PRs to main, agent/codex implementation branches, QA branches and integration branches.

## 4. Project-specific coverage contract

Required suites are grouped by owning system:
- Agent 1: runtime composition, admission, durable transfer, queue/party continuity, startup/shutdown and return adapters.
- Agent 2: combat, survivor state, Threat ability catalog/runtime/effect pairings, five-map orchestration, disconnect and pause recovery, result handoff.
- Agent 3: five-map manifest identity, compiler, template and runtime readiness, plus stable interaction marker resolution shared with Agent 1.
- Agent 4: client snapshot state, monotonic phase revision and publisher contracts.
- Cross-agent gates cover runtime/admission handoff, Threat/outcome recovery, map identity and client snapshot publication.

The contract JSON is a minimum registration set, not a code-coverage percentage and not an execution assertion. Required test additions must remain stable and must not be weakened to make a run green.

## 5. Defect evidence discovered by first CI run

The initial QA run on commit `14d06aab0c48f7b26a58829f8f22d053e3b4641a` passed project mapping and exact inventory checks (65/65) but official `luau-compile` failed in `src/server/Services/MatchBackend.lua` within `RetryFailedPlayers`:
- line 854: expected `)` closing the `pcall(function()` opened at line 722, got `if`;
- line 858: expected identifier, got `)`;
- line 884: expected end-of-file, got `end`.

The compile output is an executed failure, not an authored assertion. Agent 5 reported this to Agent 1 on PR #69. QA does not patch MatchBackend because Agent 1 owns the transfer implementation. New independent CI jobs re-run syntax, Rojo build and Lune tests against the current integration head so all available evidence can be captured in the presence of a syntax error.

## 6. Cross-reference to AFTERLIFE engineering research

- Research/09: preserves the distinction between software validation and cohort/player KPI evidence. Retention and player-quality metrics require actual cohorts; they are not code test results.
- Research/38: defines code-audit risk, static verification and honest status labels. This automation makes its project/test evidence repeatable.
- Research/39 (Roblox Production Engineering Deep Reference): establishes partially managed Rojo/Git code workflow while Studio remains authoritative for authored map assets. CI therefore validates source projects but cannot certify physical maps.
- Research/48: defines the end-to-end V1 journey and integration/release gate. A passing module suite does not mean that match composition, durable return, reward and player presentation are operational.
- Research/83: records known profile leases, persistence, MatchBackend and lifecycle hazards. QA recovery tests must exercise those invariants without changing retry/lease policy to satisfy a test.
- Research/99: maintains ordered readiness gates and human-playtest entry criteria. This QA system supplies evidence; it does not waive owner approval, production setup, compliance or the explicit human-playtest gate.
- Agent 1 PR #69 and its current integration branch: supplies the MatchPlace composition/admission graph and integration blockers.
- Agent 2 PR #66: owns Threat/outcome/disconnect policy and the canonical recovery test behavior.
- Agent 3 PR #63: owns authored five-map content and map template readiness.
- Agent 4 PR #62: owns client presentation and client-state integration.

## 7. Roblox platform research and implications

### TestService vs StudioTestService
Official Creator Hub TestService documentation describes RegisterSuite, RegisterTest and RunTestsAsync and states tests only run when TestService.Enabled is true in Studio playtesting/Team Test. Edit mode and published live servers do not enable it. The current repo's self-executing Scripts therefore use regular Play/Run execution, not TestService callback suites.

StudioTestService is a separate Studio-only service exposed to plugins. It can launch Play/Run or a multiplayer test, add simulated players and coordinate the server/client test lifecycle. Use it for Studio automation only; its availability does not create a headless GitHub Actions engine runner.

### Luau compile and type checking
Luau is a gradually typed language. Syntax compilation is a hard blocking gate because no Roblox API stubs are needed to parse source. Static type analysis is useful but requires API definitions/configuration and a project warning baseline. A type-analysis warning is distinct from a syntax error and must be reported separately.

### DataStore safety
Roblox's DataStore guidance warns that Studio API access can reach the same stores used by the live experience when enabled. Integration tests must use a separate test universe/version and separate store namespace, not a developer Studio session connected to production data.

### Teleport testing
Roblox supports TeleportAsync tests in Studio Test and Team Test with a new test server, but documents differences for private-server/job identifiers and some operations. Critical reserved-server/TeleportInitFailed/recovery claims still require controlled published test-universe verification.

## 8. External verification gates that remain open

1. Roblox Studio Play/Run execution with server Output captured for every test Script.
2. StudioTestService or equivalent multi-client automation for lobby, admission, client state, join/leave, Threat disconnect and grace-expiry scenarios.
3. Published test-universe transfer/reconciliation through actual reserved servers.
4. DataStore lease fencing, ordered mutation queues, durable match results/rewards and shutdown recovery.
5. MessagingService queue/worker delivery, duplicate delivery and retry exhaustion.
6. Physical five-map model/marker/collision/spawn/protected-volume inspection and runtime readiness.
7. Client UX, input, accessibility, device, streaming and replication checks.
8. Owner approval of PlaceIds, policy revisions, rewards, product identifiers and production configuration.

A missing workflow run, empty status, missing artifact, skipped script, or Lune-only test result is not an engine pass. A passing Studio run in an unpublished test place is not proof of production behavior.

## 9. Release rule

Keep release NO-GO until the current automated blocking gates pass, failures are repaired by the owning agents, engine/service integrations have evidence in a dedicated test experience, maps/client are inspected in Roblox Studio, and Research/99 entry conditions are explicitly satisfied. No QA result is allowed to upgrade a system beyond the environment in which the evidence was collected.

## Sources

- Roblox TestService: https://create.roblox.com/docs/reference/engine/classes/TestService
- Roblox StudioTestService: https://create.roblox.com/docs/reference/engine/classes/StudioTestService
- Roblox Studio testing modes: https://create.roblox.com/docs/studio/testing-modes
- Roblox Luau type checking: https://create.roblox.com/docs/luau/type-checking
- Roblox Data Stores: https://create.roblox.com/docs/cloud-services/data-stores
- Roblox Teleport between places: https://create.roblox.com/docs/projects/teleport
- Lune-test manifest and CLI docs: https://pigxity-games.github.io/lune-test
- Rojo: https://rojo.space/docs/v7/


## 10. First independent-run evidence

On the 76-suite integration checkpoint, the Lune job executed all scripts and reported 30/76 passed and 46/76 non-passing: 17 unsupported fake Instance classes, 3 scheduler/yield limitations, 2 source parse failures in MatchBackend, 3 table-freeze/readonly exceptions, and 21 remaining assertion, contract or runtime failures. The Luau compiler independently reported the MatchBackend parser defect. The Rojo job built default and MatchPlace but rejected the earlier test.project.json because a file mapping redundantly declared Script for a .server.lua file. The current Agent 1 integration baseline has no such explicit class override; the QA verifier now checks for regressions. These failures remain recorded and are not converted into passes.
