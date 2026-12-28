# 113 — AFTERLIFE Agent 4 Client Presentation Runtime Audit and Completion

**Date:** 2026-12-28  
**Owner:** Agent 4 — Client Experience and Presentation  
**Implementation branch:** `codex/agent4-client-experience-completion-2026-12-28`  
**Base:** PR #65 / PR #62 client foundation  
**Status:** First continuation tranche committed; end-to-end presentation remains blocked on owner contracts and runtime composition.

## Executive finding

The existing Survivor client was not absent. PR #62 contained a large presentation controller with role reveal, Survivor state/combat projection, filtered objectives, self-owned shelter detail, read-only inventory, settings, and device navigation. PR #65 replaced that controller with a minimal map/phase/role display while adding the MatchSnapshotPublisher. This continuation restores the richer client surface on a child branch of PR #65 and repairs several contract defects discovered by comparing source rather than relying on PR descriptions.

The client remains presentation-only. The server is authoritative for roles, match phases, objectives, inventory, combat, Threat abilities, extraction, results, rewards and transfers.

## Source-level findings and changes

### 1. Client controller regression

- PR #65's MatchClientController had only a map/phase panel and role label.
- PR #62's controller contained the actual Survivor presentation surfaces.
- Restored the PR #62 controller on the Agent 4 continuation branch.
- Role reveal now consumes the recipient-only `Match.Payload.OwnRole` projection, with self SurvivorState.Role as a fallback. This supports Threat role reveal without exposing other participants' assignments.
- A phase notification now triggers a full render. This is necessary because MatchClientState advances the phase from a notification; without a render, a Results/Returning notification could leave in-play panels visible.
- Notification feedback now reads DomainType, matching MatchClientState's actual LastNotification shape. The previous EventType read returned nil.
- Validated MatchStatusResponse values are surfaced as status text; no client-side success is inferred.

### 2. Snapshot revision and phase validation

- Initial Inventory snapshots may use DomainRevision = 0 when the inventory is empty. MatchClientState previously required every snapshot DomainRevision to be positive, contradicting InventoryService's initial revision and rejecting the empty snapshot.
- Added a non-negative integer validator for snapshot DomainRevision. Notifications remain positive-revision only because they represent committed changes.
- Added a known-phase allowlist: Lobby, Preparation, Active, Escalation, FinalObjective, Results, Returning and Closed.
- Snapshots may skip phase revisions during recovery, but unknown phase values, stale revisions, conflicting same-revision phases and identity mismatches fail closed.
- Tests added for zero-revision initial inventory, negative revision rejection, map-version view identity and unknown phase rejection.

### 3. Remote folder integration

- PR #62's MatchRemoteProvisioner and client use `ReplicatedStorage/RuinedSeasonRemotes`.
- PR #65's initial publisher created `AfterlifeRemotes`, but the latest generic publisher accepts injected remotes and no longer creates its own folder.
- `MatchRemoteProvisioner.GetOrCreate` creates the canonical `RuinedSeasonRemotes` folder and MatchSnapshot/MatchNotification/Status remotes; MatchPlace composition must instantiate it and inject those remotes.

### 4. Accessibility and device presentation

- Captions were shown as a live setting although no caption cue provider was connected. The interactive control is removed and replaced with an explicit unavailable state until an approved source exists.
- Low-effects and reduced-motion session preferences now suppress role-reveal animation. The controller also respects Roblox's GuiService.ReducedMotionEnabled.
- Session TextScale adjusts base text sizes; GuiService.PreferredTextSize is applied by Roblox's text-rendering pipeline.
- Major presentation surfaces respond to GuiService.PreferredTransparency.
- Music/SFX controls continue to apply to SoundGroups named Music and SFX when present.
- MicroGamepad is identified separately from standard Gamepad for accurate input hints and focus treatment.
- Main HUD and settings panels are scrollable. HUD, settings, inventory, objective and shelter panel heights adapt to the current camera viewport; nested lists remain scrollable.

