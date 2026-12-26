# 48 - AFTERLIFE V1 Completion Architecture, Monetization and Release Gates

**Prepared:** 2026-12-26  
**Repository:** enginejank-arch/Afterlife  
**Branch:** main  
**Status:** Proposed design and architecture update; not implementation, not tested, not production-approved.  
**Owner boundary:** No testing, playtesting, Roblox Studio execution, implementation, deployment or production operations in this phase. Human playtesting begins only after a complete, operational and monetized V1 exists.

## 1. Purpose

Turn the current source and research state into a coherent V1 completion plan. This document does not replace approved game design, existing API contracts or owner-controlled decisions. It identifies the integration boundary between the committed server foundation and the systems still needed for a complete product.

## 2. Verified repository baseline

The game repository contains a committed server-side Luau foundation and two Rojo mappings. The inspected source tree includes:

- Waiting-room services for lobby policy, lobby lifecycle, map voting, transfer coordination and remote request validation.
- Match-place services for arrival admission, runtime orchestration primitives, match phases, objectives, map loading, roles and role history.
- Player profile/session and purchase/reward persistence primitives.
- Monetization service and an intentionally empty monetization catalog.
- Separate WaitingRoom and MatchPlace server bootstraps.

The inspected tree does not contain `src/client`, `src/shared`, a client UI/input/camera/audio/animation implementation, or authored map assets. The project README states that production PlaceIds remain zero sentinels, the full MatchPlace runtime is not integrated, and core gameplay/economy rules remain incomplete.

**Important source discrepancy to track:** `MatchRuntimeService.lua` exists, but the current `MatchPlaceBootstrap.server.lua` does not construct or start it. The current MatchPlace bootstrap starts arrival admission, profile sessions and monetization only. It also does not construct the MapLoader, RoleService, ObjectiveService, MatchService or RewardService dependency graph. This is an integration gap, not a test result.

## 3. V1 completion definition

V1 is not "all files exist." It is a complete player journey with explicit status evidence at each layer:

1. **Entry:** players can create/join a lobby, understand the rules, invite friends and form a valid 8–12 player roster.
2. **Match transfer:** the server prepares one reserved destination, records the roster durably, transfers players and reconciles partial arrivals.
3. **Admission:** the destination validates each arriving player against the durable match record and correct reserved server.
4. **Profile readiness:** each admitted player has one valid, current profile session before gameplay begins.
5. **Match composition:** one composition root creates exactly one instance of every match service and injects dependencies in a documented order.
6. **Playable loop:** map load, role assignment, objective progression, threat counterplay, survivor escape/failure, match results and return-to-hub are connected.
7. **Persistence:** profile, inventory, progression, cosmetics, rewards and purchases have explicit schema/version and idempotency rules.
8. **Monetization:** real approved catalog IDs, truthful shop presentation, receipt grants, entitlement checks and durable purchase records are configured.
9. **Presentation:** client lobby, HUD, interaction, input, camera, audio, animation and accessibility designs are implemented against server-owned state.
10. **Operations:** structured logs, safe recovery, support procedures, privacy boundaries, release/rollback notes and monitoring definitions exist.
11. **Release readiness:** all owner decisions are resolved and every feature is honestly labeled Designed, Implemented, Integrated, Static-reviewed, Studio-tested, Published-tested or Production-verified.

This is a release definition, not a claim that V1 currently exists.

## 4. Proposed MatchPlace composition architecture

### 4.1 Ownership boundaries

