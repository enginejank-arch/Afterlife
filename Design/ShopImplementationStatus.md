# Junction Outfitter & Exchange — Shop Implementation Status

**As of:** 2026-12-27  
**Repository branch:** `feature/ruined-season-junction-shop-v1`  
**Status:** Shop UI/catalog and purchase-integrity source increments implemented; physical storefront, runtime verification and live commerce remain gated.

This document is a source-side implementation boundary. It does not approve products, prices, assets, animation sales, or purchase behavior.

## Current implementation

- `src/client/ShopController.client.lua` provides a persistent shop entry, responsive category browser, owned-cosmetic presentation, equip/unequip requests, tagged-counter opening, and a native Roblox Shop handoff.
- `src/server/Services/ShopService.lua` provides profile-gated snapshots, strict request schemas, rate limiting, compatibility-checked equip/unequip, permanent game-pass ownership checks, and server-validated `JunctionShopCounter` interactions.
- `src/server/Services/CosmeticCatalog.lua` defines 18 stable internal planning CosmeticIds. All 18 are `Draft`; draft entries are not public inventory.
- `src/server/Services/MonetizationCatalog.lua` has empty DeveloperProducts and GamePasses and keeps `CommerceEnabled = false`.
- `WaitingRoomBootstrap.server.lua` constructs and starts the shop with the canonical monetization commerce switch.
- `default.project.json` maps the client shop controller into StarterPlayerScripts.

## Cosmetic planning inventory (not for sale)

These entries are draft concepts only. They have no approved Robux prices, Creator Hub product/pass IDs, published preview assets, final grant definitions, or sale availability.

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

Do not display these as purchasable listings or convert planning capacity into approved SKU count.

## Animation and presentation inventory boundary

The animation production bible (Research/36) describes gameplay/presentation animation families for Survivors, the Warden/Disaster Controller, and shared lobby/result flows. It explicitly states that no animation IDs, sound IDs, or VFX assets are approved. It requires rig, ownership, published asset ID, metadata, version, and test evidence before an animation is production-ready.

The listed locomotion, interaction, attack, telegraph, reaction, escape, result, and spawn animations are game-production requirements or candidates—not shop products. Optional social emotes are not approved for sale merely because an emote category exists in the cosmetic planning catalog.

**Current approved saleable animation count: zero.** No published animation asset IDs, sale prices, licensing/ownership approvals, preview assets, or cosmetic grant mappings were found in the active source catalog.

## Customer journey and platform boundary

1. A player opens the shop from the persistent UI entry or a server-bound `JunctionShopCounter` prompt.
2. The client requests a snapshot; the server requires a loaded profile and returns only public saleable entries plus owned inventory.
3. Owned cosmetics can be equipped/unequipped through server-validated requests.
4. For an approved pass-backed listing, the detail panel fetches the local player's current Game Pass price on the client; the purchase button sends only the CosmeticId to the server, which resolves the approved PassId and opens Roblox's individual Game Pass purchase prompt after validating the listing, sale state, profile, and permanent ownership.
5. The header's native Roblox OpenShop entry remains available for broader platform discovery. The server remains responsible for permanent ownership checks and equip eligibility; client prompt-completion state is never treated as proof of a durable grant.

The current integration is a native Roblox Shop handoff, not a custom multi-item checkout. No custom cart or order service exists. Do not create a cart that implies bundled checkout, reserve stock, or an order confirmation state without an approved product model and a supported purchase flow. For pass purchases, refresh server-owned entitlement state after the platform prompt and show ownership only when the server confirms it.

## Required gates before a real listing can be activated

For each SKU, supply and review:
- stable CosmeticId and immutable ProductKey/Pass mapping;
- actual Creator Hub PassId or Developer ProductId and current platform price;
- approved cosmetic benefit and grant-definition version;
- final asset, preview, rig/compatibility, creator ownership, and licensing/provenance;
- category, customer-facing name and description, availability state, and retirement/recovery behavior;
- support/refund/revocation handling and product kill-switch behavior.

The Research/65 and Research/72 purchase-integrity source blockers have now been addressed in this branch (source implementation only):
- PlayerDataService profiles are schema v2 with a unique per-acquisition LeaseToken.
- Mutation, renewal and release compare the exact JobId + LeaseToken pair and validate expiry inside UpdateAsync.
- Per-user DataStore operations are serialized by a bounded FIFO queue; retries and cache publication remain inside the queue.
- Shutdown rejects new work, releases known sessions and drains accepted queues for a bounded period.
- Developer-product definitions require ProductKey, CatalogVersion, GrantDefinitionVersion and an exact grant payload. A deterministic canonical payload fingerprint is recomputed by MonetizationService and PlayerDataService.
- Receipt tombstones store ProductId, ProductKey, CatalogVersion, GrantDefinitionVersion, PayloadFingerprint, GrantedAt and AppliedProfileRevision. A repeated PurchaseId with mismatched metadata—or a legacy tombstone without a fingerprint—is a conflict, not a second grant.
- The canonical MonetizationCatalog commerce switch is false. ProcessReceipt remains able to resolve already-issued receipts for Active/Retired/RecoveryOnly definitions.

