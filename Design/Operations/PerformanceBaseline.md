# AFTERLIFE / Ruin Season — Performance Baseline and Live Operations Plan

**Prepared:** 2026-12-28  
**Owner:** Agent 8 — Performance and Live Operations  
**Evidence class:** Static source audit + opt-in instrumentation + Studio stress-test harnesses  
**Status:** Initial engineering baseline; no runtime performance target is claimed as met.

## 1. Executive status

The current repository is not yet suitable for a measured end-to-end multiplayer performance claim. The current Rojo project mappings expose server code only; the authored map templates/assets and production client runtime are not present in this repository snapshot; and the MatchPlace bootstrap does not currently compose/start the complete match simulation graph. Roblox Studio, a live server, the target device matrix and published telemetry were not available during this audit.

This work adds low-overhead, disabled-by-default timing instrumentation and removes repeated graph/ledger scans from ObjectiveService. The changes preserve server-side validation, duplicate-interaction rejection, interaction caps, objective state transitions and dependency semantics.

**No measured FPS, memory, network throughput, clone duration, server frame time, DataStore throttling rate or live player concurrency result is available yet.**

## 2. Repository and scope baseline

Audited repository: `enginejank-arch/Afterlife`, default branch `main`, then-current source head `0016b9f2b93fc057196e621238bb911416a5853a` (2026-12-28).

Rojo mappings:
- `default.project.json`: `src/server` → `ServerScriptService.Afterlife`.
- `match.project.json`: `src/server/Services` → `ServerScriptService.AfterlifeServices`; `src/match/MatchPlaceBootstrap.server.lua` → `ServerScriptService.MatchPlaceBootstrap`.
- Neither mapping includes `prototypes/` or `tests/`.

Current authored runtime scope observed:
- Match population values in `MultiplayerConfig.lua`: minimum 8, preferred 10, maximum 12. These values are marked provisional in source and are not proof that a 12-player live match has been validated or that 12 is an owner-approved product maximum.
- `MapLoader.lua` permits only `ForgottenValley` and `HollowForest`. The five-map Threat orchestration test is not evidence that five production map templates exist or load.
- `MapLoader` expects templates with SurvivorSpawns, ThreatSpawn, ObjectiveDefinitions, ResourceSpawns and ShelterZones. Actual authored Workspace/ServerStorage map templates are not in the tracked Rojo project.
- `MatchPlaceBootstrap.server.lua` starts backend/admission/profile/monetization primitives, but does not currently start the full MatchRuntimeService + MatchService gameplay composition.
- The active server tree contains no `RunService.Heartbeat` loop. Heartbeat loops found by static search are in `prototypes/audio/`, which is not mapped by either Rojo project.
- The active tree contains no `MemoryStoreService` or `MessagingService` usage. Current matchmaking is not a cross-server MemoryStore queue implementation.
- The mapped production project does not include a `src/client` runtime. Client rendering cost, UI update cadence, effect budgets and per-client replication behavior cannot be measured from the server-only source tree.
- Lobby state is currently in-process in LobbyService; public browsing enumerates all in-memory lobbies and sorts the resulting snapshots.
- WaitingRoomServer broadcasts a full member snapshot to each currently connected lobby member on each lobby notification. Fan-out is bounded by the lobby's configured capacity, but payload repetition and actual wire cost are not measured.
- PlayerDataService renews each profile lease in its own task at approximately one-third of the lease duration (default lease 120 seconds, renewal cadence approximately 40 seconds). A burst of simultaneous joins may align renewals. DataStore retries are ordered within a given call but no production request-budget telemetry is currently emitted by that service.
- MatchCoordinator's start/transfer reconciliation uses bounded periodic retries from MultiplayerConfig (5-second interval, 12 start attempts and 24 transfer attempts by current defaults); this is recovery work, not a per-frame loop.

## 3. Implemented source changes on this work branch

Branch: `agent-8/performance-baseline-objective-index`.

### Opt-in diagnostics

Added `src/server/Services/PerformanceDiagnostics.lua`:
- Disabled by default. No clocks, sample writes or MicroProfiler labels are collected while disabled. Objective progress, public lobby enumeration and notification fan-out bypass profiling callback creation when disabled; map clone/cleanup is infrequent and uses a no-timing pass-through.
- `Measure(label, callback)` uses `os.clock()`, preserves multiple return values, rethrows callback errors and emits a MicroProfiler label through `debug.profilebegin/profileend` where available.
- Maintains a bounded 120-sample ring per label. Count, average and max are cumulative since Reset; p50/p95 are calculated from the most recent retained sample window.
- `Increment(name, amount)` maintains opt-in event counters.
- `GetDataStoreBudgetSnapshot(DataStoreService)` reads live StandardRead/Write/List/Remove and OrderedRead/Write/List/Remove budgets. This is a budget observation, not a DataStore operation.
- `Reset()` clears counters and samples.