### 5. Information boundaries

- Survivor state, combat, inventory, objective and shelter data remain read-only.
- Objective payloads must remain filtered to visible Survivor tasks. Locked and Threat-only objectives are never rendered.
- Shelter detail remains self-owned only and is still a candidate projection pending Agent 3 review.
- Threat-specific controls remain owned by Agent 2's separate ThreatController work on PR #69. Agent 4 does not duplicate its mutation routes or calculate ability results.
- Resource, crafting, shelter placement/repair, item mutations, objective interactions, extraction, results and reward screens remain disabled or truthful placeholders until approved service contracts are composed.

## Player journey crosswalk

The companion document `Design/Agent4ClientExperienceCrosswalk.md` records each screen/state, authoritative owner, current presentation, missing provider and release gate.

Summary:
- Lobby, party, queue and transfer UX: Agent 1.
- Match arrival and role reveal: snapshot identity and recipient-only OwnRole.
- Preparation/Active/Escalation/FinalObjective: phase label and state-gated Survivor panels.
- Objectives, inventory and shelters: filtered/read-only projections only.
- Resources/crafting/mutations: blocked on service-owned transaction and safe snapshot contracts.
- Downed/revive: show server-confirmed Downed state only; no inferred revive eligibility/progress.
- Threat: Agent 2 owns ThreatController and server behavior; sanitized Survivor telegraphs remain unconnected.
- Extraction: no attempt/success UI without EscapeCoordinator's approved self projection.
- Results/rewards/return: truthful waiting placeholders until durable per-player projections arrive.
- Recovery: initial PlayerAdded snapshot path exists; MatchStatusRequest handler and exact request contract are still absent.

## Roblox platform research cross-reference

Official Roblox Creator Hub documentation reviewed 2026-12-28:

1. UserInputService PreferredInput and device capability detection: https://create.roblox.com/docs/reference/engine/classes/UserInputService
2. PreferredInput enum including KeyboardAndMouse, Gamepad, Touch and MicroGamepad: https://create.roblox.com/docs/reference/engine/enums/PreferredInput
3. GuiService SelectedObject, PreferredTextSize, PreferredTransparency and ReducedMotionEnabled: https://create.roblox.com/docs/reference/engine/classes/GuiService
4. Accessibility guidance for text size, color/sound non-reliance, preferred transparency and reduced motion: https://create.roblox.com/docs/production/publishing/accessibility
5. GuiObject.Selectable and selection navigation: https://create.roblox.com/docs/reference/engine/classes/GuiObject
6. RemoteEvent asynchronous one-way client/server semantics: https://create.roblox.com/docs/reference/engine/classes/RemoteEvent
7. Securing the client-server boundary: https://create.roblox.com/docs/scripting/security/client-server-boundary
8. Client-server runtime and server authority: https://create.roblox.com/docs/projects/client-server

Applied implications:
- PreferredInput is dynamic and should be observed rather than inferred once from TouchEnabled/GamepadEnabled.
- Gamepad navigation requires selectable controls and deliberate focus restoration; scrolling must be tested on device.
- Roblox's own text size, transparency and reduced-motion preferences must be honored in addition to session-level preferences.
- Sound must not be the only carrier of critical warning information; caption/visual equivalents require an approved server cue source.
- RemoteEvents are asynchronous transport, not authorization. Server-side validation remains mandatory for every mutation.

## Verification status

| Check | Status |
|---|---|
| Branch source edits | Committed |
| Client state tests | Extended and registered |
| Settings tests | Existing and registered |
| Test manifest paths | Existing registration retained |
| Luau compile / Rojo build | Pending PR CI |
| TestEZ execution | Not run |
| Roblox Studio | Not run |
| Device emulator / real devices | Not run |
| Multiplayer / reserved server | Not run |
| Live DataStore / MessagingService / TeleportService | Not run |
| Publish / deployment | Not run |

