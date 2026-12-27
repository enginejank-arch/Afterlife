# Junction Physical Shop Area — Source Implementation Status

**Project:** Ruined Season  
**Scope:** Lobby environment integration only  
**Status:** Source implemented; Studio/runtime verification outstanding  
**Branch:** `feature/ruined-season-junction-shop-area-sync`  
**Base:** Current store/shop source branch; store catalog and purchase work remain independently owned.

## Ownership boundary

This increment owns only the lobby-side physical area, placement, generated greybox geometry and bootstrap composition. It does not modify catalog, item, price, purchase, entitlement or inventory logic.

## Implementation

- `JunctionShopAreaService` is composed by `WaitingRoomBootstrap` after `ShopService` starts.
- An authored `Workspace.JunctionShopArea` is preserved. If it contains `OutfitterCounter`, that BasePart is tagged if needed.
- If no authored area exists but a `JunctionShopCounter` is already tagged, it is preserved and no duplicate area is generated.
- Otherwise, the service generates an open-front storefront greybox with concrete floor/backing, metal returns/supports, a clear entrance, sign panel, counter, display lockers/shelves and warm task lighting.
- The generated counter is named `OutfitterCounter`, carries `InteractionPurpose=OpenShop`, and is tagged `JunctionShopCounter`.
- Existing ShopService handles the ProximityPrompt, distance/line-of-sight validation and opening the existing shop UI.

## Placement

1. A BasePart tagged `JunctionShopAreaAnchor` is used as the exact storefront origin.
2. Otherwise, the service uses `JunctionLobbySpawn`, the first SpawnLocation, or a Model named `Junction`, offsetting the storefront away from the arrival point.
3. If none exists, a warning is emitted and world origin is used as a temporary greybox fallback.

## Verification

Static source inspection only. No Luau compiler/type checker, Roblox Studio session, runtime interaction, device test, 24-player crowd review, publish or deployment has been performed. Final anchor placement and geometry review require the actual Junction greybox.
