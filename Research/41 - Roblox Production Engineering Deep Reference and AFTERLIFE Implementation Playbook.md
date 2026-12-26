# 39 - Roblox Production Engineering Deep Reference and AFTERLIFE Implementation Playbook

**Prepared:** 2026-12-26  
**Scope:** Deep technical supplement to Research/33, /35, /36, /37 and /38.  
**Status:** Research and implementation guidance. No design decisions or asset IDs are approved by this document.

## 1. Executive findings

The existing research already covers the broad Roblox development surface. The highest-value missing details are not more generic tutorials; they are engine-specific integration rules and an AFTERLIFE implementation sequence that prevents animation, UI, assets and networking from being built against unstable gameplay contracts.

Newly emphasized platform facts:
- An Animator must be created on the server and replicate to clients for animation replication to work. For a player character, animations started on that player's client can replicate when the Animator is under that character's Humanoid/AnimationController. For non-player rigs, animations must be loaded and started on the server to replicate.
- Animation Editor clips run on a 30 FPS timeline. Priorities are layered, and markers can be detected through GetMarkerReachedSignal.
- Roblox's Input Action System is the recommended cross-platform abstraction for actions shared by keyboard/mouse, touch and gamepad.
- ScreenGui safe-area behavior is a first-class design concern; important interactive controls must avoid device cutouts and core UI.
- Instance streaming applies to Workspace descendants, not ReplicatedStorage. It can reduce join time, memory use and irrelevant replication, but streamed world objects may be absent on a client at a given moment.
- Roblox's documented Git workflows distinguish Studio-native, partially managed and fully managed approaches. The Creator Hub recommends starting with the simplest workflow that meets the project's needs; partially managed Rojo is a practical default for code-first teams while Studio remains authoritative for maps/assets.

## 2. Animation implementation details

### 2.1 Rig and ownership gates

Before production animation:
1. Select the character rig standard (R15, custom skinned rig, or another approved standard).
2. Freeze skeleton/bone names and attachment conventions.
3. Confirm the experience/group owns or has permission to use every published animation.
4. Confirm the Animator is created by the server and is not independently constructed on each client.
5. Decide which tracks are started by the character's owning client and which are server-started (NPCs/non-player rigs).
6. Record the published asset ID only after upload succeeds.

Do not mix rig standards casually. A clip authored for one hierarchy may fail or deform when played on another.

### 2.2 Track layering and interruption

Use a state/priority matrix, not scattered Play/Stop calls:
- Core/default locomotion.
- Movement modifier (crouch, injured, carry).
- Upper-body action (repair, interact, carry).
- Full-body action (vault, fall, knockdown).
- Threat windup/attack/recovery.
- Hit reaction and defeat.
- Optional lobby/social layer.

For each pair of states define whether the new state interrupts, blends with, or waits for the current state. Define cleanup for AnimationTrack.Ended, character removal, respawn, controller destruction and interrupted actions. Do not leave marker connections alive after a track is replaced.

### 2.3 Marker discipline

Use named markers for presentation timing such as footstep, cloth, tool contact, latch, release, impact VFX and camera cue. Marker callbacks may play presentation, but must never authorize a hit, damage, objective progress, item consumption or reward. Gameplay timing is independently validated by server state.

### 2.4 IK discipline

Use IK only for targeted polish: hands on handles/tools, foot placement on uneven ground, head look-at and carry alignment. Validate chain root/end effector/target, constrain joint limits, fade weight in/out, and test avatar scale. Do not use IK to hide bad interaction placement, collision or map geometry.

## 3. Client UI and input implementation details

### 3.1 Input abstraction

Define gameplay actions independently from physical bindings. Example logical actions (proposals only): Interact, Sprint, Crouch, UseItem, PrimaryAbility, SecondaryAbility, Ping, OpenInventory, Confirm, Cancel. Bind each action to supported keyboard/mouse, touch and gamepad inputs. Read PreferredInput to update glyphs and contextual touch controls. Avoid separate gameplay logic branches for each device.

The current project has no client input controller; this is a proposed design, not existing code.

### 3.2 Screen and safe-area structure

- Use ScreenGui with an explicit ScreenInsets policy.
- Keep interactive HUD and buttons inside the safe area.
- Use full-bleed backgrounds only when being obscured is harmless.
- Prefer scale, AnchorPoint, UIListLayout/UIGridLayout and constraints over hard-coded pixel coordinates.
- Keep touch targets comfortably reachable and avoid the thumb zones used for movement/camera.
- Support gamepad focus order, visible selection, cancel/back behavior and no hover-only affordances.
- Reflow when PreferredInput, viewport size or orientation changes.
- Provide text/icon redundancy, contrast, scalable text and reduced-motion options.