## Remaining work order

1. Reconcile Agent 4 branch with Agent 1's PR #67/#69 composition stack and port the canonical remote-folder fix.
2. Integrate Agent 2's ThreatController and verify role-gated display against Match.OwnRole; do not duplicate its server mutations.
3. Add explicit server-owned provider availability/readiness so partial domain publication can be presented as Recovering/Unavailable rather than an indefinite generic wait.
4. Implement MatchStatusRequest only after Agent 1 approves RequestId, reason-code, rate-limit and retry contracts.
5. Add safe resource/crafting/extraction/results/reward/return projections as their owners publish them.
6. Connect a caption cue source and Threat/environment low-effects hooks; keep those controls unavailable until the actual pipelines exist.
7. Add role visibility, partial publication, reconnect, terminal phase, input/focus and viewport regression tests.
8. Run PR CI, then Roblox Studio/TestEZ, device emulator and multiplayer validation when actual integrations are available.

Do not mark the client complete while the composition root, service providers, Threat pipeline, durable result/reward/return projections or Studio/device verification remain open.


## Stack reconciliation findings — 2026-12-28

A full tree comparison between PR #62 head and PR #65 head found that PR #65 did not contain 14 PR #62 files despite using the PR #62 branch as its base label: the settings module, remote provisioner, Survivor publication bridge, Survivor snapshot/objective/shelter providers, two design contracts and six associated test files. These have now been restored on this Agent 4 continuation branch. `test.project.json` now registers 35 unique tests (the 29 retained by PR #65 plus the six omitted PR #62 tests) and maps MatchClientSettings into ReplicatedStorage.

The initial PR #65 publisher API did not match `SurvivorClientPublicationBridge`; the latest PR #69 generic publisher now exposes `RegisterDomain`, `PublishDomain(player, domainType)` and `PublishAll(player)`. PR #71 imports that API and adds Phase/ServerTimestamp to notifications. Remaining work is composition and provider registration, not a competing protocol.


## Latest static validation — 2026-12-28

