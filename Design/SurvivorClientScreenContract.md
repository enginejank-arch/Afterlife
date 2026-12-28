# Survivor Client Screen and State Contract

**Owner:** Agent 4 — Survivor Gameplay and Client Experience  
**Protocol authority:** OD-071 / Match Client and Remote Protocol  
**Status:** Implementation crosswalk; not a claim that all 17 screens or gameplay contracts are complete.

## Product and presentation principles

Ruin Season's Survivor client must support two distinct threat pillars and all five map/threat pairings. It should present danger, objective choice, route and recovery decisions without revealing hidden information or inventing server state.

The UI direction follows the vault's production brief: midnight-blue/charcoal surfaces, storm-grey borders, restrained muted teal, amber attention/interaction, muted red danger, muted green completion/safety and neutral moonlight information. Use readable type, safe areas, high-value contrast and responsive touch/gamepad/keyboard navigation. Avoid neon/cyberpunk styling, excessive bloom, full-screen notification stacks and color-only warnings.

Critical threat/hazard cues need a visual shape/icon and text/caption equivalent, with audio where available. Reduced-effects presentation must preserve meaning and timing.

## 17-screen implementation crosswalk

| # | Screen | Authoritative source / owner | Client behavior and current gate |
|---:|---|---|---|
| 1 | Lobby | Lobby client / Agent 1 | Existing lobby protocol remains unchanged. No lobby migration in OD-071. |
| 2 | Match loading/admission | MatchArrivalService, MatchRuntimeService / Agent 1 | Show connecting/admission state; never infer arrival or match readiness from local loading completion. Requires safe Match snapshot. |
| 3 | Role reveal | RoleService / Agent 1 | A dedicated reveal card displays the invoking player's server-assigned role and map, auto-dismisses and supports Continue/keyboard/gamepad dismissal. No role selection or role ticket. |
| 4 | Active HUD | MatchService, SurvivorStateService, CombatService, ObjectiveService / service owners | Current PR renders map/phase, server-assigned self role/participation state, health/status and read-only inventory/objectives when providers are composed. Active/Revived/Downed participants retain in-play panels; Eliminated/Escaped participants see their state and lose inventory/objective panels. Effects/revives are gated to Active/Escalation/FinalObjective and pending revives cancel on non-combat phase transitions. |
| 5 | Objective board | ObjectiveService / Agent 1 or objective owner | Show owner-approved objective names, dependencies, progress and availability. Never infer progress from interaction animation. |
| 6 | Inventory | InventoryService / transaction owner | A dedicated read-only inventory screen lists server-projected ItemId/Quantity stacks and carry weight. Zero-revision empty inventory is supported. Equip/unequip/use/drop intents remain disabled pending their own approved transaction contracts. |
| 7 | Crafting | CraftingService / transaction owner | Show approved recipes, station/region eligibility and authoritative preview/commit status. Blocked by #59/#60 recipe and MapVersion schema reconciliation. |
| 8 | Shelter placement | ShelterService / transaction owner | A read-only MY SHELTERS board now lists only the invoking Survivor's committed structures with BuildableId, RegionId, health/state and per-structure revision; it omits owner IDs, structure IDs and transforms. Agent 3 review of the region resolver/field allowlist is pending. Placement/repair actions remain blocked by #59/#61 manifest/geometry/transaction reconciliation. |
| 9 | Threat ability controls / threat cues | ThreatService, CombatService, MapHazardService / Agent 2 | Survivor receives only sanitized telegraph, hazard, duration and counterplay cues; never hidden controller intelligence or exact Survivor tracking. |
| 10 | Pings/team communication | PingService / service owner | Enable only when composed, ready and enabled by pinned policy. Communication cannot advance objectives or reveal hidden positions. |
| 11 | Downed/revive | CombatService / Agent 2 | HUD shows the server-confirmed DOWNED participation state and zero health; no revive eligibility/progress overlay or revive intent is exposed until Agent 2 approves the per-player UI contract. Do not infer a new Second Wind mechanic from proposed GDD text. |
| 12 | Final objective/extraction | ObjectiveService + EscapeCoordinator + SurvivorStateService | Objective Board shows FinalEscape only after it becomes visible/unlocked; HUD shows ESCAPED only from the server-confirmed self ParticipationState. No extraction-readiness/attempt UI or extraction details are exposed until EscapeCoordinator publishes its safe per-player contract. |
| 13 | Results | MatchService / Agent 2 | Current HUD shows RESULTS · WAITING FOR PLAYER SUMMARY and hides in-play panels. No outcome, score or other-player result is fabricated; full result screen waits for a durable per-player projection. |
| 14 | Reward delivery | RewardService / Agent 2 | No client reward amount or grant status is shown yet. Wait for a self-only durable delivery projection that distinguishes Accepted/Pending/Unavailable from committed delivery. |
| 15 | Return | ReturnToHubCoordinator / Agent 1 and Agent 2 | Current HUD shows RETURNING · WAITING FOR HUB HANDOFF and hides in-play panels. Transfer IDs, teleport status and completion are not claimed until the return lifecycle publishes a self-only confirmed state. |
| 16 | Recovery overlay | MatchStatusRequest + owning service | Reconcile own outstanding RequestId/OperationId and fresh safe snapshots only. Current request handler and exact request format are not implemented. |
| 17 | Settings/accessibility | Client-local settings module / Agent 4 | Current session-only preferences: text scale, contrast, captions, reduced motion, low effects and audio preference state. Role-reveal animation respects reduced-motion; captions/low-effects and persistence remain open. |

