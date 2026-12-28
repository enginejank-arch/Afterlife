# Five-Map Runtime Template Authoring Contract

**Status:** Implementation contract for the current MatchPlace loader; authored geometry and values remain outstanding.  
**Scope:** The five approved V1 map/threat pairings only. This document does not mark any map RuntimeReady.

## Canonical map/controller matrix

| MapId | ThreatId | Pillar | ControllerMode | Physical ThreatSpawn |
|---|---|---|---|---|
| HollowForest | Warden | Monster | EmbodiedHunter | Required BasePart |
| ForgottenValley | Tempest | Disaster | EnvironmentController | Must be absent |
| RookeryFairgrounds | Bellman | Monster | EmbodiedHunter | Required BasePart |
| AshglassFoundry | Breaker | Monster | EmbodiedHunter | Required BasePart |
| CinderlineRidge | Wildfire | Disaster | EnvironmentController | Must be absent |

Disaster controllers issue validated environment commands; they are not monster characters. The loader therefore never requires or teleports a disaster controller to a monster ThreatSpawn. A separate controller presentation/staging policy is still required before player-facing release; this contract does not invent one.

## ServerStorage hierarchy

```text
ServerStorage
└── AfterlifeMaps (Folder)
    ├── HollowForest (Model)
    ├── ForgottenValley (Model)
    ├── RookeryFairgrounds (Model)
    ├── AshglassFoundry (Model)
    └── CinderlineRidge (Model)
```

Each map Model must contain:

| Child / attribute | Type | Requirement |
|---|---|---|
| MapVersion | Model attribute, non-empty string | Required; immutable for a published template revision |
| SurvivorSpawns | Folder of BaseParts | Exactly 11 unique authored markers for V1's maximum 11 Survivors; all markers must be valid and distinct |
| ThreatSpawn | BasePart | Required only for EmbodiedHunter; forbidden for EnvironmentController |
| ControllerAnchor | BasePart | Required only for EnvironmentController; forbidden for EmbodiedHunter |
| ObjectiveDefinitions | Folder | At least one valid definition; exactly one prerequisite-gated FinalEscape |
| ObjectivePoints | Folder | Server-resolved stable objective marker IDs; must match definitions |
| ExtractionPoints | Folder | Server-owned extraction markers; must match the extraction contract |
| ProtectedVolumes | Folder of BaseParts | Exact canonical VolumeId set; server-only volumes must resolve to stable IDs and valid authored bounds |
| ResourceSpawns | Folder | Authored resource nodes and stable IDs; empty placeholders are not valid production content |
| ShelterZones | Folder | Authored shelter regions; no assumed protection values |
| HazardZones | Folder | At least one authored region; IDs and geometry must match effect definitions |
| ThreatAbilityDefinitions | Folder | Map-allowlisted ability definitions; every ability must resolve to an implemented effect |

The current loader removes server-only folders/markers from the Workspace clone while retaining their ServerStorage references in the server map context. Do not move private definitions into replicated map geometry.

## Authoring rules

- Use stable, unique, versioned IDs for landmarks, routes, objective points, extraction points, resource nodes, shelters, hazard regions and connected wildfire regions.
- ProtectedVolumes must contain exactly the canonical stable volume IDs for the map. Each BasePart carries a unique VolumeId attribute; the folder is retained server-side and removed from the active Workspace clone. Its bounds and purpose must be authored and validated, not inferred from arbitrary names.
- Every required objective must be solo-completable. No required node may have a multi-player gate or depend on an optional node.
- ObjectiveDefinitions must form a valid acyclic dependency graph with exactly one terminal FinalEscape node that has prerequisites.
- Every non-FinalEscape objective definition must resolve to at least one server-owned ObjectivePoint with a valid ProximityPrompt and server-authored progress/cooldown attributes. FinalEscape must have no generic ObjectivePoint and must use the dedicated ExtractionPoints path. Every extraction interaction must resolve to a server-owned ExtractionPoint.
- Every HazardZone referenced by a threat ability must exist in the same map version. No ability may target arbitrary client-selected geometry.
- Disaster map manifests must use EnvironmentController mode, provide ControllerAnchor, and omit ThreatSpawn. Monster map manifests must use EmbodiedHunter mode, provide ThreatSpawn, and omit ControllerAnchor.
- Required resources, recipes, shelter behavior, hazard counterplay, protected volumes, streaming boundaries, and objective fallback routes must be authored and validated before RuntimeReady.
- Do not insert guessed numeric tuning, dummy production IDs, invisible fallback geometry, or empty folders merely to satisfy loader checks.
- Keep map-specific design and asset provenance in the canonical map dossier. This contract is a loader compatibility boundary, not a substitute for a manifest compiler.