- **MatchArrivalService:** sole authority for durable roster admission and match arrival completion.
- **PlayerDataService:** sole owner of profile storage, session lease, durable progression, receipt and reward ledgers.
- **PlayerProfileSessionService:** lifecycle adapter for profile acquisition/release in the MatchPlace.
- **RoleHistoryStore:** durable fairness history and atomic threat-role commit.
- **RoleService:** role assignment policy and per-match role result.
- **MapLoader:** validates and owns the loaded map instance and manifest.
- **ObjectiveService:** owns objective graph and authoritative progress state.
- **Trusted map/gameplay adapters (not present):** translate player intent into server-validated action IDs; derive progress only from server-owned action definitions.
- **MatchService:** owns the canonical match phase machine, timers, outcome and disconnect policy.
- **RewardService:** converts one immutable match result into durable idempotent grants through PlayerDataService.
- **MatchRuntimeService:** gates initialization/start until the durable roster is complete and all expected profile sessions are ready.
- **MonetizationService:** one receipt owner per server process; grants only through PlayerDataService.

No service may reach into another service's private tables or create a competing owner for the same domain.

### 4.2 Required lifecycle ordering

The MatchPlace composition root should follow this conceptual order:

1. Acquire a one-time runtime lock and validate PlaceId/reserved-server context.
2. Construct shared persistence and transfer dependencies.
3. Construct profile-session coordination and start profile loading.
4. Construct role history, role assignment, map loading, objective, match and reward services.
5. Construct MatchRuntimeService and subscribe it to roster/profile readiness events.
6. Construct and start the monetization receipt owner.
7. Start MatchRuntimeService listeners **before** starting MatchArrivalService, so a fast arrival completion cannot be emitted before the runtime listener is connected.
8. Start MatchArrivalService last; it may now admit players and publish roster completion.
9. On any startup failure, destroy constructed services in reverse dependency order and release the runtime lock.
10. On shutdown, stop new work, release profile sessions, preserve durable state, and clean up listeners/timers/instances.

The precise constructor signatures and teardown semantics must be reconciled against the current source modules and contracts before any implementation is authorized. This section is a design sequence, not executable code.

### 4.3 Runtime state gates

The match must not start until all of the following are true:

- A single durable MatchRecord is associated with this reserved server.
- Every roster UserId is admitted by MatchArrivalService.
- Every roster player is still connected.
- Every expected profile session is loaded and held by this server.
- The selected map manifest is valid and loaded.
- Role assignment has committed successfully.
- Objective definitions have passed structural validation.
- The approved match lifecycle and configuration are available.

A retryable persistence/role-history condition remains pending and recoverable. A permanent initialization error must fail closed, preserve an operator-readable reason, and use the approved roster recovery policy rather than silently starting a partial match.

## 5. Match lifecycle contract to freeze

The source currently uses the phase vocabulary:

`Lobby → Preparation → Active → Escalation → FinalObjective → Results → Returning → Closed`

The older architecture and map-specific designs must be reconciled to this single state machine. For each transition define: trigger, owning service, allowed roles, timeout, durable writes, client presentation, cancellation behavior and recovery.

The complete match transaction should be:

`Admitted → ProfilesReady → MapReady → RolesCommitted → Preparation → Active → Escalation → FinalObjective → ImmutableResult → RewardsCommitted → ReturnPerPlayer → Closed`

The immutable result should include MatchId, map/mode, final outcome, canonical end reason, role assignment, per-player participation/contribution facts, result schema version and a stable result ID. It must not be recalculated differently on a retry. RewardService must key grants idempotently from that result identity.

## 6. Objective and interaction trust boundary

ObjectiveService is a useful server-owned graph primitive, but it is not itself a complete world interaction system.

The missing adapter boundary must:

- Accept a narrow action ID, not an arbitrary client-supplied progress amount.
- Validate player membership, role, current phase, objective state, prerequisites, distance, line of sight, cooldown and action-specific requirements on the server.
- Derive progress amount, duration, resource cost and effect from a server-owned, versioned action definition.
- Apply per-action caps and idempotency keys.
- Reject replayed, forged, stale, out-of-range and phase-invalid requests.
- Emit a canonical state change for UI/audio/animation presentation.
- Define dependency failure behavior: fail descendants, unlock alternate paths, cancel, or fail the match. This remains an owner decision.

No client is authoritative for progress, inventory, role, damage, currency, objective completion or escape state.

## 7. Map and gameplay content requirements

