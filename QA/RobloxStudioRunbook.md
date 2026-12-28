# AFTERLIFE Studio Test Execution Runbook

## Purpose

The CI Lune job is a compatibility simulator. This runbook defines the separate engine execution gate.

## Build and launch

From the repository root:

```sh
npm run qa:setup
npm run qa:verify
npm run qa:build
```

Open `.artifacts/rojo/tests.rbxlx` in Roblox Studio using a dedicated unpublished test experience/place. Do not connect Studio API access to production DataStores.

The Rojo test project mounts application services below `ServerScriptService.RuinedSeasonServices` and all registered test scripts below `ServerScriptService.Tests`. The test files are self-executing server Scripts. In Studio Play/Run or Team Test, they execute in the server context. Review server Output; each suite must emit its completion line, and any Script error, timeout, disabled Script, missing service, or missing completion line is a failure/unverified result.

## Evidence record

For every engine run, retain:

- Git commit SHA and QA branch/PR.
- Roblox Studio version and test place/universe identifiers (never production identifiers in public logs).
- Exact map/config/policy revisions.
- Play/Run or Team Test mode and simulated client count.
- Complete server Output plus client Output for client-state checks.
- Per-suite completed/passed/failed/timeout/skipped inventory.
- Any service API permissions enabled for the isolated test universe.
- Tester and date.

Do not use a Studio API access toggle against a live experience's stores. A separate test universe is required for persistence tests.

## Multiplayer sequence

Use StudioTestService from a Studio plugin when automating Play/Run or multiplayer scenarios. The documented API includes `ExecutePlayModeAsync`, `ExecuteRunModeAsync`, and `ExecuteMultiplayerTestAsync`. Capture the plugin's test result together with server/client output.

At minimum exercise:

1. Lobby admission and whole-party roster integrity.
2. Exact durable MatchPlace admission and duplicate/stale arrival rejection.
3. Client snapshot initialization, phase revision monotonicity and role projection.
4. Threat disconnect, global pause propagation, reconnect, early grace timer, expiry and retry exhaustion/manual recovery.
5. Combat/Survivor state/Objective/Threat behavior under active and paused match phases.
6. Five-map manifest/template/interaction marker readiness and cleanup.
7. Terminal outcome, immutable result handoff, reward idempotency, return/requeue and shutdown recovery.

Studio teleport tests use `TeleportAsync`; Roblox documents differences between Studio Test/Team Test and production server identifiers. Verify reserved-server transfer and retry behavior again in a dedicated published test universe before production sign-off.

## Release boundary

A Rojo build is place-file generation, not execution. A Lune pass is an emulator result, not engine evidence. A Studio Play/Run pass is engine evidence for that test place/configuration only. Published test-universe verification is separate. Production release still requires the ordered gates in Research/99.
