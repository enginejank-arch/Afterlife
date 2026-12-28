# Five-map greybox review checklist

**Status:** Prototype review gate. All five generated maps remain non-runtime-ready.

## Shared gates

- [ ] Validate generated boundary walls against the actual approved playable boundary, streaming behavior and performance on the minimum supported device.
- [ ] Confirm all mandatory spaces connect as a loop or have an approved alternate route.
- [ ] Walk every required objective path with one Survivor; no simultaneous interaction or second-player gate.
- [ ] Review the generated opening-pocket and first-objective protection volumes; confirm the final authored volumes protect the Survivor's first orientation and first interaction from prohibited early effects. The generated volumes do not enforce gameplay protection.
- [ ] Verify spawn candidates have safe ground, readable orientation and no immediate line-of-sight attack lane.
- [ ] Check all doors, bridges, ladders, stairs, ramps and gaps physically; do not infer traversability from blockout silhouettes.
- [ ] Confirm every region volume matches its actual gameplay footprint and does not overlap unrelated regions.
- [ ] Validate shelters and extraction volumes against approved mechanics.
- [ ] Review sightlines, cover, accessibility, low-graphics readability and mobile-scale landmarks.
- [ ] Replace provisional geometry with reviewed geometry and record a revision before tuning.
- [ ] Assign stable resource, shelter, objective interaction, hazard and ability definition IDs.
- [ ] Author all required numeric tuning from approved decisions/playtests, not from the generator.
- [ ] Validate objective DAG and deterministic fallback inputs for every required resource.
- [ ] Complete solo 1v1 traversal and counterplay playtests.
- [ ] Approve content/version bundle and only then set RuntimeReady=true.

## Hollow Forest / Warden

- [ ] Forest edge clearly orients to first access clue.
- [ ] Woodland and facility form a loop; no forced dead end.
- [ ] Facility interior and exterior transitions are legible.
- [ ] Underground research remains optional.
- [ ] Extraction corridor has a second approach/emergency bypass.
- [ ] Warden den has no direct opening spawn line or immediate pounce lane.

## Forgotten Valley / Tempest

- [ ] Residential opening has visible landmark and first objective route.
- [ ] Power/comms and evacuation-route branches can be completed sequentially.
- [ ] Flood pressure cannot remove all valid routes.
- [ ] High-ground shelter remains reachable; underground refuge is never the only safe option.
- [ ] Controller anchor is command-only; no monster avatar/spawn dependency.
- [ ] First hazard cannot damage the arrival pocket or opening interaction.

## Rookery Fairgrounds / Bellman

- [ ] Main Gate, Midway and attractions establish a readable loop.
- [ ] Service Yard reachable via Midway or signed maintenance bypass.
- [ ] Mirror Pavilion is never the sole mandatory route.
- [ ] Perimeter Gate remains reachable if optional attraction content is disabled.
- [ ] Bellman start is outside immediate spawn attack lanes.
- [ ] False cues cannot imitate objective completion or system UI.

## Ashglass Foundry / Breaker

- [ ] Required spaces reachable without precision jumps or character-specific movement.
- [ ] Furnace, casting floor and machinery establish readable attack lanes and cover.
- [ ] Pump/cooling plant and maintenance tunnel create viable alternate route.
- [ ] Heavy machinery cannot seal every mandatory path.
- [ ] Breaker start has no straight-line opening charge.
- [ ] Ambient machinery is distinct from player-controlled disaster hazards.

## Cinderline Ridge / Wildfire

- [ ] Water source and pump remain reachable throughout the encounter.
- [ ] Main ridge road and quarry/creek bypass are both viable after route clearance.
- [ ] Fire perimeter cannot close both evacuation routes simultaneously.
- [ ] Smoke preserves essential navigation information.
- [ ] Controller anchor is command-only.
- [ ] First spot fire cannot pre-ignite the only water source or first interaction corridor.


## Resource and shelter identity checks

