# Five-map greybox authoring

This directory contains a Roblox Studio Command Bar generator for the five owner-approved Ruined Season V1 map identities.

## Run

1. Open a local Studio place with the Ruined Season source project.
2. Open `studio/BuildFiveMapGreyboxes.lua`.
3. Copy the complete source into Studio's Command Bar and execute it.
4. Run `studio/BuildFiveMapVisualPass.lua` if the visual dressing review is required.
5. Run `studio/ValidateFiveMapGreyboxes.lua` and resolve all authoring-contract errors.
6. Run `studio/ValidateFiveMapTraversalPaths.lua` to probe spawn-to-objective and spawn-to-extraction navigation connectivity.
7. Run `studio/InstallFiveMapGreyboxesAsTemplates.lua` to clone the five prototype models into `ServerStorage/RuinedSeasonMaps`.
8. Run `studio/ValidateFiveMapTemplateRegistration.lua` to verify the installed five-map template set.
9. Run `studio/ValidateMapStreamingConfiguration.lua` in the actual MatchPlace to inspect Workspace streaming settings and Persistent model usage.
10. Run `studio/ValidateMapCollisionAndQueryFlags.lua` to audit CanCollide, CanTouch, CanQuery, anchoring and collision groups.
11. Review each map using `Design/GreyboxReviewChecklist.md`.

The generator replaces only `Workspace.AfterlifeGreyboxMaps`. The separate installer clones only validated design-only prototypes into `ServerStorage.RuinedSeasonMaps`; it refuses to replace any existing map template not explicitly marked as an Afterlife greybox prototype. Neither script publishes, uploads assets, approves tuning, changes MapCatalog readiness, or enables runtime admission.

## Output status

Every generated model carries the complete provisional map version bundle (MapVersion, ContentRevision, ObjectiveGraphVersion, ItemCatalogVersion, ResourceNodeSetVersion, RecipeCatalogVersion, ShelterRegionSetVersion, ThreatAbilityCatalogVersion and AccessibilityProfileVersion); every version remains `TBD`. It also records the survival pillar and threat archetype identity. Every generated model is marked:
- `PrototypeOnly=true`
- `RuntimeReady=false`
- `ManifestStatus=DesignOnly`
- `MapVersion="TBD"`
- `NumericTuningApproved=false`

The generated geometry is deliberately provisional. Coordinates, dimensions, routes, resource locations, shelters and marker placement are greybox placeholders for Studio traversal review. The objective graph IDs and dependency edges are transcribed from the canonical map specifications; progress thresholds, item requirements, costs, cooldowns, warning/active durations, yields, health and all other numeric tuning are not invented.

The generator creates semantic folders and marker candidates to accelerate authoring, including provisional boundary walls and two non-enforcing opening review volumes (Survivor opening pocket and first objective interaction). The review volumes explicitly set `GameplayProtectionImplemented=false`; they do not grant immunity or alter runtime targeting. Objective prompts are disabled, ability definitions are incomplete, and the output is not a playable match template. MapLoader and MatchService must continue to fail closed for these prototypes.

## Map-specific greybox goals

- Hollow Forest: forest-edge opening, woodland loop, research-facility exterior/interior, optional underground branch, clearing and extraction bypass.
- Forgotten Valley: town/civic/utility districts, flood corridor, mountain evacuation route, high-ground and underground shelter candidates.
- Rookery Fairgrounds: main gate, midway loop, mirror pavilion, carousel/grandstand, service yard, maintenance bypass, first-aid pavilion and perimeter gate.
- Ashglass Foundry: receiving yard, furnace hall, casting floor, pump/cooling plant, maintenance bypass, control loft, shipping bay and shelter.
- Cinderline Ridge: ranger station, water infrastructure, firebreak, quarry bypass, ridge road, lookout, campground shelter and evacuation staging.

## Production boundary