To enable in a server-side Studio command bar during a controlled profiling session:

```lua
local ServerScriptService = game:GetService("ServerScriptService")
local Diagnostics = require(ServerScriptService.Afterlife.Services.PerformanceDiagnostics)
Diagnostics.Reset()
Diagnostics.Enabled = true
```

To inspect timings and the live DataStore request budget:

```lua
local DataStoreService = game:GetService("DataStoreService")
local snapshot = Diagnostics.GetSnapshot()
for label, metric in pairs(snapshot.Metrics) do
    print(label, metric.Count, metric.P50Ms, metric.P95Ms, metric.MaxMs)
end
local budgets = Diagnostics.GetDataStoreBudgetSnapshot(DataStoreService)
for requestType, budget in pairs(budgets.Budgets) do
    print(requestType, budget)
end
```

Disable with `Diagnostics.Enabled = false`. Keep it disabled in normal production until the instrumentation overhead has been profiled and an operator-facing access path has been approved.

### Instrumented hot paths

- `MapLoader`: template clone, removal of server-only folders, Workspace publish and map destruction; plus map clone/destroy counters.
- `ObjectiveService.UpdateProgress`: full operation duration; accepted interaction counter.
- `LobbyService.GetPublicSnapshots`: enumeration/copy/sort duration and count returned.
- `WaitingRoomServer.NotifyMembers`: fan-out duration and recipient count.

### ObjectiveService algorithmic optimization

Previously, every objective completion called a scan of all objectives and their dependency lists. The active objective progress path also scanned a player's processed-interaction set and the contributor set to count entries.

The implementation now:
- Builds a reverse dependency adjacency list at initialization.
- Stores each objective's remaining dependency count.
- Visits only direct dependents of the objective that just completed.
- Tracks each player's processed-interaction count and each objective's contributor count incrementally.
- Keeps the same processed interaction IDs, duplicate rejection, per-player 256-entry cap, per-objective 1024-entry cap, player/roster/role checks, and objective change events.

This changes completion propagation from repeated whole-graph scans to work proportional to the completed node's out-degree; interaction/contributor counting becomes O(1) rather than a scan of bounded tables. Snapshot copying/sorting and dependency validation at initialization are intentionally unchanged.

## 4. Static bottleneck register

