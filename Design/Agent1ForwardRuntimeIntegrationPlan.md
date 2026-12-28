# Agent 1 — Forward Runtime Integration Plan

**Workstream:** Agent 1 — Junction → Party/Queue → Admission → Transfer → MatchPlace → Gameplay Runtime  
**Audit date:** 2026-12-28  
**Status:** Read-only reconnaissance complete for the inspected stacks; integration branch established; source reconciliation and runtime composition remain in progress. This document is not a runtime readiness approval.

## Authority and baseline

- Game implementation: `enginejank-arch/Afterlife`.
- Design authority: `enginejank-arch/obsidian-afterlife`.
- Game repository default branch: `main`, inspected head `e9ec79df57bec5ebbb8c4f5fac9fdc5cd8d31708`.
- Current integration base: PR #59 head `cfb664eb2c685921d620883d5d4ffd39efa38eb4` (`codex/implementation-objective-interaction-matchplace-v1`).
- Vault inspected head: `8a8403e74d16cc1bf4bac11dad6d96879488c9a2`.
- The requested `00_CODEX_ENTRYPOINT.md`, `02_LIVE_REPOSITORY_STATE.md`, and `03_IMPLEMENTATION_ROADMAP.md` were not found at the vault repository root or its `obsidian-afterlife/` subfolder. Use the current Project 001 Specification Index, Canonical Authority and Conflict Register, Cross-Repository Current State handoff, and Implementation Traceability Matrix as the available authority path. Do not invent an entrypoint or treat a stale snapshot as current.

## Canonical owner decisions

The inspected vault records OD-001 through OD-069 as approved (69 approved, 0 pending, 0 rejected). OD-069 is approved with modification. OD-060/065/066/067/068 remain applicable.

- Social Waiting Room capacity: 1–24.
- Standard match capacity: 2–12, exactly one human Threat Controller and 1–11 Survivors.
- Target 12 participants in approximately 30 seconds; start immediately at 12, or at expiry with a valid roster of at least 2.
- Whole parties are indivisible. OD-067 premade parties of 2–3 are Survivor-only; solo candidates can fill the reserved Controller slot.
- Existing compatible Forming matches take priority over creating new matches.
- RoleService alone assigns the single Threat Controller. No client role selection, role ticket, preference or opt-in/opt-out.
- OD-068 post-match continuation requires its explicit consent and fresh MatchIds/roles.

PR #32 claims OD-070 party-member Threat eligibility. The inspected canonical owner register ends at OD-069; OD-067 explicitly states premade parties are Survivor-only. PR #56 also identifies this discrepancy and follows OD-067. Do not consume the unsupported OD-070 claim.

## Verified PR graph and ownership

### Queue and transfer
- #10: durable Q_GLOBAL queue foundation; base `feature/ruined-season-junction-shop-area-sync` @ `c35e1711de9833cc0eebd30e234fafe6574f111f`; head `codex/rs-od065-queue-shop-integration-v3` @ `6f631d3f7e237c0cd708a228ef3ba51d862580fc`.
- #15: party-scoped queue admission; base #10 head; head `codex/rs-party-queue-admission` @ `32033b0b318d4dc09e9501929f74ed13479e33fa`.
- #56: OD-069 Forming-match fill, durable worker, MessagingService source lock adapter, Phase A MatchRecordRepository and per-player LaunchAttemptId/LaunchUnknown safeguards; base #15 head; head `codex/rs-od069-existing-forming-fill` @ `cdfa90de93f3c36d15178ba38322b97917b91886`.
- #56 still does not consume dispatch outboxes or create the composite MatchId / subset-roster transfer. OD-003 Phase B is an explicit migration/evaluation gate. Do not invent a second transfer schema.

### MatchPlace stack A
- #17 → #24 → #25 → #26 → #27–#35.
- #24 establishes `EmbodiedHunter` / `EnvironmentController`, `Pillar=Monster|Disaster`, `SurvivalPillar=MonsterSurvival|DisasterSurvival`, exact 11 Survivor markers, and full version-bundle checks.
- #26 ports durable results/rewards/return/requeue, but has 16 required modules absent at its reviewed state.
- #35 adds production MapManifestCatalog/Compiler integration to MapLoader. All five maps remain DesignOnly / RuntimeReady=false.
- #35 review comment identifies a map-content parity issue: compiler manifest spawn candidate IDs enumerate 11 markers while copied catalog entries still expose two; reconcile IDs without inventing coordinates. It also identifies `AfterlifeMaps` versus `RuinedSeasonMaps` template-root disagreement.

