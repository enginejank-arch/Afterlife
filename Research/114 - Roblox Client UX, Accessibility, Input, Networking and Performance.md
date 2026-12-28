# Roblox Client UX, Accessibility, Input, Networking and Performance Research

**Research date:** 2026-12-28  
**Scope:** Ruin Season / AFTERLIFE client presentation, MatchPlace HUDs, Threat controls, device support and server-client boundaries.  
**Primary sources:** Roblox Creator Hub documentation linked below. The implementation conclusions are cross-referenced against the current MatchClientController, ThreatController, MatchClientState and Agent 1/2 server contracts.

## Verified platform guidance

### Text accessibility and layout

- Roblox exposes the player's preferred text-size setting through `GuiService.PreferredTextSize`. Treat it as an accessibility input, not a decorative preference.
- `TextScaled` is not a substitute for user-controlled text sizing. Keep explicit `TextSize` values and use wrapped labels.
- Use `TextService:GetTextSize()` to measure the rendered text at the available width and recalculate label height/positions when the preferred text size or session text scale changes.
- Avoid fixed one-line labels for dynamic status, objective, inventory and error text. Text wrapping, measured height and a scrollable container are safer than clipping.
- Roblox also exposes preferred transparency and reduced-motion preferences. Session-level settings must change the actual presentation behavior, not merely the displayed toggle.

### Input and gamepad navigation

- `UserInputService.PreferredInput` reports the player's preferred input family and can change while the experience is running. The current PreferredInput enum includes Touch, Gamepad, KeyboardAndMouse and MicroGamepad.
- Subscribe to preference changes and update hints/focus; do not infer the active device only from the last input event.
- Gamepad UI navigation uses selectable GuiObjects and `GuiService.SelectedObject`. Explicit `NextSelectionUp/Down/Left/Right` links are useful where separate ScreenGuis need intentional navigation.
- Controller scrolling must be tested with actual focus navigation and scrollable containers, not inferred from mouse-wheel behavior.
- The Threat HUD now gates snapshot polling on the local server-projected OwnRole=Threat attribute, positions opposite the Survivor panel, and links gamepad focus back to the shared accessibility settings control.

### Safe areas and responsive layout

- Keep interactive HUD content inside the Core UI safe area. The current ScreenGuis use `IgnoreGuiInset = false`, preserving the standard safe inset behavior.
- Responsive layout must account for viewport width and height, safe areas, touch targets, scrolling and preferred text size together.
- Use a compact phase/status surface for terminal states and role-specific layouts rather than leaving large empty in-play panels visible.
- Do not assume a desktop-sized panel can be scaled proportionally and remain readable on narrow portrait screens.

### Client/server boundaries and physics ownership

- Client input, aim hints, local targeting previews and presentation state are not authoritative.
- Roblox network ownership can allow a client to simulate physics for its character or other assemblies. Server systems must validate movement, interactions, hit results, target eligibility and transactions rather than trusting client-side positions or outcomes.
- Client presentation may reflect server-published phase allowlists, cooldown/resource snapshots and safe target feedback, but it must not decide that an ability hit, an escape, a purchase, an objective or a reward succeeded.
- The client must not expose another participant's private state or hidden Threat information.

### Remote communication and reliability

- RemoteEvents are the normal asynchronous event channel. RemoteFunctions yield the caller until a response is returned; avoid frequent polling from every player.
- The Threat snapshot RemoteFunction is now called only when the local server-projected role is Threat, preventing Survivor clients from repeatedly issuing Threat snapshot requests.
- Remote payloads are untrusted at the server boundary. Validate player identity, role, phase, revision, operation identity, target and transaction semantics on the server.
- Revision fencing, phase fencing, duplicate suppression and defensive copies remain necessary for stale snapshots, reconnects, partial domain publication and independently published domains.
- Do not use an unreliable event for match outcomes, inventory transactions, rewards, extraction or other state that must not be lost.

## Afterlife implementation cross-reference

| Platform guidance | Current client application | Remaining validation |
|---|---|---|
| Preferred text size and measured layout | TextService-based dynamic HUD label measurement; wrapped text; session TextScale; native PreferredTextSize | Verify Largest text preference on narrow mobile screens |
| Preferred input families | Touch, keyboard/mouse, Gamepad and MicroGamepad hints/focus | Real controller and TV/remote testing |
| Gamepad focus | Explicit Threat controls focus and settings navigation; selectable scrolling controls | Studio gamepad/controller emulator and hardware |
| Safe areas | ScreenGui IgnoreGuiInset=false | iOS/Android cutout and safe-area testing |
| RemoteFunction cost | Threat snapshot polling only for own Threat role | Profile server request volume in multiplayer |
| Server authority | Ability phase allowlists and safe snapshots are presentation-only; server owns activation/outcomes | Verify Agent 1/2 live runtime composition |
| Partial publication | Match snapshot message explicitly says other domains synchronize independently | Add server readiness/status request contract |
| Recovery | Friendly unavailable/pending/rejoin guidance | Verify reconnect and session-loss flows in Studio |

## Current contract gaps

- Agent 1 still needs to compose MatchPlaceBootstrap, register approved snapshot providers and implement the MatchStatusRequest server handler. The client listens for MatchStatusResponse but does not send a speculative request.
- No current domain provider implements ProjectSafeNotification; MatchSnapshotPublisher.PublishNotification remains fail-closed until approved projectors exist.
- Agent 2 still needs to publish ongoing self-only Threat movement state if the gameplay contract requires it. The current HUD presents movement effect results only.
- Agent 3's five-map YAML manifests currently declare design-only/runtimeReady=false and contain TBD version/bounds plus resource/shelter identity mismatches against runtime compilers. The client must not consume them until runtime-valid, version-pinned, client-safe marker references are supplied.
- Resource, crafting, shelter mutation, extraction, results/rewards and return surfaces remain constrained by missing approved server providers/transactions. The client intentionally does not fabricate or enable those operations.

## Official Roblox Creator Hub sources

- [Accessibility](https://create.roblox.com/docs/ui/accessibility)
- [Gamepad input and UI navigation](https://create.roblox.com/docs/ui/gamepad)
- [PreferredInput enum](https://create.roblox.com/docs/reference/engine/enums/PreferredInput)
- [UserInputService](https://create.roblox.com/docs/reference/engine/classes/UserInputService)
- [GuiService](https://create.roblox.com/docs/reference/engine/classes/GuiService)
- [ScreenGui](https://create.roblox.com/docs/reference/engine/classes/ScreenGui)
- [ScrollingFrame](https://create.roblox.com/docs/reference/engine/classes/ScrollingFrame)
- [Remote events and callbacks](https://create.roblox.com/docs/scripting/events/remote)
- [Network ownership](https://create.roblox.com/docs/physics/network-ownership)
- [UI performance](https://create.roblox.com/docs/performance-optimization/design)

**Verification note:** This research is documentation review and source-level cross-reference. It does not constitute Studio, device, controller hardware, multiplayer load or live-service validation.
