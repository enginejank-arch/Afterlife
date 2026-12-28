# Five-Map Production Content — Agent 3 Validation Report

**Date:** 2026-12-28  
**Owner:** Agent 3 — Five-Map Production Content  
**Branch:** `agent3/five-map-production-content`  
**Integration base:** PR #53 head `4859bfeec80ea7dc915451d33913e00634fceddc`  
**Status:** Initial source-contract reconciliation committed; physical production authoring and Studio validation outstanding.

## 1. Scope and inherited work

All five V1 maps remain mandatory:
- Hollow Forest — Warden / Monster / EmbodiedHunter.
- Forgotten Valley — Tempest / Disaster / EnvironmentController.
- Rookery Fairgrounds — Bellman / Monster / EmbodiedHunter.
- Ashglass Foundry — Breaker / Monster / EmbodiedHunter.
- Cinderline Ridge — Wildfire / Disaster / EnvironmentController.

Inherited PRs #16, #21, #33 and #34 are a separate authoring/compiler chain. PRs #35 and #53 are the active MatchPlace runtime integration chain. Agent 3 uses #53 as the runtime integration base and carries forward the non-runtime authoring artifacts; shared runtime services and readiness gates are not replaced.

## 2. Changes committed

- `145518797f7b71a46c73dbb78abbbf4e869c3ae5`: `MapManifestCatalog.lua` now exposes the eleven canonical Survivor spawn IDs for every map.
- `9d18156480419657855e4a623bc1962ff8089826`: MapLoader default template folder is `AfterlifeMaps`, matching the authoring contract.
- `51d764c0fbd070800eedf8bc64a0d25d90b6ce47`: template-contract test now uses the default `AfterlifeMaps` path rather than injecting a path override.
- `39d3b0e53a4ef82e406ddf196996e6085351fbec`: identity test asserts all eleven canonical spawn names and order for all five maps.
- `d5ab44d18e00b1e4902d092ae9c784bc29c1836a`: Studio greybox validator now rejects noncanonical or missing Survivor spawn IDs.
- The five design-only YAML manifests, authoring contract, greybox checklist, and existing Studio greybox/visual-pass/validator scripts were carried forward from PR #21's authoring branch. The five manifests each define eleven canonical spawn IDs.

## 3. Discrepancies

### Survivor spawn identity

**Before:** Runtime MapManifestCatalog contained only two provisional spawn candidates per map. MapLoader required exactly eleven unique Survivor spawn BaseParts. The later authoring manifests and generator defined eleven canonical IDs.

**Now:** Runtime catalog, manifests, generator, automated identity assertions, and Studio validator use the canonical `<MAP_PREFIX>_SURVIVOR_SPAWN_01` through `_11` identifiers.

### Template folder

**Before:** MapLoader defaulted to `RuinedSeasonMaps`, while the authoring contract specified `ServerStorage/AfterlifeMaps`.

**Now:** MapLoader defaults to `AfterlifeMaps`; the contract test exercises this default. Production Studio templates must be authored under `ServerStorage/AfterlifeMaps`.

## 4. Verification classification

| Evidence type | Current state |
|---|---|
| Source edits committed | Yes |
| Five canonical YAML manifests present on Agent 3 branch | Yes |
| Runtime catalog has eleven canonical IDs per map | Authored; source inspected |
| Identity test updated | Yes; not executed |
| MapLoader folder default changed | Yes; test updated, not executed |
| Studio validator checks canonical spawn names | Authored; not executed |
| Static source checks | Manual source inspection only |
| Roblox Studio generator execution | Not verified |
| Physical production environments in ServerStorage | None verified |
| Studio traversal/collision/streaming tests | Not run |
| Solo 1v1 completion | Not tested |
| Eleven-Survivor spawn and full-roster match | Not tested |
| Human multiplayer playtest | None |
| Any map RuntimeReady | No; all remain fail-closed |

## 5. Asset inventory

