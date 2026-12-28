# AFTERLIFE Cross-Domain Outcome Snapshot Identity and Phase Consistency

**Date:** 2026-12-28  
**Workstream:** Agent 2 — match completion, Threat and Objective state  
**Implementation branch:** `codex/agent2-threat-runtime-match-completion`

## Existing design and source research reconciled

This change closes a source-level gap identified by comparing current implementation against:

- [[64 - AFTERLIFE Combat State Individual Escape and Match Outcome Ownership Audit]] — MatchService is the sole winner owner; ObjectiveService owns extraction readiness, EscapeCoordinator owns individual extraction, SurvivorStateService owns participant state, and terminal results must snapshot canonical participant state.
- [[70 - AFTERLIFE Combat Individual Escape Threat Effect and Map Runtime Contract Deep Reconciliation]] — canonical outcome snapshots are tied to MatchId, MapVersion, RosterRevision and participant states; ObjectiveService's final extraction activation is not itself a per-player escape.
- [[88 - AFTERLIFE Immutable Match Result Reward Outbox and Per-Player Return Ledger Source-Aligned Data Model]] — one immutable Result + RewardPlan aggregate is the durable source for grants/returns; retries reuse one ResultId/fingerprint.
- [[90 - AFTERLIFE Threat Ability Combat Effect and Individual Escape Integration Contract]] — ThreatService may orchestrate effects but must not decide winner or mutate participant/objective state directly.
- [[99 - AFTERLIFE Ordered V1 Readiness Gates Dependency Register and Human Playtest Entry Criteria]] — MapVersion-pinned manifests, owner-approved policies, result/reward persistence and physical map verification are separate release gates.
- [[114 - AFTERLIFE Immutable Result Candidate Retry Fencing and Roblox Persistence Reliability]] and [[115 - AFTERLIFE Reward Outbox Aggregate Integrity and Claim Lease Validation]] — terminal candidate and reward outbox identity must remain immutable across uncertainty.

The architecture already carried much of this data, but the outcome coordinator and final snapshot builder did not consistently assert that every domain was reporting the same exact match/map/roster revision. A structurally valid snapshot from a stale version could therefore reach policy evaluation or result construction if its user IDs still looked plausible.

## Implemented identity fences

### Survivor state and MatchService

SurvivorStateService's canonical outcome snapshot contains MatchId, MapVersion, RosterRevision, Phase, PhaseRevision, IsPaused and sorted participant facts. MatchService remains the sole owner of phase transitions and winner decisions; the new checks consume its pinned RuntimeContext and do not introduce another lifecycle.

### ObjectiveService

`ObjectiveService:SetRoster` now receives the exact `baseContext` created by MatchService. It validates and pins MatchId, MapId, MapVersion, RosterRevision, Phase and PhaseRevision. A later attempt to replace the pinned map/roster or initialization phase returns Conflict rather than silently changing objective identity.

`GetOutcomeSnapshot` now exposes MatchId, MapId, MapVersion, RosterRevision and IsPaused together with extraction-readiness and per-player escape aggregates. MatchService still owns phase; ObjectiveService does not independently choose a winner or define a victory threshold.

### ThreatService

`ThreatService:GetThreatSnapshot` now includes RosterRevision alongside MatchId, MapId, MapVersion, ThreatUserId, Phase, PhaseRevision and IsPaused. Ability/effect facts remain server-owned and are not derived from client claims.

### MatchOutcomeCoordinator

Before reporting readiness or evaluating a policy, the coordinator now:
- Confirms the request matches the initialized MatchId/MapId/MapVersion/RosterRevision tuple.
- Confirms SurvivorStateService's snapshot matches MatchId/MapVersion/RosterRevision.
- Treats stale phase, phase revision or pause projection as Pending.
- Confirms ObjectiveService returns the same MatchId/MapId/MapVersion/RosterRevision and pause state.
- Treats immutable identity mismatches as Conflict.

