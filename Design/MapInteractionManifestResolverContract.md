# Map Interaction Manifest Resolver Contract

**Owner:** Agent 3 — Map Content and World Systems  
**Consumer:** Agent 1 — GameplayRuntimeFactory / TrustedInteractionAdapter  
**Status:** Implemented source resolver; runtime manifest projection and Studio verification remain outstanding.

## Contract

```lua
MapInteractionManifestResolver.Resolve(mapData, compiledManifest)
    -> resolvedManifest, nil
    -> nil, stableReasonCode
```

The resolver requires exact `MapId` and `MapVersion` equality between the loaded map context and compiled manifest. It returns:

- `MapId` and `MapVersion` copied from the validated map context;
- `Interactions` keyed by canonical `InteractionId`;
- `InteractionCount`, which must be positive.

Each interaction definition uses the existing `TrustedInteractionAdapter` schema:

- `TargetStableId`, `IntentType`;
- `Instance` for world-bound non-resource targets;
- `ObjectiveId` and `ProgressAmount` for Objective;
- `ResourceNodeId` for Resource;
- `RecipeId` and `StationContext` for Craft/CraftBegin;
- `BuildableId` for ShelterPlace;
- `AllowedRoles` and `AllowedPhases` as allowlist arrays or boolean sets;
- `MaxDistance`, `CooldownSeconds`, optional `Generation`, `Placement`.

## Stable instance resolution

- World-bound targets are indexed from `mapData.Model:GetDescendants()` using the authored `MarkerId` attribute only.
- Instance names are never used as a fallback identity.
- Duplicate `MarkerId` values reject the entire manifest.
- Objective targets must resolve to a BasePart descendant of the active map clone.
- Resource targets use `ResourceNodeId == TargetStableId` and must resolve to exactly one server-only `NodeInstanceId` under `mapData.ResourceSpawns`. `TrustedInteractionAdapter` subsequently resolves the live resource instance through `ResourceService:GetNodeInstance`.
- The resolver rejects map/version mismatches, missing markers, duplicate targets, invalid allowlists, unsupported intent types, and incomplete type-specific fields.

## No invented tuning

The resolver validates supplied numeric values but does not supply defaults. Missing progress, range, cooldown, recipe, buildable, station or resource identities remain blockers. The source resolver is not evidence that the map manifest contains approved interaction tuning.

## Integration

Agent 1 may provide `ResolveInteractionManifest = MapInteractionManifestResolver.Resolve` through `GameplayRuntimeFactory.BindingsProvider`. The compiled manifest must include the approved `Interactions` dictionary and MapLoader must pass the matching active map context. No production readiness is implied by the resolver existing or its unit tests passing.

## Verification boundary

The registered deterministic test source covers stable-ID resolution, version mismatch, missing and duplicate markers, duplicate target IDs, allowlist validation and server-only resource-node identity. The Roblox/Luau test runner has not been executed in this environment. Physical templates, Studio playtests and production manifest approval remain separate gates.