### MatchPlace stack B
- #46 → #50 → #51 and #59.
- #50 is a composition/lifecycle contract, not code.
- #51 and #59 are sibling children of #50 and both change MatchRuntimeService. #59 ports the relevant bounded retry/departure behavior, but this must be checked against the exact #51 patch and tests before choosing the canonical combined implementation.
- #59 adds ObjectiveInteractionAdapter hardening, GameplayCatalog, MapResourceDefinitionCompiler and readiness requirements. It does not construct the complete MatchPlace service graph.

### Gameplay transaction stack
- #54 → #57 → #58 → #60 → #61.
- #60 explicitly records incompatible RecipeManifest fields and integer-vs-string MapVersion between its crafting service and #59 GameplayCatalog/compiler.
- #61 explicitly records that the #59 BuildableManifest compiler does not provide required StructureTemplateId, role/phase/map/region, caps and placement geometry.
- #59 and #58 have different ResourceService contracts; #54 and #59 overlap ObjectiveInteractionAdapter.
- These are owner-boundary conflicts; no implicit adapter/coercion or service duplication is acceptable.

## Conflict register

| Conflict | Competing PRs / source heads | Files / interface | Downstream consumers | Required reconciliation |
|---|---|---|---|---|
| MatchPlace bootstrap / transfer record | #56 vs #17/#26 and current #59 base | MatchPlaceBootstrap, MatchBackend, MatchRecordRepository | MatchArrivalService, MatchRuntimeService, MatchCoordinator, Teleport backend | Preserve Phase A single-writer MatchRecordRepository and attempt identity. Port deliberately; do not replace with another schema. |
| MatchPlace composition graph | #17/#50/#59 vs #26/#35 | MatchPlaceBootstrap, MatchPlaceReadinessGate, MapLoader | Every match service | One root, one owner per service, structural gate plus config/adapter/runtime readiness gates. |
| Results/rewards/returns | #18/#19/#26 vs #46 | MatchService, MatchResultsRepository/Service, PlayerDataService, ReturnToHubCoordinator, policies | Runtime lifecycle, profile sessions, requeue | Select one durable aggregate and one result/reward/return lifecycle after path-level compare. |
| Runtime admission race | #51 vs #59 | MatchRuntimeService, MatchStartRetryScheduler, tests | MatchPlace startup and departure reconciliation | Combine race coverage and bounded scheduler semantics; one MatchRuntimeService implementation. |
| Map catalog/compiler | #14/#24/#33/#34/#35 vs #59 base | MapCatalog, MapLoader, MapManifestCatalog/Compiler, readiness gate | RoleService, MapLoader, objective/resource/hazard systems | Port production compiler and canonical map fields; reconcile 11 marker IDs and template root. |
| Objective trust | #54 vs #59 | ObjectiveInteractionAdapter | ObjectiveService, client remotes, trusted world actions | One server-owned validation/dispatch adapter; preserve operation idempotency and map/version fencing. |
| Resource contract | #58 vs #59 | ResourceService, MapResourceDefinitionCompiler | InventoryService, CraftingService, objective interaction | Canonical constructor/API and node schema; preserve ResourceId/RegionId; explicit adapter only if contract owner approves. |
| Crafting catalog | #59 vs #60 | GameplayCatalog, CraftingService, RecipeManifest, MapVersion | InventoryService, recipe UI, station interactions | Resolve integer/string MapVersion and exact required recipe schema; no implicit coercion. |
| Shelter/buildable catalog | #59 vs #61 | GameplayCatalog compiler, ShelterService, BuildableManifest | InventoryService, placement world adapter | Extend approved manifest contract only with owner agreement; no fabricated placement data or numeric tuning. |
| Party-role authority | #32 vs canonical OD-067 / #56 | PartyService eligibility, MatchmakingPolicy, RoleService | Queue worker, final roster, results, requeue | Canonical OD-067 Survivor-only party rule remains binding; OD-070 is not approved in inspected register. |

## Verified verification state

- PRs #15, #17, #24, #26, #32, #35, #46, #50, #51, #56, #59, #60 and #61 are open draft work in the inspected inventory.
- No submitted reviews or inline review threads were returned for the sampled PRs. PR comments contain important agent handoffs, including shared-file ownership warnings.
- GitHub commit-status lists for #35, #56, #59 and #61 heads were empty. This is not a CI pass.
- The relevant PR descriptions state their new tests are authored/registered, not executed. No Luau analyzer, TestEZ, Studio, DataStore, MessagingService, TeleportService, multiplayer, publish or deployment evidence is claimed.