Remaining purchase gates: real Creator Hub product/pass IDs and approved immutable definitions; legacy receipt conflict support/reconciliation; controlled rollout so old schema-v1 servers are drained before schema-v2 profiles are written; Studio and purchase-sandbox validation; and operational refund/revocation/support procedures. The monetization catalog is empty, so no checkout can be completed from this shop today.

## Implementation verification boundary

The current branch contains source implementation and static review records. The latest recorded shop increment explicitly reports no Luau analysis, automated test execution, Roblox Studio execution, purchase sandbox test, runtime verification, or publishing. GitHub Actions/status lookups for the previously inspected shop PR head returned no workflow runs or status checks. Do not describe these as passed.

The repository has no approved Luau test runner or automated test workflow. Before adding one, identify and approve a runner that can execute Luau in CI. At minimum, cover catalog visibility, owned/retired visibility, permanent pass ownership versus trial access, profile gating, remote schema rejection, rate limits, equip compatibility, same-UserId queue ordering, queue saturation, stale-token write/renew/release rejection, legacy-lock migration, unknown receipt write retry, duplicate receipt replay, changed-payload conflict, and shutdown drain.

## Remaining implementation and release gates

1. Supply approved final cosmetic assets, preview metadata, immutable grant definitions, and real Creator Hub Game Pass IDs that belong to this experience.
2. Populate `CosmeticCatalog.Purchase.PassId` and `MonetizationCatalog.GamePasses` with exact bidirectional mappings; keep the commerce switch false until all active entries are reviewed.
3. Resolve the legacy receipt conflict/reconciliation and schema-v1 to schema-v2 controlled rollout gates documented above.
4. Add an approved Luau test runner and automated tests for publication validation, purchase mapping, request schema/rate limits, permanent ownership versus trials, and post-prompt refresh.
5. Run Roblox Studio, device-layout, live-price, pass-ownership, and purchase-sandbox verification before enabling commerce.


## Purchase-integrity implementation update — 2026-12-27

Source branch head at update: https://github.com/enginejank-arch/Afterlife/tree/feature/ruined-season-junction-shop-v1. Draft PR: https://github.com/enginejank-arch/Afterlife/pull/5.

The purchase-integrity slice now includes acquisition-token fencing, bounded per-user FIFO profile persistence, cache publication within queue ownership, bounded shutdown draining, and canonical developer-product receipt payload fingerprints. Legacy schema-v1 locks without a token are preserved unchanged and treated as occupied until expiry. Existing receipt tombstones without fingerprints are treated as conflicts and require an explicit support/reconciliation path.

**Rollout warning:** schema-v2 profiles are not readable by the old schema-v1 code. Do not publish this branch while old servers can still accept new joins unless a controlled drain/rollout barrier and rollback plan are in place. Commerce remains disabled and no products are configured.

**Still not verified:** no Luau compiler, automated tests, Studio runtime, purchase sandbox, device test or published transaction has been run. Source presence is not runtime proof.


## Catalog publication validator implementation — 2026-12-27

Implemented `src/server/Services/CatalogPublicationValidator.lua` and wired it into `WaitingRoomBootstrap.server.lua` before profile or shop services start.

The validator:
- accepts only the explicit Draft, Approved, Active, Retired, and RecoveryOnly lifecycle states;
- validates category definitions and equip-slot/role compatibility;
- requires every Active listing to have customer-facing name/description/category, a preview image asset ID and accessible alt text;
- requires an Active purchase mapping to be a real positive integer PassId, an exact matching `GamePassCatalog[PassId].CosmeticId`, and `PriceSource = "MarketplaceService"`;
- rejects duplicate active pass mappings and orphan pass benefits;
- rejects purchase mappings attached to Draft or Approved concepts.

Prices are deliberately not stored as authored numeric values. The declared source is Roblox MarketplaceService; a later storefront integration must retrieve and display the current platform price and handle lookup failures as unavailable, never substitute a guessed amount.

Current 18 cosmetic entries remain Draft and contain no purchase mappings. The current game-pass catalog remains empty and `CommerceEnabled` remains false, so the validator accepts the existing planning catalog while making future incomplete Active listings fail startup.

**Not included in this increment:** product detail UI, image rendering, live price retrieval/display, cart, checkout, purchase prompts, or animation sales. Those require approved product IDs/assets and a supported customer purchase flow.

