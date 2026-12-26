# 37 - AFTERLIFE Gameplay Mechanics and System Contracts Specification

**Prepared:** 2026-12-26  
**Status:** Project-specific architecture/specification with unresolved owner decisions clearly marked.  
**Purpose:** Connect existing backend systems to the missing playable game without inventing the GDD.

## 1. Project truth and scope boundary

AFTERLIFE is a Roblox asymmetric multiplayer survival-horror experience. The README and source confirm an initial server-side multiplayer foundation. They do not confirm a complete playable V1.

Known project identifiers:
- Maps: `ForgottenValley`, `HollowForest`.
- Roles: `Threat` and `Survivor`.
- Lobby and separate reserved MatchPlace architecture.
- Minimum players: 8; preferred: 10; maximum: 12 (verify current config before changing).
- Objective types supported by the current service: Primary, Secondary, Preparation, FinalEscape, Threat.
- Match phases in MatchService: Lobby, Preparation, Active, Escalation, FinalObjective, Results, Returning, Closed.
- Match outcome labels include SurvivorVictory and ThreatVictory.

Do not silently reconcile these names or values with older GDD material. The current code and owner-approved design must be reconciled explicitly.

## 2. Existing backend contracts

### Lobby and matchmaking
- LobbyPolicy: structural constraints.
- LobbyService: authoritative in-memory lobby lifecycle, membership, invitations, readiness, map selection, start lock and transfer state.
- MapVoteService: server-authoritative map vote/tie resolution.
- MatchCoordinator: start authorization, transfer guards and reconciliation.
- MatchBackend: durable transfer records, reserved server routing and arrival reconciliation.
- WaitingRoomServer: request schema, rate limits, RemoteFunction request boundary and RemoteEvent notifications.

Client contract still missing:
- Lobby UI controller.
- Snapshot refresh and revision reconciliation.
- Request pending/error states.
- Invite/leave/map vote/ready/start interactions.
- Reconnect and transfer-pending UX.

### Roles
- RoleHistoryStore persists role history with compare-and-commit and per-match idempotency.
- RoleService assigns roles fairly using committed history.
- MatchService expects one Threat and all remaining players as Survivors.

Open design questions:
- Is there exactly one Threat for every supported lobby size?
- How is fairness measured and communicated?
- What happens when the selected Threat disconnects before or during play?
- Is AI fallback still a requirement from the older GDD? If yes, what is the transition and balancing rule?

### Objectives
ObjectiveService:
- Loads objective definitions from map templates.
- Validates objective IDs, names, types, progress requirements and dependencies.
- Detects invalid dependency cycles.
- Enforces roster membership and role eligibility.
- Tracks progress, contributors and bounded per-player interaction IDs.
- Unlocks dependent objectives and records final escape completion.

Important integration boundary:
- The source comment says trusted map/gameplay adapters must validate world interactions before calling UpdateProgress.
- Such adapters are not present in the current source tree.
- ObjectiveService is not a proximity detector or complete interaction system.
- The current ObjectiveService outcome snapshot exposes SurvivorEscapeComplete but does not itself expose the active survivor count expected by MatchService's optional count reconciliation. The match service separately maintains its own count.

Required future adapter checks:
- Player alive/eligible state.
- Correct match and map.
- Correct role.
- Valid objective state and phase.
- Server-computed distance and line of sight.
- Interaction duration/cooldown.
- Required item/tool/resource.
- Required players present at completion.
- Rate limits and idempotency.
- Streamed-out or destroyed object behavior.
- Server-owned progress amount; never trust a client-supplied amount.

### Match runtime
- MatchArrivalService verifies arrival against durable backend records.
- PlayerProfileSessionService coordinates profile loading.
- MatchService owns phase timing, role assignments, outcome and cleanup.
- MatchRuntimeService waits for roster admission/profile readiness before starting.

README explicitly says the full MatchPlace runtime is not yet integrated. Verify which bootstrap currently constructs MatchService, ObjectiveService, MapLoader and RewardService before calling the runtime complete.

### Persistence and rewards
- PlayerDataService contains versioned profiles, session leases and idempotent reward/purchase ledgers.
- RewardService orchestrates idempotent match rewards using injected RewardPolicy.
- MonetizationService owns receipt processing and gamepass checks.
- MonetizationCatalog is intentionally empty pending real Creator Hub IDs.
- Reward formulas, progression and catalog entries are not approved/complete.

## 3. Gameplay loop specification template

Do not invent the actual loop. For every map/mode, fill these fields:
1. Match fantasy and player promise.
2. Survivor win condition.
3. Threat win condition.
4. Phase timeline and transition conditions.
5. Objective graph with prerequisites and alternate paths.
6. Resource types, acquisition, carrying, loss and caps.
7. Inventory slots, item ownership and use rules.
8. Crafting recipes, stations, costs, time and interruption.
9. Shelter purpose, placement, ownership, repair and destruction.
10. Threat abilities: input, tell, range, cost, cooldown, effect, counter and server validation.
11. Survivor counterplay and team coordination.
12. Spawn rules, protection and anti-camping.
13. Disconnect, rejoin, AFK and server-shutdown policy.
14. Rewards, progression and post-match summary.
15. Accessibility and platform control variants.
16. Acceptance criteria and test evidence.

