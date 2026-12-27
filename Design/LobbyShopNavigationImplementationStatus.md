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


## Shop bridge integration — 27 December 2026

The prototype LobbyScreen now resolves the active shop panel through `PlayerGui.AfterlifeShop.OpenShopRequest` when no explicit `actions.onShop` callback is injected. The active ShopController creates and listens to this client-local BindableEvent. This avoids a second shop panel and does not expose any server/purchase authority.

**Production status remains incomplete:** `prototypes/` is excluded from active Rojo mappings and no production LobbyScreen composition root exists in the current runtime tree. The existing ShopController persistent entry and physical counter are active; this bridge is ready for the eventual production lobby host. Studio integration is still required.


## Preview implementation update — 27 December 2026

The active shop now supports local 3D Model preview and optional Accessory try-on. Accessory try-on is allowed only for catalog entries with `Compatibility.Survivor == true` and only when the cloned local avatar contains a matching Attachment. It is a preview-only clone; no live character or server state is changed. No final preview assets exist yet. The prototype lobby navigation bridge remains non-runtime until a production lobby composition root is added to the active Rojo tree.


## Production composition-root audit — 27 December 2026

The requested production lobby bridge integration is **blocked on the production lobby root**, not on the shop bridge:

- The active shop-area branch maps `src/client/ShopController.client.lua` through `default.project.json`; it creates and listens to `PlayerGui.AfterlifeShop.OpenShopRequest`. This remains the single-panel, client-local bridge.
- The only located lobby UI root is `src/client/AfterlifeClient.client.lua` on draft PR #1 / `feature/client-lobby-ui-v1`. It is not present in the active shop-area branch or canonical main. Its current source still requests a 10-slot lobby and exposes only two map-vote choices, so it is not reconciled with the current 1–24 social-lobby / five-map contract.
- Do not port that draft root as production or create a replacement state store/router. The next valid integration is to inject a callback from the accepted, contract-reconciled production lobby composition root to the existing `OpenShopRequest` BindableEvent.
- Until then, the existing ShopController persistent entry and physical JunctionShopCounter remain the active shop access paths. End-to-end lobby-navigation integration is not complete.

Tracking: https://github.com/enginejank-arch/Afterlife/issues/3 and draft lobby UI PR https://github.com/enginejank-arch/Afterlife/pull/1. No source code was changed by this audit; no Luau, Studio, device, crowd-flow or runtime verification was performed.