The Afterlife source repository contains no committed Roblox model packages, meshes, textures, image/audio binaries, or imported map assets. The Obsidian generated-asset-pack records inspected for landmark models, Hollow Forest underground structure, Forgotten Valley emergency infrastructure, floodwater transitions, and hazard/threat effects are written specifications only. Their status statements explicitly say that no binary models, textures, Roblox instances, imports, tests, or published assets were created.

The current Studio scripts produce provisional geometry in `Workspace.AfterlifeGreyboxMaps`. They are greybox and visual-dressing tools, not production templates. The source contract explicitly prohibits copying them into `ServerStorage/AfterlifeMaps` or promoting them to runtime readiness before design, traversal, tuning, asset and version approvals.

## 6. Remaining production blockers

1. Complete Studio execution of the inherited greybox generator and validator; record build commit and evidence.
2. Review and correct physical scale, collision, traversal, route connectivity, landmarks, vertical accessibility, spawn safety and map boundaries.
3. Author production-quality environment models and approved asset imports for all five maps; the available generated packs are specifications, not model files.
4. Bind actual objective world instances, extraction markers, resource nodes, shelter zones, hazard zones and Threat/Controller anchors to canonical manifest IDs.
5. Resolve all required TBD values and version bundles with the respective objective, resource/item/recipe, shelter, Threat, disaster, combat and runtime owners.
6. Verify deterministic solo completion, required-resource fallback paths, counterplay, route preservation, opening protection, accessibility and mobile/streaming performance.
7. Run Studio server tests and authorized 1v1/full-roster multiplayer tests; attach evidence per map.
8. Keep `RuntimeReady=false` for all maps and preserve the five-map MatchPlace readiness gate until every required gate passes.

## 7. Launch gate

No map is deferred. A map is not complete because a manifest compiles, a generator exists, a greybox validates semantically, or a folder exists. Production readiness requires reviewed physical content, authoritative bindings, executed tests, and recorded Studio/multiplayer evidence for each of the five maps.


## 8. Additional shared-content crosswalk blockers

A second audit compared the five PR #21 YAML manifests with the active runtime catalog and PR #59/60 service contracts.

- YAML resource entries use per-instance `nodeId` plus `itemId`, `regionId`, `yield` and `respawn`. The runtime projection uses grouped `ResourceId` entries and allowed `ItemIds`. PR #59's `MapResourceDefinitionCompiler` expects each physical `ResourceSpawns` BasePart to carry `NodeInstanceId`, `ResourceId`, `ItemId` and positive `Quantity`. The mapping from YAML nodeId to NodeInstanceId and from physical node to ResourceId needs owner approval.
- YAML shelter-zone IDs differ from the current runtime catalog's ZoneId values for all five maps. Footprint bounds, allowed buildables and structure limits are also unresolved. ShelterService delegates placement geometry to an injected adapter; Agent 3 will not invent or replace that contract.
- The Rookery manifest references `ITEM_INCIDENT_LEDGER`, which is absent from the inspected PR #59 GameplayCatalog candidate IDs/aliases. Its inventory-vs-narrative collectible semantics require catalog-owner decision.
- The current GameplayCatalog candidate set covers some Hollow Forest and Forgotten Valley buildables but does not contain the map-specific buildable candidates proposed for Rookery Fairgrounds, Ashglass Foundry and Cinderline Ridge.

A dedicated crosswalk is recorded in `Design/FiveMapRuntimeContentCrosswalk.md`. Findings were posted for owner review in PR #59 (comment 8143903209) and PR #60 (comment 8143904784). No ResourceService, ShelterService, GameplayCatalog, CraftingService or shared catalog implementation was changed by Agent 3.


## 9. Runtime spawn identity enforcement

The runtime loader previously enforced eleven distinct BaseParts but did not compare their names to the compiled manifest's canonical spawn candidates. That gap is now closed in Agent 3's draft:
- `94c4461b1a30df8c9e7e6eb761f8eb2e7a03a079` — MapLoader rejects missing, extra, duplicate or noncanonical Survivor spawn names against `SurvivorSpawnCandidates`.
- `89a7e3e729bd7771e9e9a93234af8d5fa4a46afe` — positive template tests now use the canonical spawn names and add rejection coverage for eleven unique but noncanonical names.
- `625f739d20021abf199d8a0974843f75e901e34a` — test suite output count corrected to 10.