These are blockout primitives, not final art, licensed assets, collision-certified routes, balance-approved hazard volumes or accessibility-approved layouts. Review actual traversability and all required solo objective routes in Roblox Studio before promoting any map manifest or setting RuntimeReady.


## Visual greybox dressing pass

After generating the five greyboxes, run `studio/BuildFiveMapVisualPass.lua` from the Studio Command Bar.

- Adds deterministic, asset-free themed dressing for all five map prototypes.
- Adds map-specific foliage, fairground stalls/mirrors, foundry pipes/tanks, flood-response props, ridge rocks/trees, warning signs and local lights.
- Writes only under each model's `VisualPass_PrototypeOnly` folder and replaces only that folder when rerun.
- Does not modify the generated gameplay markers, objective graph, runtime folders, ServerStorage, Lighting, or readiness gates.
- All added parts are non-colliding prototype decoration. The output remains `PrototypeOnly=true` and `RuntimeReady=false`.

This pass improves visual identity and traversal-review context; it is not final art, optimized production geometry, or evidence that any map is ready for match admission.


## Canonical resource and shelter marker pass

The greybox generator now places one prototype marker for each resource `nodeId` and shelter `zoneId` in the five design-only YAML manifests. The Studio validator checks those exact identity sets and their map-region bindings.

These are review locators, not production resource nodes or shelter placement volumes:
- Resource markers carry `ManifestNodeId`, `ItemId` and `RegionId`; `NodeInstanceId`, `ResourceId` and `Quantity` remain absent until the ResourceService owner approves the crosswalk and numeric values.
- Shelter markers carry `ZoneId`, `RegionId` and proposed buildable IDs; footprint bounds, structure limits and placement validation remain unresolved.
- Every marker remains `PrototypeOnly=true`. Do not promote these markers or the generated greyboxes into `ServerStorage/AfterlifeMaps`.


## Objective interaction point pass

The greybox generator now creates the six canonical objective interaction markers per map from the manifest interaction/point records. Each marker carries MarkerId, InteractionId, ObjectiveId, RegionId, ActionType, AllowedRoles and AllowedPhases, plus a disabled prototype ProximityPrompt.

ProgressAmount, MaxInteractionDistance and InteractionCooldownSeconds remain absent until the ObjectiveInteractionAdapter/catalog owner approves numeric values. Prompts remain disabled. These markers are not playable or runtime-bindable; do not enable prompts or promote templates.


## Extraction and controller identity pass

The generator places each extraction marker in the explicit `extractionRegion` from its YAML manifest and records the required final objective ID. The validator checks the extraction ID, region, objective, map ThreatId, SurvivalPillar and the exact Warden/Bellman/Breaker Threat start or Tempest/Wildfire EnvironmentController anchor identity.

The validator also reports explicit remaining production blockers for imported production assets, approved objective/resource/shelter/hazard runtime bindings, Threat/EnvironmentController execution, solo critical-path execution, eleven-Survivor/full-roster validation, Studio/human multiplayer evidence and the complete version bundle. A validator pass cannot clear these production blockers.


## Semantic marker placement hardening

The greybox generator now allocates all eleven Survivor spawn positions and each map's Threat/controller start using a deterministic cached 56-cell (8×7) grid across the assigned region floor. Objective interactions, extraction, resource candidates and shelter candidates then use the same allocator. Each of the 56 grid candidates is bounds-tested once per region and cached; allocation chooses the candidate with greatest clearance from already reserved semantic markers. Grid centers are separated by at least 10 studs. Slots blocked by collidable part bounding boxes in the current map model are discarded. This is a conservative bounds check, not exact mesh/collision certification. Generation fails closed when no clear slot remains. The grid provides 56 theoretical candidate centers per region before geometry rejection. The Studio validator independently checks RegionVolume containment, collidable bounding-box overlap and cross-category marker spacing. These prototype checks do not certify avatar traversal, prompt reach, sightlines, map balance or production collision.


