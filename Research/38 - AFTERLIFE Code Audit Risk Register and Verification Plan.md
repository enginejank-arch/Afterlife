# 38 - AFTERLIFE Code Audit, Risk Register and Verification Plan

**Prepared:** 2026-12-26  
**Status:** Static repository audit and test plan. No Studio execution was performed.  
**Purpose:** Make code status, integration risks and verification work visible and repeatable.

## 1. Audit scope and method

Inspected the GitHub `main` tree, README, Rojo mappings, current engineering guide, project audit and representative modules:
- MultiplayerConfig
- WaitingRoomServer
- ObjectiveService
- MatchService
- MatchPlaceBootstrap

The source tree is small enough for a full file-by-file review next, but this checkpoint is a focused architecture/static audit. No claim of full semantic verification is made.

## 2. Confirmed source layout

- `src/server/Services/`: server services.
- `src/server/WaitingRoomBootstrap.server.lua`: waiting-room bootstrap.
- `src/match/MatchPlaceBootstrap.server.lua`: MatchPlace admission/bootstrap.
- `default.project.json`: maps only server source.
- `match.project.json`: maps server Services and MatchPlace bootstrap.
- No client source tree exists in the inspected Git tree.
- No test directory or automated test suite appears in the inspected Git tree.
- README states no automated test suite/test-first workflow is being added under the current project directive.

## 3. Strengths observed

- `--!strict` appears in inspected modules.
- Service dependencies are injected.
- Lobby requests use explicit action allowlists and strict schemas.
- WaitingRoomServer uses server-side rate buckets and clears per-player rate state on departure.
- ObjectiveService validates finite positive progress, roster membership, role authorization, objective state, dependency references and cycles.
- Objective interactions use bounded idempotency ledgers.
- MatchService validates roster uniqueness, player admission, role count and phase transitions.
- Match resolution has a pending outcome and reward retry guard.
- MatchPlaceBootstrap requires reserved-server context and durable arrival admission.
- README describes durable transfer records, profile sessions and receipt ownership.

These are static observations, not test results.

## 4. Risks and verification questions

### R1. Client source and Rojo mappings absent
**Evidence:** recursive repository tree has no `src/client` or client mapping.  
**Impact:** no committed lobby consumer, HUD, input, camera, audio or animation presentation.  
**Action:** approve client tree and implement one end-to-end lobby vertical slice.  
**Priority:** Critical for playable UX.

### R2. Match runtime integration incomplete
**Evidence:** README explicitly says full MatchPlace runtime is not yet integrated; MatchPlaceBootstrap currently starts arrival/profile/monetization services but does not visibly construct MapLoader, ObjectiveService, RoleService, MatchService, RewardService or MatchRuntimeService in the inspected bootstrap.  
**Impact:** players may be admitted/profile-loaded without a complete playable match runtime.  
**Action:** design and integrate a dedicated composition root with startup gates and deterministic cleanup.  
**Priority:** Critical.

### R3. Objective world adapter missing
**Evidence:** ObjectiveService comment assigns world interaction validation to trusted adapters; no adapter appears in the inspected source tree.  
**Impact:** objective graph/progress primitives do not provide playable interactions by themselves.  
**Action:** add server-owned interaction adapter after map definitions and interaction rules are approved.  
**Priority:** Critical.

### R4. Objective progress amount trust boundary
**Evidence:** UpdateProgress accepts an `amount` argument and trusts the caller to be a validated adapter, as documented in its comment.  
**Impact:** an unsafe caller could grant excessive progress even though the service clamps final progress.  
**Action:** ensure only server-owned adapter calls it; derive progress amount from server-side action definitions; add max-per-action and phase validation at the adapter boundary. Consider tightening the service API to accept an action ID rather than arbitrary amount.  
**Priority:** High.

### R5. Match phase and objective phase contract
**Evidence:** MatchService owns phases; ObjectiveService UpdateProgress does not receive or validate match phase.  
**Impact:** without an adapter gate, objectives may accept progress in unintended phases.  
**Action:** adapter must enforce allowed phase/objective-type combinations; ideally pass an immutable server-verified context or centralize action authorization.  
**Priority:** High.

### R6. Objective dependency failure propagation
**Evidence:** FailObjective marks an objective failed but does not visibly cascade failure/lock handling to dependents.  
**Impact:** downstream objectives may remain Locked indefinitely or have undefined recovery.  
**Action:** define explicit failure propagation, alternate dependency paths, cancellation or match-failure policy and test it.  
**Priority:** High.