The compiled manifest already exposes `SurvivorSpawnCandidates`; this change uses that existing contract and does not change the compiler. Tests remain authored, not executed. The #35 MapLoader owner was notified in PR #35 comment 8143930355 for review of the narrow validation extension.


## 10. Canonical resource and shelter prototype markers

The inherited greybox generator previously emitted generic `ResourceNodeCandidate_N` and `ShelterCandidate_N` placeholders. These did not preserve the per-node and per-zone IDs in the YAML manifests. Agent 3 has replaced those generic placeholders with one named prototype marker for every YAML resource node and shelter zone on all five maps.

- `35b2443b8851569d0aace02e926996694dac4ba6` — generator emits canonical resource-node and shelter-zone marker IDs with their authored ItemId/RegionId and proposed buildable list.
- `1f228d60271fb58f17138c9ba10441d96c609ac2` — Studio validator checks exact resource and shelter marker sets, known region references, prototype-only flags, and absence of unapproved runtime resource attributes.
- `0ecbdda1f5776959434f63b75f849b6965a2da65` — malformed markers fail validation without nil-index errors.
- `f76704f4ceb12219f0872abfc4d47a1e97f71773` and `224c925edd788212676754a142f42a564f2afb36` — corrected per-map expected identity arrays in the validator.
- `9b9ccfc02020d9bcd4ce28e62f1bc57a34ca5c18`, `c02b15ff4bd77efb64009694684746d9b02f6eb4` and `06ad2688ea60e5d5745cff411abda633daf07e54` — updated Studio README, authoring contract and greybox checklist.

A static source cross-check now confirms that for each of the five maps the YAML resource node IDs exactly match the generator and validator sets (7/8 nodes per map), and YAML shelter zone IDs exactly match the generator and validator sets (2/3 zones per map). This is source consistency only; the Studio generator and validator have not been run.

All generated resource/shelter markers remain prototype-only. Resource markers intentionally omit `NodeInstanceId`, `ResourceId` and `Quantity` pending the PR #59 owner-approved mapping and numeric values. Shelter markers are location identifiers only; footprint bounds, structure limits and placement validation remain unresolved. This tranche does not create production resource nodes or approved shelter placement volumes.


## 11. Objective interaction points and YAML correction

The YAML audit found copy/paste binding errors in the PR #21 manifests: five of six Rookery points, five of six Ashglass points, and five of six Cinderline points incorrectly referenced the first objective and region. These point records are now corrected to match their corresponding interactionId, ObjectiveId and approved map objective-region assignment:
- `1b68a6b4f42bf8ed2e69e61f587e62a5a4810c19` — Rookery Fairgrounds point bindings.
- `bcc1f746f4e03aa1dda296224d05b9bb1d63a148` — Ashglass Foundry point bindings.
- `ea6edf4096a730399ca51295319a8e6d41f32c64` — Cinderline Ridge point bindings.

The Studio generator now creates six canonical ObjectivePoints markers per map, using the manifest pointId/interactionId as MarkerId and InteractionId, with the correct ObjectiveId, RegionId, ActionType, AllowedRoles and AllowedPhases. Each marker includes a disabled ProximityPrompt. It intentionally omits numeric `ProgressAmount`, `MaxInteractionDistance` and `InteractionCooldownSeconds` until the PR #59 owner approves server-catalog values:
- `cd1b7a921367cd53ad79b2775ea69886363c537c` — objective interaction point authoring.
- `59221dd87a6228d95cf2a9978d91e570b8ddb8ed` — Studio validator exact interaction point checks.
- `5921f667e9a8efdc5838974c3c818508c0ac184a` — objective interaction crosswalk.
- `864bf88bace903929ed47ad57907d01c27ad14db`, `e46c6915d661d50e25259d65c68a3061153ea62a` and `032e5ff3882f3d0fb2a690fe3b21557d6a4aea7b` — Studio README, authoring contract and review checklist.