Each map requires a versioned manifest and a complete server-owned content graph.

### The Forgotten Valley
- Disaster-controller role and approved ability kit.
- Survivor preparation and evacuation loop.
- Objective graph and alternate routes.
- Resource-node and shelter definitions.
- Threat telegraphs and fair counterplay.
- Clear escape/failure conditions.
- Lighting, storm phases, audio states and performance budgets.

### The Hollow Forest
- Warden role and approved ability kit.
- Survivor exploration/objective loop.
- Objective graph and escape route.
- Resource-node and shelter definitions.
- Monster tracking, pressure and readable counterplay.
- Clear escape/failure conditions.
- Forest lighting, visibility, audio identity and performance budgets.

Do not assume that the two threat kits, objective chains, map timing or day/night rules are approved merely because the two map concepts are approved.

## 8. Monetization architecture and product philosophy

### 8.1 V1 commercial principle

Monetize identity, expression and optional social value. Do not sell competitive victory, survival certainty, essential counterplay, or relief from intentionally frustrating design.

**Recommended first catalog categories (proposal only):**
- Survivor and threat cosmetics.
- Outfits, skins, trails, emotes and victory presentations.
- Profile banners, titles, badges/frames and lobby identity.
- Cosmetic loadout slots or presentation organization, only if they do not affect match power.
- Private servers as a social/community option, if supported by the final product design.

**Defer until the live game has demonstrated value:**
- Subscription tiers, because they create a recurring content-delivery promise.
- Repeatable consumables, until the resource/economy rules and fair use cases are approved.
- Creator marketplace or UGC systems, until moderation, attribution, rights and safety operations are designed.

Avoid paid stats, paid threat damage, paid survivor durability, paid objective speed, hidden odds, fake scarcity, misleading bundles and paywalls around essential game systems.

### 8.2 Receipt and entitlement contract

- One receipt-processing owner per server process.
- Treat PurchaseId as the durable idempotency key.
- Verify the product exists in the approved server-side catalog.
- Wait for the current profile lease; do not grant from client purchase-complete signals.
- Persist grant and receipt identity before acknowledging success.
- Handle duplicate delivery, concurrent callbacks across servers, out-of-order receipts, player departure, save failure and retry.
- Keep gamepass entitlement checks server-side.
- Version product definitions and grant payloads; never reinterpret an old receipt using a changed grant definition.
- Add purchase history/support lookup without exposing private receipt details to clients.

The current MonetizationCatalog is intentionally empty. Real product IDs, names, prices, contents, entitlement policy and refund/support language remain unapproved.

### 8.3 Revenue model research notes

Roblox currently documents passes, developer products, subscriptions, private servers, paid access and Creator Rewards. Current platform documentation states that passes generally return 70% of Robux spent in the creator's own experience; subscriptions have recurring benefits and policy obligations; regional pricing/managed pricing affects eligible items. Eligibility and rates must be rechecked at launch.

Do not depend on Creator Rewards, a single whale cohort, paid access or subscriptions as the only revenue model. Design the shop around transparent value and a strong free core loop.

## 9. Discovery and retention design implications

Roblox's current Recommended for You documentation describes a retrieval/ranking system that uses engagement, retention and monetization signals. Its published priority signals include play-through rate, first-play bounce, play days and playtime; the 2026 discovery update expanded the evaluation horizon to 28 days.

Translate this into product design, not algorithm gaming:

- Make the game promise legible in its title, icon, thumbnails and first minute.
- Reach the first meaningful survivor/threat decision quickly.
- Give each round a readable objective and a satisfying result.
- Make friend joining, party continuity and intentional co-play natural.
- Provide medium-term mastery and collection goals without mandatory grind.
- Create repeatable, fair content moments that players can explain or share.
- Track new-player cohorts separately by acquisition source, device, party size and version.
- Keep public CCU, visits, likes and creator views labeled as activity/discovery proxies; they are not D1/D7/D30 retention.

