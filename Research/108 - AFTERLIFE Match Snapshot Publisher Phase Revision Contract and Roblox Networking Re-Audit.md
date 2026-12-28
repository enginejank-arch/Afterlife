# 108 - AFTERLIFE Match Snapshot Publisher, Phase Revision Contract and Roblox Networking Re-Audit

**Date:** 2026-12-28  
**Branch:** `codex/afterlife-match-snapshot-publisher-v1`  
**Implementation baseline:** `codex/rs-survivor-client-experience` (the server/client contract branch underlying PR #62).  
**Scope:** First server-side implementation slice paired with the version-fenced MatchPlace client state/HUD.  
**Verification boundary:** Source review and repository registration only. No Luau analyzer, TestEZ, Roblox Studio, Rojo build, multiplayer, live service, publish or deployment success is claimed.

## 1. Why this slice was selected

Cross-reference of Research/92, Research/99, Research/102–104, the current MatchClientState/MatchClientController source, MatchService and MatchPlaceBootstrap found a concrete client/server contract gap:

- The client accepts snapshots only when ProtocolVersion, SnapshotType, MatchId, MapId, MapVersion, MatchConfigVersion, Phase, PhaseRevision, DomainType, DomainRevision and ServerTimestamp are valid.
- The client discovers server-created RemoteEvents named MatchSnapshot, MatchNotification and MatchStatusResponse.
- The inspected MatchService snapshot contained MapVersion and Phase, but did not expose a monotonic PhaseRevision.
- The inspected MatchPlace bootstrap did not create the three match remotes or construct a publisher.
- The client correctly refuses to create remotes and does not author gameplay state.

This implementation addresses the missing phase revision and server-publisher module without fabricating domain mutation schemas or claiming the MatchPlace composition root is complete.

## 2. Implemented source changes

### 2.1 MatchService phase revision

- Initialize a new match at PhaseRevision = 1.
- Increment PhaseRevision exactly once after each validated phase transition.
- Include PhaseRevision in GetMatchSnapshot() output.
- The revision is independent of wall-clock timestamps and provides deterministic stale-phase rejection.

### 2.2 Multiplayer configuration version

- Add explicit MatchConfigVersion = `match-config.v1`.
- Config.Validate rejects a missing/empty version.
- The version must be bumped when phase semantics or the client-visible match configuration contract changes. It is not a substitute for an approved map content/version bundle.

### 2.3 MatchSnapshotPublisher
- Added the publisher to the structural MatchPlace required-module inventory; the gate verifies its presence, not that the publisher has been constructed or started.

Added `src/server/Services/MatchSnapshotPublisher.lua`:

- Creates/validates server-owned ReplicatedStorage/AfterlifeRemotes RemoteEvents.
- Provisions MatchSnapshot, MatchNotification and MatchStatusResponse.
- Listens to MatchService.PhaseChanged and Players.PlayerAdded.
- Publishes the initial/current snapshot when possible and re-publishes after phase transitions.
- Emits a server-generated notification EventId and monotonic DomainRevision.
- Requires an explicit MatchConfigVersion and injected Roblox services.
- Uses the existing MatchService:GetMatchSnapshot() public read API.
- Does not accept client mutations or invent an intent router.

### 2.4 Per-recipient information projection

The publisher intentionally does not forward the internal MatchService snapshot wholesale.

Public fields are limited to match/map identity, phase/revision, timing, outcome, extraction readiness and aggregate counts. Each recipient receives only their own role assignment as OwnRole. The publisher omits the full roster, the full assignment table, ThreatUserId, other players' role assignments, profile state, lease tokens, transfer credentials and server-only map definitions.

This follows the client protocol's privacy constraints in Research/92 and Roblox's server-authority/client-server security guidance.

### 2.5 Client snapshot consumption

- Added `MatchClientState:GetDomainSnapshot(domainType)` to expose a defensive copy of one accepted domain payload without exposing the mutable internal state table.
- Updated the MatchPlace HUD to display only the recipient's own role from the Match domain payload. If no role projection has arrived, it displays a pending state rather than inferring one.
- Extended MatchClientState contract tests to verify domain access, missing-domain behavior and defensive-copy isolation.

### 2.6 Regression source

Added and registered `MatchServicePhaseRevisionTest.server.lua`, covering:
- initial positive phase revision;
- Lobby → Preparation increments revision;
- Preparation → Active increments revision;
- returned snapshots expose the committed phase and revision.

The test is authored/registered, not executed.

## 3. Roblox platform research cross-reference

Official Creator Hub documentation reviewed on 2026-12-28:

1. **Remote events and callbacks** — RemoteEvents are asynchronous one-way communication; clients and servers must use the correct replicated location and event direction. The publisher creates remotes on the server and sends server-to-client state only.  
   https://create.roblox.com/docs/scripting/events/remote
2. **Securing the client-server boundary** — client-supplied arguments and instance references are untrusted; critical actions require server validation. This publisher accepts no gameplay mutation requests and projects only server-derived values.  
   https://create.roblox.com/docs/scripting/security/client-server-boundary
3. **Server authority model** — server state is authoritative while clients report inputs; prediction/presentation must not be confused with authoritative outcomes. The HUD remains a presentation consumer.  
   https://create.roblox.com/docs/projects/server-authority
4. **Client-server runtime** — server maintains authoritative replicated state; clients receive runtime DataModel state. Remote provisioning belongs to server composition, not LocalScripts.  
   https://create.roblox.com/docs/projects/client-server
5. **Luau type checking** — strict typing and Studio Script Analysis are available, but repository source presence is not equivalent to successful engine analysis.  
   https://create.roblox.com/docs/luau/type-checking
6. **Teleport between places** — TeleportAsync is the server-side API for place/server transfer; transfer remains a separate backend/admission concern and is not replaced by this snapshot publisher.  
   https://create.roblox.com/docs/projects/teleport
7. **Data stores and memory stores** — durable player/result state belongs in DataStores; high-throughput temporary cross-server matchmaking state belongs in MemoryStores. Client snapshots are ephemeral replication and are not persistence.  
   https://create.roblox.com/docs/cloud-services/data-stores  
   https://create.roblox.com/docs/cloud-services/data-stores-vs-memory-stores

## 4. Important implementation boundaries

This slice does **not** complete MatchPlace runtime composition.

Still required before the publisher can be started in production:

- Construct MatchService and its complete approved dependency graph in MatchPlaceBootstrap.
- Construct MatchSnapshotPublisher with Players, ReplicatedStorage, HttpService, MatchService and Config.MatchConfigVersion.
- Start the publisher before MatchArrivalService can admit the final roster and before MatchRuntimeService can transition the match.
- Add explicit snapshot domains for objectives, participant state, inventory, crafting, shelter, threat abilities, extraction, results and reward/return status only after each owning service's safe projection is defined.
- Add request/response handling only after OD-071/domain-owner payload and reason-code schemas are approved. Do not expose generic client mutation endpoints.
- Ensure cleanup destroys publisher connections before destroying MatchService and the remaining dependency graph.

The existing MatchPlace bootstrap on the base branch still does not construct MatchRuntimeService, MatchService, RoleService, MapLoader, ObjectiveService, RewardService or the full lifecycle graph. A standalone publisher module does not close that composition gap.

## 5. Current release blockers carried forward

- Production LobbyPlaceId and MatchPlaceId remain zero sentinels; startup correctly fails closed.
- All five map catalog entries remain RuntimeReady=false with TBD version bundles.
- Owner-approved RewardPolicy, DisconnectPolicy, SurvivorVictoryPolicy and numeric balance values remain separate approval gates.
- Full server-side service graph and gameplay domain snapshot publication remain incomplete.
- Lobby client and full MatchPlace client journey remain incomplete.
- No Rojo build, Luau type analysis, automated test execution, Studio integration, multiplayer validation, DataStore/MessagingService/TeleportService validation, publishing or deployment is claimed.
- No human playtesting is authorized before the complete operational V1 gates and explicit owner authorization in Research/99.

## 6. Re-evaluated work order

1. Reconcile the PR #62 client protocol with the new server publisher and verify exact field parity.
2. Finish the MatchPlace composition graph against Research/50 and Research/67, using consumer-before-producer startup and reverse-order cleanup.
3. Wire the publisher into the composition root and add owner-approved domain snapshot projections.
4. Reconcile MatchRuntimeService, MatchService, SurvivorStateService and ObjectiveService as the single participant/outcome authority.
5. Finish durable result/reward/return recovery and transfer dispatch/MatchId migration gates.
6. Integrate Inventory, Resource, Crafting and Shelter consumers against the approved shared catalog and movement trust adapter.
7. Integrate Combat, Threat, map hazard and individual escape systems.
8. Author and validate all five map templates, version bundles and production manifests.
9. Complete lobby/MatchPlace client UX, semantic input, camera/audio/animation and accessibility.
10. Complete shop/progression and platform production configuration.
11. Run static analysis, automated suites, Rojo builds, Studio, multiplayer, persistence/teleport fault-injection and operational release gates when the relevant execution integrations are available.

Each completed slice must trigger another source/contract audit. Do not mark a gate complete based only on module presence.

## 7. Source files changed in this slice

- `src/server/Services/MatchSnapshotPublisher.lua` — new.
- `src/match/client/MatchClientState.lua` — defensive domain snapshot read API.
- `src/match/client/MatchClientController.client.lua` — recipient-only role presentation.
- `tests/MatchClientStateTest.server.lua` — defensive domain payload coverage.
- `src/server/Services/MatchService.lua` — PhaseRevision initialized, incremented and included in snapshots.
- `src/server/Services/MatchPlaceReadinessGate.lua` and `tests/MatchPlaceReadinessGateTest.server.lua` — publisher module presence is now a structural requirement.
- `src/server/Services/MultiplayerConfig.lua` — explicit MatchConfigVersion and validation.
- `tests/MatchServicePhaseRevisionTest.server.lua` — new regression source.
- `test.project.json` — test registration.
- `README.md` and `Research/00 - Research Master Index.md` — implementation/research inventory updates.

## 8. Evidence and confidence

- High confidence: source contracts and code paths described above were fetched from the named GitHub branch during this pass.
- Medium confidence: Roblox platform recommendations are based on current official Creator Hub documentation linked above.
- Not established: compilation, type safety, test pass, runtime behavior, integration, live platform service behavior, Studio deployment or production readiness.
