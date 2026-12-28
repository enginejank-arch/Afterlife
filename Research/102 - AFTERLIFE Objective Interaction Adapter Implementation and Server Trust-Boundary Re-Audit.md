# 102 - AFTERLIFE Objective Interaction Adapter Implementation and Server Trust-Boundary Re-Audit

**Date:** 2026-12-27  
**Implementation branch:** `codex/implementation-objective-interaction-matchplace-v1`  
**Baseline:** MatchPlace composition/gameplay stack at PR #50 head, with the objective adapter hardened and a deterministic descriptor test suite added.  
**Review type:** GitHub source review, official Roblox Creator Hub documentation review, and static cross-reference. No Luau compiler, TestEZ execution, Roblox Studio runtime, multiplayer simulation, publishing or deployment was available in this session.

## 1. Implementation completed in this increment

The existing `src/server/Services/ObjectiveInteractionAdapter.lua` was extended rather than duplicated. Its API now matches the lifecycle already called by `MatchService:InitializeMatch`:

- `new(dependencies)`
- `Initialize(matchContext, mapData)`
- `GetReadiness(matchId)`
- `DestroyMatch(matchId)`
- `Destroy()`

The adapter now:

1. Binds server-side `ProximityPrompt.Triggered` listeners to BasePart interaction markers beneath the active map's `ObjectivePoints` folder.
2. Resolves objective type from the server-only `ObjectiveDefinitions` folder and rejects unknown targets and all FinalEscape objectives.
3. Pins each active adapter context to `MapId`, `MapVersion` and `ObjectiveGraphVersion` from the loaded map/version bundle.
4. Validates a marker descriptor: bounded marker/objective identifiers, finite positive progress, bounded interaction distance and cooldown, and role/phase allowlists.
5. Accepts per-marker `AllowedRoles` and `AllowedPhases` attributes; safe defaults are Survivor and Active/Escalation/FinalObjective. Progress and cooldown are not defaulted: the authored marker must provide both values.
6. Rechecks live Player membership, current match identity, allowed match phase, assigned role, current objective state, living character, server-side distance, raycast line of sight, server prompt enabled state and per-objective cooldown on every activation.
7. Generates the operation GUID and supplies the progress delta on the server. No client-supplied UserId, objective progress, completion flag or operation ID is accepted.
8. Uses a per-player token bucket to limit prompt-triggered work and cleans event connections, cooldowns and token state on teardown.
9. Emits a server-owned `InteractionChanged` BindableEvent for accepted/rejected interaction feedback and exposes a readiness snapshot.

The technical guardrails are centralized in the module: interaction range is capped at 20 studs, progress per activation at 100 units, cooldown is bounded to 0.1–30 seconds, and the token bucket starts with capacity 5 and refills at 1.25 tokens/second. These are defensive implementation ceilings/defaults, not approved player-balance values or a substitute for map-specific authored values.

## 2. Test source added

Added `tests/ObjectiveInteractionAdapterTest.server.lua` and registered it in `test.project.json`.

The 11 deterministic descriptor cases cover:
- valid descriptor normalization;
- missing marker identity;
- non-finite, zero, negative and over-cap progress;
- zero, over-cap and non-finite range;
- zero/over-cap cooldown;
- invalid and duplicate roles;
- invalid phases;
- nil descriptor rejection.

**Test state:** authored and registered, not executed. The tests do not exercise a real ProximityPrompt, Roblox physics/raycast behaviour, multiplayer replication or live MatchService lifecycle.

## 3. Cross-reference with the existing project contracts

### Research/56 — ObjectiveService and trusted interaction boundary

Research/56 identifies that `ObjectiveService.UpdateProgress(player, objectiveId, amount, interactionId, matchId)` performs roster, objective-state, role, finite-progress and duplicate-operation checks but does not own phase, world-instance, range, line-of-sight, cooldown or request-rate validation. The new adapter supplies that missing caller-side boundary.

Remaining from this contract:
- movement plausibility/anti-teleport validation is still a separate dependency; character physics can be client-owned;
- item/tool requirements and atomic item consumption are not implemented in this adapter;
- objective operation-ledger capacity and retention policy still need per-objective budget alignment;
- map version is pinned in the adapter context, but ObjectiveService's own stored objective aggregate is not yet version-aware;
- client-facing snapshots/status mapping are not implemented.

### Research/69 and Research/89 — atomic transaction ownership

