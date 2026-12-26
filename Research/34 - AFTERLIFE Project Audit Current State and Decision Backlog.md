# 34 - AFTERLIFE Project Audit, Current State and Decision Backlog

**Audit date:** 2026-12-26  
**Repository:** enginejank-arch/Afterlife  
**Branch:** main  
**Latest inspected commit:** d0e51133e5010286eaece843f8d210489e674b79  
**Status:** Repository and research audit only. No Roblox Studio runtime execution or production verification was performed in this pass.

## 1. Executive checkpoint

AFTERLIFE is a Roblox asymmetric multiplayer survival-horror project. The repository has a meaningful server-side foundation, but its own README correctly states that it is not a complete or production-ready V1.

The repository is also the primary research vault. The GitHub integration has read/write access to the private repository. This is a GitHub-backed vault workflow, not a direct live connection to the user's local Obsidian process.

## 2. What was verified

### Repository state
- Private repository: enginejank-arch/Afterlife.
- Default branch: main.
- Roblox source and Rojo project files are present.
- Research folder has documents 00 through 32 indexed in the master index.
- Latest commits on Dec 26 added evidence audit batches 4 and 5 and their index entries.

### Server foundation listed in README
- MultiplayerConfig and LobbyPolicy.
- LobbyService and WaitingRoomServer.
- MapVoteService.
- MatchBackend and MatchCoordinator.
- MatchArrivalService and MatchRuntimeService.
- RoleHistoryStore and RoleService.
- MapLoader, MatchService, and ObjectiveService.
- PlayerDataService and PlayerProfileSessionService.
- RewardService.
- MonetizationService and MonetizationCatalog.
- Separate MatchPlace Rojo mapping.

### Code observations from inspected files
- MultiplayerConfig currently fixes the player bounds at 8 minimum, 10 preferred, 12 maximum, with one threat role.
- ReadinessPolicy is AllReady but marked provisional.
- Match timing values are marked provisional.
- LobbyPlaceId and MatchPlaceId are both zero sentinels and startup validation rejects them.
- MatchService has explicit phase transitions: Lobby, Preparation, Active, Escalation, FinalObjective, Results, Returning, Closed.
- ObjectiveService validates match roster membership, role authorization, objective state, finite positive progress, and duplicate interaction IDs. It enforces dependency graph validation and bounded interaction ledgers.
- MapLoader expects server-owned map templates with SurvivorSpawns, ThreatSpawn, ObjectiveDefinitions, ResourceSpawns, and ShelterZones.
- WaitingRoomServer validates allowed request keys, applies per-action rate limits, and maps internal failures to safe client-facing reason codes.
- MonetizationCatalog is intentionally empty until real Creator Hub product IDs exist.

These observations are based on source inspection, not runtime proof.

## 3. Missing or incomplete implementation areas

### Client and presentation
- No client source tree appeared in the inspected default Rojo mapping.
- No implemented ScreenGui/HUD/menu controllers were found in the repository searches performed for this audit.
- No published animation registry or integrated character animation controller was found in the inspected source layout.
- No integrated client input abstraction or audio presentation layer was found.

### World and gameplay
- Actual map assets/templates are not present in the repository's declared current state.
- Warden and Disaster Controller ability kits remain outstanding.
- Inventory, resources, crafting, and shelters remain outstanding.
- Objective interaction adapters are not integrated.
- MatchService is committed but full MatchPlace runtime integration is outstanding.
- Exact Forgotten Valley and Hollow Forest win conditions remain unresolved.
- Blackout/day-night behavior remains unresolved.
- AI threat fallback in the older GDD is not reconciled with the newer architecture.

### Product and operations
- Production PlaceIds are not set.
- RewardPolicy, reward formulas, progression/level rules, and threat disconnect/rejoin policy are not approved.
- Real monetization product IDs are not configured.
- Process-restart recovery and operator tooling remain incomplete.
- The README says no automated test suite or test-first workflow is to be added under the current project directive. Do not add one unless that directive changes.
- Human playtesting is reserved for after a complete operational monetized V1 exists, per the README. Do not silently change this gate.

