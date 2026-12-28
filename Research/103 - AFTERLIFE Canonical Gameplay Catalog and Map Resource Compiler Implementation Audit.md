# 103 - AFTERLIFE Canonical Gameplay Catalog and Map Resource Compiler Implementation Audit

**Date:** 2026-12-27  
**Branch:** `codex/implementation-objective-interaction-matchplace-v1`  
**Review scope:** Canonical item identity reconciliation, map resource authoring compilation, exact ResourceService contract alignment and release-gate cross-reference.  
**Verification scope:** GitHub source inspection and structural checks only. No Luau parser/type analyzer, TestEZ execution, Studio simulation, multiplayer server, live DataStore, published place or deployment was available.

## 1. Why this increment was required

The newer `Design/Maps/SharedCatalog.manifest.yaml` uses canonical item identifiers such as `MAT_WOOD`, `SUPPLY_MEDICAL`, `MAT_ELECTRICAL`, `TOOL_REPAIR_KIT`, `KIT_FLOOD_BARRIER` and `KIT_CONCEALED_SHELTER`. The code projection in `MapManifestCatalog.lua` and earlier Research/63 use legacy names such as `ITEM_WOOD`, `ITEM_MEDICAL_SUPPLY`, `ITEM_ELECTRICAL_COMPONENT` and `ITEM_REPAIR_KIT`.

InventoryService rejects any transaction line not found in its configured ItemDefinitions. ResourceService directly passes manifest-derived item IDs into InventoryService. Wiring resource collection without reconciling these names would therefore lead to `UnknownItem` transaction rejections.

The project also had no typed bridge from authored map resource parts to ResourceService's concrete `{NodeInstanceId, ItemId, Quantity, Instance, ...}` initializer input. The manifest only identifies resource concepts, regions and candidate item types; it does not create world instances, numeric yields or per-instance identities.

## 2. Source implementation

### 2.1 GameplayCatalog

Added `src/server/Services/GameplayCatalog.lua`.

- Defines 20 candidate item IDs aligned to the SharedCatalog identity vocabulary.
- Normalizes 15 legacy IDs from the older Lua projection/Research 63 into canonical IDs.
- Applies explicit map allowlists to map-specific items.
- Registers 10 stable recipe candidate IDs and 7 buildable candidate IDs from the shared catalog vocabulary.
- Exposes candidate item, recipe and buildable identity lists.
- Provides fail-closed compilers for InventoryService item definitions, CraftingService recipe definitions and ShelterService buildable definitions.
- Requires explicit owner approval, a version-matched approval payload and complete numeric tuning before those compilers may emit runtime service definitions.

No weights, stack limits, carrying capacity, ingredient quantities, recipe costs, craft time, structure health, repair amounts, yields, or respawn timings were invented. The catalog status remains `OwnerReviewRequired`, `RuntimeReady=false`, and `NumericTuningApproved=false`. Accordingly all runtime compilers return `GameplayCatalogNotApproved` today.

### 2.2 MapResourceDefinitionCompiler

Added `src/server/Services/MapResourceDefinitionCompiler.lua`.

The authoring compiler:
1. Requires map identity, version, a server-owned map Model and a descendant `ResourceSpawns` Folder.
2. Verifies every resource definition, region and item against the map manifest and canonical catalog.
3. Requires each resource BasePart to be anchored and explicitly author `NodeInstanceId`, `ResourceId`, `ItemId` and positive integer `Quantity`.
4. Rejects duplicate node IDs, unknown resource IDs, item/resource mismatches, map-disallowed items, non-boolean enabled flags, unbounded/malformed attributes and unsupported timed respawn policies.
5. Normalizes legacy item IDs and returns the exact definition tuple consumed by `ResourceService:Initialize`.
6. Marks authoring output `RuntimeReady=false` and uses `AUTHORING_ONLY` when no approved ResourceNodeSetVersion exists.

The Runtime purpose also requires approved gameplay catalog and manifest status, a matching non-TBD map/item/resource version bundle and the existing MapCatalog readiness gate. All current maps fail that gate by design.

### 2.3 ResourceService snapshot identity

Updated `ResourceService` to preserve optional `ResourceId` and `RegionId` in node state, resource snapshots and successful collection events, including reconciliation after uncertain inventory outcomes. This keeps map/content identity server-authored throughout the resource lifecycle and avoids making clients infer resource region or type from local part names.

## 3. Test sources added

Registered the following deterministic source suites in `test.project.json`:

- `GameplayCatalogTest.server.lua`: 12 cases for canonical IDs, legacy normalization, map restrictions, map-resource projection, recipe/buildable candidate lists and closed approval gates.
- `MapResourceDefinitionCompilerTest.server.lua`: 9 cases for authoring compilation, manifest/resource membership, item pairing, duplicate IDs, anchored world instances, explicit quantity, unsupported respawn policy, runtime gate and map identity.