### R7. Interaction idempotency ledger lifecycle
**Evidence:** bounded interaction IDs are retained per objective/player until objective cleanup; limits are constants.  
**Impact:** a legitimate high-interaction session may hit ledger caps; IDs may grow to configured maximum.  
**Action:** verify expected interactions per match, reject/reconcile duplicate requests, and clear per-player records at safe lifecycle points. Do not raise caps without profiling.  
**Priority:** Medium.

### R8. MatchService outcome snapshot shape
**Evidence:** MatchService checks optional `ActiveSurvivorCount` in ObjectiveService outcome snapshot; ObjectiveService currently returns only `SurvivorEscapeComplete`.  
**Impact:** the optional reconciliation path never executes with the current provider. MatchService still tracks a separate active survivor count.  
**Action:** either remove dead optional logic or define a single authoritative count provider; test disconnect/rejoin semantics before choosing.  
**Priority:** Medium.

### R9. Phase vocabulary and timeout behavior
**Evidence:** MatchService has a phase state machine and README flags vocabulary reconciliation as unresolved.  
**Impact:** phase transitions may not match actual map objective and match design.  
**Action:** owner approves a single lifecycle diagram and timing table before integration.  
**Priority:** High.

### R10. Production configuration sentinels
**Evidence:** README states LobbyPlaceId and MatchPlaceId are zero sentinels and readiness/timing/rate values are provisional.  
**Impact:** startup intentionally blocks until valid configuration is provided.  
**Action:** set real published place IDs and owner-approved config only in a controlled deployment change.  
**Priority:** Critical before published operations.

### R11. No tests or Studio execution evidence
**Evidence:** README says no automated test suite under current directive; no test tree found.  
**Impact:** static review cannot prove correctness, replication, persistence, teleport or gameplay behavior.  
**Action:** maintain a manual verification matrix now; later add tests only if project directive changes.  
**Priority:** High.

### R12. Monetization and rewards incomplete
**Evidence:** catalog intentionally empty; RewardPolicy and product entries not approved.  
**Impact:** rewards and receipts cannot be treated as launch-ready.  
**Action:** owner-approved economy design, actual Creator Hub IDs and test purchase verification.  
**Priority:** High before launch.

## 5. Manual verification plan

### Static/configuration
- Parse both Rojo JSON files.
- Confirm source paths and class mapping.
- Search for duplicate remote creation and receipt ownership.
- Check every remote handler for type, range, permission, phase, rate and replay validation.
- Check every DataStore mutation for session lease and idempotency.
- Check every service for Destroy/cleanup and connection/timer cleanup.

### Lobby
- Host create, join, leave, invite, ready, privacy, map vote and start.
- Unauthorized start and private lobby visibility.
- Duplicate request, stale revision and notification reordering.
- Host departure and empty lobby.
- Start cancellation and transfer failure.
- Rate-limit and malformed payload cases.

### Match transfer
- Full roster, partial roster, duplicate arrival, late arrival and wrong reserved server.
- Player disconnect during transfer.
- Server shutdown before and after durable transfer commit.
- Reconciliation after process restart.
- Profile lease acquisition and stale session rejection.

### Match runtime
- Missing map template and malformed ObjectiveDefinitions.
- Invalid objective type, dependency and cycle.
- One Threat and correct Survivor roster.
- Match phase transition and timeout.
- Objective complete, fail, dependency unlock and final escape.
- Survivor and Threat disconnect at every phase.
- Reward failure, duplicate retry and outcome idempotency.

### Client/UI once implemented
- Device/input matrix in Research/35.
- Lost notifications and snapshot recovery.
- Server denial/pending/success states.
- Safe area, text scale, gamepad focus, touch reachability.
- Client tampering does not change server state.

### Performance and release
- Profile baseline phone and desktop.
- MicroProfiler frame-time spikes.
- Streaming map join/exit and memory.
- Low graphics, many players, many active sounds/effects.
- Published-experience teleport and DataStore tests in isolated test data.
- Rollback plan and release notes.

## 6. Definition of done

A feature is not complete because its file exists. Mark each feature as:
- **Designed:** approved mechanics and acceptance criteria exist.
- **Implemented:** source/assets exist.
- **Integrated:** bootstrap and runtime contracts are connected.
- **Static-reviewed:** code was inspected.
- **Studio-tested:** tested in Roblox Studio with evidence.
- **Published-tested:** tested in a published test experience.
- **Production-verified:** operational evidence exists.