The coordinator remains a reader/evaluator of approved policies. MatchService remains the only phase/winner authority.

### MatchResultSnapshotBuilder

Before constructing terminal results, the builder now checks:
- MatchService terminal snapshot identity against MatchRecord.
- SurvivorStateService MapVersion/RosterRevision/phase/phase revision/pause identity.
- Objective outcome MatchId/MapId/MapVersion/RosterRevision/pause identity and each objective's MapId.
- Threat MatchId/MapId/MapVersion/RosterRevision/controller identity and phase/phase revision/pause identity.

Any cross-domain mismatch raises a terminal-fact validation error; the immutable result is not built from mixed identities.

## Regression coverage

- `MatchOutcomeCoordinatorTest.server.lua`: changed roster context and participant map version are rejected; stale participant phase revision and stale objective pause state remain Pending; stale objective map version is Conflict.
- `MatchResultSnapshotBuilderTest.server.lua`: rejects mismatched objective map version, participant roster revision and Threat roster revision.
- `ThreatServiceTest.server.lua`: asserts Threat snapshots retain the exact initialized roster revision.
- `ObjectiveServiceOutcomeIdentityTest.server.lua` (new): creates a deterministic authored objective graph, pins ObjectiveService to MatchService context, verifies identity/pause projection and rejects replacement map version, roster revision and initialization phase revision.
- `test.project.json` now registers 52 server suites. Static tree inspection verified all 52 registered test source paths exist.

## Roblox Creator Hub cross-reference (checked 2026-12-28)

- [Securing the client-server boundary](https://create.roblox.com/docs/scripting/security/client-server-boundary): server must validate client-triggered inputs, permissions, player state, spatial constraints and rate limits; never accept client-selected instance mutations as authoritative.
- [Security and cheat mitigation tactics](https://create.roblox.com/docs/scripting/security/security-tactics): assume all client data and client-triggered events can be fabricated; server remains the source of truth for simulation, rules, progression and critical decisions.
- [Network ownership](https://create.roblox.com/docs/physics/network-ownership): clients owning unanchored parts can manipulate physics; client-triggered Touched is not proof of a legitimate collision. Threat movement, combat, extraction and environmental outcomes must use server-side state validation.
- [GlobalDataStore:UpdateAsync](https://create.roblox.com/docs/reference/engine/classes/GlobalDataStore): callback may be invoked repeatedly and cannot yield; transform functions must remain deterministic under retries and must return nil to cancel a write.
- [Data store best practices](https://create.roblox.com/docs/cloud-services/data-stores/best-practices): serialize writes per key, prefer UpdateAsync for shared state, retry only transient conditions with bounded exponential backoff/jitter, and reconcile unknown write outcomes instead of recalculating new result facts.
- [Task scheduler](https://create.roblox.com/docs/performance-optimization/microprofiler/task-scheduler): apply physics changes before simulation in PreSimulation and inspect simulation results in PostSimulation; avoid excessive per-frame work.

This change does not add client-driven simulation or any per-frame scheduling. The sources support the authority and consistency boundaries, not claims of Studio execution.

## Remaining verification and owner gates

- Pinned GitHub CI compiles every Luau source/test file, builds default/match/test Rojo projects and validates test registration. The currently observed CI run for the 52-suite branch head must be recorded after completion.
- CI does not execute the server test scripts. No TestEZ execution, Roblox Studio, multi-client, live DataStore, TeleportService, publishing or deployment is claimed.
- The five maps remain RuntimeReady=false until physical production assets, versioned authored references and Studio validation evidence are delivered.
- The victory threshold, disconnect policy/grace, Threat numeric profiles and reward definition/eligibility remain owner approval gates. Candidate values are not activated by this change.
- The live Obsidian connector is not exposed in this session. This note and its index entry are committed in the Afterlife repository research tree; do not claim direct live-vault synchronization.