## Runtime readiness gate

A map remains not runtime-ready until:
1. Its approved manifest is versioned and all required TBDs are resolved.
2. Its Model conforms to this contract and all cross-references validate.
3. Objective graph and one-Survivor progression are validated.
4. Every ability has warning, active, recovery/expiry, cooldown/cost and counterplay definitions.
5. Spawn, protected-volume, route, resource, shelter, extraction and streaming checks pass.
6. Studio multiplayer tests cover 1v1 and the supported roster range.
7. The map/threat pairing has recorded owner-approved verification evidence.

## Known integration boundary

The current MatchPlace branch can load only authored templates satisfying the existing structural checks. This contract documents the expected hierarchy and controller-mode split; it does not create map geometry, approved objective values, final art, client UI, CombatService, shelter damage, or Roblox runtime verification.


## V1 map-specific authoring crosswalk

The IDs below are transcribed from the current Obsidian map specifications. They are stable authoring candidates, not proof that corresponding geometry or gameplay assets exist. Preserve them unless a versioned design migration is approved.

Every map manifest must explicitly declare `mapId`, uppercase `threatArchetypeId`, `pillar` (`Monster` or `Disaster`), `controllerMode` (`EmbodiedHunter` or `EnvironmentController`), and the corresponding `survivalPillar` (`MonsterSurvival` or `DisasterSurvival`). These values must exactly match MapCatalog. Keep the nine version-bundle fields explicit and fail-closed until approved values exist.

### HollowForest — Warden

**Regions:** `HF_FOREST_EDGE`, `HF_DEEP_WOODLAND`, `HF_FACILITY_EXTERIOR`, `HF_FACILITY_INTERIOR`, `HF_UNDERGROUND_FACILITY`, `HF_SHELTER_CLEARINGS`, `HF_EXTRACTION_CORRIDOR`.

**Required objective order:** `HF_DISCOVER_ACCESS` → `HF_RESTORE_FACILITY` → `HF_PREPARE_EXTRACTION` → `HF_ACTIVATE_EXTRACTION` → `HF_FINAL_ESCAPE`.

**Optional objectives:** `HF_RECOVER_RESEARCH`, `HF_ESTABLISH_SAFE_ROUTE`.

**Ability IDs:** `HF_SCENT_TRACE`, `HF_POUNCE`, `HF_ROOT_SNARE`, `HF_ECHO_HOWL`, `HF_SHADOW_STEP`.

**Canonical Survivor spawn IDs:** HF_SURVIVOR_SPAWN_01, HF_SURVIVOR_SPAWN_02, HF_SURVIVOR_SPAWN_03, HF_SURVIVOR_SPAWN_04, HF_SURVIVOR_SPAWN_05, HF_SURVIVOR_SPAWN_06, HF_SURVIVOR_SPAWN_07, HF_SURVIVOR_SPAWN_08, HF_SURVIVOR_SPAWN_09, HF_SURVIVOR_SPAWN_10, HF_SURVIVOR_SPAWN_11.

### ForgottenValley — Tempest

