# Disaster Controller — Strategic Command Deck Proposal

**Scope:** Forgotten Valley / Tempest and Cinderline Ridge / Wildfire.  
**Status:** Proposed V1 presentation default for Codex implementation; no RuntimeReady promotion.

## Core decision proposal

The Disaster Controller is a human strategic operator, not an embodied Monster. The player is not spawned into the Survivor traversal space and does not receive a physical ThreatSpawn. The map's `ControllerAnchor` is a server-authored strategic camera anchor, not a character spawn point.

The client receives a server-authorized presentation payload containing the map identity, controller anchor transform, current match phase, objective/region summaries and the map's server-authored ability definitions. The client never chooses arbitrary world coordinates or directly mutates hazard state.

## Screen layout

- **Top status bar:** map name, match phase, remaining time, current pressure state and connection status.
- **Objective rail:** required objective progress, optional objective progress and extraction-readiness state.
- **Region board:** authored region IDs, current hazard state, route condition and available ability targets. Regions are selected from server-provided IDs only.
- **Ability console:** one card per available Threat ability, with cost, cooldown, warning duration, active duration, legal phases and legal regions.
- **Event feed:** accepted/rejected command results, hazard warnings, objective state changes and cooldown completion.

## Camera and navigation

- Begin at the map's `ControllerAnchor` CFrame.
- Provide bounded pan and zoom within authored map bounds; do not permit arbitrary free-fly scouting outside the playable map.
- The camera is client presentation only. Server-owned map state, hazard state and ability validation remain authoritative.
- A reduced-motion setting must disable camera easing and optional shake.
- The controller avatar is not visible in the Survivor map and is not a target, collision object or objective dependency.

## Command flow

1. Select an authored region.
2. Select an ability whose server-provided `AllowedRegions` includes that region.
3. Confirm the command.
4. Send `AbilityId`, `RegionId` and a unique `RequestId` through the existing server request boundary.
5. Render only the server's accepted/rejected result and server-issued cooldown/telegraph state.

The server verifies match membership, Threat role, active phase, ability identity, region identity, cooldown, cost, command idempotency and map-specific counterplay. The client cannot send a position, radius or arbitrary target CFrame.

## Map-specific identity

- **Tempest / Forgotten Valley:** weather and water-system command language; wind direction, flood corridors, electrical warnings and evacuation-route pressure.
- **Wildfire / Cinderline Ridge:** fire and wind command language; ignition boundaries, smoke regions, water suppression, falling timber warnings and evacuation-route pressure.

Use the exact ability IDs and parameters from each map's manifest/ThreatAbilityDefinitions. Do not invent cooldowns, costs, durations or damage values in the client.

## Fairness and accessibility

- Every critical warning has visual direction, readable text and captions; sound is supplemental.
- Hazard warning and active states are distinct.
- The controller cannot disable Survivor movement, objective UI, interaction prompts or extraction UI.
- No ability may create a permanent route lock or an unavoidable global wipe.
- No paid item, shop purchase or cosmetic changes ability power, legal targets, command frequency or counterplay.
- Survivors receive readable telegraphs and a viable response route before an environmental effect becomes dangerous.

## Runtime readiness gate

A Disaster map is not RuntimeReady until:
- `ControllerAnchor` is authored and validated against the map's playable bounds.
- the controller presentation payload is issued only to the assigned Threat Controller;
- the strategic camera and command console are implemented;
- command requests are bound to server-owned ability and region definitions;
- camera reset, match teardown, disconnect and reconnect paths are handled;
- the 1v1 and full-roster experience is reviewed for fairness.

This proposal does not claim those systems are implemented. It gives Codex a coherent, bounded default to build rather than leaving the Disaster Controller without a player-facing experience.