The new adapter deliberately does not directly mutate InventoryService, ResourceService, CraftingService or ShelterService. Those domain mutations must retain the shared operation identity/fingerprint and atomic transaction boundary. The existing `TrustedInteractionAdapter` is the intended domain-action route for resource/crafting/shelter interactions; it must be reconciled and composed with the objective adapter rather than bypassed.

FinalEscape remains a distinct EscapeCoordinator/SurvivorStateService flow and cannot be granted by a generic progress marker.

### Research/99 — release gates

This increment advances a narrow part of G2 (trusted objective interaction). It does not close the MatchPlace composition, full gameplay, maps, client, persistence, production platform, monetization, operations or human-playtest gates.

The production map and platform blockers remain deliberate:
- every MapCatalog entry is still `RuntimeReady=false`;
- map versions and version-bundle fields remain TBD;
- no complete authored map templates have been added to the runtime source tree;
- LobbyPlaceId and MatchPlaceId remain zero sentinels and configuration validation fails closed;
- the MatchPlace bootstrap still does not construct/start the full MatchRuntimeService/gameplay/results/reward/return graph;
- no human playtest or production deployment is authorized by this code change.

### Research/100 — presentation and accessibility assets

The HUD, visual asset briefs, animation blueprint and vault-only AudioController remain separate content/presentation work. The new BindableEvent is an internal server signal only; no client UI, caption, audio or visual interaction feedback is claimed.

## 4. Current Roblox platform guidance cross-reference

The current Roblox Creator Hub security guidance explicitly warns that client-triggered ProximityPrompt events can be fired at arbitrary range/frequency and that client-side prompt properties such as Enabled, MaxActivationDistance and RequiresLineOfSight cannot be trusted as server authorization. This adapter therefore repeats role, phase, live-character, range and raycast checks on the server and adds its own rate limiter:

- [Securing the client-server boundary](https://create.roblox.com/docs/scripting/security/client-server-boundary)
- [Security and cheat mitigation tactics](https://create.roblox.com/docs/scripting/security/security-tactics)
- [Proximity prompts](https://create.roblox.com/docs/ui/proximity-prompts)

Roblox also documents that clients commonly own their character physics and can manipulate reported position/velocity. A server raycast and distance check at interaction time are necessary but are not a complete movement-integrity system. The planned MovementValidator must be integrated with policy that accounts for latency and map traversal:

- [Network ownership, movement validation, and physics](https://create.roblox.com/docs/scripting/security/network-ownership)
- [Client-server runtime](https://create.roblox.com/docs/projects/client-server)

The source uses `--!strict`, but strict annotation is not proof of type correctness. Run Luau analysis in Studio/CI and execute the registered deterministic tests before relying on runtime behaviour:

- [Luau type checking](https://create.roblox.com/docs/luau/type-checking)

## 5. Static risks and next implementation order

| Priority | Next work | Reason / exit evidence |
|---|---|---|
| P0 | Complete MatchPlace composition | Bootstrap currently constructs arrival/profile/monetization/persistence pieces only; it does not construct MatchRuntimeService and the gameplay/results/reward/return graph. Add graph ownership, start ordering, reverse-order cleanup and registration tests without bypassing config/readiness gates. |
| P0 | Integrate participant/combat/threat lifecycle | CombatService, SurvivorStateService and ThreatService exist as modules, but MatchService/MatchRuntimeService do not yet prove their complete initialization, phase synchronization, disconnect and cleanup paths. |
| P1 | Integrate inventory/resource/crafting/shelter | Construct match-scoped services after map load, initialize from pinned manifest, and connect trusted interactions using InventoryService's atomic transaction APIs. |
| P1 | Implement map authoring/templates | Author full ServerStorage map templates, marker attributes, resource/shelter folders, extraction and hazard instances; keep RuntimeReady=false until version bundle, numeric tuning and asset validation all pass. |
| P1 | Implement the client experience | Add shared snapshot/intent protocol, ClientBootstrap, screen routing, input parity, HUD, objective interaction feedback, captions and accessibility behaviour. |
| P2 | Verify persistence, rewards, monetization and operations | Validate staging DataStore/Teleport flows, live Creator Hub IDs, product receipts, rollback and incident/support readiness. |

## 6. Verification boundary

- GitHub source writes: completed on this feature branch.
- JSON project mapping: updated; parse verification remains to be performed.
- Unit test source: added and registered; not run.
- Luau parser/type analysis: not available in this session.
- Roblox Studio, live DataStore, MessagingService, TeleportService and multiplayer runtime: not available.
- Published places/assets/products and Obsidian desktop state: not modified or verified.

Do not mark the adapter as runtime-tested, the full game as integrated, or any V1 release gate as complete based on this increment.