**Regions:** `FV_RESIDENTIAL_DISTRICT`, `FV_CIVIC_EMERGENCY_DISTRICT`, `FV_UTILITY_DISTRICT`, `FV_FLOOD_CORRIDOR`, `FV_MOUNTAIN_EVAC_ROUTE`, `FV_HIGH_GROUND_SHELTER_ZONES`, `FV_UNDERGROUND_SHELTER`.

**Required objective order/branches:** `FV_RESTORE_POWER` → `FV_RESTORE_COMMS`; independent branch `FV_CLEAR_EVAC_ROUTE`; both feed `FV_STAGE_EVACUATION` → `FV_FINAL_EVAC`.

**Optional objectives:** `FV_RESCUE_SURVIVORS`, `FV_RESTORE_BEACONS`.

**Ability IDs:** `FV_PRESSURE_FRONT`, `FV_FLASH_FLOOD`, `FV_GRID_BLACKOUT`, `FV_STRUCTURAL_SHOCK`.

**Canonical Survivor spawn IDs:** FV_SURVIVOR_SPAWN_01, FV_SURVIVOR_SPAWN_02, FV_SURVIVOR_SPAWN_03, FV_SURVIVOR_SPAWN_04, FV_SURVIVOR_SPAWN_05, FV_SURVIVOR_SPAWN_06, FV_SURVIVOR_SPAWN_07, FV_SURVIVOR_SPAWN_08, FV_SURVIVOR_SPAWN_09, FV_SURVIVOR_SPAWN_10, FV_SURVIVOR_SPAWN_11.

### RookeryFairgrounds — Bellman

**Regions:** `RF_MAIN_GATE`, `RF_MIDWAY`, `RF_MIRROR_PAVILION`, `RF_CAROUSEL_GRANDSTAND`, `RF_SERVICE_YARD`, `RF_MAINTENANCE_TUNNEL`, `RF_FIRST_AID_PAVILION`, `RF_PERIMETER_GATE`.

**Required objective order:** `RF_FIND_MAINTENANCE_ACCESS` → `RF_RESTORE_FAIR_POWER` → `RF_RELEASE_PERIMETER_GATE` → `RF_ACTIVATE_RESCUE_SIGNAL` → `RF_EXTRACTION_READY`.

**Optional objectives:** `RF_RECOVER_INCIDENT_LEDGER`, `RF_RESTORE_PUBLIC_LIGHTS`.

**Ability IDs:** `RF_TOLLING_BELL`, `RF_MIRROR_LURE`, `RF_RIDE_REVERSAL`, `RF_SHOWTIME`.

**Canonical Survivor spawn IDs:** RF_SURVIVOR_SPAWN_01, RF_SURVIVOR_SPAWN_02, RF_SURVIVOR_SPAWN_03, RF_SURVIVOR_SPAWN_04, RF_SURVIVOR_SPAWN_05, RF_SURVIVOR_SPAWN_06, RF_SURVIVOR_SPAWN_07, RF_SURVIVOR_SPAWN_08, RF_SURVIVOR_SPAWN_09, RF_SURVIVOR_SPAWN_10, RF_SURVIVOR_SPAWN_11.

### AshglassFoundry — Breaker

**Regions:** `AF_RECEIVING_YARD`, `AF_FURNACE_HALL`, `AF_CASTING_FLOOR`, `AF_PUMP_COOLING_PLANT`, `AF_MAINTENANCE_TUNNEL`, `AF_CONTROL_LOFT`, `AF_SHIPPING_BAY`, `AF_BREAK_ROOM_SHELTER`.

**Required objective order/branches:** `AF_LOCATE_CONTROL_STATION` feeds both `AF_STABILIZE_FURNACE` and `AF_CLEAR_SHIPPING_ROUTE`; both feed `AF_RELEASE_SHIPPING_GATE` → `AF_EXTRACTION_READY`.

**Optional objectives:** `AF_RESTORE_SAFETY_LIGHTS`, `AF_RECOVER_SHIFT_RECORDS`.

