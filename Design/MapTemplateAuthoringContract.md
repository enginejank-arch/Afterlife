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
| ResourceSpawns | Folder | Authored resource nodes and stable IDs; empty placeholders are not valid production content |
| ShelterZones | Folder | Authored shelter regions; no assumed protection values |
| HazardZones | Folder | At least one authored region; IDs and geometry must match effect definitions |
| ThreatAbilityDefinitions | Folder | Map-allowlisted ability definitions; every ability must resolve to an implemented effect |

The current loader removes server-only folders/markers from the Workspace clone while retaining their ServerStorage references in the server map context. Do not move private definitions into replicated map geometry.

## Authoring rules

- Use stable, unique, versioned IDs for landmarks, routes, objective points, extraction points, resource nodes, shelters, hazard regions and connected wildfire regions.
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

**Marker candidates:** `HF_SURVIVOR_SPAWN_EDGE_A`, `HF_SURVIVOR_SPAWN_EDGE_B`, `HF_WARDEN_START_DEN`, `HF_EXTRACTION_MARKER_01`.

### ForgottenValley — Tempest

**Regions:** `FV_RESIDENTIAL_DISTRICT`, `FV_CIVIC_EMERGENCY_DISTRICT`, `FV_UTILITY_DISTRICT`, `FV_FLOOD_CORRIDOR`, `FV_MOUNTAIN_EVAC_ROUTE`, `FV_HIGH_GROUND_SHELTER_ZONES`, `FV_UNDERGROUND_SHELTER`.

**Required objective order/branches:** `FV_RESTORE_POWER` → `FV_RESTORE_COMMS`; independent branch `FV_CLEAR_EVAC_ROUTE`; both feed `FV_STAGE_EVACUATION` → `FV_FINAL_EVAC`.

**Optional objectives:** `FV_RESCUE_SURVIVORS`, `FV_RESTORE_BEACONS`.

**Ability IDs:** `FV_PRESSURE_FRONT`, `FV_FLASH_FLOOD`, `FV_GRID_BLACKOUT`, `FV_STRUCTURAL_SHOCK`.

**Marker candidates:** `FV_SURVIVOR_SPAWN_TOWN_A`, `FV_SURVIVOR_SPAWN_TOWN_B`, `FV_CONTROLLER_ANCHOR`, `FV_EXTRACTION_MARKER_01`.

### RookeryFairgrounds — Bellman

**Regions:** `RF_MAIN_GATE`, `RF_MIDWAY`, `RF_MIRROR_PAVILION`, `RF_CAROUSEL_GRANDSTAND`, `RF_SERVICE_YARD`, `RF_MAINTENANCE_TUNNEL`, `RF_FIRST_AID_PAVILION`, `RF_PERIMETER_GATE`.

**Required objective order:** `RF_FIND_MAINTENANCE_ACCESS` → `RF_RESTORE_FAIR_POWER` → `RF_RELEASE_PERIMETER_GATE` → `RF_ACTIVATE_RESCUE_SIGNAL` → `RF_EXTRACTION_READY`.

**Optional objectives:** `RF_RECOVER_INCIDENT_LEDGER`, `RF_RESTORE_PUBLIC_LIGHTS`.

**Ability IDs:** `RF_TOLLING_BELL`, `RF_MIRROR_LURE`, `RF_RIDE_REVERSAL`, `RF_SHOWTIME`.

**Marker candidates:** `RF_SURVIVOR_SPAWN_GATE_A`, `RF_SURVIVOR_SPAWN_GATE_B`, `RF_BELLMAN_START_SERVICE`, `RF_EXTRACTION_MARKER_01`.

### AshglassFoundry — Breaker

**Regions:** `AF_RECEIVING_YARD`, `AF_FURNACE_HALL`, `AF_CASTING_FLOOR`, `AF_PUMP_COOLING_PLANT`, `AF_MAINTENANCE_TUNNEL`, `AF_CONTROL_LOFT`, `AF_SHIPPING_BAY`, `AF_BREAK_ROOM_SHELTER`.

**Required objective order/branches:** `AF_LOCATE_CONTROL_STATION` feeds both `AF_STABILIZE_FURNACE` and `AF_CLEAR_SHIPPING_ROUTE`; both feed `AF_RELEASE_SHIPPING_GATE` → `AF_EXTRACTION_READY`.

**Optional objectives:** `AF_RESTORE_SAFETY_LIGHTS`, `AF_RECOVER_SHIFT_RECORDS`.

**Ability IDs:** `AF_GROUNDING_BLOW`, `AF_RIPPER_CHARGE`, `AF_FORGE_LOCK`, `AF_TEMPERED_HIDE`.

**Marker candidates:** `AF_SURVIVOR_SPAWN_RECEIVING_A`, `AF_SURVIVOR_SPAWN_RECEIVING_B`, `AF_BREAKER_START_FURNACE`, `AF_EXTRACTION_MARKER_01`.

### CinderlineRidge — Wildfire

**Regions:** `CR_RANGER_STATION`, `CR_WATER_TANK_CREEK`, `CR_NORTH_FIREBREAK`, `CR_QUARRY`, `CR_RIDGE_ROAD`, `CR_LOOKOUT`, `CR_CAMPGROUND_SHELTER`, `CR_EVAC_STAGING`.

**Required objective order/branches:** `CR_RESTORE_WATER_PUMP` feeds both `CR_ESTABLISH_FIREBREAK` and `CR_CLEAR_RIDGE_ROUTE`; both feed `CR_SIGNAL_EVACUATION` → `CR_EXTRACTION_READY`.

**Optional objectives:** `CR_RESCUE_CAMPERS`, `CR_ACTIVATE_LOOKOUT_BEACON`.

**Ability IDs:** `CR_WIND_SHIFT`, `CR_SPOT_FIRE`, `CR_SMOKE_SURGE`, `CR_FALLING_TIMBER`.

**Marker candidates:** `CR_SURVIVOR_SPAWN_RANGER_A`, `CR_SURVIVOR_SPAWN_RANGER_B`, `CR_CONTROLLER_ANCHOR`, `CR_EXTRACTION_MARKER_01`.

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


## MapManifestCompiler contract
- `MapManifestCompiler.Compile(mapId, {Purpose="Authoring"})` compiles the current design-only manifest into a deeply frozen, deterministic prototype data structure. It never grants RuntimeReady.
- Authoring compilation validates exact MapCatalog identity, dense/unique region and record arrays, objective IDs/dependencies, acyclic objective graph, exactly one terminal FinalEscape, solo-completable objectives, region references for hazards/resources/shelters, and controller marker mode.
- Optional objectives are represented as optional regardless of the legacy helper's ObjectiveType default. A required objective may not depend on an optional objective.
- `Purpose="Production"` fails closed unless ManifestStatus is Approved, RuntimeReady is true, NumericTuningApproved is true, MapVersion matches the canonical catalog, and the complete MapCatalog version bundle is ready.
- The current five manifests are DesignOnly and RuntimeReady=false; they compile only for authoring and are explicitly PrototypeOnly.
- The compiler is not yet wired into the active PR #24 MapLoader/MatchPlace composition stack. Production MapLoader integration remains a required integration step; no map is launch-ready because the compiler module exists.
