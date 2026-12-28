# Gameplay Transaction Services — MatchPlace Port Status

**Source:** Obsidian PR #103, `feat/ruined-season-gameplay-transactions-foundation`.  
**Target:** Afterlife MatchPlace source tree.  
**Status:** Ported as reviewable modules; not yet composed into the MatchPlace runtime.

## Ported modules

- `InventoryService.lua` — match-local inventory, bounded idempotency ledger, atomic candidate-state transactions and safe snapshots.
- `ResourceService.lua` — server-owned resource-node claims, generation-bound collection IDs, atomic inventory grants and pending-outcome reconciliation.
- `CraftingService.lua` — versioned recipe catalog, non-consuming craft preview, atomic commit and cancellation/reconciliation.
- `ShelterService.lua` — server-validated placement reservation, serialized commit, buildable/repair token handoff, idempotent structure damage and explicit uncertain-spawn state.
- `TrustedInteractionAdapter.lua` — client intent IDs resolved against server-owned definitions, active-match/role/phase checks, server-measured range/line-of-sight and domain routing.

## Integration boundary

The modules are dependency-injected and deliberately fail closed. They do not invent:
- item weights, stack limits, item definitions or grant policies;
- resource yields, respawn rules or map resource node contents;
- recipe costs, station policies or phase eligibility;
- shelter geometry, protection values, buildable definitions or spawn adapters;
- interaction manifests, cooldowns, rate limits or domain callbacks.

The canonical source PR #103 remains the source of truth for these module revisions. This port does not modify that PR.

## Not yet complete

- No MatchPlace composition root constructs or connects these services.
- MapLoader resource-node cloning/registry construction is not yet wired to ResourceService.
- ObjectiveInteractionAdapter is not yet connected to TrustedInteractionAdapter.
- Inventory/Resource/Crafting/Shelter state is not yet exposed through the approved client remote protocol.
- Approved item, resource, recipe, shelter and interaction catalogs remain required.
- No Roblox Studio execution or multiplayer test is claimed.

The MatchPlace readiness gate already lists these modules as required. Their presence is necessary, not proof of integration or readiness.