No Luau runtime, automated test runner, Roblox Studio session, or CI workflow was available/executed for this increment. GitHub source presence and startup wiring can be inspected, but this is not runtime verification.


## Product detail and preview experience — 2026-12-27

The shop client now supports an item-detail view for entries already returned by the server-authoritative snapshot. Each visible item can open a detail surface with its name, description, availability/ownership state, and a large preview region. The preview uses only the server-supplied catalog image asset ID and alt-text metadata; when no approved preview exists, the UI shows an explicit unavailable placeholder instead of fabricating artwork. The view returns to the selected category without another network request.

The ShopService snapshot now carries preview image and alt-text fields only for items that have already passed the server's public visibility rules (owned, active paid listing, or active earnable entry). It does not expose unpublished Draft/Approved concepts, purchase IDs, or hard-coded prices. ForSale detail copy directs players to Roblox's native purchase surface for current pricing and confirmation; the custom panel does not represent a custom checkout or cart.

**Current catalog state:** all 18 planning entries remain Draft, commerce remains disabled, and there are no approved preview assets or saleable products. Therefore the new detail/preview path is implemented but has no live product entries to display yet. The fallback is expected until real, approved preview metadata is supplied.

**Verification boundary:** source-level static checks only. Roblox Studio UI rendering, touch/controller layout, image loading, marketplace price display, and live purchase flows have not been executed in this increment.


## Server-authoritative purchase refresh and detail preview — 2026-12-27

The shop now has an item detail surface. Server snapshots include preview image asset IDs and alt text only for items already public under the catalog visibility rules; missing artwork uses an explicit placeholder. No draft concept, synthetic asset, custom price, cart or custom checkout is exposed. Current catalog items remain Draft and have no preview IDs.

Pass purchase completion is observed on the server only. ShopService listens to the server `PromptGamePassPurchaseFinished` event, rechecks `GetPassOwnershipAsync().Owned`, and sends `ShopRefresh` only after permanent ownership is confirmed. The client does not use prompt completion as authority. Roblox's `OpenShop` API requires `PromptExternalPurchase`; the StarterPlayerScripts LocalScript currently runs outside a sandboxed container. If script sandboxing is introduced, the capability must be explicitly granted and Studio-verified.


## Individual Game Pass purchase and live-price flow — 2026-12-27

Implemented a per-cosmetic purchase path using Roblox Game Passes:

- The server snapshot exposes the GamePassId only for a catalog item that is Active, mapped bidirectionally to the exact cosmetic, and published for sale while commerce is enabled. The client then verifies live sale status and retrieves the local player's current price; the server independently rechecks sale status immediately before opening the purchase prompt.
- The client requests current pass information with `MarketplaceService:GetProductInfoAsync(passId, Enum.InfoType.GamePass)` and displays the current `PriceInRobux` for the local player. This is client-side so account-specific price optimization can be reflected. Price lookups are cached per pass for 60 seconds and fail closed when unavailable, off-sale, malformed, or mismatched.
- The detail view provides an individual purchase CTA, loading/unavailable states, and a truthful handoff message. Roblox's own purchase prompt remains the final price/confirmation surface.
- The client sends only the stable CosmeticId. The server resolves the PassId from the canonical catalog, checks commerce enablement, Active status, exact game-pass benefit mapping, profile state, and permanent ownership, then confirms the pass is currently for sale before calling `PromptGamePassPurchase`.
- Server-side purchase requests have the existing remote rate limit plus a separate five-second per-player purchase-prompt cooldown. No client-supplied price or PassId is trusted.
- The server's existing `PromptGamePassPurchaseFinished` handler still rechecks permanent ownership with `GetPassOwnershipAsync` before refreshing the shop. A free trial is not treated as permanent cosmetic ownership.
- Cosmetic purchase mapping now uses the explicit `Purchase.PassId` field, avoiding the ambiguous `ProductId` label for a Game Pass identifier.

**Current release gate remains closed:** all 18 cosmetic concepts are Draft, the game-pass catalog is empty, and `CommerceEnabled = false`. The individual purchase implementation is therefore dormant until actual Creator Hub PassIds, final grants, and approved assets are supplied. No prices or product identifiers were invented.

**Verification boundary:** source-level static checks and current Roblox Creator Hub API documentation review. No live pass ID exists to exercise price retrieval, prompt eligibility, personalized price display, or post-purchase ownership reconciliation. No Luau compiler, Roblox Studio, purchase sandbox, or automated CI test ran.


**Follow-up hardening:** purchase prompt cooldown is reserved before yielding to MarketplaceService, preventing concurrent purchase requests from racing through the prompt gate. Active temporary pass access (for example, a free trial) is explicitly rejected as a permanent cosmetic purchase entitlement; the player must obtain permanent ownership before the item is marked owned.
