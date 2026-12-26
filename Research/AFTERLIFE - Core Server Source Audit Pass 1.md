# 40 - AFTERLIFE Core Server Source Audit, Pass 1

**Audit date:** 2026-12-26  
**Repository:** enginejank-arch/Afterlife  
**Branch:** main  
**Latest source baseline reviewed:** commit `7f23508e5a46168c998459affa4e74df204eb499` plus current file blobs fetched during this pass.  
**Status:** Static inspection only. No Roblox Studio, automated, or published-server tests were run.

## 1. Scope

Inspected the README, both Rojo project mappings, both bootstraps, MatchPlace integration modules, and the following server services:

- LobbyPolicy
- LobbyService
- MapVoteService
- MatchBackend
- MatchCoordinator
- WaitingRoomServer
- MatchArrivalService
- RoleHistoryStore
- RoleService
- PlayerDataService
- PlayerProfileSessionService
- RewardService
- MonetizationService
- MonetizationCatalog
- MatchRuntimeService
- MatchService
- ObjectiveService
- MapLoader
- MultiplayerConfig

This is a broad first-pass architecture and risk review, not a formal line-by-line proof of correctness.

## 2. Architecture that is already present

### Waiting Room
The WaitingRoom bootstrap constructs LobbyService, MapVoteService, PlayerDataService, PlayerProfileSessionService, MonetizationService, MatchBackend, MatchCoordinator and WaitingRoomServer. It starts profile sessions and monetization before starting the client adapter. Cleanup is centralized and the owned services are destroyed.

WaitingRoomServer has:
- An allowlisted action schema.
- Per-action rate limiting.
- Profile-loaded gating.
- Input validation and bounded lobby IDs.
- Server-side host checks for map-vote initiation.
- Safe structured responses.
- RemoteFunction request and RemoteEvent notification boundaries.

### Lobby and transfer
LobbyService is the in-memory lobby state owner. MatchCoordinator owns orchestration. MatchBackend owns durable transfer records, reserved-server routing and reconciliation. This separation is explicit and should be preserved.

MatchBackend uses UpdateAsync for durable state transitions, launch claims, retry leases, arrival records and idempotency. TeleportAsync uses ReservedServerId. Teleport data is not treated as proof of admission; MatchArrivalService validates durable backend records.

### Persistence and receipts
PlayerDataService uses versioned profiles, UpdateAsync, session locks, heartbeat renewal and guarded profile mutations. PlayerProfileSessionService coordinates profile lifecycle for lobby and verified match admission.

MonetizationService is the single ProcessReceipt owner in each server process, validates receipt shape, waits for profile readiness, and delegates idempotent grants to PlayerDataService. The catalog is intentionally empty until real product IDs and benefits are approved/configured.

### Role fairness and outcomes
RoleHistoryStore uses persistent compare-and-commit selection and per-match idempotency. RoleService delegates cross-server fairness to that store. MatchService owns match phases, timers, outcome resolution and reward orchestration through an injected RewardPolicy.

### Objective and map foundation
ObjectiveService validates objective definitions, dependency graphs, player/role eligibility and bounded interaction IDs. It explicitly expects a trusted server-owned world adapter to validate interactions before UpdateProgress. MapLoader clones validated server-owned map templates and expects the declared map folder structure.

## 3. Critical integration gap confirmed

The current MatchPlace bootstrap constructs:
- MatchBackend
- PlayerDataService
- MatchArrivalService
- PlayerProfileSessionService
- MonetizationService

It starts profile sessions, monetization and arrival handling.

It does **not** construct/start:
- MatchRuntimeService
- MatchService
- MapLoader
- ObjectiveService
- RoleService
- RoleHistoryStore
- RewardService

MatchRuntimeService exists, but its required dependencies are not composed in the current MatchPlace bootstrap. Consequently, the current MatchPlace code cannot be described as a fully integrated playable match runtime.

Do not solve this by simply requiring MatchRuntimeService. A safe composition root also needs the correct RoleHistoryStore, RoleService, MapLoader, ObjectiveService, MatchService, RewardService/RewardPolicy, approved disconnect policy, map templates, startup order, event wiring and reverse-order cleanup.

## 4. Risk register updates

| ID | Priority | Finding | Required next action |
|---|---|---|---|
| S01 | Critical | MatchPlace gameplay runtime is not composed/started | Design and implement full dependency composition after policy/map prerequisites |
| S02 | Critical | Trusted objective world adapters are absent | Specify server-owned interaction schema and validation |
| S03 | Critical | Actual map templates/assets are absent | Author one graybox map matching MapLoader and ObjectiveService schemas |
| S04 | High | PlaceIds remain zero sentinels | Obtain real published place IDs and verify correct place ownership |
| S05 | High | AllReady readiness status remains provisional | Owner must approve or replace policy; enforce approved status as a release gate |
| S06 | High | RewardPolicy and disconnect policy are not approved | Write explicit policy records before MatchService composition |
| S07 | High | Ability kits and counterplay are not defined | Approve mechanics cards before ability implementation or animation production |
| S08 | Medium | 8/10/12 player bounds are hard-coded in validation | Decide whether locked design constraints or configurable values |
| S09 | Medium | MatchService phase vocabulary must be reconciled with older design docs | Freeze one approved lifecycle and update specs |
| S10 | Medium | Objective dependency failure/cascade behavior remains undefined | Define whether dependent objectives lock, fail, substitute or recover |

