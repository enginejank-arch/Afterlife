# Shop Preview Asset Authoring Guide

**Project:** Ruined Season  
**Status:** Implementation contract; no preview assets approved  
**Runtime folder:** `ReplicatedStorage.ShopPreviewAssets`  
**Asset key:** exact stable `CosmeticId`

## 1. Purpose

Provide safe, deterministic client-only preview assets for the Junction Outfitter & Exchange. This guide describes how approved preview assets are authored and consumed. It does not approve any cosmetic concept, model, texture, accessory, animation, or sale listing.

## 2. Supported asset forms

Each direct child of `ReplicatedStorage.ShopPreviewAssets` must be named with the exact catalog `CosmeticId`.

### Model — static 3D preview

Use a `Model` for a complete static presentation, including Threat silhouettes, outfit mannequins, profile props, or other cosmetics that cannot be safely attached to the player's current avatar.

Requirements:
- Include only the geometry, approved textures/materials, and visual components required for the preview.
- Include a sensible pivot and a nonzero bounding box.
- Do not include scripts, LocalScripts, tools, remotes, prompts, click detectors, gameplay hitboxes, or runtime controllers.
- Keep the model within a reasonable authored scale; avoid huge hidden bounds that break camera framing.
- Preview geometry must not imply gameplay capability or power that the cosmetic does not grant.

### Accessory — local Survivor avatar try-on

Use an `Accessory` only for a wearable item intended for a Survivor-compatible avatar. The client will:
1. Clone the local player's current character.
2. Require a Humanoid and a Handle Attachment.
3. Require an Attachment with the same name on the cloned avatar.
4. Attach a cloned Accessory to that clone and display it inside a local ViewportFrame.

Requirements:
- The catalog entry must explicitly declare `Compatibility.Survivor = true`.
- The accessory Handle must contain the correct named Attachment for the supported avatar rig.
- Provide and test the supported rig type(s), including R6/R15 if both are intended.
- Use a single clean Handle with correct attachment orientation and bounds.
- Do not use scripts, animation controllers, prompts, click detectors, or gameplay logic.
- If no matching attachment exists or the avatar cannot be cloned, the UI falls back to the approved image/placeholder. It must not attempt to force an attachment.

Accessory try-on is preview-only. It never equips the item, writes inventory, changes profile data, or changes the live character. It does not currently support full clothing/outfit replacement, Threat rig try-on, or emote animation playback.

## 3. Client safety boundary

The active ShopController clones supported assets into a local `ViewportFrame` / `WorldModel`. It removes script and interactive descendants, anchors preview geometry, disables collision/touch/query where available, and creates a local camera.

Preview assets must never be parented to `Workspace`, attached to the live character, or sent to the server. The server's catalog snapshot remains authoritative for ownership, compatibility, lifecycle and equip state.

## 4. Presentation fallback order

1. Local Model or eligible Accessory asset keyed by CosmeticId.
2. Approved catalog preview image and AltText.
3. Explicit unavailable placeholder.

A missing preview asset is not a reason to expose a Draft listing or to block the shop panel. Do not use placeholder art as proof that a final asset is approved.

## 5. Approval packet

Before an asset is placed in the runtime folder, record:
- CosmeticId and display name.
- Asset owner, provenance, license/rights and approval record.
- Asset type (Model or Accessory), supported rig(s), and scale/pivot review.
- Compatibility/slot mapping and confirmation that no gameplay effect is present.
- Preview image, AltText and localization/accessibility review.
- Performance budget, texture/material review and Studio test evidence.
- Reviewer and version/hash so the preview can be reproduced.

## 6. QA checklist

- [ ] Asset name exactly matches an existing stable CosmeticId.
- [ ] Catalog entry is approved for public presentation; Draft concepts remain hidden.
- [ ] No scripts, remotes, prompts, click detectors, tools or gameplay logic are included.
- [ ] Model bounds and camera framing are readable on desktop and mobile.
- [ ] Accessory attachment names/orientation match each supported avatar rig.
- [ ] Failed/missing attachment uses the safe image/placeholder fallback.
- [ ] Try-on does not mutate the live character, profile, inventory or equipped state.
- [ ] Closing details, switching items, refreshing catalog and respawning clean up local preview clones.
- [ ] No preview clone is parented to Workspace or replicated to other players.
- [ ] Studio tests cover R6/R15, no-character, malformed asset, and mobile viewport cases.

## 7. Current state

The runtime folder is mapped by `default.project.json`, but no final Model or Accessory assets are currently approved or supplied. All 18 planning catalog entries remain Draft and hidden. This guide is a future asset-authoring contract, not a statement that assets or production QA are complete.


### Runtime attachment verification

The current client implementation validates that the Accessory Handle is a BasePart and that a same-named Attachment exists on the cloned avatar. It calls `Humanoid:AddAccessory()` on the clone, verifies that the accessory is parented to the clone and has an Accessory Weld, and attempts `Humanoid:BuildRigFromAttachments()` if the client-side weld is missing. If a valid weld still cannot be confirmed, the preview clone is destroyed and the image/placeholder fallback is used. This is a defensive runtime path; Studio testing on each approved rig remains mandatory.


## Roblox API references

- [Humanoid:AddAccessory](https://create.roblox.com/docs/reference/engine/classes/Humanoid#AddAccessory) — attachment matching and the client-side weld caveat; the implementation verifies the resulting weld and attempts `BuildRigFromAttachments()` on the clone when necessary.
- [WorldModel](https://create.roblox.com/docs/reference/engine/classes/WorldModel) — local ViewportFrame character/model presentation and lifecycle considerations.