A static source cross-check passed for all five maps: each has six YAML interactions, six objective-point records and six generator interaction markers; point IDs, objective IDs, regions, action types, roles and phases match. This is source consistency only. Studio execution is still unverified. The PR #21 authoring owner was notified in comment 8144083105; the PR #59 interaction adapter owner was asked to confirm pointId → MarkerId in comment 8144083725. Neither comment constitutes approval.


## 12. Map-specific 3D asset pack coverage

The Obsidian Generated Asset Packs index explicitly states that its 56 pack documents are written briefs/generation prompts and that a pack title is not proof of a generated, licensed, imported or runtime-integrated asset.

Inspected map-specific 3D briefs include:
- Hollow Forest: understory/forest floor (Batch 014), underground facility structure/utilities (015), extraction-preparation equipment (017), research evidence artifacts (018).
- Forgotten Valley: emergency infrastructure/evacuation route (013), mountain evacuation vista/terrain (016), flooded residential shells/salvage (019), floodwater/shoreline transitions (020), civic/commercial frontage (021).
- Shared cross-map kits: environment landmarks (005), shelter/objective props (006), resource/crafting/survivor equipment (007), hazard/threat effects (008), environmental storytelling/route framing (009), door/gate/hatch components (012 and 022), materials/damage/decal and audio/lighting/weather systems.

No dedicated map-specific 3D environment pack documents were found for Rookery Fairgrounds, Ashglass Foundry or Cinderline Ridge in the current asset-pack index. Their current environment support is the design map specification plus generic shared kits and the provisional Studio greybox. Those three maps therefore need approved environment asset briefs and actual model deliverables.

No binary meshes, textures, Roblox model files, images or audio assets were found in either repository. The SVG animation prototypes are not environment geometry. No generated asset is currently available to import into Studio.


### Asset-brief follow-up

After the initial inventory, three missing map-specific written briefs were added to the Obsidian ownership-log branch and indexed in draft vault PR #130:
- Rookery Fairgrounds 3D Environment Model Batch 027.
- Ashglass Foundry 3D Environment Model Batch 028.
- Cinderline Ridge 3D Environment Model Batch 029.

These are design briefs only; they do not change the binary-asset inventory. No meshes, textures, Roblox models or imported assets have been generated. The vault PR remains draft/unmerged.

**Execution limitation:** no Roblox Studio execution connector is available in this session. The generator and validator can be authored and committed here, but Studio import, execution, physical traversal review and multiplayer evidence require an authorized Studio environment. 3D generation integrations were surfaced for connection, but no 3D generation job has been run.


## 13. Extraction-region and threat-start identity audit

A map-specific placement audit found that the inherited greybox generator had placed every extraction marker in the last listed region, which did not preserve the YAML extraction-region binding on Forgotten Valley, Rookery Fairgrounds and Cinderline Ridge. The generator now reads an explicit per-map `extractionRegion` matching the YAML extraction block and also binds the extraction marker to the map's required final objective. The Studio validator now checks the exact extraction marker ID, required objective and extraction region, as well as the canonical Warden/Bellman/Breaker start ID or Tempest/Wildfire controller-anchor ID and the threat/survival-pillar identity.

- `77880fe32623db45c9b483c04ac6c6dbfc7bb7ce` — initial final-objective extraction-region placement correction.
- `c0b7d4ae6e3206a64f3b59115251ad82f0768668` — explicit YAML extraction-region bindings for all five maps.
- `8d6dc649a00fa884e2e26a559fcd839f23e6eea3` — threat start/controller anchor and extraction identity validation.
- `9fc374bd0b3f7b31974c35f539cd45358c80508e` — validator extraction-region parity with YAML.

