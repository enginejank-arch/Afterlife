# Five-Map Runtime Content Crosswalk — Agent 3

**Date:** 2026-12-28  
**Status:** Integration audit; owner confirmation required before map template bindings are authored.  
**Scope:** Map-authored resource nodes, resource service IDs, shelter zones, buildable catalog, and shared runtime adapter boundaries.  
**Rule:** This document does not change ResourceService, ShelterService, GameplayCatalog, CraftingService, or other shared runtime systems.

## 1. Confirmed stable identities

All five YAML manifests and the runtime MapManifestCatalog now agree on:
- MapId, Pillar, SurvivalPillar, ThreatArchetypeId and ControllerMode.
- Ordered region IDs.
- Required and optional objective IDs.
- Threat ability IDs.
- Eleven canonical Survivor spawn IDs per map.

These are the current map identity baseline. Map geometry and physical marker bindings remain unverified.

## 2. Resource identity mismatch

The PR #21 YAML manifests define individual physical resource nodes with `nodeId`, `itemId`, `regionId`, `yield` and `respawn`. The active runtime projection instead defines grouped `Resources` entries with `ResourceId`, `RegionId` and `ItemIds`.

The PR #59 `MapResourceDefinitionCompiler` expects:
- a manifest resource registry keyed by `ResourceId`, with `RegionId` and allowed `ItemIds`;
- each authored BasePart under `ResourceSpawns` to carry `NodeInstanceId`, `ResourceId`, `ItemId` and positive `Quantity`;
- optional `DefinitionVersion`, `Enabled`, `RequiredTool` and supported respawn attributes;
- a server-resolved Part instance belonging to the map's `ResourceSpawns` folder.

The ResourceService consumes `NodeInstanceId`, `ResourceId`, `RegionId`, `ItemId`, `Quantity` and the authored Part instance. It does not consume YAML `nodeId` or `yield` directly.

### Per-map identifier inventory

| Map | YAML physical node IDs | Runtime ResourceId groups |
|---|---|---|
| HollowForest | HF_NODE_WOOD_01, HF_NODE_SCRAP_01, HF_NODE_METAL_01, HF_NODE_CLOTH_01, HF_NODE_MEDICAL_01, HF_NODE_ELECTRICAL_01, HF_NODE_RESEARCH_01 | HF_WOOD_CACHE, HF_DECOY_MATERIAL_CACHE, HF_FACILITY_COMPONENT_CACHE, HF_ELECTRICAL_CACHE |
| ForgottenValley | FV_NODE_WOOD_01, FV_NODE_SCRAP_01, FV_NODE_METAL_01, FV_NODE_CLOTH_01, FV_NODE_FOOD_01, FV_NODE_MEDICAL_01, FV_NODE_ELECTRICAL_01, FV_NODE_FUEL_01 | FV_RESIDENTIAL_SUPPLIES, FV_CIVIC_MEDICAL_CACHE, FV_UTILITY_CACHE, FV_FLOOD_CORRIDOR_SALVAGE |
| RookeryFairgrounds | RF_NODE_WOOD_01, RF_NODE_SCRAP_01, RF_NODE_METAL_01, RF_NODE_CLOTH_01, RF_NODE_MEDICAL_01, RF_NODE_ELECTRICAL_01, RF_NODE_LEDGER_01 | RF_MIDWAY_SALVAGE, RF_MEDICAL_CACHE, RF_SERVICE_ELECTRICAL_CACHE |
| AshglassFoundry | AF_NODE_WOOD_01, AF_NODE_SCRAP_01, AF_NODE_METAL_01, AF_NODE_CLOTH_01, AF_NODE_MEDICAL_01, AF_NODE_ELECTRICAL_01, AF_NODE_FUEL_01 | AF_RECEIVING_SALVAGE, AF_FURNACE_COMPONENT_CACHE, AF_PUMP_REPAIR_CACHE |
| CinderlineRidge | CR_NODE_WOOD_01, CR_NODE_SCRAP_01, CR_NODE_METAL_01, CR_NODE_CLOTH_01, CR_NODE_FOOD_01, CR_NODE_MEDICAL_01, CR_NODE_FUEL_01, CR_NODE_ELECTRICAL_01 | CR_RANGER_SUPPLY_CACHE, CR_WATER_PUMP_COMPONENTS, CR_QUARRY_SALVAGE |

**Required owner decision:** Confirm whether YAML `nodeId` remains the stable per-instance `NodeInstanceId`, and define the authoritative mapping from each physical node to one runtime `ResourceId`. Do not collapse or rename these IDs without agreement. The map builder must not invent quantity/yield or respawn policy.

