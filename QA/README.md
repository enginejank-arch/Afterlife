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
3. Confirm every server test Script registered by the current test.project.json is present under ServerScriptService.Tests and executes. Review server Output for each script's PASS/self-test summary and all Script errors. A missing output, disabled Script, timeout, or skipped suite is unverified.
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

## Historical independent-run evidence — 2026-12-28

The first full independent job on the earlier 76-suite checkpoint reported 30/76 Lune scripts passed and 46/76 non-passing. Per-script logs contained 17 unsupported fake Instance classes, 3 scheduler/yield limitations, 2 MatchBackend source parse errors, 3 freeze/readonly-table exceptions and 21 other assertion, contract or runtime failures. The runner now classifies known emulator limitations as blocked; any blocked or failed test continues to fail the overall gate. Assertions remain unchanged.

The independent PR #78 run [52275567925](https://github.com/enginejank-arch/Afterlife/actions/runs/52275567925) checked out merge commit `8f9f50e7a5e5417f6f45955e7e99404fe0178c20`, combining QA head `d12a889975602c9aaa1ae8dfa7e1a5bbe92c1cc2` with base `6d7d574b84f4e5498f3ebae63b2e6e4cdf818563`.

- Project inventory: PASS — 78 registered server scripts.
- Official Luau syntax compilation: PASS — 223 files.
- Rojo builds: PASS — Junction/default, MatchPlace, and test projects.
- Lune: FAIL — 33 passed, 25 failed, 20 blocked (78 total).
- Advisory diagnostics completed but do not count as release verification.
- Roblox Studio, Team Test, isolated-universe service integration, physical map validation and device/accessibility verification were not run.

The 25 failures comprised 16 assertion/contract failures, 6 runtime failures and 3 immutability failures. The 20 blocked suites comprised 17 unsupported fake Instance classes and 3 scheduler limitations. This result is historical evidence for that exact checkout, not the current source baseline.

See [IndependentRun_52275567925.md](IndependentRun_52275567925.md) for the earlier per-suite classifications, owner routing, and remediation order.

## Current independent run — 2026-12-28

The current Agent 01 source head is `f6c7d6d6051048f984cbdfa2e2ea3cf70debe5be`. AFTERLIFE QA run [52279112256](https://github.com/enginejank-arch/Afterlife/actions/runs/52279112256) completed with an overall **FAIL**:

- Project inventory: PASS — 82 registered paths, 82 source scripts, no missing/duplicate paths; required coverage entries present.
- Luau syntax: PASS — 229/229 files compiled.
- Rojo builds: PASS — default/Junction, MatchPlace and test projects.
- Lune: FAIL — 36 passed, 22 failed, 24 blocked (82 total).
- Advisory diagnostics completed; advisory only.
- Roblox Studio, Team Test and isolated-universe service integration were not run.

See [Agent08_IndependentRun_52279112256.md](Agent08_IndependentRun_52279112256.md) for exact test classifications, blocked Instance classes, failure signatures, owner routing and remediation order. Do not treat the 36 emulator passes as Studio verification. Release remains NO-GO.