The final authored mapping is:
- Hollow Forest: `HF_EXTRACTION_CORRIDOR` → `HF_FINAL_ESCAPE`.
- Forgotten Valley: `FV_MOUNTAIN_EVAC_ROUTE` → `FV_FINAL_EVAC`.
- Rookery Fairgrounds: `RF_MIDWAY` → `RF_EXTRACTION_READY`.
- Ashglass Foundry: `AF_BREAK_ROOM_SHELTER` → `AF_EXTRACTION_READY`.
- Cinderline Ridge: `CR_LOOKOUT` → `CR_EXTRACTION_READY`.

A static source cross-check confirms all five YAML extraction-region/required-objective pairs match the generator and validator. This is not Studio execution evidence; the validator has not been run.


### Follow-up fail-closed reporting

- `3953ed8a0edb63cf2c5a45ac2e9533f6da51f8b8` — Studio validator now prints explicit blockers for production asset import, runtime marker bindings, Threat/EnvironmentController execution, solo completion, eleven-Survivor/full-roster validation, and Studio/human multiplayer evidence.
- `65c65b5ba64aa4e5a62ca9d6c7aa95cf14e93f8c` — Studio README documents the extraction/controller identity gate and the non-clearable production blockers.

The validator's successful semantic check still does not certify or set RuntimeReady. It intentionally leaves all production gates open.


## 14. Consolidated static source cross-check (2026-12-28)

A fresh read of the current branch rechecked the YAML manifests, runtime catalog, MapLoader, Studio generator and Studio validator. All checks below are source inspection only; none is an executed Luau, Studio or multiplayer test.

| Map | Canonical Survivor spawns | Resource node IDs | Shelter zone IDs | Objective interaction points | Region graph |
|---|---:|---:|---:|---:|---|
| Hollow Forest | 11/11 aligned | 7/7 aligned | 2/2 aligned | 6/6 aligned | 7 regions, 8 links, connected |
| Forgotten Valley | 11/11 aligned | 8/8 aligned | 3/3 aligned | 6/6 aligned | 7 regions, 8 links, connected |
| Rookery Fairgrounds | 11/11 aligned | 7/7 aligned | 2/2 aligned | 6/6 aligned | 8 regions, 10 links, connected |
| Ashglass Foundry | 11/11 aligned | 7/7 aligned | 2/2 aligned | 6/6 aligned | 8 regions, 10 links, connected |
| Cinderline Ridge | 11/11 aligned | 8/8 aligned | 2/2 aligned | 6/6 aligned | 8 regions, 10 links, connected |

Additional static checks passed:
- YAML, runtime catalog and generator use the same eleven canonical Survivor spawn IDs on every map; the validator constructs the exact expected names from each map prefix and a required count of eleven.
- All resource and shelter ID sets match exactly between YAML, generator and validator.
- Each map's six interaction IDs match between YAML, generator and validator; objective, region, action, role and phase mappings were cross-checked in the earlier section.
- All five extraction region / required final-objective pairs match YAML, generator and validator.
- MapLoader defaults to `AfterlifeMaps` and enforces the compiled manifest's canonical spawn candidate names; the template test includes rejection of eleven unique noncanonical names.
- Threat start/controller anchor and survival-pillar identity checks are present.

No claim is made that routes are physically traversable, hazard volumes are tuned, spawn positions are safe, objectives are playable, or solo/full-roster matches complete. Roblox Studio execution and human playtests remain outstanding.


## 15. Semantic marker placement and spatial integrity pass

The prior generator put every interaction marker at the center of its assigned region. In regions with multiple objectives, prompts could occupy identical coordinates; the extraction point could share the same location. Fixed resource offsets could also crowd the eleven-Survivor opening spawn ring.

The generator now allocates all eleven Survivor spawns and each map's ThreatSpawn/ControllerAnchor through a deterministic 56-cell, 8×7 region-floor grid. Objective interactions are sorted by stable ID and allocated next, followed by extraction, resources and shelters. A candidate must have a clear 8×6×8-stud query volume against collidable part bounding boxes and remain at least 10 studs from every already reserved marker. Generation fails closed when no free slot exists.

The Studio validator independently checks:
- marker center is inside its assigned RegionVolume;
- the 8×6×8-stud marker volume does not intersect collidable part bounding boxes;
- every semantic marker remains at least 10 studs from other semantic markers in its region;
- each marker has the expected prototype placement-status attribute.

