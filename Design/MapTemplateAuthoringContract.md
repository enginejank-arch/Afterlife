# Five-Map Runtime Template Authoring Contract

**Status:** Implementation contract for the current MatchPlace loader; authored geometry and values remain outstanding.  
**Scope:** The five approved V1 map/threat pairings only. This document does not mark any map RuntimeReady.

## Canonical map/controller matrix

| MapId | ThreatId | Pillar | ControllerMode | Physical ThreatSpawn |
|---|---|---|---|---|
| HollowForest | Warden | Monster | EmbodiedMonster | Required BasePart |
| ForgottenValley | Tempest | Disaster | EnvironmentController | Must be absent |
| RookeryFairgrounds | Bellman | Monster | EmbodiedMonster | Required BasePart |
| AshglassFoundry | Breaker | Monster | EmbodiedMonster | Required BasePart |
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
| SurvivorSpawns | Folder of BaseParts | At least one; enough distinct spawn parts for the admitted Survivor roster |
| ThreatSpawn | BasePart | Required only for EmbodiedMonster; forbidden for EnvironmentController |
| ControllerAnchor | BasePart | Required only for EnvironmentController; forbidden for EmbodiedMonster |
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
- Every objective definition must resolve to exactly one server-owned ObjectivePoint. Every extraction interaction must resolve to a server-owned ExtractionPoint.
- Every HazardZone referenced by a threat ability must exist in the same map version. No ability may target arbitrary client-selected geometry.
- Disaster map manifests must use EnvironmentController mode, provide ControllerAnchor, and omit ThreatSpawn. Monster map manifests must use EmbodiedMonster mode, provide ThreatSpawn, and omit ControllerAnchor.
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