## Survivor spawn orientation pass

All eleven prototype Survivor spawn candidates now face the map's first required objective region. Each spawn records the canonical opening ObjectiveId and target RegionId; the Studio validator checks the stored identity and verifies the horizontal LookVector points toward the assigned region center. This is a deterministic orientation aid only. It does not certify the spawn's sightline, concealment, safe-ground clearance, or first-second threat counterplay.


## Marker-capacity diagnostics

The per-region 8×7 grid has 56 possible centers before bounds filtering. When allocation fails, the generator now reports both the number of bounds-clear candidates and the number of markers already reserved in that region. The validator also checks that each map opening ObjectiveId is exactly the first objective in its expected graph and that its assigned region belongs to that map. These checks make capacity and target-map errors diagnosable; they do not replace Studio execution.


## Prototype template installation boundary

The installer is intentionally a guarded authoring convenience, not a production deployment tool. It preserves `PrototypeOnly=true`, `RuntimeReady=false`, `ManifestStatus=DesignOnly` and `MapVersion=TBD`. The registration validator checks the five model identities, required non-empty folders, eleven Survivor spawn markers, two ProtectedVolumes, six objective interaction points and one extraction point per map. It does not certify final art, approved gameplay definitions, collision, streaming, accessibility, or physical playability. MapLoader must continue to reject these templates.

The traversal probe uses PathfindingService's default agent parameters and tests every Survivor spawn against all six objective markers and the extraction marker, plus ThreatSpawn-to-objective routes for embodied-hunter maps. It is a connectivity baseline only; use the actual approved Survivor/Threat agent dimensions and inspect the navigation mesh in Studio before production sign-off. The script does not change readiness.

The streaming audit is read-only and reports Workspace.StreamingEnabled, ModelStreamingBehavior, streaming radii and Persistent model counts; it does not change Studio-only settings. The collision/query audit is read-only and checks static anchoring, CanTouch, interaction-target CanQuery, active shelter anchor flags, prototype decoration flags and server-only volume/resource marker flags. It reports collision-group names/counts without inventing or changing the approved collision matrix.


## Agent 06 visual presentation and landmark prototype pass

After the Agent 03 greybox and visual dressing passes above, run these Agent 06 utilities from the Studio Command Bar against a disposable greybox copy:

1. `studio/BuildFiveMapLandmarkPrototype.lua` — creates 17 decorative landmark assemblies under each map's `LandmarkPass_PrototypeOnly` folder.
2. `studio/BuildFiveThreatPresentationPrototype.lua` — creates five static presentation studies under `ThreatPresentation_PrototypeOnly`: Warden, Bellman and Breaker silhouettes, plus Tempest and Wildfire environmental fields.
3. `studio/ValidateFiveMapVisualPass.lua` — read-only isolation check for VisualPass_PrototypeOnly, LandmarkPass_PrototypeOnly and ThreatPresentation_PrototypeOnly.

The Agent 06 builders replace only their own output folders. They do not alter the greybox generator, visual dressing, gameplay markers, manifests, template installer or runtime services. All generated parts are anchored and have CanCollide, CanTouch and CanQuery disabled. The validator's PASS means prototype isolation only; it is not visual-quality, traversal, gameplay, performance or release evidence. All maps remain RuntimeReady=false.

The canonical-vault Agent 06 utility notes and exact validation contract are mirrored under `Games/Project 001 - Ruined Season/Source Code/studio/` in the Obsidian vault. Agent 03's generator/visual-pass source synchronization remains a separate handoff and is not rewritten by this branch.

**Placement in the run sequence:** execute the Agent 06 builders after step 4 (Agent 03 visual dressing) and before the final visual review. The Agent 03 template installer does not copy these Agent 06 folders into ServerStorage; they remain Workspace-only review studies by design. Re-run the Agent 03 validator/installer according to Agent 03's instructions if you change the underlying greybox content.