## Reconciliation sequence

1. Preserve all branches and PRs; do not merge by recency or GitHub mergeable flag.
2. Treat #56 Phase A MatchRecordRepository as the transfer persistence candidate; verify its contract against the current MatchBackend and MatchArrivalService before porting.
3. Reconcile the map catalog/manifest compiler with #24/#35 and current #59 gate. Keep all five maps blocked until full production manifests, exact version bundles, physical templates and Agent 3 readiness evidence exist.
4. Resolve #51/#59 MatchRuntimeService overlap and tests before composition.
5. Reconcile #54/#58/#60/#61 service contracts with #59 catalog/compiler outputs under their respective owners.
6. Reconcile #26/#46 results/reward/return ownership and ensure profile leases survive all required durable grant obligations.
7. Implement MatchPlaceBootstrap as the sole composition root only after every required module, constructor, adapter, config and policy contract is available. Start consumers before event producers; start MatchArrivalService only after all admission consumers are subscribed; unwind constructed services in reverse order; ShutdownCoordinator owns BindToClose.
8. Integrate queue dispatch only after the approved composite transfer migration gate is satisfied. Keep ambiguous transfer outcomes LaunchUnknown; never relaunch the full roster.
9. Register composition/contract/failure-injection tests, then run them in the supported Roblox test environment. Keep authored/registered/executed/Studio/multiplayer evidence separate.
10. Update the vault traceability matrix and release gates from verified source/test/runtime evidence only.

## Ownership boundaries

- Agent 1: lobby/party/queue/transfer continuity, MatchPlace composition, dependency injection, startup/readiness/shutdown integration.
- Agent 2: ThreatService, AbilityRuntime, Threat mechanics, outcomes and assigned results/reward/return behavior.
- Agent 3: physical map production, authored map content and map validation.
- Agent 4: Survivor client experience, HUD, controls and presentation.
- Shared contracts must be coordinated with their service owner before edits. Agent 1 must not independently rebuild Threat, physical map, or Survivor client systems.

## Execution environment boundary

The available GitHub connector can inspect and modify repository branches. No Codex agent-spawn/launcher or Roblox Studio MCP action was exposed in this session. Direct Obsidian application access was not exposed; the Obsidian repository mirror is accessible through GitHub. Therefore this tranche makes no claim of agent swarm execution, direct vault-app sync, Studio deployment or Roblox runtime verification.


## Follow-up exact ancestry comparisons — 2026-12-28

Additional compare evidence refines the graph above:

- PR #12 (lobby client architecture) is based at `439c7fb2f019e30a091d5f4602d55e4c1e8663e6`; PR #10's current head is `6f631d3f7e237c0cd708a228ef3ba51d862580fc`. GitHub compare reports PR #10 head is 54 commits ahead and 0 behind the PR #12 base. PR #13 is stacked on #12. Therefore #12/#13 are a stale client branch relative to current #10 and need deliberate port/reconciliation, not blind merge. Their shared LobbyService, MapCatalog, MapVoteService, WaitingRoomServer and bootstrap contracts must be checked against party queue actions and server-owned queue state.
- PR #26 head `504b9989f2fdfae0d75d906f788f72eafaa2e1d4` and PR #46 head `ca01ed6e5611f99b9d2a692c209f85b6ac41da91` are **diverged** (162 commits ahead on the compare side and 1 commit behind). The compare reports overlapping changes in MatchPlaceBootstrap, MapLoader, MapManifestCatalog, MatchBackend, MatchPlaceReadinessGate, MatchResultsRepository, MatchResultsService, MatchRuntimeService, MatchService, MultiplayerConfig, PartyService, PlayerDataService, RewardService, RoleService, WaitingRoomBootstrap and test.project.json, alongside substantial unique services/tests. This is a high-risk merge boundary; choose canonical file owners and reconcile exact APIs/test mappings.
- PR #33/#34 form a separate manifest identity/compiler branch (`codex/rs-three-map-manifest-authoring` → #33 → #34), not the same ancestry as #35. PR #35 is based on PR #32 and independently ports the production manifest compiler into the active loader stack. Compare both implementations before selecting one.
- PR #14 is a separate five-map runtime/greybox branch based on main. PR #20, on the #13 lobby branch, records the older `EmbodiedMonster` identifier. Prefer the canonical `EmbodiedHunter` contract established in the later MatchPlace loader reconciliation (#24/#35) only after checking the exact map catalog/manifest consumers.

These comparisons establish ancestry and file overlap, not runtime compatibility or test success.
