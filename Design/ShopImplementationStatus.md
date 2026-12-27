# Junction Outfitter & Exchange — Shop Implementation Status

**As of:** 2026-12-27  
**Implementation branch:** `feature/ruined-season-junction-shop-area-sync` (physical storefront integration PR #7)  
**Status:** Structural shop and purchase-integrity source implemented; physical greybox integration present; design-to-source reconciliation recorded; runtime verification and commercial release remain gated.

**Authoritative implementation handoff:** [`Design/JunctionShopSpecification.md`](JunctionShopSpecification.md)  
**Canonical product/design authority:** Obsidian vault documents linked from that handoff. The vault remains canonical for product decisions; this repository records executable implementation.

## Readiness verdict

The shop is **not production-ready** and paid V1 commerce is **not approved by this document**. The current state is a Codex-ready structural baseline once the latest PR branch is reviewed. The V1 GDD still lists monetization policy and whether V1 includes a store as an open decision. Keep the commerce kill switch off until the owner explicitly closes that decision and supplies complete product definitions.

## Current implementation

- `src/client/ShopController.client.lua`: persistent shop entry, responsive category browser, owned-cosmetic presentation, equip/unequip requests, item details/previews with explicit placeholder behavior, live local Game Pass price lookup, individual native purchase prompt request, tagged-counter open event, and optional Roblox Shop handoff.
- `src/server/Services/ShopService.lua`: profile-gated snapshots, strict request schemas, rate limiting, compatibility-checked equip/unequip, permanent game-pass ownership checks, server-validated `JunctionShopCounter` interactions, server-resolved pass purchase authorization, and permanent-ownership refresh.
- `src/server/Services/CosmeticCatalog.lua`: 18 stable internal planning CosmeticIds. All remain `Draft`; they are not public listings or approved sale SKUs.
- `src/server/Services/MonetizationCatalog.lua`: empty DeveloperProducts and GamePasses; `CommerceEnabled = false`.
- `src/server/Services/CatalogPublicationValidator.lua`: fail-closed publication validation, preview metadata, lifecycle checks, and exact bidirectional Game Pass mappings.
- `src/server/Services/JunctionShopAreaService.lua`: physical storefront greybox fallback, authored-area/counter reuse, optional designer anchor, and `JunctionShopCounter` tagging. This is not final art and placement still requires review in the actual Junction greybox.
- `WaitingRoomBootstrap.server.lua`: constructs and starts monetization, shop, and physical-area services.
- `default.project.json`: maps the client controller into StarterPlayerScripts.

## Structural product baseline

- Permanent Junction lobby service, not a sixth destination or game mode.
- Persistent UI entry and optional physical counter open the same shop panel.
- UI must remain accessible in a 1–24 player social lobby; physical access is optional and must not block circulation, party/communications, dispatch/matchmaking, destination sightlines, or spawn.
- Product philosophy: deterministic cosmetic identity/expression only; no gameplay power or paid access to core gameplay.
- Product families are candidates only: Survivor cosmetics, all five Threat identity cosmetics, lobby emotes/gestures, profile presentation, and fixed-content bundles only if separately approved.
- Categories: Featured, Survivors, Threats, Emotes & Gestures, Profiles, Bundles, Owned; render only categories with applicable approved content.
- PlayerDataService owns durable inventory. ShopService authorizes requests. MonetizationService remains the single receipt authority. Client signals never prove ownership.
- No custom cart or multi-item checkout exists. Roblox native purchase surfaces are used for any future approved pass-backed listing.

## Catalog planning inventory — not for sale

The 18 stable planning IDs and draft names remain recorded below. They are not approved SKUs, sale listings, assets, or Creator Hub products.

| CosmeticId | Draft display name | Category |
|---|---|---|
| RS-COS-SURV-OUTFIT-01 | Reclaimed Field Uniform | Survivors |
| RS-COS-SURV-OUTFIT-02 | Evacuation Crew Jacket | Survivors |
| RS-COS-SURV-OUTFIT-03 | Weatherproof Salvage Kit | Survivors |
| RS-COS-THREAT-WARDEN-01 | Warden Alternate Presentation | Threats |
| RS-COS-THREAT-BELLMAN-01 | Bellman Alternate Presentation | Threats |
| RS-COS-THREAT-BREAKER-01 | Breaker Alternate Presentation | Threats |
| RS-COS-THREAT-TEMPEST-01 | Tempest Alternate Presentation | Threats |
| RS-COS-THREAT-WILDFIRE-01 | Wildfire Alternate Presentation | Threats |
| RS-COS-EMOTE-01 | Acknowledgement Gesture | Emotes |
| RS-COS-EMOTE-02 | Quiet Salute | Emotes |
| RS-COS-EMOTE-03 | Sit and Rest | Emotes |
| RS-COS-EMOTE-04 | Group Signal | Emotes |
| RS-COS-PROFILE-BANNER-01 | Junction Dispatch Banner | Profiles |
| RS-COS-PROFILE-BANNER-02 | Hollow Forest Banner | Profiles |
| RS-COS-PROFILE-BANNER-03 | Rookery Fairgrounds Banner | Profiles |
| RS-COS-PROFILE-BANNER-04 | Ashglass Foundry Banner | Profiles |
| RS-COS-PROFILE-BANNER-05 | Forgotten Valley Banner | Profiles |
| RS-COS-PROFILE-BANNER-06 | Cinderline Ridge Banner | Profiles |

Approved saleable animation count remains zero. Gameplay locomotion, interaction, attack, telegraph, reaction, escape, result and spawn animations are production requirements/candidates, not shop products. Social emotes are not sale-approved merely because an Emotes category exists.

## Customer journey and platform boundary

1. Open from persistent Shop navigation or the server-validated `JunctionShopCounter`.
2. Request a profile-gated server snapshot containing only safe public catalog data and the player's own safe ownership/equip state.
3. Inspect details and preview only approved assets; missing art uses an explicit placeholder.
4. For a future approved pass listing, the client retrieves the local player's current platform price and submits only the stable CosmeticId.
5. The server resolves the canonical PassId, validates active catalog status, exact benefit mapping, profile readiness, permanent ownership and live sale eligibility, then opens Roblox's native prompt.
6. The server confirms permanent ownership before refreshing owned inventory. Temporary trial access is not permanent ownership.
7. Roblox native Shop/OpenShop is an optional broader discovery surface, not a custom cart/checkout.

No price, platform ID, grant, final asset, or live SKU may be invented.

## Commercial policy and launch gate

**OPEN OWNER DECISION:** whether V1 includes paid commerce remains unresolved in the V1 GDD. The shop shell and inventory service can be built and tested without enabling paid commerce. Do not interpret the design recommendation for cosmetic-only direct purchases as approval.

Until explicit owner approval and a complete per-SKU packet exist:
- `CommerceEnabled = false`.
- `DeveloperProducts = {}` and `GamePasses = {}`.
- All 18 planning entries remain Draft.
- No Robux prices, Creator Hub IDs, preview assets, grant definitions, or sale states are fabricated.
- No premium currency, paid random items, subscriptions, trading, consumable power, or competitive advantage is implemented.

Per-SKU activation requires stable CosmeticId, final asset and provenance, preview/alt text, compatibility, exact immutable grant definition/version, actual Creator Hub PassId/ProductId, current platform pricing mode, exact mapping, retirement/recovery behavior, support/refund/revocation handling, localization/accessibility review and QA evidence.

## Outstanding work and release blockers

1. Explicitly resolve whether paid commerce is part of V1; separately approve any proposed SKU family and assortment.
2. Supply final cosmetic assets, preview metadata, rights/provenance, immutable grants, real Creator Hub IDs and support policy.
3. Review the physical storefront greybox placement against the actual Junction; replace temporary spawn/origin placement with an authored anchor and approved environment art.
4. Resolve legacy receipt tombstone conflicts and define support/reconciliation operations.
5. Plan controlled schema-v1 to schema-v2 rollout, old-server drain barrier and compatible rollback.
6. Complete remaining reward transaction fingerprint/outbox work in its own approved workstream.
7. Select and approve a Luau test runner; add catalog, shop, entitlement, remote, queue, receipt and migration tests.
8. Run static/lint/type checks, integration/fault tests, Roblox Studio, 24-player crowd/circulation, touch/gamepad/keyboard, live-price and purchase-sandbox verification.
9. Obtain explicit owner release approval before publishing or enabling commerce.

## Verification boundary

Static source inspection and repository comparisons are not Roblox runtime proof. No Luau compiler/type check, approved automated test runner, Studio execution, device test, 24-player crowd test, purchase sandbox, published transaction or live release verification is claimed by this status document.

## Reconciliation record — 2026-12-27

Compared the Afterlife implementation branch and open shop PRs against the Obsidian vault's:
- `Ruined Season Shop Experience Design`
- `Ruined Season Shop and Monetization Architecture`
- `Ruined Season Shop Catalog Proposal`
- `OD-067 Five-Map Social Lobby and Matchmaking Architecture`
- `Implementation Traceability and Release Readiness Matrix`

The vault confirms the intended permanent Junction Outfitter & Exchange experience and cosmetic-only product philosophy, but the V1 GDD leaves paid monetization/store inclusion open. This handoff preserves that distinction: structural shop is an implementation target; commercial activation is owner-gated.

The physical shop-area integration exists on the newer `feature/ruined-season-junction-shop-area` branch / PR #7 and is not to be overwritten by changes made against the older shop-only branch. It generates a greybox only when no authored area/counter exists, and its temporary fallback placement still needs review in the actual Junction environment.

See `Design/JunctionShopSpecification.md` for the Codex execution contract and acceptance criteria.


## Lobby navigation and category visibility reconciliation — 2026-12-27

- The active `ShopController.client.lua` provides its own persistent Shop entry and uses the same panel for the tagged physical counter event.
- The separate `prototypes/client/ui/screens/LobbyScreen.lua` contains a callback-injected Shop navigation action, but `prototypes/` is excluded from active Rojo runtime mappings and no production composition root currently injects that callback. Do not count that prototype as completed end-to-end lobby navigation.
- The active ShopController now derives visible category tabs from the server snapshot and hides categories without approved/public inventory. If a refresh removes the selected category, the UI selects the first remaining visible category. This prevents empty static tabs such as Bundles from appearing as if content is missing.
- Static source assertions for the current integration branch checked the category filtering/fallback, client CosmeticId-only purchase request, server PassId resolution, trial-vs-permanent ownership, bidirectional publication validation, 18 Draft entries, disabled commerce, duplicate storefront protection, counter tagging, bootstrap order, and handoff/status boundaries: 14/14 passed. These assertions are not a Luau parser, unit test, or runtime test.


## Local preview and lobby navigation bridge — 2026-12-27

- Active ShopController exposes `PlayerGui.AfterlifeShop.OpenShopRequest`, a client-local BindableEvent that opens the existing panel; no second panel or server authority is created.
- Prototype LobbyScreen prefers injected `actions.onShop`, then falls back to the BindableEvent bridge when mounted beneath PlayerGui alongside the active shop controller.
- `default.project.json` now creates `ReplicatedStorage.ShopPreviewAssets` for approved local 3D preview Models keyed by stable CosmeticId.
- Item detail now prefers a local ViewportFrame preview from that folder. Model assets are cloned into a local WorldModel; scripts and interactive prompt/click descendants are removed and parts are anchored with collision/touch/query disabled where available. Accessory assets may be attached to a sanitized clone of the current avatar only when the catalog marks Survivor compatibility and a matching attachment exists. The live character is never changed. Image and explicit unavailable fallbacks remain.
- Local accessory try-on is now implemented as a preview-only operation against a cloned local avatar. It does not equip or mutate the live character/profile. Full outfit replacement, threat rig try-on, emote animation preview, and runtime asset/attachment verification remain incomplete. No approved preview Models or Accessories are currently supplied.
- The prototype LobbyScreen remains outside active Rojo mappings and there is no production lobby composition root in the active runtime tree. The live persistent Shop button and physical counter are active; the BindableEvent is the integration seam for the future production lobby controller. Do not mark the prototype as production navigation.


### Preview asset authoring guide

See `Design/ShopPreviewAssetAuthoring.md` for exact Model/Accessory asset structure and review requirements. No preview assets are approved yet, so all existing Draft concepts remain hidden and use no preview asset in production.


- Accessory try-on attachment path validates a BasePart Handle and matching named Attachment, calls `Humanoid:AddAccessory()` on the cloned avatar, verifies an Accessory Weld, and attempts `Humanoid:BuildRigFromAttachments()` if the client-side weld is absent. Failure destroys the clone and uses the safe image/placeholder fallback. This is source-level defensive handling; Studio rig tests remain required.