**Ability IDs:** `AF_GROUNDING_BLOW`, `AF_RIPPER_CHARGE`, `AF_FORGE_LOCK`, `AF_TEMPERED_HIDE`.

**Canonical Survivor spawn IDs:** AF_SURVIVOR_SPAWN_01, AF_SURVIVOR_SPAWN_02, AF_SURVIVOR_SPAWN_03, AF_SURVIVOR_SPAWN_04, AF_SURVIVOR_SPAWN_05, AF_SURVIVOR_SPAWN_06, AF_SURVIVOR_SPAWN_07, AF_SURVIVOR_SPAWN_08, AF_SURVIVOR_SPAWN_09, AF_SURVIVOR_SPAWN_10, AF_SURVIVOR_SPAWN_11.

### CinderlineRidge — Wildfire

**Regions:** `CR_RANGER_STATION`, `CR_WATER_TANK_CREEK`, `CR_NORTH_FIREBREAK`, `CR_QUARRY`, `CR_RIDGE_ROAD`, `CR_LOOKOUT`, `CR_CAMPGROUND_SHELTER`, `CR_EVAC_STAGING`.

**Required objective order/branches:** `CR_RESTORE_WATER_PUMP` feeds both `CR_ESTABLISH_FIREBREAK` and `CR_CLEAR_RIDGE_ROUTE`; both feed `CR_SIGNAL_EVACUATION` → `CR_EXTRACTION_READY`.

**Optional objectives:** `CR_RESCUE_CAMPERS`, `CR_ACTIVATE_LOOKOUT_BEACON`.

**Ability IDs:** `CR_WIND_SHIFT`, `CR_SPOT_FIRE`, `CR_SMOKE_SURGE`, `CR_FALLING_TIMBER`.

**Canonical Survivor spawn IDs:** CR_SURVIVOR_SPAWN_01, CR_SURVIVOR_SPAWN_02, CR_SURVIVOR_SPAWN_03, CR_SURVIVOR_SPAWN_04, CR_SURVIVOR_SPAWN_05, CR_SURVIVOR_SPAWN_06, CR_SURVIVOR_SPAWN_07, CR_SURVIVOR_SPAWN_08, CR_SURVIVOR_SPAWN_09, CR_SURVIVOR_SPAWN_10, CR_SURVIVOR_SPAWN_11.

## Crosswalk validation requirements

- Every listed region ID must resolve to exactly one server-owned HazardZone/region identity.
- Every listed AbilityId must be defined once under that map's ThreatAbilityDefinitions and must resolve to an effect implementation.
- Every required ObjectiveId must resolve to one ObjectiveDefinitions entry and one server interaction marker; optional IDs must never become extraction prerequisites.
- Every marker candidate must be reviewed against the actual greybox. Do not silently create invisible or unreferenced markers just to satisfy the table.
- Keep the exact objective branch dependencies above; all required work must be sequentially completable by one Survivor.
- The final node in each graph represents extraction readiness only. Individual escape remains a separate per-player server transition.
- Map dimensions, coordinates, progress thresholds, cooldowns, warning/active durations, resource yields, health, costs, and all other numeric tuning remain unapproved/TBD.


## Studio greybox prototype output

The repository includes a manual Studio-only generator at `studio/BuildFiveMapGreyboxes.lua` and a structural validator at `studio/ValidateFiveMapGreyboxes.lua`.

- The generator creates five models under `Workspace/AfterlifeGreyboxMaps`; it replaces only that prototype folder when rerun.
- Region landmarks, route links, candidate spawns, controller anchors/spawns, objective definition stubs, objective marker stubs, extraction markers, hazard volumes, resource candidates, shelter candidates and ability-definition stubs are generated from the V1 map identity crosswalk.
- Objective dependency IDs are preserved from the canonical map specifications. Every generated required objective is tagged for one-player completion.
- The geometry coordinates, sizes, route links, landmark dimensions and marker placements are provisional greybox authoring values, not approved map dimensions or balance.
- The generator is not mapped by either runtime Rojo project and never writes into ServerStorage. Objective prompts are disabled; ability definitions omit approved effect IDs and numeric timing; resource/shelter values remain TBD.
- Every generated model carries `PrototypeOnly=true`, `RuntimeReady=false`, `ManifestStatus=DesignOnly`, `MapVersion="TBD"` and `NumericTuningApproved=false`.
- MapLoader independently rejects catalog entries that are not runtime-ready and rejects any template marked PrototypeOnly.
- The Studio validator checks map/region/objective/ability IDs, controller mode, marker references, final-escape separation, objective dependency references and graph acyclicity. It does not certify collision, path connectivity, traversal, accessibility, performance or gameplay.