| Priority | Area | Finding | Consequence | Owner / disposition |
|---|---|---|---|---|
| P0 | MatchPlace lifecycle | Complete gameplay graph is not composed by the current MatchPlace bootstrap. | A true match-scale performance baseline cannot be recorded. | Agent 1: wire runtime first; then rerun this plan. |
| P0 | Map content | MapLoader supports two map IDs; templates/assets are not tracked in the mapped project. | Five-map load/clone/cleanup profile is blocked. | Agent 3: reconcile five approved content combinations with authored templates and versions. |
| P1 | Escape prompt cleanup | EscapeCoordinator now disconnects prompt connections on partial initialization failure. Its normal `DestroyMatch` path disconnects all match prompt connections, but the current MatchService cleanup path does not call this method because the coordinator is not injected/composed there. | Once integrated, completed/aborted matches could retain prompt event connections unless the owning lifecycle calls DestroyMatch. | Partial-initialization leak fixed on this branch. Agent 1 must wire EscapeCoordinator cleanup into successful and aborted match teardown and add a lifecycle test. |
| P1 | Objective dependency completion | Old implementation rechecked all objectives for each completion. | Cost grew with all graph nodes/edges for each objective completion. | Optimized on this branch with reverse adjacency and remaining counts. |
| P1 | Objective interaction ledger | Old implementation recounted processed IDs and contributors on each valid interaction. | Repeated table traversal under interaction load. | Optimized on this branch with incremental counts; dedupe/caps retained. |
| P1 | Lobby discovery and retention | GetPublicSnapshots scans every in-process lobby, copies public/open snapshots and sorts results. Closed lobby records remain in `_lobbies`; `CompleteTransfer` retains member entries containing Player references, and no removal/retention policy was found. `_completedTransfers` also retains idempotency tombstones. | Both browse CPU and retained memory can grow with historical lobby volume; Player Instances can remain referenced after a lobby is closed. | Scan count instrumented. Agent 1 must design bounded terminal-record/tombstone retention with a transfer-recovery horizon and regression tests; do not prune blindly. |
| P1 | Lobby notification fan-out | Same snapshot is sent to each connected member using one FireClient per recipient; a deferred callback is scheduled for each LobbyChanged subscriber delivery. | CPU and replicated payload cost scale with member count × snapshot size × update rate. | Instrumented only. Agent 1 owns lobby integration; any delta protocol must retain revision/resync semantics. |
| P1 | Coordinator terminal-state retention | MatchCoordinator retains `_prepared[key]` and `_snapshots[key]` for accepted starts; successful transfer completion does not remove those entries. They are only cleared when the coordinator is destroyed. | Completed-match prepared records/snapshots can accumulate for a long-running lobby server. | Agent 1 to define terminal cleanup after durable completion while preserving pending/unknown transfer recovery state. |
| P0 | Shutdown persistence drain | ProfileSessionService and PlayerDataService release loaded profiles sequentially. Each PlayerDataService `_update` can retry 3 times with deterministic 1s and 2s waits, excluding DataStore call latency. With 12 profiles this is already 36s of retry wait in the worst alignment before network time, beyond Roblox's 30s BindToClose wait. | A shutdown may outlive the platform close window, leaving leases to expire and/or pending profile obligations unresolved. | Agent 7: establish one bounded shutdown drain/deadline and per-user queue ownership; safely bound concurrency without releasing stale leases or abandoning idempotent writes. Roblox shutdown window is 30s; see official DataModel guidance. |
| P1 | Persistence lease renewal | One renewal task per loaded player; periodic UpdateAsync can align across players. Wait is fixed at lease/3 (default 40s for a 120s lease) with no jitter. | Simultaneous joins can synchronize renewals and create DataStore budget bursts. | Agent 7 owns persistence. Budget API added; no persistence scheduling/retry changes made here. |
| P1 | Role history reads | RoleHistoryStore.GetSnapshot performs sequential GetAsync calls for each candidate, with up to 3 attempts per user. | At the current provisional 12-candidate source ceiling, match role assignment may serially issue as many as 36 reads, increasing start latency and budget pressure. | Agent 1/7 to measure and consider bounded concurrency/batching only after request budgets and compare-and-commit semantics are preserved. |
| P1 | Transfer reconciliation | Bounded polling tasks wait 5 seconds between attempts. | Concurrent unresolved operations can produce background request bursts. | Agent 1 owns transfer lifecycle; measure in a fault-injection load test before changing retry semantics. |
| P2 | Client performance | Client production mapping/runtime is absent. | Rendering, UI, effects, device-tier and input-latency costs remain unmeasured. | Agent 4 owns client presentation. |
| P2 | Multi-server queue | No MemoryStoreService or MessagingService use found in the active source. | No current cross-server queue workload to tune; don't add these services solely as speculative optimization. | Revisit only if product architecture adopts cross-server matchmaking. |

## 5. Memory, asynchronous work and shutdown audit

| Area | Static observation | Risk / owner action |
|---|---|---|
| Lobby terminal records | Closed lobby records and completed-transfer idempotency keys are retained in LobbyService; closed lobby Members still hold Player references. | Design bounded cleanup with an explicit recovery/tombstone retention horizon; Agent 1 owns this. |
| Coordinator records | MatchCoordinator keeps prepared match records and snapshots after successful transfer; maps are cleared only at service destruction. | Clear only after durable transfer completion and watcher exit; preserve ambiguous/pending attempts. Agent 1 owns this. |
| Profile release | Destroy paths release profiles sequentially; a 3-attempt `_update` may sleep 1s + 2s per profile. | Potentially exceeds Roblox's 30-second BindToClose window at current provisional roster size. A single bounded drain is P0 for Agent 7. |
| Profile heartbeat | One renewable task per loaded player waits a fixed lease/3 interval. | Consider deterministic stagger/jitter and expose renewal latency/failure counters; retain generation fencing and lease recovery. Agent 7 owns this. |
| Role assignment store | Candidate history records are read serially, up to 3 GetAsync attempts per candidate. | Measure at peak candidate count; avoid uncontrolled parallelism that exhausts the per-server budget. Agent 1/7 own this. |
| Arrival/transfer retry workers | MatchArrival, MatchRuntime and MatchCoordinator use bounded delays and per-operation guards; MatchService phase timers use match/phase generations. | No active per-frame loop observed. Instrument queue/watcher counts and ensure cleanup cancels or invalidates scheduled callbacks. |
| Remote request buckets | WaitingRoomServer removes a player's rate-limit bucket during PlayerRemoving. | No per-player rate-bucket retention issue observed. Keep this cleanup. |
| Spatial queries | EscapeCoordinator performs one server Raycast per extraction attempt after membership/role/phase/range checks. | Event-triggered rather than a recurring spatial polling loop. Profile under concurrent extraction attempts after integration. |

