# 33 - Roblox Engineering, Animation, UI, Audio and Gameplay Field Guide

**Prepared:** 2026-12-26  
**Purpose:** Add a practical, source-linked Roblox Creator Hub reference for AFTERLIFE. This is a technical research guide, not approval to change game design or production settings.

## Evidence and implementation rules

- Roblox Creator Hub documentation is the primary technical source. Re-check API pages before implementation because engine APIs and recommendations evolve.
- Label statements as **DOCUMENTED**, **PROJECT OBSERVATION**, **RECOMMENDATION**, or **OPEN DECISION**.
- Never invent asset IDs, place IDs, animation IDs, product IDs, retention, revenue, or performance results.
- A committed script is not proof that it ran successfully in Studio or production.
- Keep game-critical state and authorization server-owned. Client code presents UI, captures input, plays local presentation, and requests actions.
- Keep new client code in a deliberate client source tree and update Rojo mappings explicitly. Do not place authoritative game logic in replicated containers.
- Preserve current game rules and provisional values unless the owner explicitly approves a change.

## 1. Roblox project architecture

### Documented platform model

Roblox experiences use a client-server runtime and a hierarchical DataModel. Server scripts do not replicate to clients. ReplicatedStorage is available to both sides, while ServerScriptService and ServerStorage are server-only. StarterGui is copied to each player's PlayerGui; StarterPlayer is the home for player scripts and character configuration.