## 4. Decisions that must remain owner-controlled

Do not independently decide:
- Whether AI can replace the threat player.
- Warden/Disaster Controller ability kits and counterplay.
- Health, injury, downed, revive, and death rules.
- Resource types, inventory capacity, crafting recipes, shelter construction, or costs.
- Exact objective chains and victory conditions for either map.
- Blackout/day-night schedule.
- Readiness policy and match timing values currently labeled provisional.
- Reward formulas, XP, progression, or product catalog.
- Disconnect/rejoin and role reassignment rules.
- Monetization design or prices.

For each decision, record options, tradeoffs, recommendation, and owner approval status in a dedicated decision record before implementation.

## 5. Recommended next implementation sequence

1. **Architecture freeze review:** reconcile README, older GDD, service contracts, phase vocabulary, and unresolved decisions.
2. **Operational configuration:** obtain real published place IDs and approve provisional configuration values.
3. **Match runtime completion:** integrate MatchService, ObjectiveService, MapLoader, RewardService, and profile lifecycle into MatchPlace bootstrap with cleanup and recovery.
4. **World slice:** create one complete test map template that satisfies MapLoader's required hierarchy and objective definition schema.
5. **Client foundation:** add a deliberate client source tree and Rojo mapping for UI, input, camera, audio, and animation presentation.
6. **One end-to-end survivor action:** input -> remote intent -> server validation -> authoritative state change -> client HUD/audio/animation feedback.
7. **One end-to-end threat action:** input -> server validation -> cooldown/state -> clear animation telegraph -> counterplay -> outcome.
8. **Complete the core gameplay definitions:** Warden/Disaster Controller, resource/inventory/crafting/shelter, objective graph, map rules, disconnect behavior.
9. **Deployment and validation:** use a private published test experience for teleport flows and production-like DataStore separation. Follow the project's stated testing gate.

This order deliberately avoids polishing UI or animations before the underlying gameplay contracts and map interactions exist.

## 6. Ideas for later

These are proposals, not approved requirements.

### Gameplay readability
- Distinct audio/visual warning language for threat proximity, attack windup, objective danger, and shelter safety.
- Map landmarks that remain recognizable in fog and low graphics settings.
- Objective interaction prompts that show action, hold duration, progress, and required role.
- Short post-match recap showing objective contribution and match-defining events, if it does not reveal private information.

### Animation
- Small state-based animation library with event markers for footsteps, interaction contact, and ability impact.
- Procedural IK for hand placement on doors, repair points, and carried objects after base animations work.
- Threat silhouette and movement tells that communicate danger without requiring expensive effects.

### HUD and accessibility
- Input glyphs that adapt to touch/gamepad/keyboard.
- Adjustable audio categories and reduced-motion option.
- Text-plus-icon state indicators; no color-only information.
- Contextual HUD that hides irrelevant systems until they are available.
- Mobile safe-zone and thumb-zone layout review.

### Engineering and operations
- Versioned telemetry schema and an event dictionary.
- Structured server logs for transfer, profile lease, objective, reward, and receipt state transitions.
- Bounded recovery dashboards/operator notes.
- Content validation script or Studio checklist for map template hierarchy, after owner approval of tooling scope.
- Asset registry for map, animation, audio, and UI IDs with ownership/permission metadata.

## 7. Research and competitor audit status

- At the earlier audit checkpoint, Research/00 listed 32 research documents; the latest main inventory now contains 56 Research documents.
- At the earlier audit checkpoint, Research/23 and Research/24 contained 1,000 prompts each; latest counts are 1,030 visual and 1,020 audio prompts. These are inspiration inventories, not validated treatments.
- Research/22 defines a source-linked Top 50 audit process and captured 49 visible rows in its Dec 26 snapshot; rank 50 was not present in the captured page extract.
- Evidence-backed batches 1–5 cover ranks 1–30 in the current audit sequence, but title-specific gaps remain.
- Ranks 31–49 still require the same title-level shop, update-history, creator, and activity-proxy audit. Rank 50 must be resolved from a fresh chart snapshot.
- Never label public CCU, visits, or chart position as D1/D7/D30 retention.
- Keep date-stamped snapshots and source links. Do not infer causality from update timing and player-count movement.

