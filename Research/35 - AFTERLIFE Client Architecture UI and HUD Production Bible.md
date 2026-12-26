# 35 - AFTERLIFE Client Architecture, UI and HUD Production Bible

**Prepared:** 2026-12-26  
**Status:** Research/specification. No client implementation or visual direction is approved by this document.  
**Purpose:** Define the missing client-side foundation for AFTERLIFE without moving authority away from the server.

## 1. Verified repository baseline

- `default.project.json` maps `src/server` to ServerScriptService.
- `match.project.json` maps the server Services folder and MatchPlace bootstrap.
- The current repository tree contains no `src/client`, `src/shared`, HUD, menu, input controller, camera controller or animation presentation modules.
- `WaitingRoomServer` creates `AfterlifeRemotes/LobbyRequest` (RemoteFunction) and `LobbyNotification` (RemoteEvent). The client-side consumers do not yet exist in the repository.
- The README describes a substantial server foundation but explicitly says the complete MatchPlace runtime is not integrated.

This is a source-tree observation, not proof that no unpublished Studio assets exist.

## 2. Recommended source and runtime architecture

Proposed, subject to owner approval:

```text
src/
  server/
    Services/
    Bootstrap/
  client/
    Bootstrap.client.lua
    Controllers/
      LobbyController.lua
      MatchHudController.lua
      ObjectiveController.lua
      InteractionController.lua
      InputController.lua
      CameraController.lua
      AudioController.lua
      AnimationController.lua
      AccessibilityController.lua
    UI/
      Components/
      Screens/
      Themes/
  shared/
    Types/
    Constants/
    Contracts/
    Presentation/
```

Rojo mapping proposal:
- Server-only modules remain under ServerScriptService.
- Client entry points map to StarterPlayerScripts or StarterGui deliberately.
- Shared modules contain only public schemas, presentation constants and safe types. Never put secrets, authoritative economy state or server-only logic in ReplicatedStorage.
- UI instances may be created in code or authored in Studio. Choose one primary source-of-truth per screen; avoid competing generated and hand-authored copies.
- Add the new mapping only after the owner approves the layout and the first client vertical slice is ready.

## 3. Client responsibilities and forbidden authority

The client may:
- Read server snapshots and render them.
- Capture input and translate it into action requests.
- Play local animations, camera effects, UI transitions and non-authoritative audio.
- Predict cosmetic feedback when it can be corrected safely.
- Maintain transient screen state such as selected tab or open panel.

The client must not decide:
- Role assignment, match membership or phase.
- Damage, hit validity, health, death or revive eligibility.
- Objective progress or completion.
- Inventory ownership, resource balances, crafting success or shelter ownership.
- Purchases, rewards, progression, escape success or win/loss outcomes.

Every request is an intent. The server validates identity, role, match, phase, distance, line of sight, cooldown, resource requirements, action limits and replay/idempotency rules before committing.

## 4. Screen inventory

### A. Lobby / Waiting Room

Required information:
- Current lobby identity and privacy.
- Host identity and host-only actions.
- Roster, ready state and player count.
- Map vote choices and current tally where disclosure is fair.
- Invite, leave, privacy and start controls.
- Minimum/maximum player constraints.
- Clear waiting, start-locked, transfer-pending, failed and retry states.

Rules:
- Never display Start as successful until the server accepts the request.
- Prevent double-submit while a request is pending.
- Treat server snapshots as authoritative and revision-aware.
- A lost notification must not permanently desynchronize the UI. Refresh with a snapshot.
- Do not reveal private lobby information to non-members.
- Use a clear empty/error/loading state rather than blank panels.

### B. Survivor match HUD

Priority hierarchy:
1. Immediate actionable danger or interaction.
2. Current primary objective and its state.
3. Team/roster status that is approved and tactically useful.
4. Health/injury, resources and inventory only after their rules are approved.
5. Secondary status and optional information.

Potential components:
- Objective title, concise next step and progress.
- Contextual interaction prompt.
- Input glyph that changes with PreferredInput.
- Team status panel, only if it improves coordination.
- Match phase/time indicator.
- Resource slots after inventory design is approved.
- Subtle threat warning layer with fair, non-spoiling cues.
- Settings and accessibility entry point.

### C. Threat HUD

Potential components:
- Role identity and current phase.
- Threat objective and available actions.
- Cooldown/charge state.
- Ability explanation and input hints.
- Target/objective context.
- Clear disabled states and reasons.

Do not expose survivor-only private information or create information asymmetry beyond the approved design.

### D. Shared screens

- Loading and joining.
- Preparation / active / escalation / final objective.
- Objective update and completion.
- Match results and reward summary.
- Reconnecting, transfer pending, admission failure.
- Settings, controls, accessibility and audio.
- Tutorial and contextual help.

## 5. Layout and input engineering

