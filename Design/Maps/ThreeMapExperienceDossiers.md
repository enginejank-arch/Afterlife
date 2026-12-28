# Ruined Season V1 — Rookery, Ashglass and Cinderline Experience Dossiers

**Status:** Creative design expansion for owner-approved V1 maps.  
**Implementation boundary:** These dossiers define intended player experience and authored content requirements. They do not approve numeric tuning, asset IDs, map dimensions, lighting values, or runtime readiness.

## Shared experience contract

- Each map supports the approved 1v1 floor: one human Threat Controller and one Survivor. The same authored objectives and routes must scale to the standard roster of one Threat Controller and up to eleven Survivors.
- A single Survivor must be able to complete every required objective without voice chat, paid items, optional objectives, or another player's presence.
- Optional objectives add lore, contribution, earnable progression, and alternate utility. They never gate extraction.
- The server owns objective state, inventory/resource transactions, hazards, damage, escape eligibility, and per-player escape records.
- The final objective means the map is extraction-ready. EscapeCoordinator records each Survivor's individual escape.
- Threat powers must communicate warning, affected area, active state, recovery, and counterplay. No permanent route lock, unavoidable global wipe, or paid counterplay.
- Every map has a legible first action, a protected opening, at least two meaningful route choices after orientation, a recoverable mid-match state, and a readable extraction finale.
- The shop is cosmetic/identity-facing. No purchase changes objective requirements, resource yields, threat power, Survivor durability, or escape eligibility.

## Rookery Fairgrounds — Bellman

### Player fantasy
A once-bright traveling fair has been abandoned mid-season. The midway still flickers, the mirror pavilion returns distorted silhouettes, and the service tunnels contain the machinery needed to open the perimeter. Bellman turns the fairground's own showmanship into a hunting ground.

### Spatial identity and traversal
- **Main Gate:** safe orientation, public map board, visible perimeter objective and a readable view into the midway.
- **Midway:** central circulation loop with multiple sightline breaks and attraction-side route choices.
- **Mirror Pavilion:** deceptive reflections and optional incident-ledger discovery; visual tricks must never falsify objective or teammate UI.
- **Carousel / Grandstand:** elevated landmark and exposed crossing. The ride's motion is a telegraphed environmental set piece, never a random instant kill.
- **Service Yard:** repair materials and access to the utility backbone.
- **Maintenance Tunnel:** protected alternate route linking the service yard to power control; it must remain traversable when contested.
- **First-Aid Pavilion:** recovery landmark and one shelter candidate.
- **Perimeter Gate:** final extraction-readiness landmark and individual escape boundary.

### Required match arc
1. Find Maintenance Access: locate the service route and establish the first safe route choice.
2. Restore Fair Power: repair the central distribution system; power visibly restores selected midway lighting and control panels.
3. Release Perimeter Gate: unlock the physical evacuation boundary through a server-authorized gate interaction.
4. Activate Rescue Signal: prepare the extraction point and broadcast a readable signal.
5. Extraction Ready: unlock the perimeter escape marker. Each Survivor exits individually.

### Optional experiences
- Recover Incident Ledger: reveal the fair's shutdown story and award non-power contribution.
- Restore Public Lights: improve navigation and reduce ambiguity in selected routes, but never required to escape.

### Bellman identity and counterplay
- **Tolling Bell:** a directional sound-and-visual warning that pressures a region; Survivors can move out of the announced danger area or use cover.
- **Mirror Lure:** creates a short-lived decoy silhouette or false attraction cue. It cannot overwrite teammate markers, objective markers, or authoritative UI.
- **Ride Reversal:** telegraphs a ride/track hazard before activation; the hazard affects a bounded lane and leaves a safe alternate route.
- **Showtime:** a high-pressure reveal/engagement window with a conspicuous start and end. It cannot disable Survivor controls or suppress critical UI.

All timings, ranges, charges, cooldowns and effect magnitudes remain unapproved/TBD. The final implementation must include clear visual equivalents and captions for every critical sound cue.

### Visual and audio direction
Use faded carnival paint, damp canvas, oxidized steel, cracked bulbs, weathered prize signage and a small number of vivid surviving light sources. The fair should feel abandoned rather than whimsical. Bellman's audio language is bell resonance, distant calliope fragments, rigging creak and attraction motors; critical cues need captions and visual direction indicators.

## Ashglass Foundry — Breaker

### Player fantasy
A glass-and-steel foundry was shut down after a catastrophic industrial incident. The furnace is unstable, the casting floor is obstructed, and the shipping gate is the only viable evacuation route. Breaker weaponizes industrial weight, vibration and machinery without making the environment arbitrarily lethal.

### Spatial identity and traversal
- **Receiving Yard:** broad opening space with visible routes into furnace and maintenance zones.
- **Furnace Hall:** dominant vertical landmark and furnace stabilization objective.
- **Casting Floor:** industrial obstacle field with readable safe lanes and material opportunities.
- **Pump / Cooling Plant:** utility route that supports furnace counterplay and hazard recovery.
- **Maintenance Tunnel:** alternate route that prevents the main industrial floor from becoming a single choke point.
- **Control Loft:** elevated navigation landmark and optional safety systems.
- **Shipping Bay:** route-clearance objective and final gate approach.
- **Break-Room Shelter:** recovery landmark and protected route anchor.