## 8. Work log for this audit

- Connected to the private GitHub repository through the authorized GitHub integration.
- Inspected the latest commit history, README, research master index, core configuration, match/objective/map services, and selected lobby/monetization services.
- Reviewed official Roblox Creator Hub guidance for architecture, Luau, networking/security, persistence, teleportation, animation, IK, cross-platform UI/input, audio, performance, and analytics.
- Added Research/33 technical field guide and Research/34 project audit/backlog.
- Updated Research/00 index.
- No game source files were modified because this pass found missing product/design/runtime decisions rather than a narrowly defined, verified code defect. Do not make speculative code edits or claim tests were run.

## 9. Next checkpoint

Start with the architecture freeze review and MatchPlace runtime integration gap. Do not restart the competitor research from scratch. Continue the Top 50 audit at rank 31, resolve rank 50 from a new snapshot, and preserve all existing evidence records.


## Research expansion checkpoint — 2026-12-26

The vault now includes four focused companion specifications:
- Research/35: client architecture, lobby/match HUD, adaptive UI, safe areas, input and accessibility.
- Research/36: animation pipeline, state/priority matrix, markers, IK, audio routing and VFX QA.
- Research/37: AFTERLIFE-specific service contracts, objective adapter boundary, mechanic cards, map spec and owner decisions.
- Research/38: static code risk register, manual verification plan, feature status definitions and change log template.

### Additional static audit findings
- The inspected recursive Git tree contains no `src/client`, `src/shared`, test folder or automated test suite.
- `default.project.json` maps only `src/server`; the MatchPlace mapping adds the server Services and MatchPlace bootstrap.
- ObjectiveService explicitly expects a trusted world/gameplay adapter, which is absent from the inspected source tree. Its UpdateProgress amount must therefore only be supplied by a server-owned adapter that derives the amount from approved action definitions.
- MatchService checks an optional ActiveSurvivorCount in the ObjectiveService outcome snapshot, but the current ObjectiveService snapshot returns only SurvivorEscapeComplete. Decide whether to centralize that count or remove the unused reconciliation path.
- FailObjective does not visibly cascade failure to dependent objectives. Define dependency failure behavior before map content is authored.
- MatchPlaceBootstrap currently wires arrival/profile/monetization services; README says the complete MatchPlace runtime is not integrated. Verify composition of MapLoader, ObjectiveService, RoleService, MatchService and RewardService before declaring the match playable.

No gameplay code was changed during this research-only vault expansion. No Roblox Studio tests or production tests were run. The README and owner-approved design remain authoritative where this audit identifies unresolved behavior.


## Second-pass code review findings — 2026-12-26

A further static pass inspected MultiplayerConfig, both bootstraps, MatchRuntimeService, MapLoader, RoleService, RewardService and PlayerDataService. See [[38 - AFTERLIFE Code Audit Risk Register and Verification Plan]] for detailed evidence and remediation.

Newly recorded points:
- MultiplayerConfig.Validate hard-codes 8/10/12 player counts, so changing the centralized values alone is insufficient.
- ReadinessPolicyStatus is marked Provisional, but the current validator checks only the AllReady string and does not enforce an approved status.
- MatchRuntimeService is present as a source module but is not composed/started by the inspected MatchPlaceBootstrap; MatchService, MapLoader, ObjectiveService, RoleService and RewardService are also not constructed there.
- MapLoader and ObjectiveService need a complete validated map-template schema and actual authored map assets.
- RoleService assigns DisasterController on ForgottenValley and Warden on HollowForest; the corresponding approved ability kits and presentation remain outstanding.

These are static findings, not Studio-confirmed runtime defects. No gameplay source was changed.


## Latest repository refresh — 2026-12-26