- [ ] Every YAML resource node ID has one matching prototype marker in `ResourceSpawns`.
- [ ] Every YAML shelter zone ID has one matching prototype marker in `ShelterZones`.
- [ ] Marker region bindings refer to real map regions.
- [ ] Prototype resource markers do not claim approved ResourceId, NodeInstanceId, Quantity or respawn behavior.
- [ ] Prototype shelter markers do not claim approved footprint bounds, structure limits or placement validation.
- [ ] Runtime service-owner crosswalk approvals are recorded before production promotion.


## Objective interaction binding checks

- [ ] Each manifest interactionId has exactly one ObjectivePoints marker with the same pointId/MarkerId.
- [ ] Marker ObjectiveId and RegionId match the manifest point record and approved objective graph.
- [ ] AllowedRoles, AllowedPhases and ActionType match the manifest.
- [ ] A ProximityPrompt exists but remains disabled in prototype builds.
- [ ] ProgressAmount, MaxInteractionDistance and InteractionCooldownSeconds remain absent until approved server catalog values exist.
- [ ] FinalEscape is represented only by its extraction marker and remains owned by EscapeCoordinator.


## Spawn orientation and arrival readability

- [ ] Confirm all eleven Survivor spawn markers face the first required objective's assigned region and that its landmark/signage is visible at avatar eye height.
- [ ] Validate that the facing direction does not expose the entire opening ring to a straight-line Threat charge, pounce or disaster telegraph.
- [ ] Confirm the opening objective is visually understandable from every spawn position, including low graphics and mobile camera height.
- [ ] Review spawn-ring crowding, camera obstruction and safe-ground collision in a full 11-Survivor Studio session.


## Marker-grid capacity diagnostics

- [ ] Confirm the Studio log reports enough bounds-clear candidate cells for every required marker in each region.
- [ ] Record ClearCandidates and Reserved values for any NoBoundsClearSemanticMarkerSlot failure; do not reduce the 10-stud separation to make generation pass.
- [ ] Verify opening-objective identity/region errors are resolved against the canonical objective graph, not by changing the validator expectation.


## Current canonical runtime identity checks — 2026-12-28

- [ ] Confirm the YAML, MapManifestCatalog and generator are in exact parity for ResourceNodeIds, ShelterZones, CandidateAllowedBuildables, Regions, ProtectedVolumes, ThreatAbilities, Threat/controller anchors, extraction markers and all 30 objective interaction tuples.
- [ ] Confirm each ShelterZones BasePart has Name=ZoneId, matching RegionId and exact CandidateAllowedBuildables; ensure AllowedBuildables is absent until approved.
- [ ] Confirm each map has exactly 2/3/2/2/2 shelter zone markers by map order and each zone's RegionId exists in the canonical Regions set.
- [ ] Confirm MapLoader rejects missing, duplicate, unexpected or mismatched shelter zones and candidate lists.
- [ ] Confirm each ThreatAbilityDefinitions Configuration has Name=AbilityId and the exact compiled ThreatAbilities set.
- [ ] Confirm each HazardZones child folder has matching RegionId and one anchored, positive-size RegionVolume; no missing/duplicate/unexpected region.
- [ ] Confirm each ResourceSpawns BasePart has Name=ManifestNodeId=NodeInstanceId, exact ResourceNodeIds membership and NodeIdentityStatus=CanonicalDesignIdentityOnly until approval.
- [ ] Confirm each ProtectedVolumes marker has the exact canonical VolumeId set and gameplay protection remains disabled until implemented.
- [ ] Confirm each ObjectivePoints marker has MarkerId=TargetStableId and matching ObjectiveId/RegionId.
- [ ] Treat CandidateAllowedBuildables, resource node IDs and Threat ability IDs as identity/candidate metadata only; none implies approved runtime gameplay behavior.
- [ ] Do not mark RuntimeReady until the actual Studio-generated templates, streaming settings, collision, traversal, effect lifecycle, TestEZ and playtest evidence have been reviewed.