### Required match arc
1. Locate Control Station: identify the plant's control network and unlock the two parallel work branches.
2. Stabilize Furnace: restore a safe operating state through server-authorized repair interactions.
3. Clear Shipping Route: remove obstructions from the independent shipping route branch.
4. Release Shipping Gate: both branches converge to open the evacuation boundary.
5. Extraction Ready: activate the individual escape marker in the shipping bay.

### Optional experiences
- Restore Safety Lights: improve navigation and hazard readability in selected interior spaces.
- Recover Shift Records: reveal the incident history and grant non-power contribution.

### Breaker identity and counterplay
- **Grounding Blow:** a clearly telegraphed impact with a bounded danger footprint; moving to marked safe lanes or behind authored structural cover is valid counterplay.
- **Ripper Charge:** a committed traversal attack with a visible wind-up, fixed lane and recovery window. It cannot turn corners without warning.
- **Forge Lock:** temporarily pressures one machinery lane or interaction point, but cannot lock both objective branches or the only route forward.
- **Tempered Hide:** a defensive stance with visible state and a recovery opportunity; Survivors can reposition, complete alternate tasks, or disengage.

All damage, durations, costs and cooldowns remain TBD. Industrial hazards must be deterministic, telegraphed and recoverable; no hidden kill volumes or unmarked damage surfaces.

### Visual and audio direction
Build a strong silhouette hierarchy: furnace glow, overhead gantries, casting channels, cooling pipes, control loft and shipping doors. Use heat shimmer and sparks sparingly so they do not obscure silhouettes or telegraphs. Audio identity centers on low machinery rumble, cooling pumps, metal strain, furnace venting and Breaker's heavy movement.

## Cinderline Ridge — Wildfire

### Player fantasy
A remote mountain recreation corridor is cut off by a fast-moving wildfire. Survivors restore water infrastructure, establish a defensible firebreak, clear an evacuation road and signal the response route while Wildfire manipulates wind, spot fires and smoke.

### Spatial identity and traversal
- **Ranger Station:** safe orientation and first utility landmark.
- **Water Tank / Creek:** water-pump objective and a reliable visual anchor.
- **North Firebreak:** objective branch and visible line separating threatened and safer terrain.
- **Quarry:** alternate route and resource opportunity.
- **Ridge Road:** evacuation route with multiple readable obstructions and safe pull-offs.
- **Lookout:** high-visibility landmark and optional beacon.
- **Campground Shelter:** recovery landmark with a shelter candidate.
- **Evacuation Staging:** finale and individual escape zone.

### Required match arc
1. Restore Water Pump: reactivate the water system and establish a counterplay resource.
2. Establish Firebreak: create a defensible boundary using the restored water network.
3. Clear Ridge Route: independently clear the evacuation road.
4. Signal Evacuation: both branches converge to establish the evacuation signal.
5. Extraction Ready: unlock the staging-area escape marker for individual Survivor exits.

### Optional experiences
- Rescue Campers: optional rescue and contribution path with no mandatory NPC dependency.
- Activate Lookout Beacon: improves navigation and warning visibility without being required for extraction.

### Wildfire identity and counterplay
- **Wind Shift:** announces a directional change before smoke or fire propagation changes. It cannot instantly redirect a hazard onto a Survivor with no reaction window.
- **Spot Fire:** marks a bounded ignition area with visible smoke/embers before activation. Survivors can clear the marked area, use water counterplay or choose an alternate route.
- **Smoke Surge:** reduces visibility in a communicated region but preserves objective markers, critical UI, accessible navigation cues and a safe exit path.
- **Falling Timber:** marks the threatened tree/structure and fall direction before impact; it cannot create a permanent route block or unavoidable spawn trap.

The Wildfire controller changes environmental pressure through server-owned hazard regions. No arbitrary client-selected fire placement is permitted. Spread, wind, damage, suppression, costs and durations remain TBD pending authored geometry and balance approval.

### Visual and audio direction
Use a mountain recreation palette transitioning from pine green and cold rock to ember orange, smoke grey and emergency beacon red. Preserve long-distance landmarks and readable skyline silhouettes. Smoke density must respect accessibility settings. Audio identity uses wind direction, distant fire crackle, stressed timber and emergency radio tones; every critical warning has a visual equivalent and caption.

## Cross-map integration and acceptance

For each of the three maps, the implementation package must include:
- Production geometry and authored ServerStorage template conforming to the map template contract.
- Complete map manifest and all version-bundle values resolved.
- Objective definitions, objective points, extraction points and server-resolved interaction IDs.
- Resource nodes, item definitions, recipe definitions and shelter zones with no unresolved references.
- Threat ability definitions mapped to implemented effects, with warning, active, recovery, cost/cooldown and counterplay.
- Survivor and Threat/controller staging appropriate to the map's controller mode.
- A safe opening, solo-completable required route, alternate traversal and protected extraction approach.
- HUD, objective board, pings, accessibility cues, captions and controller input support.
- Match result, contribution, reward and return-to-lobby integration.
- 1v1 and full-roster balance/performance evidence before RuntimeReady is approved.

## Explicit non-goals for V1
No required objective may depend on a paid item, optional rescue, voice chat, random-only drop, another Survivor, or a specific cosmetic. Do not add multi-controller matches, procedural whole-map generation, or permanent route destruction as a substitute for authored encounter design.
