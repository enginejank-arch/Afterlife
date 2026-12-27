# Junction Outfitter & Exchange — Shop Implementation Status

**As of:** 2026-12-27  
**Repository branch:** `feature/ruined-season-junction-shop-v1`  
**Status:** First shop increment implemented; storefront and live commerce remain gated.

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
4. When an approved pass-backed catalog entry exists and both commerce gates are enabled, the client can hand the player to Roblox's native Shop surface.
5. The server remains responsible for permanent ownership checks and equip eligibility; a client prompt-completion event is not proof of a durable grant.

The current integration is a native Roblox Shop handoff, not a custom multi-item checkout. No custom cart or order service exists. Do not create a cart that implies bundled checkout, reserve stock, or an order confirmation state without an approved product model and a supported purchase flow. For pass purchases, refresh server-owned entitlement state after the platform prompt and show ownership only when the server confirms it.

## Required gates before a real listing can be activated

For each SKU, supply and review:
- stable CosmeticId and immutable ProductKey/Pass mapping;
- actual Creator Hub PassId or Developer ProductId and current platform price;
- approved cosmetic benefit and grant-definition version;
- final asset, preview, rig/compatibility, creator ownership, and licensing/provenance;
- category, customer-facing name and description, availability state, and retirement/recovery behavior;
- support/refund/revocation handling and product kill-switch behavior.

Before enabling commerce, also close the existing P0 persistence gaps documented in Research/72: receipt payload/catalog/grant fingerprints, profile lease fencing, and per-user ordered mutation. Confirm one receipt authority across all places. The current monetization catalog is empty, so no checkout can be completed from this custom shop today.

## Implementation verification boundary

The current branch contains source implementation and static review records. The latest recorded shop increment explicitly reports no Luau analysis, automated test execution, Roblox Studio execution, purchase sandbox test, runtime verification, or publishing. GitHub Actions/status lookups for the previously inspected shop PR head returned no workflow runs or status checks. Do not describe these as passed.

The repository's prior README development policy did not include an automated test runner. The current task requests critical behavior tests; before adding a framework, identify and approve a runner that can execute Luau in CI. At minimum, cover catalog visibility under both commerce states, owned-item visibility, retired-owned visibility, permanent pass ownership versus trial access, profile gating, remote schema rejection, rate limits, and equip compatibility.

## Next implementation increments

1. Add a tested catalog publication validator and explicit product metadata contract (including preview and price sourced from approved platform data).
2. Add item detail/preview presentation once final preview assets exist.
3. Select a supported purchase UX: native Roblox Shop/pass prompts or a separately approved product flow. Do not promise a cart unless that flow supports one.
4. Add post-prompt server entitlement reconciliation and truthful pending/success/error messaging.
5. Add and run Luau tests, then Studio/device and purchase-sandbox verification before opening the commerce gate.