**Promotion gate:** review and revise the greyboxes in Studio, complete one-Survivor traversal and counterplay tests, author the full approved manifest and numeric tuning, then create production map templates in ServerStorage. Never flip RuntimeReady on a generated prototype.


The greybox generator also creates four provisional boundary walls per map and two non-enforcing opening review volumes: the Survivor opening pocket and the first required objective interaction. These volumes carry `GameplayProtectionImplemented=false`; they are visual/layout review aids only and do not prevent hazards or threat abilities from affecting those areas.


Each greybox model carries the complete version-bundle attribute set from the shared manifest contract. Every value remains `TBD`; the model is `RuntimeReady=false` and `ManifestStatus=DesignOnly`. The generator records only stable map identity/pillar/threat metadata and does not infer catalog versions from prototype geometry.


## Agent 3 prototype marker crosswalk (2026-12-28)

The Studio greybox authoring pass now emits prototype-only markers matching every `resources.nodes[].nodeId` and `shelters.zones[].zoneId` in the five YAML manifests. The Studio validator checks the exact ID sets and verifies that each marker references a known map region.

This does not resolve the runtime resource/shelter schema. The ResourceService owner must approve the mapping from YAML `nodeId` to physical `NodeInstanceId` and the manifest `ResourceId`; item quantity and respawn policy remain unapproved. The ShelterService/placement-adapter owner must approve canonical zone IDs, footprint bounds, allowed buildables and structure limits. Until then, prototype resource markers intentionally omit runtime `NodeInstanceId`, `ResourceId` and `Quantity` attributes, and shelter markers are locators only. All generated markers remain prototype-only and must not be copied into production templates.


## Objective interaction marker contract (prototype-only)

The Studio generator emits each manifest objective point as a BasePart named by its canonical pointId and carrying MarkerId, InteractionId, ObjectiveId, RegionId, ActionType, AllowedRoles and AllowedPhases. A ProximityPrompt is included but disabled. This maps the manifest's interactionId/pointId to the ObjectiveInteractionAdapter's MarkerId convention.

The adapter's required numeric ProgressAmount, MaxInteractionDistance and InteractionCooldownSeconds are intentionally not set while their source values remain TBD. No prompt may be enabled until the ObjectiveInteractionAdapter owner approves the mapping and server-owned numeric catalog values. FinalEscape remains owned by EscapeCoordinator and is not a normal ObjectivePoints interaction marker.


## Canonical resource node identity contract (2026-12-28)

Each map carries an exact `ResourceNodeIds` array in MapManifestCatalog and its YAML manifest. Every physical `ResourceSpawns` BasePart must have:
- `Name = ManifestNodeId = NodeInstanceId`, with the ID present in the map's canonical ResourceNodeIds set;
- `NodeIdentityStatus = CanonicalDesignIdentityOnly` while the map is DesignOnly;
- `ItemId` and `RegionId` as design references;
- `ResourceId = nil` and `Quantity = nil` until the resource owner approves the node-to-resource-group mapping and yield.

MapLoader validates the exact ResourceNodeIds set. MapResourceDefinitionCompiler rejects unknown node IDs and rejects a physical node whose RegionId does not match its referenced ResourceId group's RegionId. ResourceService cannot initialize from identity-only markers; ResourceId, Quantity, required-tool and respawn rules remain owner-approval gates.