- Latest inspected main-branch commit: `7f23508e5a46168c998459affa4e74df204eb499` (Top 50 evidence audit batch 7 index update).
- Competitor evidence batches 1–7 now cover snapshot ranks 1–40. Ranks 41–49 remain, and rank 50 must be resolved from a fresh chart snapshot.
- Fresh inspection of `src/match/MatchPlaceBootstrap.server.lua` confirms it constructs MatchBackend, PlayerDataService, MatchArrivalService, PlayerProfileSessionService and MonetizationService, then starts arrival handling. It does not construct/start MatchRuntimeService, MatchService, MapLoader, ObjectiveService, RoleService or RewardService.
- `MatchRuntimeService` exists but is not wired into the MatchPlace composition root. ObjectiveService still needs a trusted server-owned world interaction adapter. MapLoader still requires actual map templates with its declared hierarchy.
- `default.project.json` maps server source only; `match.project.json` maps the MatchPlace server bootstrap and services. No client/shared source mapping was added.
- The provisional 8/10/12 player configuration, AllReady status, zero PlaceIds, empty product catalog, and unresolved reward/disconnect/gameplay policies remain unchanged.
- Added [[39 - Roblox Production Engineering Deep Reference and AFTERLIFE Implementation Playbook]] with current official Creator Hub findings and a safe implementation order.
- No gameplay source changed because unresolved owner decisions and missing runtime dependencies make speculative bootstrap changes unsafe. No Studio or published-server tests were run.

### Next checkpoint
Continue competitor evidence ranks 41–49, resolve rank 50 from a fresh snapshot, and perform a full module-by-module static audit before proposing a scoped MatchPlace composition change. Preserve the existing README and owner-controlled decision gates.


## Deep swarm checkpoint — 2026-12-26

- Latest inspected main-branch sequence includes competitor audit batch 8 (ranks 41–49), a new 2018–2026 Roblox/YouTube/TikTok evidence timeline, and a Roblox retention signals update. Rank 50 remains unresolved pending a fresh chart snapshot.
- Added [[AFTERLIFE - Roblox Production Engineering Deep Reference and Implementation Playbook]], with verified Creator Hub details on Animator replication, Animation Editor markers/priorities, Input Action System, ScreenGui safe areas, instance streaming, performance and Rojo source-of-truth options.
- Added [[AFTERLIFE - Core Server Source Audit Pass 1]], a broad static source audit of the core server modules and both bootstraps.
- Core modules reviewed include LobbyPolicy, LobbyService, MapVoteService, MatchBackend, MatchCoordinator, WaitingRoomServer, MatchArrivalService, RoleHistoryStore, RoleService, PlayerDataService, PlayerProfileSessionService, RewardService, MonetizationService, MonetizationCatalog, MatchRuntimeService, MatchService, ObjectiveService, MapLoader and MultiplayerConfig.
- Confirmed again: WaitingRoom has an explicit composition root; MatchPlace does not yet compose/start MatchRuntimeService, MatchService, MapLoader, ObjectiveService, RoleService, RoleHistoryStore or RewardService.
- Confirmed existing safeguards worth preserving: strict Luau typing, dependency injection, action allowlists, rate limits, durable transfer records, reserved-server admission verification, session leases, idempotent reward/purchase records and single ProcessReceipt ownership.
- No gameplay code was modified. MatchPlace integration remains blocked by unresolved owner decisions, missing policies, objective adapters and authored map templates. No Roblox Studio or published-server tests were run.
- The master index was reconciled to unique document numbers 39–43.

### Next work
Continue the remaining source-level review and design freeze, then plan a scoped MatchPlace composition implementation. Continue title-level Top 50 audits for remaining shop/creator gaps and obtain a fresh chart snapshot for rank 50. Keep research evidence, design approval, code implementation and runtime verification as separate statuses.


## Index correction — 2026-12-26

