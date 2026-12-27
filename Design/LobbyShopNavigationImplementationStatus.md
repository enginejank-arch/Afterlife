# Lobby Shop Navigation — Source Implementation Status

**Project:** Ruined Season  
**Status:** Prototype navigation implemented; host callback/runtime integration outstanding  
**Source branch:** `feature/ruined-season-junction-shop-area-sync`  
**Related:** PR #7 — physical Outfitter & Exchange area; PR #5 — store/catalog implementation (parallel owner)

## Scope

Add a first-class Shop destination to the lobby composition without duplicating the shop panel or changing the parallel store workstream.

## Source implementation

- `prototypes/client/ui/screens/LobbyScreen.lua` now renders a persistent `SHOP` action in the lobby header.
- The screen receives the callback as `actions.onShop`; no remote, catalog, price, ownership or purchase authority is added to the presentation module.
- The existing `src/client/ShopController.client.lua` remains the single owner of the shop panel, catalog presentation and existing persistent Shop entry.
- The physical `JunctionShopCounter` continues to open that same panel through the existing server-validated `ShopOpen` event.
- The screen's action is disabled when the composition root does not supply `onShop`, avoiding a dead-looking control that falsely implies a working route.

## Integration contract

The eventual lobby composition root must inject `actions.onShop` and route it to the existing ShopController panel. Do not create a second ShopPanel, a second catalog request path, or another purchase/entitlement authority. A local client event or equivalent composition-owned callback is appropriate; clients must not attempt to fire the server-to-client `ShopOpen` RemoteEvent.

## Verification and limitations

- Static source review confirms the Shop action is rendered and callback-injected.
- `prototypes/` is intentionally excluded from active Rojo runtime mappings; the current prototype ScreenRouter has no production composition root.
- The existing ShopController's independent persistent entry and physical counter event remain available in the active StarterPlayerScripts mapping.
- No Luau parser/type checker, automated test runner, Roblox Studio execution, touch/gamepad/keyboard test, or 24-player crowd test was run.
- The callback has not been wired by an active runtime host. Do not mark end-to-end lobby navigation complete until that integration and Studio verification exist.

## Ownership boundary

This workstream owns lobby navigation composition only. The other agent remains owner of shop UI/catalog/items/prices/purchase/entitlement/inventory logic. The existing shop UI is reused.