These are implementation blockers and design gaps, not all confirmed runtime bugs.

## 5. Code quality patterns to preserve

- `--!strict` across server modules.
- Dependency injection rather than hidden global service access.
- One owner per mutable state domain.
- Server-authoritative state and narrow client request adapters.
- Allowlisted request fields and action rate limits.
- Bounded retries and idempotent state transitions.
- Session leases and profile ownership checks.
- Durable transfer records and admission reconciliation.
- Safe public snapshots rather than exposing internal tables.
- Explicit cleanup for event connections, services and temporary state.
- Empty product catalog rather than fabricated identifiers.
- Provisional settings clearly labeled instead of presented as approved facts.

## 6. Specific review questions for the next source pass

### MatchBackend / MatchCoordinator
- Verify every transfer state transition against crash points before and after UpdateAsync claims.
- Verify TeleportInitFailed handling, late arrivals, retry lease expiry and full-launch attempt limits.
- Verify cleanup of active player routing state on every terminal path.
- Verify ambiguous TeleportAsync outcomes cannot cause duplicate full launches.

### PlayerDataService
- Verify all mutating methods require the current session lease.
- Verify release and shutdown paths cannot clear another server's lease.
- Verify stale heartbeat generations cannot renew a departed/replaced player session.
- Verify unknown DataStore outcomes and duplicate grants remain idempotent.
- Verify profile normalization/migration behavior for malformed and future schema versions.

### MonetizationService
- Keep a single ProcessReceipt owner per server process.
- Verify unknown product IDs are handled with an operational alert/runbook once products exist.
- Verify receipt retry and player departure paths do not acknowledge ungranted purchases.
- Populate catalog only from actual Creator Hub product IDs and approved benefit definitions.

### WaitingRoomServer / LobbyService
- Verify every action checks membership, host status and lifecycle at the service boundary.
- Verify revision checks prevent stale host updates and double-starts.
- Verify map-vote timers are cancelled/invalidated on lobby closure or vote replacement.
- Verify public lobby snapshots do not disclose private lobby data or invite tokens.
- Verify all PlayerRemoving paths clean up membership and invitation state safely.

### Role and Objective systems
- Verify role history is committed once per MatchId under concurrent servers.
- Verify disconnect/rejoin does not silently change threat assignment.
- Verify objective progress cannot be forged by client-supplied amounts.
- Verify dependency cycles, failed dependencies and alternate paths are handled consistently.
- Verify outcome evaluation is idempotent under simultaneous objective completion and disconnect events.

## 7. Implementation order

1. Complete owner decisions: readiness, player bounds, phase lifecycle, threat disconnect/AI fallback, reward policy, ability kits and map victory conditions.
2. Obtain published place IDs and establish a separate test experience/data boundary.
3. Author one schema-valid graybox map and validate every nested required object.
4. Implement trusted objective adapters and one complete survivor interaction.
5. Compose MatchPlace dependencies in a dedicated bootstrap with explicit startup and reverse cleanup.
6. Wire MatchRuntimeService only after MatchService, profile readiness, role assignment, map loading and objective initialization are ready.
7. Add one threat action with telegraph, server validation and counterplay.
8. Add client UI/input/audio/animation against the stable server contract.
9. Execute the project's approved verification gates; do not claim runtime success from static inspection.

## 8. Ideas for later

- Add a durable transfer-state timeline view for operator diagnosis.
- Add a DataStore lease diagnostic record with server JobId and lease age, avoiding sensitive profile data.
- Add a receipt exception/unknown-product alert pathway.
- Add a server-only map validation command that checks nested spawn parts, objective IDs, dependency references, resources and shelter markers.
- Add a deterministic match event log for objective, role, phase and outcome transitions.
- Add a remote contract registry shared by client and server only after client architecture is approved.
- Add an asset registry check for animation/audio ownership and published status.
- Add a release manifest that records source commit, Rojo project file, place version and catalog revision.

These ideas are proposals and are not implemented.

## 9. Work log

- Reconnected to the private repository through GitHub integration.
- Inspected latest commits and current README/index/audit.
- Fetched all listed core service modules and both bootstraps.
- Reviewed MatchBackend transfer claims/retries, PlayerDataService session lease renewal/release, MonetizationService receipt flow, WaitingRoomServer action validation and bootstrap cleanup.
- Confirmed the MatchPlace runtime composition gap and existing server-side safeguards.
- Added Research/40 to record the audit and future work.
- No gameplay code was changed because the missing integration depends on unresolved owner decisions, actual map assets and policy modules. A speculative code patch would not create a safe playable match.
- No Roblox Studio or published-server tests were run.

## 10. Next checkpoint

Continue the remaining module-level review and resolve the owner decisions needed for MatchPlace composition. Continue the Top 50 competitor evidence audit at ranks 41–49 and obtain a fresh snapshot to resolve rank 50. Keep all claims separated into designed, implemented, integrated, static-reviewed, Studio-tested, published-tested and production-verified.
