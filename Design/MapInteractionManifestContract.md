# Map Interaction Manifest and Active-World Resolver Contract

**Owner:** Agent 3 — map content and world systems  
**Consumers:** Agent 1 runtime composition/security, Agent 2 Threat/world effects, Agent 4 presentation  
**Status:** Source contract; production map content remains DesignOnly.

## 1. Identity and version fencing

Every resolver invocation receives the compiled manifest for the active match and a MapData table whose MapId and MapVersion must exactly equal the manifest identity. A map version is not inferred from a map name. Runtime composition must also compare the map version bundle against the match snapshot before initializing gameplay services.

The five canonical MapIds are:

- HollowForest
- ForgottenValley
- RookeryFairgrounds
- AshglassFoundry
- CinderlineRidge

All five current MapVersion values remain TBD, ManifestStatus=DesignOnly and RuntimeReady=false.

## 2. Active clone versus immutable template references

MapLoader validates the complete immutable ServerStorage template before cloning it. It then creates an active Workspace map clone and removes server-only definition folders. The MapData reference contract is:

| MapData field | Source | Runtime purpose |
|---|---|---|
| Model | Active Workspace clone | Active world ancestry and marker index |
| ObjectivePoints | Active Workspace clone | Objective interaction markers with MarkerId |
| ExtractionPoints | Active Workspace clone | Extraction target marker |
| HazardZones | Active Workspace clone | Active region volumes for hazard systems |
| ShelterZones | Active Workspace clone | Hidden, non-colliding, non-touching, queryable shelter anchors |
| ResourceSpawns | Immutable ServerStorage template | Server-only resource node identity/definition source |
| ProtectedVolumes | Immutable ServerStorage template | Server-only protected-volume definitions |
| SurvivorSpawns | Immutable ServerStorage template | Server-authoritative spawn candidates |
| ThreatSpawn / ControllerAnchor | Immutable ServerStorage template | Server-authoritative controller start |
| ThreatAbilityDefinitions | Immutable ServerStorage template | Server-only ability identity definitions |
| ObjectiveDefinitions | Immutable ServerStorage template | Server-only objective graph definitions |

**ShelterZones exception:** unlike ResourceSpawns and ProtectedVolumes, ShelterZones are retained in the active clone because TrustedInteractionAdapter requires a world target to be a descendant of the active map model. MapLoader hides each anchor and sets CanCollide=false, CanTouch=false and CanQuery=true. The immutable template remains the source used for compile-time validation.

## 3. Compiled shelter-zone schema

Each compiled `ShelterZones` entry has this shape:

```lua
{
    ZoneId = "HF_SHELTER_FOREST_EDGE",
    RegionId = "HF_FOREST_EDGE",
    CandidateAllowedBuildables = {
        "KIT_NOISE_DECOY",
        "KIT_NOISE_DAMPENER",
        "KIT_CONCEALED_SHELTER",
    },
    -- Production-only, absent until separately approved:
    -- AllowedBuildables = { ... },
    -- PlacementValidationImplemented = true,
    -- PlacementBounds = { CFrame = CFrame.new(...), Size = Vector3.new(...) },
    -- StructureLimit = positive integer,
    PrototypeOnly = true,
}
```

Rules:
- CandidateAllowedBuildables is non-empty, unique design metadata; it does not authorize placement.
- AllowedBuildables, when supplied, must be non-empty and a subset of the candidate list.
- A malformed approved list, placement flag, bounds object or structure limit fails compilation.
- Production requires a separately approved AllowedBuildables list, PlacementValidationImplemented=true, positive finite PlacementBounds CFrame/Size and positive integer StructureLimit.
- Current maps contain only CandidateAllowedBuildables. No footprint bounds, limits or placement validation are approved.
- When Production bounds are approved, the physical ShelterZones BasePart must have CFrame and Size exactly matching PlacementBounds.CFrame/Size, and its StructureLimit attribute must equal the compiled StructureLimit. MapLoader and MapInteractionManifestResolver both reject physical/manifest mismatch.
- When the shared `GameplayCatalog` module is present, the compiler cross-checks every candidate against `GameplayCatalog.GetBuildableIds(MapId)` and records `CandidateBuildableCatalogComplete`, `CandidateBuildableCatalogStatus`, `UnresolvedCandidateBuildables` and `GameplayCatalogStatus` in the compiled zone. If a map-only stacked branch does not yet include the GameplayCatalog module, it records `CatalogUnavailable`, marks candidates unresolved and blocks Production rather than hard-failing module load. Authoring compilation retains these diagnostics; Production requires the GameplayCatalog to be Approved/RuntimeReady/NumericTuningApproved and all candidate IDs to resolve for the map.

