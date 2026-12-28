# AFTERLIFE — Manual Roblox Studio Import Guide

**Purpose:** GitHub is the implementation source of truth. Codex is responsible for deploying and configuring the completed source in Roblox Studio through the Roblox Studio MCP/integration. The owner will not manually copy code or perform deployment. Rojo is not a required workflow unless Codex determines it is necessary and the owner approves the dependency.

## Current truth

The owner opened RUINED SEASON (PlaceId 129601452026814) in Roblox Studio on 2026-12-27 and reported that the game service hierarchy was empty. Screenshots showed a default Baseplate and SpawnLocation, with standard Roblox services present. This is evidence about that open place only; it does not establish the contents of the other seven places.

The GitHub repository contains a partial server foundation and design/prototype material. It is not yet a complete game. A source file being present in GitHub does not mean it has been copied into Studio, executed, or verified.

## Import policy

1. Do not copy files marked prototype, research, draft, or blocked into production services.
2. Do not invent production PlaceId, product ID, pass ID, asset ID, sound ID, or animation ID values.
3. Do not copy the Lobby bootstrap and MatchPlace bootstrap into the same place. They are separate runtime entry points.
4. Do not assume the five owner-named map places are the final map-loading topology until the owner confirms whether they are standalone destinations or asset/development places.
5. Keep server authority in server scripts/modules. Client UI sends intent only; it never decides rewards, roles, inventory, combat, objectives or match outcomes.
6. Copy only a release-tagged import manifest after required gates are green. The manifest in this directory is currently a structural reference, not release authorization.

## Current source-to-Studio structure

### Waiting Room / Lobby runtime

When the lobby destination and place ID are approved, the intended structure is:

```text
ServerScriptService
└── Afterlife
    ├── WaitingRoomBootstrap.server.lua
    └── Services
        ├── LobbyPolicy.lua
        ├── LobbyService.lua
        ├── MapVoteService.lua
        ├── MatchBackend.lua
        ├── MatchCoordinator.lua
        ├── MultiplayerConfig.lua
        ├── MonetizationCatalog.lua
        ├── MonetizationService.lua
        ├── PlayerDataService.lua
        ├── PlayerProfileSessionService.lua
        └── WaitingRoomServer.lua
```

This reflects default.project.json and the current bootstrap's script.Parent.Services dependency. Confirm the final service inventory against the current bootstrap before copying; this list is not a claim that the lobby is release-ready.

### Match runtime

When the MatchPlace destination and place ID are approved, the intended structure is:

```text
ServerScriptService
├── MatchPlaceBootstrap.server.lua
└── AfterlifeServices
    ├── MatchArrivalService.lua
    ├── MatchBackend.lua
    ├── MultiplayerConfig.lua
    ├── MonetizationCatalog.lua
    ├── MonetizationService.lua
    ├── PlayerDataService.lua
    └── PlayerProfileSessionService.lua
```

This reflects match.project.json and the current MatchPlace bootstrap's ServerScriptService.AfterlifeServices dependency. It is only the currently wired bootstrap dependency set. MatchRuntimeService and the complete gameplay graph are not yet composed by the bootstrap.

## Blockers before any production import

- Decide and verify the actual lobby and MatchPlace topology against the eight owner-reported place IDs.
- Replace zero PlaceId sentinels only after the owner confirms the exact destinations.
- Complete MatchPlace composition: MatchRuntimeService, map loader, role assignment, objective/gameplay services, match outcome, rewards, return routing and shutdown ownership.
- Resolve the persistence source-of-truth mismatch, profile lease fencing and ordered writes.
- Implement missing inventory/resource/crafting/shelter/combat/threat/hazard/individual-escape/results services against canonical contracts.
- Complete client/shared source and screen/remote protocol; prototype UI is not a production client.
- Author and validate the five production maps, manifests and required world instances.
- Approve policy and economy values; do not silently select provisional defaults.
- Add static validation and automated tests where the environment permits, then run Roblox Studio and published-experience verification. GitHub commits alone are not runtime evidence.

## Codex-owned Studio deployment procedure

1. Codex establishes a working Roblox Studio MCP/integration session and confirms it can inspect and modify the intended place.
2. Codex verifies the exact place ID and current Studio hierarchy before changing anything.
3. Codex deploys the release-tagged source according to the approved import manifest, preserving file names, class types, hierarchy and require paths.
4. Codex verifies all required modules and bootstraps, then runs Studio tests and inspects Output.
5. Codex records place ID, commit SHA, manifest version, changes made, test evidence and unresolved failures.
6. Codex verifies the deployed result against GitHub source and reports any drift.
7. Codex does not publish until the corresponding release gate explicitly permits it.

If the Roblox Studio MCP/integration is unavailable, Codex must report the deployment blocker and continue repository-side work. It must not claim that Studio was modified or ask the owner to manually copy code as a substitute.

## Status vocabulary

- **Designed:** described in a spec; not implemented.
- **Prototype:** experimental source; not approved for production import.
- **Implemented in GitHub:** source is committed; not proof of Studio integration.
- **Imported to Studio:** manually copied into a named place; not proof of runtime correctness.
- **Runtime verified:** executed in the stated environment with recorded evidence.
- **Playtested:** observed in an authorized human playtest with documented results.

Never collapse these states into a generic "done".