**Verification classification:** source edits and static source checks only. The generator and validator were not executed in Roblox Studio. These checks do not replace avatar collision review, route traversal, LOS, prompt reach, objective playability, solo 1v1 completion, eleven-Survivor match execution or human playtesting. Every map remains prototype-only and `RuntimeReady=false`.


## 16. Spatial-query scope and accuracy clarification

Roblox Creator Hub documents `WorldRoot:GetPartBoundsInBox` as testing part bounding boxes, not exact occupied geometry; it identifies `GetPartsInPart` as the exact-volume alternative. The generator and validator therefore classify placements as `BoundsCheckedPrototype`, not collision-certified or production-safe.

The `OverlapParams` query includes only descendants of the current map model and excludes that map's walkable region floor and shared greybox ground. It sets `RespectCanCollide=true`, so non-collidable semantic and volume markers do not block placement. This prevents unrelated Workspace content or another map from contaminating the candidate query while preserving collidable landmarks, route pieces and walls in the screen.

This is a conservative placement filter: the bounding box of a non-box part can overlap the query even where its exact occupied geometry does not. It also does not certify character capsule clearance, traversal, prompt access or production mesh collision. Studio review remains required.


## 17. Opening-objective spawn orientation

The five map prototypes now explicitly orient every Survivor spawn marker toward the region containing the first required objective:
- Hollow Forest → `HF_DISCOVER_ACCESS` / `HF_FOREST_EDGE`;
- Forgotten Valley → `FV_RESTORE_POWER` / `FV_UTILITY_DISTRICT`;
- Rookery Fairgrounds → `RF_FIND_MAINTENANCE_ACCESS` / `RF_MAINTENANCE_TUNNEL`;
- Ashglass Foundry → `AF_LOCATE_CONTROL_STATION` / `AF_CONTROL_LOFT`;
- Cinderline Ridge → `CR_RESTORE_WATER_PUMP` / `CR_WATER_TANK_CREEK`.

The builder stores `FacingObjectiveId`, `FacingRegionId` and `SpawnFacingStatus=PrototypeFacing`, with each marker rotated using `CFrame.lookAt`. The Studio validator independently checks canonical target identity and requires a horizontal LookVector dot product of at least 0.98 toward the target region center.

This verifies deterministic authoring intent, not whether the objective is visible, whether the position has safe ground/sightlines, or whether Warden/Bellman/Breaker can immediately attack the arrival pocket. Those remain human Studio review gates.


## 18. Opening-region candidate capacity correction

A capacity review found that the 72-point perimeter ring can hold at most 16 markers under the 10-stud center-spacing rule when unobstructed. That is already the full authored marker count in two opening regions before any landmark or route bounds reject candidates:
- Forgotten Valley / `FV_RESIDENTIAL_DISTRICT`: 11 Survivor spawns + 1 rescue interaction + 3 resource candidates + 1 shelter marker = 16.
- Cinderline Ridge / `CR_RANGER_STATION`: 11 Survivor spawns + 4 resource candidates + 1 shelter marker = 16.

The cached search now uses an 8×7 grid of 56 centers spanning each 78×68-stud region floor: X offsets `-35..35` at 10-stud steps and Z offsets `-30..30` at 10-stud steps. Each 8×6×8-stud query volume remains within the floor footprint. Grid centers are at least 10 studs apart, preserving minimum center spacing while increasing theoretical capacity from 16 to 56 before geometry rejection.

**Static geometry arithmetic:** 56 grid candidates; minimum center separation 10 studs; maximum query bounds are 39 studs from the region center on X and 34 on Z, matching the 78×68-stud floor half-extents. This is not a Studio query result. Bounds filtering may still reject too many locations; generation remains fail-closed.


## 19. Capacity failure diagnostics and opening-target contract

The marker allocator failure message now includes the number of geometry-bounds-clear candidate cells and the number of semantic markers already reserved in the target region. A Studio log therefore distinguishes a region with zero usable candidates from one whose remaining slots were exhausted by its required spawn/objective/resource/shelter set.