## Hazard region volume identity contract (2026-12-28)

The HazardZones folder must contain exactly one Folder per compiled manifest RegionId. Each child folder must have Name=RegionId and a RegionVolume BasePart with anchored, positive-size bounds. MapLoader validates the exact set before admitting a template. HazardId/HazardType definitions resolve through the compiled manifest's RegionId; the region volume is the spatial reference, not an implemented hazard effect.

HazardWarnings/HazardEffects instances, per-region wildfire FuelLoad/SpreadDelaySeconds/ConnectedRegions and approved effect-definition versions remain separate requirements. A valid region volume does not make the hazard lifecycle RuntimeReady.


## Threat ability identity contract (2026-12-28)

The server-only `ThreatAbilityDefinitions` folder must contain exactly one Configuration per compiled manifest ThreatAbilities entry. Each Configuration must have Name=AbilityId, with no missing, duplicate or unexpected IDs. MapLoader validates this exact set before admitting a template. This is identity parity only; the Configuration's AuthoringStatus remains prototype and does not define target-region eligibility, effect assets, telegraph data or numeric ability tuning.

Approved per-map profiles, AllowedRegionIds, resource/cooldown policies, telegraph effect definition IDs/versions and target/effect eligibility remain Agent 2/catalog-owner requirements.


## Objective interaction marker contract (2026-12-28)

For every compiled Objective interaction, the generated ObjectivePoints marker must expose MarkerId=TargetStableId, ObjectiveId equal to the compiled ObjectiveId, and RegionId equal to the compiled RegionId. The interaction resolver rejects missing/duplicate/ambiguous marker identities and verifies the active map clone contains the resolved target. The current source crosswalk confirms all 30 map interaction tuples match the generator's objective marker definitions.


## Streaming, collision and server-authority authoring contract (2026-12-28)

- Keep immutable templates and server-only definitions in ServerStorage. Clone only the selected active map into Workspace.
- Configure Workspace.StreamingEnabled in the MatchPlace through Studio; it is not scriptable. Inspect ModelStreamingBehavior and prefer Improved for eligible non-atomic model streaming. Do not mark an entire map Persistent.
- Decompose production map assets into spatially/logically coherent models. Use Atomic only for discrete assets whose client behavior requires complete initial replication; avoid large persistent containers.
- Client code must tolerate streamed-out Workspace descendants. Use stable IDs and server-owned snapshots rather than assuming a marker Instance remains present on every client.
- Treat CanCollide, CanTouch and CanQuery as independent controls. Disable CanTouch on static parts that do not need touch events. Keep CanQuery enabled only where server spatial queries require it.
- Do not use Touched or ProximityPrompt activation as proof of an eligible interaction. Resolve stable IDs on the server and validate map/version, role, phase, ancestry, range, cooldown and current state.
- Use OverlapParams with explicit Include/Exclude filters, CollisionGroup and bounded MaxParts for spatial checks. Do not use BruteForceAllSlow in live loops.
- Keep gameplay-critical environmental mutations server-authoritative. Reversible effects must be keyed by MatchId/MapId/MapVersion and restored during every cleanup path.

Studio-only settings and physical collision/streaming behavior require actual MatchPlace inspection. The current repository source does not prove these settings have been applied.


## Shelter zone physical identity contract (2026-12-28)

The ShelterZones folder must contain exactly one BasePart per compiled ShelterZones entry. Name and ZoneId must match; RegionId and CandidateAllowedBuildables must match the compiled record. An approved AllowedBuildables attribute may appear only when the manifest carries the corresponding approved list. Candidate lists are design candidates, not runtime permission.

MapManifestCompiler requires ShelterPlace.TargetStableId to be a registered ZoneId and BuildableId to belong to that zone's candidate list in Authoring. Production uses the approved AllowedBuildables list and requires PlacementValidationImplemented=true. MapLoader and MapInteractionManifestResolver independently validate the physical zone reference before use.
