# Ruined Season — ThreatService Facade

**Status:** Draft implementation on `codex/rs-threat-service-facade`; not yet runtime-composed or Studio-verified.

## Ownership

- RoleService is authoritative for the single Threat Controller assignment.
- MapCatalog is authoritative for each map's threat pairing and controller mode.
- ThreatService selects the proper archetype controller and validates the service boundary.
- MonsterControllerService owns embodied-hunter ability handling for Warden, Bellman and Breaker.
- DisasterControllerService owns environmental ability handling for Tempest and Wildfire.
- MatchService remains the sole owner of match phase and winner.

## Five-map routing

| Map | Threat | Controller mode | Facade route |
|---|---|---|---|
| Hollow Forest | Warden | EmbodiedHunter | MonsterControllerService |
| Rookery Fairgrounds | Bellman | EmbodiedHunter | MonsterControllerService |
| Ashglass Foundry | Breaker | EmbodiedHunter | MonsterControllerService |
| Forgotten Valley | Tempest | EnvironmentController | DisasterControllerService |
| Cinderline Ridge | Wildfire | EnvironmentController | DisasterControllerService |

The facade reads this mapping from MapCatalog. It contains no separate hard-coded map whitelist or ability balance.

## Safety and readiness

- Initialization requires the exact MapCatalog MapVersion, `RuntimeReady=true`, a valid one-Threat/one-or-more-Survivor roster, and equality with the authoritative RoleService assignment snapshot.
- A DesignOnly map or TBD version is rejected before the archetype controller is initialized.
- Ability requests identify only an AbilityId, request ID and bounded region intent. Target selection and effect magnitude remain server-owned by the selected controller/effect catalog.
- Client TargetUserId, damage, duration, cooldown or world-state fields are not forwarded.
- Current match identity, map and phase are rechecked against MatchService before ability access.
- ThreatService does not change roles, health, participant state, objectives, match phase or winner.
- The controller adapters continue to own their own idempotency, cooldown, phase, map, role and world-effect validation.

## API

- `Start()` starts both underlying server request listeners once.
- `Initialize(matchContext, mapContext, roleAssignments)` selects exactly one controller based on MapCatalog.
- `GetArchetype(matchId)` returns the map-bound controller identity.
- `GetAbilitySnapshot(player)` returns a defensive copy of the selected controller's ability catalog.
- `RequestAbility(player, abilityId, requestId, clientAimData)` forwards only the validated `RegionId` and request ID.
- `ApplyMatchPhase(matchId, phase, phaseRevision)` acknowledges only a phase already committed by MatchService; it never mutates match state.
- `GetReadiness(matchId)` and `GetThreatSnapshot(matchId)` provide bounded, sanitized service state.
- `DestroyMatch(matchId)` and `Destroy()` preserve retryability when cleanup is not confirmed.

## Integration boundary

The module is not yet constructed by MatchPlaceBootstrap or MatchRuntimeService. The readiness gate requires source modules and map readiness separately; this facade only satisfies the ThreatService module-presence requirement when ported into the runtime project. The current bootstrap still fails closed on the missing dependencies and non-ready map bundles.

The test suite is registered in `test.project.json`; it has not been run in Roblox Studio. No target-place runtime, map asset, teleporter, DataStore, publish or deployment evidence is claimed.