## Map-specific Survivor presentation requirements

### Hollow Forest — Warden
- Emphasize tracking counterplay, quiet movement, facility restoration and safe route choices.
- Forest fog/foliage must not hide objective markers, Warden telegraphs or interaction prompts.
- Threat silhouette and wind-up/recovery cues must separate from tree trunks, roots and facility geometry.

### Rookery Fairgrounds — Bellman
- Emphasize misdirection counterplay, landmark verification and sound information.
- Use genuine landmark cues; never create fake objective markers or deceptive critical UI.
- Bellman silhouette must remain distinct from ride frames, signage and hanging dressing.

### Ashglass Foundry — Breaker
- Emphasize machinery restoration, attack-lane awareness and route opening.
- Heavy committed attacks require visible approach/wind-up lanes and fair recovery cues.
- Smoke and furnace glow must not erase threat telegraphs, objective props or navigation.

### Forgotten Valley — Tempest
- Emphasize storm forecasting, power/flood-control mitigation, high-ground routes and evacuation.
- The Controller is an environmental player, not an embodied monster.
- Forecasts must communicate danger zone, response window and viable counterplay without color-only cues.

### Cinderline Ridge — Wildfire
- Emphasize firebreaks, water systems, smoke and evacuation-route decisions.
- Fire spread and route warnings require bounded, readable zones and low-effects equivalents.
- The Controller is an environmental player, not an embodied monster.

## Physical map-content and interaction gates

The current five-map crosswalk confirms that YAML and runtime MapManifestCatalog agree on MapId, pillar, threat archetype/controller mode, ordered region IDs, required/optional objective IDs, threat ability IDs and eleven canonical Survivor spawn IDs. Physical geometry and marker bindings are still unverified.

Do not build clickable or quantity-bearing resource UI from the YAML node IDs: the authored YAML uses per-node `nodeId/itemId/yield/respawn`, while ResourceService/MapResourceDefinitionCompiler require `NodeInstanceId/ResourceId/ItemId/Quantity` and a server-resolved Part. The mapping from each physical node to a ResourceId is unresolved. Rookery's `ITEM_INCIDENT_LEDGER` also has no confirmed catalog definition.

Do not enable shelter placement UI: YAML and runtime shelter-zone IDs disagree on all five maps, and footprint bounds, allowed buildables, structure limits and the placement geometry adapter remain unresolved.

Do not enable objective interactions from prototype markers: the current objective markers carry stable point/marker identity, but ProximityPrompts remain disabled and ProgressAmount, MaxInteractionDistance and InteractionCooldownSeconds are still TBD. These markers are not runtime-bindable interactions.

MapLoader requires eleven unique Survivor spawn BaseParts, and either ThreatSpawn for embodied Monster maps or ControllerAnchor for environmental Disaster maps, plus objective, extraction, resource, shelter, hazard and threat ability folders. The current map authoring crosswalk does not mark any map RuntimeReady. Do not present map-specific mechanics as playable until the five-map readiness gate passes.

## Contract and privacy rules

- Client sends intent only; server derives Player/UserId, role, phase, position, target Instance, range/LOS, costs, progress, damage, item counts, escape and outcomes.
- MatchId, MapVersion, MatchConfigVersion, PhaseRevision and DomainRevision fence stale state. The current service branches disagree on string-vs-number MapVersion representation; the client preserves the supplied scalar without coercion pending owner canonicalization.
- MatchService must forward committed phase transitions to SurvivorStateService, CombatService and ThreatService using the same phase/revision. Combat and Survivor state owners now expose idempotent monotonic phase reconciliation APIs.
- RequestId is a client correlation nonce; OperationId is server-generated mutation identity. They are not interchangeable.
- Duplicate requests reuse the same identity; Pending/Unavailable do not authorize a new operation.
- MatchStatusRequest may query only the invoking player's own request/operation or approved safe domain snapshots.
- No hidden Survivor positions, controller-only information, private profile/lease data or transfer credentials may enter client payloads.
- Every new domain screen needs an owner-approved snapshot/event schema, revision owner, pending/success/rejected/conflict/unavailable states, device variants and accessibility equivalents before implementation.

## Current source implementation

PR #62 currently implements the transport foundation, immutable opaque client snapshot store, map/phase HUD, server-authoritative role reveal, self-only participation/health/status presentation with in-play state gating, filtered read-only Objective Board, self-owned read-only Shelter Board, dedicated read-only Inventory screen, cross-domain Survivor/Combat revision consistency checks, preferred-input hint, session-only settings panel, remote provisioner, safe snapshot publisher and publication bridge. Combat and Survivor phase fan-out drift is fail-closed; active combat phases are explicitly gated. It does not implement the 17 domain screens end-to-end. Objective interactions, resource/crafting, shelter placement/repair, hazard/escape details, durable results and reward delivery screens remain blocked on service-owner contracts and MatchPlace composition. The read-only Shelter Board is a candidate projection awaiting Agent 3 review. The HUD does provide truthful Results and Returning phase placeholders. The initial empty Inventory is published with DomainRevision=0; subsequent committed inventory mutations advance the revision. See `Design/MatchClientProtocolIntegration.md` for the server integration handoff.