Official guidance:
- [Roblox UI overview](https://create.roblox.com/docs/ui)
- [Adaptive design guidelines](https://create.roblox.com/docs/production/publishing/adaptive-design)
- [Cross-platform development](https://create.roblox.com/docs/projects/cross-platform)
- [Input](https://create.roblox.com/docs/input)
- [ScreenGui reference](https://create.roblox.com/docs/reference/engine/classes/ScreenGui)
- [ScreenInsets reference](https://create.roblox.com/docs/reference/engine/enums/ScreenInsets)
- [HUD meter tutorial and safe areas](https://create.roblox.com/docs/tutorials/use-case-tutorials/ui/create-hud-meters)

Implementation checklist:
- Use `ScreenInsets = CoreUISafeInsets` for important interactive content unless a specific screen has a justified alternative.
- Use `None` only for intentionally full-bleed, non-interactive backgrounds that may safely sit behind cutouts/core UI.
- Prefer scale-based sizing, constraints, AnchorPoint and layout containers over fixed pixel positioning.
- Use UIListLayout/UIGridLayout and UI sizing constraints where they reduce brittle manual placement.
- Use PreferredInput / Input Action System to adapt control hints and touch UI.
- Respect device safe areas, Roblox top bar, thumb zones and controller focus navigation.
- Avoid tiny touch targets, dense text, hover-only interactions and color-only status encoding.
- Provide keyboard, gamepad and touch paths for every essential action.
- Test portrait and landscape phone layouts, tablets, desktop aspect ratios, console safe areas and text scaling.
- Support reduced motion where practical; avoid rapid flashes and excessive camera shake.
- Make audio-independent visual cues for every critical sound cue.

## 6. UI component contracts

Each component should have:
- A clear owner/controller.
- Inputs from a typed, read-only snapshot.
- Explicit loading, empty, success, disabled and error states.
- A single event path for user intent.
- No hidden gameplay mutation.
- Cleanup for event connections and tweens.
- A small visual regression checklist.

Suggested reusable components:
- StatusPill
- ObjectiveCard
- ProgressMeter
- InteractionPrompt
- PlayerStatusRow
- AbilityCard
- CooldownIndicator
- MapVoteCard
- LobbyRoster
- TransferStatus
- ResultsSummary
- InputGlyph
- ConfirmationDialog
- Toast/Announcement

Avoid building a universal component framework before two or more screens actually need the same component.

## 7. Remote and snapshot contract

Existing lobby contract:
- Request: `AfterlifeRemotes/LobbyRequest` RemoteFunction.
- Notification: `AfterlifeRemotes/LobbyNotification` RemoteEvent.
- Server returns structured success/data/reason responses.
- Client must handle failure, timeout-like stalls, stale snapshots and duplicate clicks.

Recommended client controller behavior:
1. Subscribe to notifications before requesting initial state.
2. Request a fresh snapshot.
3. Apply notifications only if their revision is newer than the local revision.
4. On gaps or invalid payloads, request a full snapshot.
5. Keep the UI in a safe pending state while requests are outstanding.
6. Disconnect listeners when the screen/controller is destroyed.

For match gameplay, prefer event-based state updates for one-way notifications and reserve RemoteFunctions for cases that truly require a response. UnreliableRemoteEvents are only for replaceable, non-critical high-frequency presentation data, never objective completion or rewards.

## 8. Accessibility and usability test matrix

| Dimension | Minimum checks |
|---|---|
| Input | Touch, mouse/keyboard, gamepad |
| Display | Small phone, large phone, tablet, desktop, TV |
| Orientation | Portrait where supported, landscape |
| Readability | Smallest supported viewport, text scale, contrast |
| Color | Color-vision deficiency, grayscale, color-independent labels |
| Motion | Reduced motion, no flashing, camera comfort |
| Audio | Muted gameplay remains understandable |
| Network | 50–150 ms simulated one-way delay, packet delay/loss where testable |
| State | Empty, loading, stale, denied, retry, success, disconnect |

Acceptance criteria:
- A first-time player can identify their role, current objective and next action without external explanation.
- Every critical button has an unambiguous enabled/disabled/pending state.
- No essential UI is hidden behind Roblox core UI or device cutouts.
- No client-only value is displayed as confirmed server truth.
- Every important state has a visible explanation and, where appropriate, an accessible audio cue.

## 9. Implementation sequence

1. Approve source mapping and UI visual direction.
2. Implement one lobby screen using existing lobby snapshots/remotes.
3. Test revisions, reconnect, duplicate input and privacy.
4. Build shared component primitives only where reuse is proven.
5. Add match phase and objective HUD after MatchPlace runtime contracts are integrated.
6. Add survivor and threat HUD variants after abilities and resource rules are approved.
7. Add accessibility, device matrix and visual regression checks.
8. Only then polish transitions and decorative motion.

## 10. Later ideas backlog

- Contextual interaction wheel, only if a simple prompt cannot scale.
- Diegetic objective compass or landmark guidance.
- Dynamic threat cue intensity tied to validated threat state.
- Optional low-motion HUD mode.
- Controller-first radial selection for non-critical inventory.
- Spectator/results recap with objective contribution.
- Tutorial overlays that disappear permanently after demonstrated mastery.

All are hypotheses to prototype, not approved features.