### 3.3 HUD information hierarchy

For survivors, prioritize danger/action prompt, primary objective, phase/time, then optional team/resources only after those mechanics are approved. For the Threat, prioritize role, phase, current ability state, cooldown and readable target context. Do not leak hidden information or present unconfirmed client predictions as server truth.

### 3.4 UI state model

Every screen/component should explicitly represent Loading, Ready, Pending, Disabled, Empty, Denied, Failed, Reconnecting and Success where applicable. Prevent duplicate submissions while pending. Subscribe to server notifications before initial snapshot fetch; apply only newer revisions and request a fresh snapshot if a revision gap or malformed payload appears.

## 4. World, streaming and performance

### 4.1 Streaming-aware interactions

Instance streaming means a client may not have every Workspace object loaded. Client UI should tolerate missing streamed instances and re-resolve references when the character/map changes. Server-side interaction validation must use authoritative world state and must not assume a client-reported target is valid. Avoid storing gameplay-critical object references only in a client controller.

### 4.2 Replication budget

Prefer state changes over per-frame replication. Send minimal deltas rather than whole inventories or full match snapshots on every event. Use UnreliableRemoteEvent only for replaceable, non-critical updates. Create complex map trees in chunks where appropriate. Tween cosmetic UI/VFX locally rather than replicating server TweenService property changes every frame.

### 4.3 Baseline performance practice

Choose a baseline low-end mobile device and measure throughout development. Profile CPU, memory, draw calls, triangles, physics, network traffic, audio voices and effect density. Use event-driven code rather than unbounded per-frame work. Test lowest and highest graphics quality, not just the developer's own machine.

### 4.4 Asset hygiene

- Reuse meshes/textures rather than importing duplicates.
- Keep asset IDs, creator ownership, permissions, rig type, version and approval state in a registry.
- Remove unused animation editor metadata from rigs before publishing/cloning frequently.
- Inspect third-party models for unexpected scripts and capabilities before insertion.
- Keep server-only assets in ServerStorage; only replicate assets clients actually need.

## 5. Git, Rojo and Studio source-of-truth policy

Roblox documents three broad workflows:
1. Studio-native: Studio is authoritative; Script Sync copies code to files.
2. Partially managed: Git is authoritative for code; Studio is authoritative for maps/assets and other authored content.
3. Fully managed: Git is authoritative for all assets/code; place files are built from the repository and deployed.

Recommended starting posture for AFTERLIFE: partially managed unless the owner deliberately chooses full asset-in-Git management. Current Rojo project files map server source only. Do not silently add a client/shared mapping before the first approved client vertical slice and explicit source-of-truth decision.

Suggested future split:
- Server source: authoritative services and bootstrap.
- Client source: input, UI, camera, audio and animation presentation.
- Shared source: safe contracts/types/constants only.
- Studio-owned maps/assets until a deliberate export/versioning workflow exists.

Keep development, stable and production environments separate. Roblox warns that places in the same experience share data stores; use a separate test experience when isolation from production data is required.

## 6. AFTERLIFE source review refresh

Latest inspected repository commit at this research pass: `7f23508e5a46168c998459affa4e74df204eb499` (Dec 26, 2026). It adds competitor audit batch 7 and updates the index.

Fresh source inspection confirms:
- `default.project.json` maps only `src/server` into ServerScriptService.
- `match.project.json` maps server Services and `src/match/MatchPlaceBootstrap.server.lua`.
- The inspected MatchPlace bootstrap constructs MatchBackend, PlayerDataService, MatchArrivalService, PlayerProfileSessionService and MonetizationService, then starts MatchArrivalService.
- It does not construct or start MatchRuntimeService, MatchService, MapLoader, ObjectiveService, RoleService or RewardService.
- `MatchRuntimeService` exists as a module and requires MatchService, MatchArrivalService and ProfileSessionService, but the current MatchPlace composition root does not wire it.
- `ObjectiveService` explicitly leaves world interaction validation to trusted server-owned map/gameplay adapters. No such adapter is present in the inspected source tree.
- `MapLoader` expects map templates containing SurvivorSpawns, ThreatSpawn, ObjectiveDefinitions, ResourceSpawns and ShelterZones. Actual authored map templates are not included in the repository's declared current state.
- `MultiplayerConfig` still contains zero PlaceId sentinels, provisional AllReady readiness status, provisional timing/rate limits, and hard-coded 8/10/12 player validation.
- The README states that the project is not production-ready and that approved reward policy, product IDs, ability kits, inventory/resources/crafting/shelters, map assets and gameplay integration remain outstanding.