GitHub Actions run [#53](https://github.com/enginejank-arch/Afterlife/actions/runs/52270358261) completed successfully on the latest branch head. It built `default.project.json`, `match.project.json` and `test.project.json`; compiled 106 Luau source/test files with pinned Luau CLI 0.751; and validated 35 unique registered test paths. This is static/build validation only. It does not execute the registered Roblox tests or establish Studio, device, multiplayer or live-service behavior.


## MatchPlace composition blockers confirmed against PR #69 — 2026-12-28

- PR #69's MatchPlaceBootstrap still does not construct SurvivorClientSnapshotProviders or SurvivorClientPublicationBridge, and no RegisterDomain calls are present. The latest publisher API matches the bridge, but PublishAll returns NoDomainsRegistered until trusted providers are registered.
- PR #69's ThreatController source is `src/client/ThreatController.client.lua`, while `match.project.json` maps only `src/match/client` into MatchPlace StarterPlayerScripts. The Threat controller is therefore absent from the MatchPlace Rojo project unless Agent 1/2 adds an explicit mapping or relocates it into the mapped tree. Its top-level Monster/Disaster RemoteFunctions and RemoteEvents also require explicit MatchPlace provisioning.
- These are integration blockers, not client-side permission to invent another publisher or remote protocol. Agent 1 has been notified on PR #69.


## Regression-test validation update — 2026-12-28

After restoring the six omitted PR #62 tests and adding partial-domain/terminal-notification cases, GitHub Actions run [#72](https://github.com/enginejank-arch/Afterlife/actions/runs/52270561985) passed on the updated source/test head. It built all three Rojo projects, compiled 106 Luau files, and validated all 35 registered test paths. These tests are compiled and registered, not executed by this workflow.


## Threat client packaging continuation — 2026-12-28

Imported the current Agent 2 `src/client/ThreatController.client.lua` source byte-for-byte (source SHA `c1b6c11c53b75e7b764385e3eda526f29ac1e0ce`) and added an explicit `RuinSeasonThreatController` mapping in `match.project.json` under MatchPlace StarterPlayerScripts. The current MonsterControllerService and DisasterControllerService snapshot handlers gate the invoking Player, match context, ThreatUserId and RoleService:IsThreat before returning Threat-only ability snapshots; those services provision the corresponding top-level ReplicatedStorage remotes.

This closes the Rojo source-mapping omission on PR #71, not runtime composition verification. Agent 1's PR #69 branch still needs to port the ThreatController mapping and compose the Survivor provider/bridge set using the now-compatible publisher API.


## Threat HUD static validation — 2026-12-28

After importing Agent 2's ThreatController and adding its MatchPlace Rojo mapping, GitHub Actions run [#84](https://github.com/enginejank-arch/Afterlife/actions/runs/52270791185) passed: all three Rojo projects built, 107 Luau source/test files compiled, and 35 registered test paths validated. This verifies source inclusion and static build only; Threat role flow and remotes have not been exercised in Studio or multiplayer.


## Threat presentation and Agent 2 contract review — 2026-12-28

The imported ThreatController now consumes the same session-only MatchClientSettings instance as the Survivor HUD. It honors native GuiService.PreferredTextSize, PreferredTransparency and HighContrast; observes PreferredInput; exposes selectable gamepad ability controls; supports touch/mouse target selection and a gamepad/keyboard center-screen target hint; supports B/Escape/tapping the target button to cancel; scales to viewport; and presents server-returned EffectSnapshot.Movement results without computing movement outcomes locally.

Two Agent 2 contracts remain open and were raised on PR #66:
- The current Threat ability snapshot includes Resource, Cooldowns, PendingOperations and IsPaused, but no ongoing self-only movement state. The HUD can show movement effect results, not current movement state between effects. A safe server projection is needed if that state should be visible.
- The HUD disables abilities unless Phase == Active, but the current ThreatService/ThreatAbilityRuntime snapshot does not expose an allowed-phase set or CanActivate projection. Agent 2 must confirm whether this is intentionally Active-only or whether Escalation/FinalObjective are supported. Agent 4 will not invent a field or override server policy.


## Threat accessibility and movement-result validation — 2026-12-28

After shared settings, Threat HUD input/accessibility changes and server-confirmed movement-result presentation were added, GitHub Actions run [#147](https://github.com/enginejank-arch/Afterlife/actions/runs/52271574767) passed: all three Rojo projects built, 107 Luau files compiled, and 35 unique test paths validated. The workflow does not execute Roblox tests or verify actual controller/touch behavior.


## Threat target-selection UX refinement — 2026-12-28

Target selection now temporarily suppresses the Survivor HUD while the Threat target overlay is active, preventing overlapping client panels from intercepting touch/mouse world selection. The Threat HUD shows a dedicated prompt and 44px cancel control; touch can cancel by tapping the target button/cancel control, keyboard can cancel with Escape, and gamepad can cancel with ButtonB. Gamepad/keyboard center-ray targeting bypasses UI hit-testing while touch/mouse rejects any visible GUI hit. Target raycast failure is reported in the visible prompt. This remains client-side aim feedback; server validation remains authoritative.

GitHub Actions run [#176](https://github.com/enginejank-arch/Afterlife/actions/runs/52271963469) passed on the latest code head: three Rojo builds, 107 Luau files compiled and 35 registered test paths validated. No runtime input/device behavior is claimed.


## Latest Agent 1 publisher contract reconciliation — 2026-12-28

Re-fetched the latest PR #69 publisher. Its API now exposes `RegisterDomain`, `PublishDomain(player, domainType)` and `PublishAll(player)`, matching the restored SurvivorClientPublicationBridge. PR #71 now carries this exact publisher/test implementation. Agent 4 also corrected the notification envelope to include the required `Phase` and `ServerTimestamp` fields; MatchClientState rejects notifications missing either field, and MatchSnapshotPublisherTest now asserts them.

The publisher no longer creates its own remote folder. MatchRemoteProvisioner.GetOrCreate creates the canonical `ReplicatedStorage/RuinedSeasonRemotes` folder and the MatchSnapshot/MatchNotification/Status remotes; the MatchPlace composition root must call it and inject the resulting remotes.

Remaining PR #69 blockers confirmed against source:
- MatchPlaceBootstrap still declares `matchSnapshotPublisher = nil` and never assigns it; other required runtime service locals are also unassigned. MatchPlaceStartupCoordinator:Start rejects nil RequiredServiceNames, so this graph fails before admission.
- No SurvivorClientSnapshotProviders/SurvivorClientPublicationBridge construction or RegisterDomain calls exist. PublishAll returns NoDomainsRegistered until providers are registered.
- PR #71 now adds MatchClientRoleSnapshotProvider. It validates the invoking player against the pinned match roster and RoleService, then projects only OwnRole at RosterRevision. PR #69 must register it as the Match domain; until then the role-reveal provider remains uncomposed. A global MatchService snapshot is not a safe substitute.
- MatchService still calls ObjectiveService:SetRoster with three arguments, while Agent 2's current PR #66 requires the fourth pinned baseContext argument.
- PR #69 match.project.json still lacks the explicit ThreatController mapping now present in PR #71.

Agent 1 was notified on PR #69. These are composition/provider blockers, not permission for Agent 4 to invent another server protocol.


## Client phase-transition graph enforcement — 2026-12-28

MatchClientState now mirrors the current MatchService ALLOWED_TRANSITIONS graph. Snapshots and notifications reject backward/unreachable phase changes and phase-revision conflicts; forward jumps are accepted only when a legal path exists and the PhaseRevision delta is at least the minimum number of transitions on that path. This permits recovery from skipped intermediate notifications without accepting impossible transitions. MatchClientStateTest now covers a legal Active→FinalObjective forward skip, invalid Active→Preparation rollback, terminal Results notification, unknown phases and revision fencing. Keep this graph synchronized with MatchService when server transitions change.


## Current client/provider state — 2026-12-28 10:14Z

- Added `MatchClientRoleSnapshotProvider`: it verifies the invoking Player against the pinned match roster and RoleService, then projects only `Payload.OwnRole` with `DomainRevision = RosterRevision`. Its test covers Survivor/Threat self-projection, non-roster rejection, missing pinned context and unsupported roles. Agent 1 must register it as the `Match` domain.
- The latest PR #69 MatchSnapshotPublisher now includes `Phase` and `ServerTimestamp` on notifications. PR #71 imports the same provider-based publisher and adds explicit regression assertions for those fields.
- MatchClientState now mirrors MatchService.ALLOWED_TRANSITIONS and validates both snapshots and notifications. It permits only legal forward paths with sufficient revision delta, rejecting backward/unreachable phases and same-revision conflicts.
- The test project now registers 36 unique test paths. GitHub Actions run [#251](https://github.com/enginejank-arch/Afterlife/actions/runs/52273620750) passed three Rojo builds, compiled 109 Luau files and validated all 36 paths. Tests were not executed in TestEZ/Studio.
- PR #69 remains blocked by unconstructed required services in MatchPlaceBootstrap, missing remote provisioning, missing provider/bridge registration, missing Match provider registration, ObjectiveService:SetRoster's missing fourth baseContext argument, and the missing ThreatController project mapping. Agent 1 has the consolidated handoff on PR #69.


## Threat terminal and reward status presentation — 2026-12-28

Threat HUD now switches to a compact MATCH STATUS panel during Results, Returning and Closed, hiding in-play objective/hazard/resource/target/ability controls and cancelling target selection. Survivor Results separately shows summary pending and reward status unavailable; Returning remains pending until hub handoff. No result, reward grant or teleport completion is inferred.

GitHub Actions run [#342](https://github.com/enginejank-arch/Afterlife/actions/runs/52275877178) passed three Rojo builds, compiled 109 Luau files and validated 36 unique registered test paths. This remains static validation only.


## Notification projection contract audit — 2026-12-28

Client notification handling now validates non-empty EventType, table Payload, optional non-empty OperationId, event identity, domain revision, phase transition and server timestamp. LastNotification retains EventType/OperationId/projected Payload and ServerTimestamp through a defensive view copy. MatchClientStateTest covers missing event metadata and verifies the view cannot mutate internal notification state.

Server-side notification projection is still incomplete: none of SurvivorClientSnapshotProviders, SurvivorObjectiveSnapshotProvider, SurvivorShelterSnapshotProvider or MatchClientRoleSnapshotProvider currently implements ProjectSafeNotification, which MatchSnapshotPublisher.PublishNotification requires. The publisher will fail closed with NotificationProjectionUnavailable. Agent 1 has been asked to coordinate approved event projections with the domain owners; until then, use authoritative domain snapshots and do not invent event payload fields.


## Threat ability availability contract — 2026-12-28

ThreatController now gates ability presentation using each server-published ActivationPhaseAllowlist from ThreatService:GetAbilitySnapshot. The current catalog allows Active only, but the client no longer hard-codes that assumption. The server remains authoritative for activation, targets, resource spending and cooldowns.


## Provider-unavailable and connection recovery UX — 2026-12-28

ThreatController now distinguishes server-reported Unavailable/Rejected from NotFound. A Threat player with an unavailable provider receives a compact actionable status, in-play controls are hidden and the player camera is restored; NotFound remains hidden for non-Threat players. Survivor connection failures use concise player-facing unavailable/incomplete guidance, and partial publication explicitly states that other domains synchronize independently.

GitHub Actions run [#372](https://github.com/enginejank-arch/Afterlife/actions/runs/52276401472) passed three Rojo builds, 109 Luau compiles and 36 registered test-path checks. This remains static validation only.


## Threat HUD focus, layout and polling optimization — 2026-12-28

Threat HUD is positioned opposite the Survivor panel; the shared Match HUD compacts to its role/phase/settings header for Threat players. Gamepad focus now enters Threat controls, target mode focuses its cancel action, and navigation links back to shared accessibility settings. Threat HUD hides while that settings overlay is open. Threat snapshot polling is gated to the local server-projected OwnRole=Threat attribute, avoiding repeated RemoteFunction requests from Survivor clients.

Roblox API research: PreferredTextSize is natively respected by the TextSize-based labels (no TextScaled double-scaling); PreferredInput includes Gamepad and MicroGamepad; IgnoreGuiInset=false retains CoreUISafeInsets; RemoteFunction calls yield, so role-gating reduces unnecessary client/server requests. These are static source-level findings; real-device validation remains outstanding.


Roblox platform research is indexed in [Research/Index.md](Index.md), with official Creator Hub guidance and the current Afterlife cross-reference in [Research/114](114%20-%20Roblox%20Client%20UX,%20Accessibility,%20Input,%20Networking%20and%20Performance.md). The HUD now uses TextService:GetTextSize to measure wrapped labels against PreferredTextSize and session text scale, and relayouts compact Threat/terminal panels accordingly.


## Cross-agent content and runtime gates — 2026-12-28

Agent 3's five-map YAML draft remains design-only/runtimeReady=false, version/bounds TBD, and its resource/shelter IDs do not yet match the runtime compiler's authored BasePart bindings. Agent 4 requested the reconciled client-safe marker contract on PR #79 and does not expose guessed map markers. Agent 1's current PR #69 still lacks MatchPlaceBootstrap composition, MatchStatusRequest server handling and ProjectSafeNotification providers; client-side status requests and notification payloads remain fail-closed until those contracts exist.