Official references:
- [Creator onboarding and DataModel structure](https://create.roblox.com/docs/onboarding/developers)
- [Scripting and Luau](https://create.roblox.com/docs/scripting)
- [Script types and locations](https://create.roblox.com/docs/scripting/scripts)

### AFTERLIFE implications

The existing default Rojo project maps only `src/server` into ServerScriptService. This is consistent with the currently committed server-only foundation, but it does not yet provide a client UI, client input, animation presentation, or HUD implementation.

Recommended future source layout, subject to owner approval:
- `src/server/`: authoritative services, persistence, validation, match orchestration.
- `src/client/`: UI controllers, input bindings, camera, local effects, audio presentation, animation presentation.
- `src/shared/`: strictly non-secret types, constants, schemas, and presentation-safe definitions.
- `assets/` or Studio-authored asset folders: maps, rigs, animations, sounds, UI assets. Keep source-of-truth and publishing workflow explicit.

Do not move server-only modules into ReplicatedStorage simply to make them easier to require.

## 2. Luau engineering standards

### Documented capabilities

Luau is Roblox's Lua-derived language with gradual typing, type annotations, string interpolation, and performance-oriented runtime features. Local scope is preferred. Modules are useful for shared libraries and clear service boundaries.

Reference: [Roblox scripting](https://create.roblox.com/docs/scripting)

### Recommended standards for this project

- Continue using `--!strict` in server modules.
- Define explicit exported types for service dependencies, snapshots, records, and result shapes as the codebase matures.
- Keep services dependency-injected, with one clear owner for each mutable state domain.
- Validate inputs at module boundaries, including finite numbers, integer ranges, string length, table keys, ownership, match identity, and lifecycle state.
- Use structured, bounded error codes at client boundaries. Keep detailed diagnostics server-side.
- Make operations idempotent when retries, receipts, teleports, reconnects, or duplicate network messages are possible.
- Avoid hidden cross-service mutation. Prefer explicit methods and immutable snapshots.
- Add cleanup paths for connections, BindableEvents, timers, temporary Instances, and per-player/per-match tables.
- Use CollectionService tags and shared handlers rather than cloning the same behavior script into every world object.
- Avoid speculative abstractions. Build the smallest complete vertical slice and extend only when real requirements demand it.

## 3. Client-server security and networking

### Documented principles

Roblox explicitly advises developers never to trust client data. Exploiters can alter local state, fire remotes with arbitrary arguments, spoof proximity interactions, and manipulate client-owned physics. The server should validate requests and own critical rules and outcomes.

RemoteEvents are asynchronous one-way messages. RemoteFunctions yield for a response and should not be used where an event is sufficient. UnreliableRemoteEvents are appropriate only for frequent, non-critical updates where dropped or reordered messages are acceptable.

References:
- [Security and cheat mitigation tactics](https://create.roblox.com/docs/scripting/security/security-tactics)
- [Remote events and callbacks](https://create.roblox.com/docs/scripting/events/remote)
- [Server authority](https://create.roblox.com/docs/projects/server-authority)

### AFTERLIFE application

The current WaitingRoomServer already uses strict request schemas, allowlisted actions, rate limits, and safe client-facing reason codes. Preserve this pattern.

For future gameplay interactions:
1. Client sends intent, not a claimed result.
2. Server checks player identity, role, match membership, phase, distance, cooldown, resource requirements, line of sight where relevant, and action limits.
3. Server calculates and commits the authoritative result.
4. Server publishes a minimal state update.
5. Client renders animation, sound, HUD feedback, and camera effects.

Do not let the client decide damage, objective completion, inventory ownership, resource totals, crafting success, shelter ownership, rewards, escape success, or threat selection.

Threat-model every new remote:
- What if a client sends the request 1,000 times?
- What if values are NaN, infinite, negative, huge, stale, or the wrong type?
- What if the player is dead, disconnected, not in this match, or has the wrong role?
- What if the same request is replayed?
- What if the server receives it during a phase transition?
- What information does the client actually need to receive?

## 4. Data persistence and cross-server lifecycle

### Documented principles

DataStoreService persists data across sessions and places in the same experience. UpdateAsync is the safer choice when multiple servers may update the same key. Its callback cannot yield. Roblox recommends buffering player data in memory, saving at sensible checkpoints, staggering periodic requests, and retrying transient failures with bounded exponential backoff and jitter.

References:
- [Data stores](https://create.roblox.com/docs/cloud-services/data-stores)
- [Data store best practices](https://create.roblox.com/docs/cloud-services/data-stores/best-practices)

### AFTERLIFE application

The repository already has versioned profiles, session leases, and idempotent reward/purchase ledgers. Preserve these safeguards.

Outstanding verification questions:
- Are all profile mutations guarded by the active lease?
- Are session lease expiration and periodic save cadence aligned?
- Can a stale retry overwrite newer profile state?
- Are unknown write outcomes reconciled safely?
- Are player departure and BindToClose paths bounded?
- Are reward and purchase grants idempotent under duplicate delivery?
- Is test data isolated from production data?

Do not enable Studio API access against live production data as a casual debugging shortcut. Use a separate test experience/data namespace.

## 5. Match transfers and reserved servers

### Documented principles

TeleportAsync is the recommended server-side teleport entry point for moving one or more players, including to reserved servers. Roblox documents ReservedServerId-based routing and warns that teleport flows need robust failure handling. TeleportService cannot be fully tested in ordinary Studio playtesting; published-experience tests are required.

References:
- [TeleportService](https://create.roblox.com/docs/reference/engine/classes/TeleportService)
- [Teleport to private servers](https://create.roblox.com/docs/projects/teleport-private-servers)
- [Teleport between places](https://create.roblox.com/docs/projects/teleport)

### AFTERLIFE application

The current code deliberately uses ReservedServerId + TeleportAsync and durable transfer records. Keep backend transfer records authoritative; do not trust teleport data alone as proof of admission.

Remaining operational work from README:
- Replace zero PlaceId sentinels with verified published LobbyPlaceId and MatchPlaceId.
- Complete process-restart recovery and operator tooling.
- Verify missing-player retry and live-server reconciliation under real published-server conditions.
- Ensure MatchPlace admission requires a matching durable record and roster.
- Test partial transfer, duplicate arrival, player disconnect, server shutdown, and late arrival paths.

## 6. Animation and character presentation

### Documented capabilities

The Roblox Animation Editor works with rigs and joint/bone tracks. Animations can be looped and assigned priorities, saved locally, then published for runtime use. Animation event markers can signal named events through GetMarkerReachedSignal. IKControl can procedurally position limbs toward targets and can be constrained to avoid unnatural joints.

References:
- [Animation Editor](https://create.roblox.com/docs/animation/editor)
- [Animation events](https://create.roblox.com/docs/animation/events)
- [Inverse Kinematics](https://create.roblox.com/docs/animation/inverse-kinematics)
- [Use animations](https://create.roblox.com/docs/animation/using)

### Recommended AFTERLIFE animation inventory

Build and validate a small readable set before expanding:
- Survivor locomotion: idle, walk, run, sprint, crouch, injured movement, climb/vault if approved.
- Survivor interaction: gather, carry, repair, revive/help, open/close, craft, shelter interaction, escape interaction.
- Threat locomotion: idle, stalk, patrol, chase, turn, recovery.
- Threat attacks: windup, active strike, recovery, miss recovery, hit reaction, stagger/stun if approved.
- Shared reactions: hit, fall, knockdown, get-up, death/defeat, victory/results.
- Lobby/social: idle variants, emotes only if approved, ready/map-vote gestures if useful.

Animation implementation rules:
- Define a state/priority matrix before publishing clips.
- Separate gameplay hit timing from visual anticipation. Server validates hits; animation markers can synchronize client-side effects but cannot authorize damage.
- Use markers for footsteps, impact VFX, camera shake, and sound cues.
- Avoid excessive simultaneous tracks and overlapping priorities.
- Keep root motion and character movement authority explicit. Do not let an animation silently become the source of truth for position.
- Test on R15/custom rigs, different avatar scales, latency, low frame rate, and mobile.
- Verify animation ownership/creator permissions for the published experience or group.
- Keep IDs in a centralized asset registry after real publishing. Never invent placeholder IDs that look real.

## 7. UI, HUD, menus, and accessibility

### Documented principles

Roblox cross-platform guidance recommends adapting to touch, gamepad, mouse/keyboard, screen size, and orientation. Scale-based layout and AnchorPoint help responsiveness. Avoid placing important mobile UI under thumb controls or in reserved corners. Use layout containers and input-type detection.

References:
- [Cross-platform development](https://create.roblox.com/docs/projects/cross-platform)
- [Position and size UI objects](https://create.roblox.com/docs/ui/position-and-size)
- [UI overview](https://create.roblox.com/docs/ui)
- [Input Action System](https://create.roblox.com/docs/input/input-action-system)

### Proposed AFTERLIFE interface architecture (design proposal, not approved art direction)

**Lobby / Waiting Room**
- Public/private lobby discovery.
- Party roster and host indicator.
- Ready state and player count.
- Map selection/voting.
- Invite, leave, privacy, and start controls.
- Clear transfer/start status and recoverable error messaging.

**In-match survivor HUD**
- Current objective and next actionable step.
- Objective progress and team contribution feedback.
- Health/injury state only after the health model is approved.
- Resource/inventory slots only after item definitions are approved.
- Contextual interaction prompt with input-specific glyph.
- Teammate status and distance only if approved and useful.
- Threat proximity cues must be legible without revealing unfair information.

**Threat HUD**
- Threat-specific objective/ability state.
- Cooldowns and ability availability.
- Target/objective context.
- Avoid giving the threat hidden information that breaks survivor counterplay.

**Shared match presentation**
- Preparation, active, escalation, final objective, results, and return phases.
- Map/round context.
- Clear win/lose/draw outcome.
- Disconnect/rejoin/transfer status.
- Settings, audio controls, accessibility options.

### HUD design rules

- Use one clear hierarchy: immediate danger/action first, objective second, secondary information last.
- Use icons plus text; never rely on color alone.
- Provide colorblind-safe states, readable type, scalable UI, reduced-motion options where practical, and audio-independent cues.
- Respect safe areas, notches, Roblox core UI, and mobile thumb zones.
- Avoid persistent clutter. Use contextual prompts and progressive disclosure.
- Keep hitboxes comfortably tappable on phones.
- Use consistent spacing, typography, icon language, feedback states, and animation duration.
- Test at phone portrait/landscape, tablet, desktop, ultrawide, and console safe-area configurations.
- Validate with actual players; visual taste is not a substitute for legibility testing.

## 8. Audio and spatial sound

### Documented principles

Sound placement determines whether audio is positional or global. Parenting Sound to a 3D object or Attachment enables positional behavior. SoundService supports non-positional audio and SoundGroups provide mixer-style control and effects. Roblox documents newer audio objects for more advanced routing and processing.

References:
- [Sound](https://create.roblox.com/docs/sound)
- [Audio](https://create.roblox.com/docs/audio)
- [Audio objects](https://create.roblox.com/docs/audio/objects)

### AFTERLIFE audio layers

- World ambience: wind, forest/valley tone, shelter interiors, weather, distant wildlife.
- Threat identity: distinct but fair audio signature, movement, ability tells, proximity layers.
- Survivor feedback: footsteps, breathing, injury, resource collection, crafting, shelter interactions.
- Objective audio: start, progress, blocked, completed, failed, final escape.
- UI audio: confirm, cancel, ready, map vote, invite, error, results.
- Match transitions: preparation tension, escalation, final objective, result stinger.

Mixing rules:
- Give critical threat cues priority over decorative ambience.
- Avoid fatigue through restrained repetition, variation, cooldowns, and volume ducking.
- Provide independent music, ambience, effects, and UI volume controls where feasible.
- Do not make essential gameplay information audio-only.
- Use spatial attenuation and occlusion intentionally; test with headphones and speakers.
- Use only assets with verified rights and valid Roblox permissions.

## 9. World design, maps, lighting, and performance

### Recommended map production pipeline

1. Define map fantasy, silhouette, route graph, objective graph, safe/unsafe spaces, and match flow.
2. Establish survivor and threat spawn constraints and validate fairness.
3. Block out routes and sightlines with simple geometry.
4. Place objective/resource/shelter interaction volumes.
5. Add landmark hierarchy and readable navigation.
6. Add lighting, materials, atmosphere, particles, and audio only after route readability works.
7. Profile memory, physics, rendering, replication, and script time.
8. Test streaming and low graphics settings.
9. Verify map templates satisfy MapLoader's required server-authored folders and definitions.

### Performance guidance

Roblox recommends budgets early for scene complexity, draw calls, dynamic lights, physics, replication, and script time. Streaming can reduce client memory/load by bringing Workspace content in as players move. Client code must tolerate streamed Instances being absent or arriving later.

Reference: [Onboarding and performance guidance](https://create.roblox.com/docs/onboarding/developers)

AFTERLIFE map risks to track:
- Dense forest geometry and foliage overdraw.
- Fog/lighting readability at low quality.
- Large numbers of dynamic lights and particles.
- Physics-heavy debris and interactables.
- Server ownership of important physics interactions.
- Streaming-safe references to objectives and interactables.
- Memory spikes during map load/unload and reserved-server startup.

Use MicroProfiler and Studio performance tools to locate actual bottlenecks before optimizing. Do not optimize by folklore.

## 10. Core gameplay systems to research and implement

Each feature must have a design spec, server contract, client presentation, failure behavior, exploit review, and measurable acceptance criteria.

### Survivor systems
- Movement and traversal.
- Health/injury and downed/revive rules (OPEN DECISION).
- Resource gathering and inventory.
- Crafting recipes and station interactions.
- Shelter construction/repair/upgrade.
- Team communication and pings.
- Objective interaction and escape.
- Disconnect/rejoin behavior.

### Threat systems
- Role-specific movement and sensory rules.
- Ability definitions, costs, cooldowns, tells, counters, and server validation.
- Chase/attack state machine.
- Threat interference with objectives.
- Counterplay and fairness.
- AI threat fallback from the older GDD must be reconciled with current architecture (OPEN DECISION).

### Shared match systems
- Phase transitions and authoritative deadlines.
- Objective dependency graph and fail states.
- Spawn protection and spawn fairness.
- Map-specific rules.
- Disconnect policy and roster changes.
- Outcome resolution and idempotent rewards.
- Results and return-to-lobby.
- Server shutdown and transfer recovery.

Do not fill design gaps by guessing. The README explicitly leaves the Warden/Disaster Controller ability kits, exact map win conditions, blackout/day-night behavior, reward formulas, threat disconnect policy, and AI fallback unresolved.

## 11. Analytics, retention, and experimentation

Roblox Creator Dashboard provides acquisition and engagement analytics. Keep platform-defined metrics separate from third-party estimates and public activity proxies. Acquisition reporting includes play-through and source metrics; cohort and retention definitions must follow the specific dashboard/report definition.

References:
- [Acquisition analytics](https://create.roblox.com/docs/production/analytics/acquisition)
- [Analytics overview](https://create.roblox.com/docs/production/analytics)
- [Engagement analytics](https://create.roblox.com/docs/production/analytics/engagement)

AFTERLIFE instrumentation candidates:
- First join, tutorial/first objective exposure, first meaningful action.
- Lobby creation/join, ready, map vote, start attempt, transfer success/failure.
- Match admission, phase transitions, objective start/progress/complete/fail.
- Survivor and threat outcomes, disconnects, rejoin success.
- Match duration, time-to-first-objective, idle time, objective abandonment.
- Reward grant success/retry and profile save outcomes.
- Client performance and error rates, sampled carefully.

Use stable event names, versioned schemas, UTC timestamps, match IDs, and privacy-conscious identifiers. Define the question before adding an event. Never claim that public CCU/visits are D1/D7/D30 retention.

## 12. Research backlog and implementation gates

### Priority 0: resolve before operational deployment
- Published LobbyPlaceId and MatchPlaceId.
- Approved readiness policy and all provisional match timings.
- MatchPlace runtime bootstrap integration.
- Approved reward policy and progression rules.
- Real product catalog IDs only if monetization is approved.
- Transfer recovery and operational tooling.
- Map templates and objective definitions.
- Reconcile phase vocabulary and match lifecycle.
- Decide AI threat fallback and map-specific victory conditions.

### Priority 1: first playable vertical slice
- Client project tree and Rojo mapping.
- Minimal lobby HUD and match HUD.
- Input abstraction for touch, keyboard/mouse, and gamepad.
- One complete map blockout with valid spawns/objectives.
- One survivor interaction from input through server validation to UI/audio/animation feedback.
- One threat ability with clear windup, server validation, counterplay, and recovery.
- Basic animation state machine and event markers.
- Complete MatchPlace bootstrap and cleanup.
- Publish/test in a private Roblox test experience.

### Priority 2: production polish
- Full animation library and IK polish.
- Spatial audio and layered ambience.
- Accessibility and settings.
- Performance budgets and low-end device passes.
- Analytics instrumentation and dashboards.
- Map variety and objective pacing.
- Creator-friendly replay/highlight moments, without compromising fair play.

### Priority 3: evidence-led iteration
- Cohort retention and funnel analysis.
- Match abandonment and role balance.
- Objective completion rates and time distributions.
- Ability use/counterplay telemetry.
- Player surveys and moderated playtests.
- Controlled experiments with one meaningful variable at a time.

## Source register

All links below are official Roblox Creator Hub references and were reviewed for this research pass on 2026-12-26.

1. https://create.roblox.com/docs/onboarding/developers
2. https://create.roblox.com/docs/scripting
3. https://create.roblox.com/docs/scripting/events/remote
4. https://create.roblox.com/docs/scripting/security/security-tactics
5. https://create.roblox.com/docs/projects/server-authority
6. https://create.roblox.com/docs/cloud-services/data-stores
7. https://create.roblox.com/docs/cloud-services/data-stores/best-practices
8. https://create.roblox.com/docs/reference/engine/classes/TeleportService
9. https://create.roblox.com/docs/projects/teleport-private-servers
10. https://create.roblox.com/docs/animation/editor
11. https://create.roblox.com/docs/animation/events
12. https://create.roblox.com/docs/animation/inverse-kinematics
13. https://create.roblox.com/docs/projects/cross-platform
14. https://create.roblox.com/docs/ui/position-and-size
15. https://create.roblox.com/docs/input/input-action-system
16. https://create.roblox.com/docs/sound
17. https://create.roblox.com/docs/audio
18. https://create.roblox.com/docs/production/analytics/acquisition
19. https://create.roblox.com/docs/production/analytics