Roblox documents that BindToClose callbacks execute in parallel and the server waits at most 30 seconds. The current sequential profile release path can independently consume more than that window through retry waits alone at high roster occupancy. See https://create.roblox.com/docs/reference/engine/classes/DataModel.

## 6. Initial performance budgets (proposed, not measured)

These are engineering gates to start a Studio/device profiling cycle. They are not Roblox platform guarantees, not current observations and not release approvals. Tune after the first representative map and full runtime are available.

| Measurement | Initial target | Measurement method / guardrail |
|---|---:|---|
| Total client frame time | 16.67 ms p95 for a 60 FPS target on the agreed baseline device | Client MicroProfiler; this is the entire frame budget, not an allowance for one script. Also report p99 and 30 FPS tier. |
| Total server Luau script work per frame | ≤4 ms p95, ≤8 ms p99 during active match | Server MicroProfiler capture; aggregate scripts, not only instrumented calls. |
| ObjectiveService.UpdateProgress | ≤1 ms p95, ≤3 ms p99 under synthetic 128-node graph and max roster | Run the supplied stress harness in Studio; record hardware/build/sample count. |
| Map clone + strip + Workspace publish | ≤250 ms p95 per map at production asset density | Profile every real map independently; record BasePart/Instance count and map version. |
| Lobby notification fan-out | ≤2 ms p95 for the maximum configured local lobby | Profile with the real snapshot size and 12 connected test clients; also record recipients and encoded payload bytes. |
| Public lobby enumeration | ≤5 ms p95 at the expected worst-case local lobby count | Generate a controlled lobby load; measure count scanned, snapshots copied and sorting time. |
| DataStore budget headroom | Maintain ≥20% of the current StandardRead and StandardWrite budget during steady-state peak load; no sustained throttling | Sample `GetRequestBudgetForRequestType` and correlate with API errors/retry counts. Because UpdateAsync consumes read and write request types, track both. |
| Cleanup/retention | Zero active-map Instances or service-owned connections retained after each match teardown | Repeat load → match → cleanup cycles; compare owned Instance/connection counters and memory trend. |
| Remote snapshots | ≤4 KiB JSON-encoded lobby snapshot target; event-driven updates only | Measure `HttpService:JSONEncode(snapshot)` length in a test harness. This is a payload-size proxy, not an exact on-wire byte count. Preserve revisions and full snapshot resync. |

A 60 FPS target corresponds to 16.67 ms per client frame. The server script budget above is a proposed share of server frame work and must be validated against physics, replication, engine work and player-count load. Do not infer server performance from a client FPS number.

## 7. Test and profiling protocol

1. Pin the Git commit, Rojo project mapping, Roblox engine version, place ID, map ID/version and test configuration.
2. Confirm the complete MatchPlace runtime and selected map assets are actually composed. Record any disabled/missing subsystems.
3. Run one-player smoke; then 2, 8, 10 and current code-config maximum 12-player load tiers. Treat 12 as a provisional source limit, not an approved product max.
4. Repeat each test on the baseline low-end supported mobile device and a reference PC. Record device model, OS, graphics quality, network region, latency and frame-time distribution.
5. Capture server and client MicroProfiler traces during map load, preparation, objective activity, peak Threat effects, hazard/event overlap, result/reward, return and teardown.
6. Use `PerformanceDiagnostics.GetSnapshot()` for instrumented code spans. Export results; do not rely on a single average or one Studio session.
7. Capture DataStore budget before, during and after peak profile load. Record UpdateAsync latency, throttle/error types, attempts, queue depth if later implemented, lease-renewal overlap, and successful/failed releases. Never use a production data store for destructive stress testing.
8. Capture remote message count, encoded payload bytes, recipient count and resync frequency. Use real snapshots and all expected recipients; no client-trusted state may be substituted for server validation.
9. Run 20 repeated match lifecycle cycles. Require no retained active-map models, no growth in service-owned event connections, and no monotonic memory rise after equivalent warm-up/cleanup cycles.
10. Compare baseline and optimized branch under identical inputs. Preserve all functional tests for duplicate interactions, role authorization, objective completion, dependency unlock, match recovery and cleanup.
11. Archive raw traces, device matrix, exact build commit, test scripts, sample counts and percentile calculations before marking any budget as passed.