## 4. System contracts and boundaries

| System | Authoritative owner | Client role | Missing integration |
|---|---|---|---|
| Lobby | LobbyService | Display snapshots/send intents | UI/controller |
| Map vote | MapVoteService | Vote/display approved tally | UI |
| Transfer | MatchBackend/Coordinator | Show progress/recoverable error | UX/recovery validation |
| Role assignment | RoleService/HistoryStore | Display assigned role | Role intro/presentation |
| Match phases | MatchService | Render phase/time | Runtime wiring/HUD |
| Objectives | ObjectiveService | Display state/send interaction intent | World adapters |
| Damage/health | Not implemented/approved | Show confirmed state | Design and server service |
| Inventory/resources | Not implemented/approved | Display and request use | Design and server service |
| Crafting | Not implemented/approved | Select recipe/request craft | Design and server service |
| Shelters | Not implemented/approved | Show interaction and state | Design and server service |
| Threat abilities | Not implemented/approved | Input and presentation | Approved kit and service |
| Rewards | RewardService + policy | Results display | Approved RewardPolicy |
| Persistence | PlayerDataService | Render profile | End-to-end verification |
| Audio/animation | Client presentation | Render confirmed states | Client tree and assets |

## 5. Required mechanics design cards

Every ability, item, objective and interaction gets a card:

- ID and player-facing name.
- Purpose and intended emotion.
- Eligible role and match phases.
- Input and accessibility alternative.
- Startup/anticipation duration.
- Active duration and recovery.
- Range, radius, target rules and line of sight.
- Resource cost and cooldown.
- Server validation and state transitions.
- Counterplay and failure conditions.
- Animation, audio, VFX and HUD dependencies.
- Network behavior and replication.
- Exploit cases and rate limits.
- Balance parameters and telemetry.
- Acceptance tests and owner approval.

This card format prevents attractive animation/UI ideas from becoming mechanics without balance or security review.

## 6. Map design specification

For Forgotten Valley and Hollow Forest, document separately:
- Top-down route graph and landmark silhouettes.
- Survivor and Threat spawn candidates.
- Objective nodes and dependency graph.
- Resource spawn logic and scarcity.
- Shelter locations and risk/reward.
- Escape route and final-objective space.
- Choke points, loops, dead ends and line-of-sight breaks.
- Traversal constraints and accessibility.
- Dynamic events such as blackout/day-night only after approval.
- Lighting/audio identity.
- Streaming and performance budgets.
- Server-owned interaction volumes and map template schema.

Use graybox play-space tests before high-detail art. A beautiful map with unclear navigation or unfair spawn geometry is not ready.

## 7. Fairness and counterplay review

For each asymmetric mechanic ask:
- Can the opposing role perceive the action before it resolves?
- Is there a meaningful response or trade-off?
- Does latency create an unavoidable hit or escape?
- Is the counter available to all intended devices?
- Does a mechanic become dominant with coordinated teams?
- Does map geometry create an uncounterable loop or spawn trap?
- Are cooldowns and resources understandable?
- Can the server reject forged, repeated or out-of-phase requests?
- Does the result remain legible in low graphics/audio-off conditions?

## 8. Open decisions requiring owner approval

- AllReady policy is a startup gate; it is not proof that the design owner approved the rule.
- AI Threat fallback from the older GDD.
- Warden/Disaster Controller naming and whether these are one role or multiple role variants.
- Ability kits, counters and resource costs.
- Health, injury, downed, revive and death rules.
- Inventory capacity and item taxonomy.
- Resource categories, spawn rates and carry limits.
- Crafting recipes and stations.
- Shelter construction, upgrades and destruction.
- Exact map objectives and victory conditions.
- Blackout/day-night behavior.
- Threat disconnect/rejoin outcome.
- Match phase vocabulary/timing.
- Reward formula and progression/level rules.
- Personal homes and private-group between-match voting.
- Monetization product IDs and catalog.
- Published LobbyPlaceId and MatchPlaceId.

## 9. Implementation order

1. Owner resolves the minimum set of rules required for a single playable match.
2. Finalize match phase and outcome contract.
3. Integrate MatchPlace runtime and dependencies.
4. Build one graybox map with valid MapLoader and ObjectiveDefinitions.
5. Build trusted objective interaction adapter and test server validation.
6. Build one complete survivor interaction and one threat counterplay loop.
7. Add client presentation and HUD for those exact contracts.
8. Add persistence/reward policy only after rules are approved.
9. Add map two, additional abilities, crafting and shelters incrementally.
10. Run exploit, latency, disconnect, performance and device testing.

## 10. Later ideas backlog

- Objective dependency variants for replayability.
- Optional side objectives with clear opportunity cost.
- Team pings with cooldown and anti-spam.
- Threat audio identity and counterplay telegraphs.
- Map-specific environmental hazards.
- Shelter trade-offs rather than universally safe bases.
- Post-match timeline of objective events.
- Fairness telemetry for role assignment and spawn outcomes.

Ideas remain unapproved until their mechanics cards and tests exist.