The existing Research/26, Research/41, Research/45 and Research/46 should remain the measurement references. No retention target should be invented from competitor public activity.

## 10. Analytics and operations design

Define a versioned event dictionary before wiring telemetry. Minimum event families:

- Lobby: created, joined, left, ready, invite accepted, start requested, start denied.
- Transfer: record prepared, teleport initiated, teleport failed, arrival admitted/rejected, roster complete, reconciliation outcome.
- Match: initialized, role committed, phase changed, objective state changed, player disconnected/rejoined, result committed, return completed/failed.
- Economy: shop viewed, purchase prompt opened, receipt received, grant committed, duplicate receipt, grant pending, entitlement checked.
- Reliability: profile lease acquired/renewed/lost, datastore failure, map load failure, service startup/cleanup failure.

Every event should include schema version, timestamp, place, JobId, MatchId when applicable, release version and a correlation ID. Never log reserved routing secrets, access codes, private purchase data or unnecessary personal data.

Operational runbooks should cover stuck transfers, missing players, profile lease contention, reward pending, receipt pending, invalid map manifest and partial return. Add kill switches for new purchases, risky product grants, map rotation and new match starts.

## 11. Client and presentation architecture

The repository has no client source tree. The client architecture should be introduced only after the server contracts it renders are frozen.

Proposed conceptual areas:
- Lobby screens: party/lobby discovery, invite, ready, map vote, transfer state.
- Match HUD: role identity, phase/timer, objective state, threat warnings, resources only when approved.
- Input abstraction: touch, gamepad and keyboard with identical server action IDs.
- Interaction presentation: contextual prompts driven by server-approved interaction definitions.
- Camera: survivor/threat modes, comfort settings, reduced shake and safe defaults.
- Audio: separate ambience, threat cues, objective feedback, UI and voice categories.
- Animation/VFX: state-driven presentation with clear gameplay telegraphs; never use visuals that conceal an attack's real timing.
- Accessibility: subtitles, text scale, color-independent cues, reduced motion, audio sliders, input remapping and mobile safe zones.

Client presentation is never a source of truth. The server sends confirmed state; the client renders it.

## 12. Human decision register

These decisions must remain owner-controlled:

1. AllReady policy approval and its provisional status.
2. AI threat fallback or strictly player-controlled threat.
3. Final role naming and whether Warden/Disaster Controller are separate kits or a shared role framework.
4. Health, downed, revive, injury and death rules.
5. Resource taxonomy, capacity, costs and crafting recipes.
6. Shelter placement, protection, damage and repair.
7. Exact objectives, dependencies, alternate paths and win/loss conditions for both maps.
8. Blackout/day-night and disaster escalation schedules.
9. Threat disconnect/rejoin and partial-roster recovery.
10. Match timings and phase-transition policy.
11. Reward, XP and progression formulas.
12. Cosmetic catalog, real product IDs, pricing and subscription scope.
13. Published LobbyPlaceId and MatchPlaceId.
14. Closed-lobby retention and notification shutdown behavior.
15. V1 map scope and the minimum complete content set.

Each decision should have options, trade-offs, recommendation, owner approval state and affected contracts.

## 13. Later ideas register — not V1 requirements

- Replayable match timeline built from privacy-safe canonical events.
- Spectator mode with hidden-information protection.
- Player-created challenge seeds and weekly community modifiers.
- Cross-session narrative breadcrumbs and seasonal community goals.
- Cosmetic achievement sets with earnable and purchasable paths.
- Accessibility profiles that persist across devices.
- Creator challenge templates and short-form clip moments.
- Versioned content manifests linking maps, assets, localization, tuning and rollback.
- Economy simulation and price sensitivity modeling before catalog expansion.
- Operator dashboard for stuck transfer, reward and receipt reconciliation.
- Matchmaking preference bands for language, latency, party size and skill if the experience later needs them.
- Additional map modifiers only after baseline maps have stable identity and fairness.

## 14. Current work sequence — design only