## 4. ShelterPlace interaction schema

A ShelterPlace interaction must bind its stable target to one canonical zone:

```lua
{
    InteractionId = "INT_HF_SHELTER_PLACE",
    TargetStableId = "HF_SHELTER_FOREST_EDGE",
    IntentType = "ShelterPlace",
    BuildableId = "KIT_NOISE_DECOY",
    RegionId = "HF_FOREST_EDGE",
    Placement = {
        ZoneId = "HF_SHELTER_FOREST_EDGE",
    },
    AllowedRoles = { "Survivor" },
    AllowedPhases = { "Active" },
    MaxDistance = positive number,
    CooldownSeconds = non-negative number,
}
```

The compiler and resolver both require:
- TargetStableId resolves to a canonical ShelterZones.ZoneId.
- Interaction RegionId equals the zone RegionId.
- Placement.ZoneId equals TargetStableId.
- BuildableId is in CandidateAllowedBuildables during Authoring, or Approved AllowedBuildables during Production.
- The resolved Instance is the matching shelter anchor in the active Workspace clone.

No ShelterPlace interaction is currently authored in the five canonical map catalogs. Do not synthesize one or choose a buildable until the GameplayCatalog and shelter owners approve the candidate-to-buildable mapping. Current cross-catalog audit: HollowForest has unresolved `KIT_NOISE_DECOY` (GameplayCatalog contains `ITEM_NOISE_DECOY`, so this is an owner naming decision); ForgottenValley candidates exist and are map-allowed but remain Draft; RookeryFairgrounds candidates `KIT_CROWD_BARRIER`, `KIT_EMERGENCY_LIGHT`, `KIT_REINFORCED_SHELTER` are unregistered or map-disallowed; AshglassFoundry candidates `KIT_COOLANT_LINE`, `KIT_WORKLIGHT`, `KIT_REINFORCED_SHELTER` are unregistered or map-disallowed; CinderlineRidge candidates `KIT_SMOKE_FILTER`, `KIT_WATER_HOSE`, `KIT_REINFORCED_SHELTER`, `KIT_EMERGENCY_BEACON` are unregistered or map-disallowed.

## 5. Other interaction target rules

- Objective: TargetStableId resolves by exact MarkerId on a BasePart under active ObjectivePoints; ObjectiveId and RegionId attributes must match the compiled interaction.
- Resource: ResourceNodeId must equal TargetStableId and resolve by NodeInstanceId in the server-only ResourceSpawns folder; physical RegionId must match the resource definition.
- Craft/CraftBegin: RecipeId and StationContext are required; the stable target resolves to a marker in the active map. No canonical CraftingStations folder or station/recipe compatibility is currently authored.
- CraftCommit, ShelterCommit and ShelterRepair: target resolution remains stable-ID based; the operation IDs, reservation IDs and structure IDs are separately validated by the server interaction adapter/service. Dynamic request data must never replace the map's canonical target identity.
- All interactions require role/phase allowlists, positive MaxDistance and non-negative CooldownSeconds for Production.

## 6. Security handoff to Agent 1

The compiled definition's `Placement.ZoneId` is server-authored and zone-pinned. TrustedInteractionAdapter must not trust a client-supplied `requestEnvelope.Placement.ZoneId`. For ShelterPlace requests, reject a client ZoneId that differs from the compiled definition and pass the server-pinned ZoneId into ShelterService; client transform fields still require server-side geometric validation. The ValidateShelterPlacement binding must verify the active MapId/MapVersion, approved footprint bounds, buildable allowlist, protected/no-build volumes, collision overlap, player eligibility and structure limit.

MapLoader's active ShelterZones reference fixes the ancestry mismatch; it does not create approved placement bounds or make a map production-ready.

## 7. Verification state

Source tests cover canonical shelter marker indexing, missing/duplicate zone references, region mismatch, candidate buildable rejection, placement-zone mismatch, active clone ancestry and marker query/collision/touch settings.

Studio generation, ServerStorage installation, navigation-mesh execution, collision/streaming inspection, 1v1 traversal and full-roster playtests remain pending. All five maps remain DesignOnly, MapVersion=TBD and RuntimeReady=false.