Together with the 11 descriptor tests from Research/102, 32 deterministic cases are now authored and registered across these increments. **None have been executed.** The in-memory Part fixtures are test inputs only; they do not constitute a production map template or Studio asset validation.

## 4. Research cross-reference and decisions

### Research/63 — Item/resource/recipe/buildable candidate content

Research/63 is still the detailed candidate design reference. It defines 17 prior item concepts, resource node families, recipes, buildables and dependency maps, while leaving numeric balance unapproved. The new GameplayCatalog retains the concept coverage and resolves identifiers against the newer SharedCatalog identity vocabulary.

### Research/69 and Research/89 — Atomic transaction ownership

ResourceService remains the only resource grant owner and InventoryService remains the only inventory transaction writer. This compiler only resolves authored content; it does not add items directly to player state. Existing atomic operation identity/fingerprint behaviour is preserved.

### Research/56 and Research/102 — Trusted interactions

The resource compiler is deliberately separate from the objective prompt adapter. Objective progress still routes through ObjectiveService and FinalEscape remains exclusive to EscapeCoordinator. Resource/crafting/shelter client intents still require the TrustedInteractionAdapter and its injected request/movement policy; this implementation has not wired those paths into MatchService.

### Research/99 — Release gate

This advances a source-contract slice within G2/G4 but does not close either gate:
- no production item/recipe/buildable tuning is approved;
- no authored map ResourceSpawns, world instances, spawn geometry or region bounds are present;
- no resource/crafting/shelter services are composed by MatchPlaceBootstrap;
- no movement-integrity adapter or client interaction UI is present;
- all five MapCatalog definitions remain RuntimeReady=false and version fields remain TBD;
- lobby/match PlaceIds remain zero sentinels and validation continues to block startup.

### Research/100 — Client and accessibility

ResourceId/RegionId now survive in server snapshots/events, but no client HUD, inventory screen, interaction feedback, audio cue, caption or accessibility presentation is integrated. Vault-only UI/audio prototypes must not be counted as live runtime code.

## 5. Roblox platform guidance cross-reference

The compiler pins node identity and catalog versions to server-authored map content. The earlier objective-interaction boundary separately validates server-side player state, role, phase, distance, raycast and rate limits. These are necessary checks, not a complete movement anti-cheat: Roblox documents that clients can own character physics and manipulate reported position/velocity. Movement validation must account for latency and remain a separate, explicitly configured policy.

Official references reviewed:
- [Securing the client-server boundary](https://create.roblox.com/docs/scripting/security/client-server-boundary)
- [Security and cheat mitigation tactics](https://create.roblox.com/docs/scripting/security/security-tactics)
- [Network ownership, movement validation and physics](https://create.roblox.com/docs/scripting/security/network-ownership)
- [Proximity prompts](https://create.roblox.com/docs/ui/proximity-prompts)
- [Luau type checking](https://create.roblox.com/docs/luau/type-checking)

## 6. Next dependency order after this increment

| Priority | Work | Exit condition |
|---|---|---|
| P0 | MatchPlace composition root | Construct MatchRuntimeService and the complete match-owned service graph, with explicit dependencies, readiness barriers, rollback and reverse cleanup. |
| P0 | Match policy + combat/role lifecycle | Reconcile MatchService phase/outcome/disconnect ownership with CombatService, SurvivorStateService, ThreatService and the map-specific controller. |
| P1 | Trusted resource/craft/shelter interaction bridge | Compose trusted interactions using explicit movement, phase, role, station and geometry policies; preserve atomic inventory transaction identities. |
| P1 | Survivor inventory and content tuning | Approve item definitions, inventory limits and recipe/buildable facts; add profile initialization, match reset and snapshot ownership. |
| P1 | Five map templates | Author server-owned models, all required folders/markers, resource node parts, shelter bounds, hazards, spawns, extraction and accessibility assets; then pin version bundles. |
| P1 | Client match experience | Implement remotes, snapshot replication, HUD, objectives, inventory, crafting, build placement, controller/mobile input, accessibility and feedback. |
| P2 | Integration verification | Luau analysis, TestEZ, Studio start/rollback, multi-client server, DataStore, MessagingService, teleport, result/reward/return and exploit tests. |

## 7. Verification truth

- GitHub source files and research document: committed on the feature branch.
- Rojo project mapping: test registrations updated; JSON syntax still requires final repository check.
- Test sources: 32 authored/registered across Research/102 and /103, zero executions.
- Luau parser/typecheck: not run.
- Roblox Studio/runtime/multiplayer: not run.
- Live services, published places, commerce, deployment: not run.
- Separate Obsidian client/vault state: not queried in this session; this source-controlled Research note is the GitHub-side record, not independent proof of Obsidian sync.