1. Complete a file-by-file static source review of all server modules and both bootstraps.
2. Reconcile the MatchPlace composition root contract and constructor dependency graph.
3. Reconcile MatchService phases, ObjectiveService outcomes and MatchResults/ReturnToHub.
4. Define the trusted objective/action adapter contract and dependency-failure semantics.
5. Define both versioned map manifests and objective graphs.
6. Finalize role kits, counterplay, disconnect policy and minimum playable round rules with owner decisions.
7. Reconcile PlayerDataService, RewardService, MonetizationService and receipt ledger behavior, including concurrent receipt delivery.
8. Define V1 cosmetics/catalog, shop presentation, pricing research and launch economics.
9. Freeze client/server remote contracts, then author client architecture and UI/input code designs.
10. Define observability, support and release operations.
11. Only after the design gate: implementation authorization. No tests or playtests in the current phase.

## 15. Official platform references

- Roblox Discovery: https://create.roblox.com/docs/discovery
- Discovery FAQ: https://create.roblox.com/docs/discovery-faq
- Analytics: https://create.roblox.com/docs/production/analytics
- Monetization: https://create.roblox.com/docs/production/monetization
- Subscriptions: https://create.roblox.com/docs/production/monetization/subscriptions
- Subscription design: https://create.roblox.com/docs/production/game-design/subscription-design
- Passes: https://create.roblox.com/docs/production/monetization/passes
- Data stores: https://create.roblox.com/docs/cloud-services/data-stores
- Player data and purchasing systems: https://create.roblox.com/docs/cloud-services/data-stores/player-data-purchasing
- MarketplaceService / ProcessReceipt: https://create.roblox.com/docs/reference/engine/classes/MarketplaceService
- Client-server security: https://create.roblox.com/docs/scripting/security/client-server-boundary
- Security tactics: https://create.roblox.com/docs/scripting/security/security-tactics
- Reserved servers: https://create.roblox.com/docs/projects/teleport-private-servers

## 16. Change record

- Date: 2026-12-26.
- Scope: architecture, product, monetization, retention, client design and release gates.
- Source implementation changed: No.
- Tests/playtests/Studio execution: None performed.
- Deployment/production operations: None performed.
- Status: Proposed design. Owner approval required for all listed decisions.


## 17. Additional static source observations from the continuation review

These are source-reading observations only; they are not execution findings:

- `MatchService.new` requires Players, Config, RoleService, MapLoader, ObjectiveService, RewardService and a DisconnectPolicy. Its phase transition table matches the phase sequence listed above, but the product-level timing and outcomes remain owner-controlled.
- `MapLoader` requires a ServerStorage folder named `AfterlifeMaps` by default, with a Model for each map and child folders/parts named `SurvivorSpawns`, `ThreatSpawn`, `ObjectiveDefinitions`, `ResourceSpawns` and `ShelterZones`. The actual map templates are not present in the declared source project state.
- `RoleService` maps ForgottenValley to DisasterController and HollowForest to Warden, and delegates persistent fairness to RoleHistoryStore. The role names and ability kits still require owner approval.
- `ObjectiveService` requires MapLoader and RoleService and reads ObjectiveDefinitions from the server-owned template. Its documented adapter trust boundary must be enforced by the composition and call graph; a client must never supply authoritative progress.
- `MatchRuntimeService` is an orchestration primitive, not a self-starting system. It must be constructed with Players, MatchArrivalService, ProfileSessionService and MatchService, then started before arrival completion can be emitted.
- `PlayerProfileSessionService` in Match mode subscribes to MatchArrivalService.PlayerAdmitted. It must be started before MatchArrivalService starts admitting players.
- `MultiplayerConfig.Validate` enforces exact 8/10/12 player values and one threat, and checks ReadinessPolicy == AllReady. The separate ReadinessPolicyStatus is currently provisional and is not used by the validator as an approval gate. This is a release governance gap; do not silently convert provisional to approved.
- `MonetizationCatalog` contains empty DeveloperProducts and GamePasses tables by design. This is correct until real published product IDs and approved grant definitions exist.
- Roblox's current MarketplaceService documentation warns that a receipt callback for one purchase can run on two servers concurrently and that unresolved receipts do not have a timer-based retry. Receipt grants therefore need durable cross-server idempotency, session ownership and an explicit support/recovery path.