These are static source observations only. No Roblox Studio runtime or published-server execution was performed.

## 7. Highest-priority AFTERLIFE build order

1. Architecture/design freeze: reconcile README, older GDD, service contracts, role vocabulary, phase transitions and owner decisions.
2. Operational gates: obtain real published PlaceIds and explicitly approve or replace provisional settings.
3. MatchPlace composition root: construct dependencies in order, start listeners before arrival completion can trigger, start MatchRuntimeService only after dependencies are ready, and clean up in reverse order.
4. World schema and map templates: author one graybox map satisfying MapLoader and ObjectiveService contracts.
5. Trusted objective adapter: server-owned distance/LOS/phase/role/action validation; derive progress server-side.
6. One vertical slice: one survivor objective action from input → server validation → authoritative state → HUD/audio/animation.
7. One Threat vertical slice with a readable telegraph and counterplay.
8. Client foundation: approved Rojo mapping, input abstraction, lobby UI, match HUD, state snapshot/revision recovery.
9. Animation/audio/VFX assets against the confirmed state machine.
10. Persistence, teleport, exploit, accessibility and performance validation in the correct test environment.

Do not polish a full UI or animation library before the gameplay states and interaction contracts are stable.

## 8. Research-backed ideas for later

These are proposals, not approved features:
- A per-action input registry that produces consistent keyboard, gamepad and touch glyphs.
- Animation marker registry linting to detect missing or misspelled presentation events.
- A streamed-object resolver that gracefully handles objects entering/leaving Workspace on the client.
- A compact server snapshot revision protocol with explicit resync reasons.
- A map-template validator that checks nested spawn parts, objective definitions, resources, shelter zones and duplicate IDs before a match starts.
- A lightweight asset registry with creator ownership and permission verification.
- A threat-cue audit that checks audio-only and visual-only readability.
- A performance budget per map area and phase, not only one global frame-rate target.
- A Rojo build/validation workflow that records the exact Git commit used to assemble a test place.
- A staged deployment policy: personal dev → shared dev → stable → production.

## 9. Source references

Official Roblox Creator Hub references checked Dec 26, 2026:
- Luau: https://create.roblox.com/docs/luau
- Developer onboarding/DataModel/client-server: https://create.roblox.com/docs/onboarding/developers
- Data stores: https://create.roblox.com/docs/cloud-services/data-stores
- Performance design: https://create.roblox.com/docs/performance-optimization/design
- Performance improvements/replication: https://create.roblox.com/docs/performance-optimization/improve
- Rojo: https://create.roblox.com/docs/projects/rojo
- File-based workflows: https://create.roblox.com/docs/projects/file-based-workflows
- Script Sync: https://create.roblox.com/docs/scripting/sync
- Animation Editor: https://create.roblox.com/docs/animation/editor
- Animation events: https://create.roblox.com/docs/animation/events
- Animation priorities: https://create.roblox.com/docs/reference/engine/enums/AnimationPriority
- Animation replication: https://create.roblox.com/docs/reference/engine/classes/Animation
- Adaptive UI: https://create.roblox.com/docs/production/publishing/adaptive-design
- Cross-platform input: https://create.roblox.com/docs/projects/cross-platform
- Gamepad and Input Action System: https://create.roblox.com/docs/input/gamepad
- ScreenGui: https://create.roblox.com/docs/reference/engine/classes/ScreenGui
- Instance streaming: https://create.roblox.com/docs/workspace/streaming
- Script capabilities: https://create.roblox.com/docs/scripting/capabilities

## 10. Work log and status

- Reconnected to private GitHub repository through the authorized GitHub integration.
- Reviewed latest commit history, README, Research/00, Research/34, existing engineering/animation/UI/mechanics/code-audit documents, MatchPlace bootstrap, MatchRuntimeService, ObjectiveService, MatchService, MapLoader, MultiplayerConfig and Rojo project mappings.
- Reviewed current Creator Hub guidance for Luau, DataStores, DataModel, security, performance, Rojo, Script Sync, animation, UI, input, streaming and script capabilities.
- Added this supplement to fill engine-specific implementation gaps and refresh the source audit.
- No gameplay source was changed: the MatchPlace integration requires unresolved policy decisions and missing map/gameplay adapters. Making a speculative bootstrap edit would create a false impression of a playable match.
- No Studio, automated or published-server tests were run.
- Next: continue Top 50 evidence audit at ranks 41–49, obtain a fresh rank-50 chart snapshot, then continue module-by-module static review and the approved MatchPlace integration plan.
