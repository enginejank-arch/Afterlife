# AFTERLIFE QA

## Reproducible local validation

On Linux x86_64:

    npm run qa:setup
    npm run qa

The setup command downloads pinned tool releases into the ignored .tools/bin directory and verifies every downloaded archive/runner against a pinned SHA-256 digest. The validation tasks can then be run individually:

| Command | Gate |
|---|---|
| npm run qa:verify | Resolve every Rojo $path, reject duplicate mappings, compare all registered test scripts to the filesystem, and enforce required cross-agent suites. |
| npm run qa:syntax | Compile every Luau file with the official luau-compile executable. |
| npm run qa:build | Build Junction, MatchPlace, and the isolated test Rojo projects to .artifacts/rojo/. |
| npm run qa:tests | Execute every registered .server.lua script in separate Lune sandboxes; up to four isolated workers run concurrently by default. |

Set QA_TEST_CONCURRENCY to a value from 1 to 8 to change the Lune worker limit. Per-script logs and a summary JSON are written to .artifacts/qa/test-logs and .artifacts/qa/lune-test-results.json.

The generated inventory is written to .artifacts/qa/test-inventory.md. Project audit and syntax evidence are also machine-readable JSON. A successful inventory check is a registration pass, not an execution pass.

## Pinned toolchain

CI pins Rojo 7.8.1, Lune 0.11.2, Luau 0.751, Selene 0.33.0, StyLua 2.7.0, and lune-test 0.3.2. Release archives and the lune-test script are SHA-256 checked in .github/scripts/install-qa-tools.sh. Rojo, Lune, Selene, and StyLua are also declared in rokit.toml. Luau compiler is installed separately from the official Luau release.

## Test architecture — what runs where

The repository's current corpus is self-executing Roblox server Scripts (.server.lua), not TestEZ suites and not TestService:RegisterTest callbacks. Every script is mapped under ServerScriptService.Tests in test.project.json. In Studio Play/Run or Team Test, Roblox runs these Scripts as server code and their assertions/errors appear in the server output.

The CI runner uses lune-test 0.3.2 on Lune 0.11.2. lune-test mounts the test Rojo project into a fake Roblox DataModel and executes each selected script in an isolated sandbox. This catches Luau behavior and many project/service/require contract regressions quickly, but it is not the Roblox engine. It does not prove real physics, replication, scheduler timing, engine-specific class behavior, actual DataStore consistency, reserved-server topology, or live TeleportService behavior.

TestService is a separate Roblox engine API for callback-based suites and TestCase assertions. The existing test corpus does not register TestService suites, so the QA runner does not claim that it uses TestService. StudioTestService is a Studio-only plugin automation API for Play/Run and multi-client tests; it is reserved for the external engine gate described below.

Selene, StyLua, and luau-analyze are advisory diagnostics at this stage. The project has no accepted lint/type baseline and has not pinned Roblox API type definitions. Their warnings are retained for review rather than weakening test assertions or misrepresenting diagnostics as regression-suite passes.

## Roblox Studio / engine verification

1. Build the isolated test place: rojo build test.project.json -o .artifacts/rojo/tests.rbxlx.
2. Open tests.rbxlx in Roblox Studio using a dedicated unpublished test place in a separate test experience/universe.
3. Run Play or Run and confirm all 78 server test Scripts appear under ServerScriptService.Tests and execute. Review server Output for each script's PASS/self-test summary and all Script errors. A missing output, disabled Script, timeout, or skipped suite is unverified.
4. Run Team Test with multiple clients for lobby admission, party integrity, client snapshot ordering, disconnect/reconnect, grace expiry, match completion, and return-to-hub.
5. Use StudioTestService from a Studio plugin for repeatable Play/Run or multiplayer sessions where automation is available; retain the run arguments, client count, returned result, and server/client logs.
6. Record exact commit, place version, map/configuration revisions, client count, and test result. Do not test against production DataStores.

Roblox TestService APIs only work with TestService.Enabled during Studio playtesting/Team Test; they are disabled in Edit mode and published live servers. The current scripts do not use TestService registration, which is why ordinary server Script execution is the present engine check.

## External verification requirements

- Studio engine execution and server/client output capture.
- Team Test / StudioTestService multi-client admission and disconnect/rejoin.
- Actual reserved-server arrival and transfer recovery. Studio teleport test has documented environment differences; validate critical semantics in a dedicated published test universe as well.
- DataStore/profile lease, ordered mutation queue, durable results/rewards and shutdown recovery in an isolated test universe.
- MessagingService queue/worker delivery, retry and idempotency under service failure.
- Physical five-map template completeness, collisions, protected volumes, markers, spawn positions and streaming behavior.
- Client state, HUD/input behavior, accessibility and supported-device verification.
- Approved production PlaceIds, policy revisions, reward configuration and monetization identifiers.

