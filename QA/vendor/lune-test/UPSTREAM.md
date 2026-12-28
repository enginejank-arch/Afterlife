# Vendored Lune Test Runner

- Upstream: https://github.com/pigxity-games/lune-test
- Pinned release: `0.3.2`
- Source commit: `044b7da4f78897465a36c6bd65b22f623a4d3098`
- License: Apache License 2.0 (see LICENSE)
- Purpose: execute the project's self-running Roblox server Scripts in a deterministic fake Roblox DataModel under Lune.

AFTERLIFE-only compatibility changes:
- Added fake Instance class contracts used by the project: BindableEvent, ValueBase/StringValue/IntValue/BoolValue/ObjectValue, Humanoid, ParticleEmitter, Sound, PointLight, and TeleportOptions.
- Implemented BindableEvent Event/Fire, ValueBase Changed semantics, minimal Humanoid health signals, and minimal ParticleEmitter/Sound methods used by tests.
- Added a bounded scheduler drain API; the CLI runner uses a scheduler-managed coroutine for each server Script so task.wait/task.spawn are schedulable while non-terminating loops fail at a fixed step ceiling.

These are test doubles only. They do not implement Roblox physics, actual particle rendering, audio output, humanoid locomotion, replication, DataStoreService, TeleportService, MessagingService, or the full engine class model. Roblox Studio Play/Run and isolated test-universe integration remain required.