The research index now reserves numbered entries 39–42 for the cross-platform trend timeline, Top 50 competitor batch 8, retention update, and visual/audio evidence quality pass. AFTERLIFE engineering documents use descriptive paths to avoid colliding with those numbered research entries. See [[AFTERLIFE - Roblox Production Engineering Deep Reference and Implementation Playbook]] and [[AFTERLIFE - Core Server Source Audit Pass 1]].


## Cross-platform trends, Top 50 matrix and retention research — 2026-12-26

- Added [[44 - Roblox YouTube TikTok 8 Year Data Top 50 Matrix and Retention Intelligence]], a concise synthesis of Roblox/YouTube/TikTok trends from 2018–2026, a fixed-time US/computer Top 50 snapshot, title-specific loop and operating fields where previously verified, retention definitions and public-proxy methodology.
- Confirmed the vault already contains 1,030 uniquely numbered visual prompts in Research/23 and 1,020 uniquely numbered audio prompts in Research/24. These are design prompts, not empirically validated winners; next step is deduplication, evidence tags and prototype testing.
- Research/19 contains 50 qualitative experience profiles. Research/43 contains a distinct 50-row Dec 26 2026 US/computer chart snapshot. Research/44 joins these sources where titles match and explicitly flags unmatched title-specific fields as unverified.
- Public creator views, current CCU, visits, favorites, update recency and estimated session duration remain proxies. Competitor D1/D7/D30/D28, payer conversion and LTV are private unless directly disclosed.
- Key fresh sources include Roblox Replay 2025/2026, Roblox June 2026 discovery update, Roblox Creator Analytics retention documentation, Newzoo's 2025 top-experience analysis, TikTok's 2023 Gaming Trend Report and YouTube's 2025 year-end trend report.
- No gameplay code changed. No claims of exhaustive 50-title shop/update/creator audits are made; those remain the next evidence-capture workstream.

## Research-only swarm continuation — 2026-12-26

The research vault was extended without changing gameplay source:

- Added Research/45: normalized 2018–2026 Roblox, YouTube and TikTok trend data, creator-economy sample and cross-platform content funnel.
- Added Research/46: Roblox retention cohort measurement, event dictionary, diagnostics, segmentation, experiment rules and ethical retention design.
- Added Research/47: Half Ragdoll title-level profile, closing the missing rank-50 identity/profile in the Dec 26 US/computer Top 50 cohort.
- Expanded Research/25, /26 and /44 with cross-links and the new evidence.
- Existing visual/audio idea banks remain at 1,030 and 1,020 numbered prompts respectively. They are idea prompts, not experimentally validated outcomes. Research/42 remains the curation/quality reference; prioritize clustering, evidence tagging and prototypes over adding near-duplicate entries.

### Updated competitor audit boundary
All 50 titles in Research/43's Dec 26 US/computer snapshot now have a corresponding profile/matrix row. The full audit is not complete: live in-game shop verification, consistent 180-day update ledgers, five-post creator packs and aligned multi-week activity captures remain open for multiple titles. Rank 50's Half Ragdoll profile is a short-launch-window snapshot, not evidence of stable long-term retention.

### Updated market/retention evidence
- 2018–2025 Roblox annual average DAU and hours are kept in a comparable annual series; 2026 Replay and Q3 metrics are separate reporting cuts.
- YouTube/TikTok evidence is reported by exact metric and period. No unsupported continuous Roblox-only social-view series is fabricated.
- Roblox's 28-day recommendation/discovery window is distinct from a D28 cohort retention metric.
- Public competitor CCU, visits, favorites, badges, likes and estimated session time are not private D1/D7/D30 retention.

No AFTERLIFE gameplay source was changed. No Studio or published-server tests were run. Research findings remain separate from approved requirements, implementation and runtime verification.


## Latest repository inventory correction — 2026-12-26

Latest verified main checkpoint: 85d69d0eafd755e97544a9a22c025073ecdb4756. The recursive tree contains 80 tracked files: 56 Research documents, 19 server services, two server bootstraps, and two Rojo mappings. No client/shared source is tracked. The project remains source-authored foundation plus design research; this inventory does not establish a complete or operational V1.