### Design follow-ups (not code changes)

A. Add an explicit `ReadinessPolicyStatus == "Approved"` release gate only after the owner approves AllReady.  
B. Define a versioned server-owned action catalog and narrow ObjectiveService adapter API.  
C. Define the exact MapLoader template/manifest schema, including version, required descendants, objective graph and resource/shelter metadata.  
D. Define MatchService-to-ObjectiveService outcome snapshot ownership and remove or satisfy the currently documented ActiveSurvivorCount shape mismatch.  
E. Define objective dependency failure propagation and recovery.  
F. Define the MatchPlace composition root with event subscription order and reverse-order cleanup.  
G. Define receipt concurrency/retry operations and a support lookup path before catalog activation.

None of A–G is approved for source implementation in this design-only phase.


## 18. Remaining service-level integration inventory

A broader read-only pass of the remaining server modules confirms the following dependency gaps:

- `RewardService` requires an injected `RewardPolicy`, but no RewardPolicy module appears in the tracked source tree. The reward policy must be designed and approved; do not invent currency/XP amounts.
- `MatchService` requires a DisconnectPolicy function and the RoleService, MapLoader, ObjectiveService and RewardService instances. The policy and service graph must be explicit at the composition root.
- `MapLoader` requires authored server-owned templates; neither map template is supplied by the source tree. Its returned spawn/definition references point to the server-storage template, while the cloned map model is placed in Workspace. Preserve that distinction in the world adapter design.
- `ObjectiveService` is a graph/progress owner, not a full resource, crafting, shelter, damage or interaction implementation. The map adapter is the only permitted caller for progress mutations.
- The contracts for InventoryService, ResourceService, ThreatService, ShelterService and CraftingService do not correspond to tracked source modules in the current tree. Treat them as design contracts only.
- `MatchArrivalService` emits RosterCompleted from the final successful arrival path, then emits PlayerAdmitted after HandlePlayerAdded returns. ProfileSessionService must already be subscribed to PlayerAdmitted, and MatchRuntimeService must already be subscribed to RosterCompleted before MatchArrivalService starts.
- `MatchRuntimeService` currently treats non-retryable initialization errors as a roster rejection and kicks connected roster members. The final V1 policy must specify whether the correct recovery is return-to-lobby, reconnectable holding, operator intervention or another owner-approved path.
- `LobbyPolicy` independently hard-codes the 8–12 capacity envelope and one-threat design assumptions. If those values ever become tunable, both LobbyPolicy and MultiplayerConfig validation must be revised together; changing only one configuration table is insufficient.
- `WaitingRoomServer` provides strict action allowlists, profile-loaded gating, rate limits and private-lobby snapshot visibility checks. This is a useful existing boundary; the future client should consume only its safe snapshots and reason codes.

### Source inventory status

| Area | Tracked source status |
|---|---|
| Lobby, voting and waiting-room adapter | Present |
| Match transfer and destination admission | Present |
| Role fairness/history | Present |
| Match phase/objective/map primitives | Present |
| Match runtime composition | Incomplete |
| Reward orchestration | Present; RewardPolicy missing |
| Inventory/resource/crafting/shelter | Contracts only; source absent |
| Threat ability gameplay | Contracts/design only; source absent |
| Client UI/input/camera/audio/animation | Source absent |
| Map templates and objective content | Assets/content absent |
| Monetization receipt processor | Primitive present; catalog intentionally empty |
| Production configuration | Place IDs and provisional policy remain unresolved |

This inventory is the current static design baseline. It must be refreshed after future authorized source changes; it is not a test report.