For persistent state, Roblox warns that Studio API access may touch the same DataStores as the live experience when enabled for that experience. Use a separate test version/universe and never enable Studio API access against production data.

A missing artifact, disabled workflow, empty status, skipped job, unexecuted script, or emulator-only result is unverified, never a pass.


## First independent-run evidence

The first full independent job on the earlier 76-suite checkpoint reported 30/76 Lune scripts passed and 46/76 non-passing. Per-script logs contained 17 unsupported fake Instance classes, 3 scheduler/yield limitations, 2 MatchBackend source parse errors, 3 freeze/readonly-table exceptions and 21 other assertion, contract or runtime failures. The runner now classifies known emulator limitations as blocked; any blocked or failed suite still fails the overall gate. Assertions remain unchanged.


## Latest independent PR #78 run — 2026-12-28

The independent workflow run [52275567925](https://github.com/enginejank-arch/Afterlife/actions/runs/52275567925) checked out merge commit `8f9f50e7a5e5417f6f45955e7e99404fe0178c20`, combining QA head `d12a889975602c9aaa1ae8dfa7e1a5bbe92c1cc2` with base `6d7d574b84f4e5498f3ebae63b2e6e4cdf818563`.

- Project inventory: **PASS** — 78 registered server scripts.
- Official Luau syntax compilation: **PASS** — 223 files.
- Rojo builds: **PASS** — Junction/default, MatchPlace, and test projects.
- Lune: **FAIL** — 33 passed, 25 failed, 20 blocked (78 total).
- Advisory diagnostics completed but do not count as release verification.
- Roblox Studio, Team Test, isolated-universe service integration, physical map validation and device/accessibility verification remain external gates.

The Lune failures are not all emulator limitations: 16 assertion/contract failures, 6 runtime failures and 3 immutability failures remain. The 17 unsupported fake Instance classes and 3 scheduler limitations remain blocked, not passed. The overall QA gate correctly fails while any failure or block remains.

See [IndependentRun_52275567925.md](IndependentRun_52275567925.md) for per-suite classifications, owner routing, and remediation order. Do not infer that passing syntax/build/inventory proves gameplay correctness.

## Current OD-070 verification — 2026-12-28

The current Agent 01 integration branch includes the owner-approved OD-070 role-independence implementation. The decision is documented in Obsidian vault PR [#107](https://github.com/enginejank-arch/obsidian-afterlife/pull/107); that PR remains open and the vault main decision register has not yet been updated. Keep this source/vault synchronization gate visible.

Agent 08 updated three tests only:
- `MatchmakingPolicyTest.server.lua`: party members are eligible for the single Threat role; added party 1v1, full-party roster and final-slot append cases.
- `PartyContinuityPolicyTest.server.lua`: mixed-role intact party can requeue after every member's verified return.
- `ResultBuilderValidatorTest.server.lua`: Threat-in-party result accepted; added a two-member party 1v1 result.

All three updated tests passed.

The latest completed run is [52279809811](https://github.com/enginejank-arch/Afterlife/actions/runs/52279809811), run 185, on QA head `5c433b34d6a39faed571d74d5d5c664790bb7e62` and source integration head `c349b3c5ea5cd79c172cc4ab98a1022af726c45d`.

- Project inventory: **PASS** — 82 registered paths, 82 source scripts, no missing/duplicate paths, required coverage present.
- Luau syntax: **PASS** — 229/229 files compiled.
- Rojo: **PASS** — default/Junction, MatchPlace and test projects.
- Lune: **FAIL** — 37 passed, 24 failed, 21 blocked (82 total).
- Failure split: 12 assertion/contract, 9 runtime, 3 immutability.
- Block split: 17 unsupported fake Instance classes, 4 scheduler emulation.
- Advisory diagnostics completed; advisory only.
- Studio, Team Test and isolated-universe service integration were not run.

See [Agent08_OD070Verification_52279809811.md](Agent08_OD070Verification_52279809811.md) for exact per-test outcomes, blocked classes, signatures and owner routing. The previous completed 82-suite run [52279112256](https://github.com/enginejank-arch/Afterlife/actions/runs/52279112256) was on the pre-OD-070 source head and is retained as historical comparison only.

The overall QA/release gate remains **NO-GO**. Do not treat emulator passes as Roblox engine verification.

## Defect register — current OD-070 run

The machine-readable run [52279809811](https://github.com/enginejank-arch/Afterlife/actions/runs/52279809811) has a companion defect register: [DefectRegister_52279809811.md](DefectRegister_52279809811.md). It assigns stable IDs, provisional severities, affected systems, test evidence, suspected causes, owners and verification requirements to all 24 failed tests, and separately tracks all 21 emulator-blocked tests. Failed tests remain untriaged until their owner confirms the root cause; blocked tests are unverified, not defects and not passes.