Use the highest status actually supported. Never skip directly from Implemented to Production-verified.

## 7. Change log template

For each future code or research change record:
- Date and commit.
- Paths changed.
- Reason.
- Evidence/research used.
- Design approval reference.
- Tests run and exact outcome.
- Tests not run.
- Known risks.
- Rollback notes.
- Follow-up backlog IDs.

## 8. Next work queue

1. Complete Top 50 competitor evidence audit ranks 31–50 and update snapshot.
2. Resolve minimum match design decisions.
3. Audit every server module and both bootstraps.
4. Approve client source layout and lobby UI contract.
5. Integrate MatchPlace runtime.
6. Implement trusted objective interaction adapter.
7. Create first playable graybox map and objective graph.
8. Build one end-to-end survivor/threat loop.
9. Add client HUD, animation and audio against confirmed server states.
10. Validate persistence, transfer recovery, exploit resistance and device performance.

## 9. Later ideas

- Automated static contract checks for Rojo mappings and remote definitions.
- A small Luau test harness if the owner later approves automated tests.
- CI check that prevents placeholder PlaceIds/product IDs from reaching release.
- Asset registry validation for animation/audio IDs and ownership.
- Match replay/event log for debugging objective and disconnect outcomes.
- Lightweight admin/operator runbook for stuck transfers and recovery.


## Second-pass source review — 2026-12-26

Additional modules inspected: MultiplayerConfig, WaitingRoomBootstrap, MatchRuntimeService, MapLoader, RoleService, RewardService and PlayerDataService.

### R13. Player-count validation is hard-coded
**Evidence:** MultiplayerConfig.Validate requires MinimumPlayers == 8, PreferredPlayers == 10 and MaximumPlayers == 12, even though the values are centralized in the config table.  
**Impact:** changing the values in configuration alone will still fail validation.  
**Action:** decide whether these are locked design constants or genuinely tunable config. If tunable, validate ordering/ranges and ThreatCount against supported bounds rather than exact literals. Do not change without owner approval.  
**Priority:** Medium.

### R14. Provisional readiness policy is not approval-gated by status
**Evidence:** MultiplayerConfig sets ReadinessPolicyStatus = "Provisional", while Validate checks only that ReadinessPolicy == "AllReady". WaitingRoomBootstrap passes that value into LobbyService.  
**Impact:** after valid PlaceIds are supplied, startup validation does not itself distinguish a provisional setting from an owner-approved setting.  
**Action:** either explicitly approve AllReady and update its status/documentation, or add a release gate that requires an approved status.  
**Priority:** High before release.

### R15. MatchRuntimeService is committed but not composed in MatchPlaceBootstrap
**Evidence:** MatchRuntimeService exists and requires MatchService, MatchArrivalService and ProfileSessionService. The inspected MatchPlaceBootstrap does not require or construct MatchRuntimeService, MatchService, MapLoader, ObjectiveService, RoleService or RewardService.  
**Impact:** the arrival/profile bootstrap does not yet start the match state machine or gameplay runtime.  
**Action:** create a dedicated composition root that constructs all dependencies, starts listeners before the arrival service can emit roster completion, handles startup rollback and destroys services in reverse ownership order.  
**Priority:** Critical.

### R16. Map template validation needs nested-structure tests
**Evidence:** MapLoader checks that required folders exist and counts direct BasePart children in SurvivorSpawns. ObjectiveService validates objective definitions and dependency cycles. The repository does not contain the actual map templates.  
**Impact:** a folder can pass the top-level check while containing invalid nested spawn/objective/resource/shelter data that fails later or behaves inconsistently.  
**Action:** document a strict map template schema and validate every spawn, objective, resource and shelter definition before cloning/starting a match.  
**Priority:** High.

### R17. Threat role identity is map-dependent
**Evidence:** RoleService maps ForgottenValley to DisasterController and HollowForest to Warden.  
**Impact:** the role names imply different kits and presentation, but ability definitions and map-specific rules are not implemented/approved.  
**Action:** preserve this mapping in design specs; approve the two role kits, counters, HUD, animation and audio identities before implementation.  
**Priority:** High.

These are static-review findings and hypotheses about integration risk. They are not runtime-confirmed defects. No code was modified and no Studio tests were run.