## 3. Item catalog gap

The five manifests use item IDs that are mostly recognized by PR #59's candidate GameplayCatalog (including the documented canonical material/supply IDs). Rookery Fairgrounds also references `ITEM_INCIDENT_LEDGER`, which is not present in that GameplayCatalog candidate set or its aliases.

**Required owner decision:** confirm whether `ITEM_INCIDENT_LEDGER` is an inventory item, a non-inventory narrative collectible, or should use another already-approved identity. Agent 3 will not invent a new item definition or alias.

## 4. Shelter-zone identity mismatch

The YAML manifests define the following zones, while the current runtime MapManifestCatalog projection defines different zone IDs:

| Map | YAML shelter zone IDs | Runtime shelter zone IDs |
|---|---|---|
| HollowForest | HF_SHELTER_FOREST_EDGE, HF_SHELTER_CLEARING | HF_SHELTER_CLEARING_A, HF_SHELTER_CLEARING_B |
| ForgottenValley | FV_SHELTER_RESIDENTIAL, FV_SHELTER_HIGH_GROUND, FV_SHELTER_UNDERGROUND | FV_HIGH_GROUND_SHELTER_A, FV_HIGH_GROUND_SHELTER_B |
| RookeryFairgrounds | RF_SHELTER_MAIN, RF_SHELTER_SERVICE | RF_FIRST_AID_SHELTER |
| AshglassFoundry | AF_SHELTER_BREAKROOM, AF_SHELTER_CONTROL | AF_BREAK_ROOM_SHELTER |
| CinderlineRidge | CR_SHELTER_CAMPGROUND, CR_SHELTER_RANGER | CR_CAMPGROUND_SHELTER |

The YAML additionally includes footprint bounds, allowed buildables and structure limits, currently unresolved. ShelterService accepts a server-owned ShelterZones folder and injected placement-validation adapter; it does not define map-specific geometry or decide these IDs itself.

**Required owner decision:** approve the canonical zone IDs and the exact marker attributes/geometry-adapter contract. Map-authored shelter zones must have explicit RegionId, validated bounds, allowed buildables and placement exclusions; no buildable may block required objective or extraction routes.

## 5. Buildable catalog coverage

The current PR #59 GameplayCatalog candidate set includes Hollow Forest and Forgotten Valley buildables, but the map specifications also propose map-specific Rookery Fairgrounds, Ashglass Foundry and Cinderline Ridge buildables. Those candidates are not yet represented in the inspected GameplayCatalog candidate set.

**Required owner decision:** the catalog owner must decide which proposed buildables are in V1, their canonical BuildableId/KitItemId/RecipeId relationship, allowed maps, and numeric tuning approval. Agent 3 will not create duplicate shop or inventory catalog entries.

## 6. Runtime template bindings

The current MapLoader expects:
- `ServerStorage/AfterlifeMaps/<MapId>`;
- exactly eleven unique Survivor BaseParts in `SurvivorSpawns`;
- `ThreatSpawn` for EmbodiedHunter maps, or `ControllerAnchor` with no ThreatSpawn for EnvironmentController maps;
- `ObjectiveDefinitions`, `ObjectivePoints`, `ExtractionPoints`, `ResourceSpawns`, `ShelterZones`, `HazardZones`, and `ThreatAbilityDefinitions`.

The runtime compiler and services must continue to fail closed when a required definition, numeric value, approved catalog or version bundle is missing. The current content authoring work does not mark any map ready.

## 7. Coordination references

- PR #59 — objective interaction and resource definition compiler; resource owner must confirm node/resource ID projection and Rookery ledger identity.
- PR #60 — crafting and shelter service stack; shelter/buildable catalog owner must confirm zone/buildable integration and keep recipe/version requirements explicit.
- PR #63 — Agent 3 map content branch; no shared service implementation is replaced.

## 8. Blockers before physical production bindings

1. Resource owner confirms `NodeInstanceId` ↔ `ResourceId` mapping and the resource part attribute contract.
2. Catalog owner resolves `ITEM_INCIDENT_LEDGER` and map-specific buildable coverage.
3. Shelter owner confirms canonical zone IDs and the placement-validation adapter contract.
4. Required item quantities/yields, respawn policy, recipe/buildable values, footprint bounds and structure limits receive explicit approval.
5. The map builder can then author real server-owned marker instances with exact stable IDs and run the appropriate compiler/Studio tests.


## 9. Objective interaction marker contract