## 8. Test harnesses added

- `tests/PerformanceDiagnosticsTest.server.lua`: verifies multi-return preservation, error propagation, bounded sample statistics and counter aggregation.
- `tests/ObjectiveServicePerformanceTest.server.lua`: builds a 128-objective dependency chain plus a 64-child fan-out graph and checks completion propagation, duplicate interaction rejection, the 256-per-player ledger cap, the snapshot count and timing counters.

These tests are committed source only. They have **not** been executed in Roblox Studio in this work session. The current Rojo project mappings do not map `tests/`; QA/automation integration is a required follow-up with Agent 5. The objective stress test requires one connected Studio test player.

## 9. Roblox platform guidance checked

- MicroProfiler supports frame-task inspection and server recordings. Use it to identify spikes and distinguish script work from physics/replication/rendering: https://create.roblox.com/docs/performance-optimization/microprofiler
- Script Profiler records CPU time from running scripts and can profile the server: https://create.roblox.com/docs/studio/optimization/scriptprofiler
- Task scheduler guidance warns that frame-scheduled work and frequent replication can overload the scheduler; avoid unnecessary per-frame connections: https://create.roblox.com/docs/performance-optimization/microprofiler/task-scheduler
- Roblox recommends avoiding excessive remote traffic and replication of unnecessary state; complex Instance tree creation/removal also has replication cost: https://create.roblox.com/docs/performance-optimization/improve
- DataStoreService exposes per-server live request budgets; UpdateAsync consumes the applicable read and write budget categories: https://create.roblox.com/docs/reference/engine/classes/DataStoreService and https://create.roblox.com/docs/reference/engine/enums/DataStoreRequestType
- MessagingService delivery is best-effort; it should not become a correctness-critical path for authoritative match state: https://create.roblox.com/docs/reference/engine/classes/MessagingService
- MemoryStore quotas/TTL and queue/hashmap/sorted-map tradeoffs are dynamic and should be monitored if a cross-server queue is adopted: https://create.roblox.com/docs/cloud-services/memory-stores

Platform documentation describes tools/constraints. It is not a measured result for this game.

## 10. Handoffs and unresolved work

- **Agent 1 — integration:** complete MatchPlace composition, expose the actual runtime workload, bound LobbyService closed-record/tombstone and MatchCoordinator prepared/snapshot retention, and call EscapeCoordinator:DestroyMatch during successful and aborted teardown; then run end-to-end profiling.
- **Agent 2 — Threat gameplay:** provide bounded ability/effect scheduling, counters for concurrent active effects, and deterministic stress scenarios for peak overlap; preserve effect idempotency and server validation.
- **Agent 3 — map content:** deliver all approved map templates and exact map/version identifiers; report part/instance counts, collision/physics profile, lighting/terrain/effect density and cleanup ownership per map.
- **Agent 4 — client presentation:** add client-side frame/UI/effect instrumentation, device-tier matrix, network payload/revision handling and client MicroProfiler captures.
- **Agent 5 — QA/release:** include the new test files in the executable test mapping and run them in Studio/CI; archive raw reports with pinned commit identifiers.
- **Agent 7 — persistence:** instrument UpdateAsync latency/retry outcomes and lease renewal; resolve sequential shutdown release against the 30-second BindToClose deadline; preserve ordered-write, lease fencing, idempotency and durable recovery guarantees.
- **Release/operations:** add production dashboards/alerts for server frame time, memory, disconnects, remote traffic, DataStore budget/error rates and match lifecycle failure rates before a public load claim.

## 11. Completion criteria

Agent 8 is complete only when:
- all active maps and the full lifecycle have a pinned performance trace;
- budgets have sample-backed pass/fail evidence on agreed devices and worst-case concurrency;
- each measured bottleneck has an owner and a validated optimization or a documented accepted tradeoff;
- repeated cleanup tests show no retained map Instances, owned connections or monotonic memory leakage;
- the production diagnostics and alerting path is documented and operational;
- QA automation runs the stress harnesses and guards regressions.

At this checkpoint, source instrumentation and a first algorithmic optimization are committed on an isolated branch. Runtime profiling, load execution, client measurements, production alerts and the complete multi-map lifecycle remain outstanding.