The validator also checks that each map opening objective ID equals the first entry in the expected objective graph and that its opening target region is one of the map canonical regions. This protects the spawn-facing rule from drift between the builder per-map manifest mapping and the validator expected map contract.

No candidate-count result is asserted for actual map geometry until the generator is run inside Roblox Studio.


## 20. MapLoader spawn-orientation integration seam

The runtime placement path was traced in `MapLoader:SpawnPlayers`: it sorts the canonical Survivor spawn parts and pivots each character using the selected spawn part's `CFrame` plus a local vertical offset. That preserves the builder-authored objective-facing yaw.

The placement transform is now factored into `MapLoader.ComputeCharacterSpawnPivot(spawnPart)`, which is used by the actual `SpawnPlayers` path. The existing deterministic MapLoader readiness self-test now includes a third test using a rotated Roblox Part to verify the resulting character pivot retains the spawn marker's forward and up axes while applying the local three-stud offset.

This is a transform-level regression test. It does not exercise a live Player, character lifecycle, loaded production map, Threat arrival, solo round or multiplayer match. It has not been executed in Studio in this session.


## ProtectedVolumes integration follow-up — 2026-12-28

Agent 1 PR #69 requires a server-only `ProtectedVolumes` folder with exact canonical `VolumeId` identities. The Agent 3 greybox generator previously created two prototype opening-protection regions under `OpeningProtectionZones` without stable IDs; these did not satisfy the runtime template contract.

### Source changes
- Renamed the prototype folder to `ProtectedVolumes`.
- Bound the existing computed Survivor-opening and first-objective volumes to the exact canonical IDs already present in MapManifestCatalog for each map.
- Added the `VolumeId` attribute to each prototype BasePart.
- Preserved `PrototypeOnly=true` and `GameplayProtectionImplemented=false`; these volumes are not active gameplay protection and do not authorize production readiness.
- Updated the Studio semantic validator to require exact IDs, unique instances, valid map regions and prototype-only safeguards.
- Updated MapLoader to reject missing, duplicate or unexpected volume IDs, retain the source folder in server map context, and remove it from the active Workspace clone.
- Extended MapLoader's template-contract suite with missing-folder, missing-ID, duplicate-ID and unexpected-ID rejection cases.

### Verification boundary
The source and test registration are committed. The generator, validator and Luau tests have not been executed in Roblox Studio. Existing greybox bounds are provisional and must not be treated as approved production protection geometry. All five maps remain `RuntimeReady=false`.


## 2026-12-28 follow-up — ProtectedVolumes, exact spawns and objective interactions

Agent 3 source updates now cover three runtime-contract gaps:
1. ProtectedVolumes: the greybox generator authors the exact two canonical volume IDs per map, the Studio validator checks them, and MapLoader rejects missing/duplicate/unexpected IDs while keeping the folder server-only.
2. Survivor spawn identity: MapLoader now requires the exact ordered set of eleven canonical Survivor spawn names from the compiled manifest, not merely eleven distinct BaseParts.
3. Interaction manifest projection: MapManifestCatalog defines six objective interaction records per map; MapManifestCompiler emits a keyed Interactions dictionary and validates all non-FinalEscape objective coverage. The explicit resolver is in draft PR #70 and compiler/catalog integration in draft PR #72.

The former RequiredProgress=1 greybox placeholder was removed. Objective progress and interaction progress/range/cooldown remain unset until owner approval. Production compilation fails closed when required tuning is absent.

Static source comparison: five map entries, five 11-spawn arrays, five ProtectedVolumes arrays, 30 objective interactions, exact MapLoader spawn checks, ProtectedVolumes checks and registered compiler/catalog/loader/resolver tests.

Evidence remains source-only. No Luau test suite, Studio generator, Studio validator, map playtest, physical collision/traversal review, asset import, streaming profile or multiplayer run has been executed. All maps remain DesignOnly and RuntimeReady=false.