The PR #59 `ObjectiveInteractionAdapter` scans the server-authored `ObjectivePoints` folder. A bindable marker needs a stable `MarkerId` (or marker name), `ObjectiveId`, a ProximityPrompt, `AllowedRoles`, `AllowedPhases`, `ProgressAmount`, `MaxInteractionDistance` and `InteractionCooldownSeconds`. The adapter derives progress and validates the marker server-side; client prompt activation is not authority.

The PR #21 YAML uses `interactionId` and `objectivePoints[].pointId` for the same marker identity. Agent 3's greybox generator now carries the point identity into `MarkerId` and `InteractionId`, and adds the corresponding `ObjectiveId`, `RegionId`, `ActionType`, allowed roles/phases and a disabled prototype ProximityPrompt.

Numeric progress/range/cooldown attributes are intentionally absent and prompts remain disabled because the YAML values are still `TBD_SERVER_CATALOG`, `TBD_SERVER_RANGE` and `TBD_SERVER_COOLDOWN`. These markers are not runtime-bindable interactions. The PR #59 owner must confirm that `pointId` → `MarkerId` is the intended identity mapping and approve the numeric catalog values.

### Corrected YAML objective-point bindings

The source PR #21 manifests contained objective-point copy/paste errors:
- Rookery Fairgrounds: five of six point records incorrectly referenced `RF_FIND_MAINTENANCE_ACCESS` / `RF_MAINTENANCE_TUNNEL`.
- Ashglass Foundry: five of six point records incorrectly referenced `AF_LOCATE_CONTROL_STATION` / `AF_CONTROL_LOFT`.
- Cinderline Ridge: five of six point records incorrectly referenced `CR_RESTORE_WATER_PUMP` / `CR_WATER_TANK_CREEK`.

Agent 3 corrected each point's ObjectiveId and RegionId to match its corresponding interaction record and the map's objective-region assignment. A static source cross-check now confirms six interactions, six objective points and six generated marker definitions per map, with matching IDs, objectives, regions, actions, roles and phases. The Studio validator checks exact point IDs, valid objective/region references, disabled prompts and absence of unapproved numeric attributes.

These YAML corrections were posted for review on PR #21 comment 8144083105; the marker mapping was posted to PR #59 comment 8144083725. Neither comment is an owner approval.


## 2026-12-28 — ProtectedVolumes and compiled interaction projection

### ProtectedVolumes
The five canonical map manifests and MapManifestCatalog carry two exact protected-volume identities per map:
- HF: HF_SPAWN_PROTECTION_VOLUME; HF_FIRST_OBJECTIVE_PROTECTION_VOLUME
- FV: FV_SPAWN_PROTECTION_VOLUME; FV_FIRST_OBJECTIVE_PROTECTION_VOLUME
- RF: RF_SPAWN_PROTECTION_VOLUME; RF_FIRST_OBJECTIVE_PROTECTION_VOLUME
- AF: AF_SPAWN_PROTECTION_VOLUME; AF_FIRST_OBJECTIVE_PROTECTION_VOLUME
- CR: CR_SPAWN_PROTECTION_VOLUME; CR_FIRST_OBJECTIVE_PROTECTION_VOLUME

The greybox generator authors these as prototype-only BaseParts in a ProtectedVolumes folder with VolumeId and RegionId. MapLoader validates exact IDs and retains the source folder server-side. The geometry remains prototype-only and GameplayProtectionImplemented=false.

### Objective interaction projection
MapManifestCatalog now carries six objective interactions per map (30 total). Each record includes InteractionId, TargetStableId, IntentType=Objective, ObjectiveId, RegionId, ActionType, AllowedRoles and AllowedPhases. The compiler emits a frozen dictionary keyed by InteractionId and validates:
- stable interaction/target identity;
- unique interaction and target IDs;
- objective and region references;
- allowed role/phase sets;
- complete interaction coverage for every non-FinalEscape objective;
- no generic interaction for FinalEscape, which remains EscapeCoordinator-owned.

ActionType is retained as authored presentation/semantic metadata; the trusted runtime intent is Objective. FinalEscape remains a dedicated extraction marker path.

### Tuning and remaining owner gates
RequiredProgress, ProgressAmount, MaxDistance and CooldownSeconds are intentionally absent from the current source catalog. Authoring compilation preserves missing values; production compilation rejects them. This corrects the former greybox RequiredProgress=1 placeholder. Resource, Crafting and Shelter interaction targets still require owner-approved definitions and physical references; they are not inferred from the objective interaction list.

Draft implementation handoff: PR #70 (stable resolver) and PR #72 (compiler/catalog integration) in enginejank-arch/Afterlife. Both remain unmerged drafts.
