# Ruined Season MatchPlace map assets

This directory is the Rojo source for `ServerStorage.RuinedSeasonMaps` in `match.project.json`.

Production maps are deliberately not included in this increment. The five catalog entries remain non-runtime-ready. A map is not launchable until its canonical manifest is approved, every version pin is populated, the model passes the runtime validator, and the release matrix records its Studio/playtest evidence.

## Required model contract

Each model must use the exact `TemplateName` from `MapCatalog.lua` and carry:

- `MapId`: exact catalog ID.
- `MapVersion`: exact approved manifest version.
- `ProductionArtApproved`: true only after art, collision, navigation, lighting, readability, performance and rights sign-off.
- `GreyboxOnly`: false for production models. Studio greyboxes must be marked true and are rejected by production MapLoader.

The MapLoader validator is authoritative. Do not make a map runtime-ready by changing only the catalog flag.

## Authored map content

Each map must provide the marker folders and named anchors required by its approved manifest and MapLoader validation: survivor and threat spawn markers, objective stations, extraction markers, hazard zones, protected volumes, resource nodes, shelter regions, and the relevant embodied-threat or environmental-controller anchors.

Marker IDs must be stable, unique within the map, and match the approved objective/resource/hazard graph. Do not copy a marker layout from a different map and change only the model name.

## Approval sequence

1. Complete the map's canonical design and technical manifest.
2. Lock all nine map content/version pins plus the server match configuration version.
3. Author the model and verify collision, spawn clearance, line of sight, objective reachability, extraction pathing and hazard boundaries in Roblox Studio.
4. Run the map validator and multiplayer playtests.
5. Record art, gameplay, performance, accessibility and rights approvals.
6. Only then set the map runtime-ready and production-art-approved.
