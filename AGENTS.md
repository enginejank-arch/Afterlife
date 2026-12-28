# Codex Entry Point — Ruin Season

You are continuing the existing Ruin Season game. Do not start a new game, replace the design, rename stable identifiers, or perform a broad rewrite. Your assignment is to reconcile the existing knowledge vault, the current game repository, and the active draft PR chains, then complete the approved V1 scope with verifiable results.

## 1. Start work immediately — targeted inspection, then implementation

Begin with the smallest read-only inspection needed to understand the next concrete task. Do not make completion of a full repository/vault/PR audit a prerequisite for implementation. Refresh the relevant repositories and files, inspect the current working-tree state, then start the highest-priority safe implementation increment. Continue broader research and reconciliation alongside implementation.

Relevant repositories:
- Game source: `enginejank-arch/Afterlife`.
- Canonical Obsidian vault: `enginejank-arch/obsidian-afterlife`.

Use targeted commands as needed:

```bash
git status --short --branch
git remote -v
git fetch --all --prune
git branch -avv
git log --graph --oneline --decorate --all -n 200
```

Preserve existing user and agent work. Do not reset, clean, force-push, rebase a shared branch, delete a branch, discard local changes, or stash user work. If pre-existing changes are present, work around them or incorporate them safely; do not wait for the owner to tell you what to do. Record the affected paths in the implementation ledger and continue.

Consult the relevant current vault decisions, map dossiers, authoring contract, art direction, system specifications and release matrix when they materially affect the task. Review the PRs/branches directly involved in the next integration step. Do not wait to inspect every document, branch, PR, comment or check before beginning useful work. Treat old branch maps and status snapshots as navigation aids, not execution gates.

## 2. Autonomous conflict resolution — conflicts are not stop conditions

**Never stop implementation or request an owner decision merely because a conflict, competing implementation, missing field, stale document or unresolved technical choice exists.** These are engineering tasks that you are authorized to resolve.

When a conflict is found:

- Inspect the affected contracts and implementations, then choose the most coherent solution consistent with the latest owner direction and project canon.
- Reconcile competing schemas, identifiers, ownership and failure behavior across every dependent consumer and test.
- Preserve useful work from competing branches; do not blindly discard or overwrite changes.
- Use a dedicated integration branch and additive/reconciling changes where needed to protect existing work.
- Record the decision, rationale and affected paths in the implementation ledger, then continue implementation immediately.
- If an exact external value is unavailable (for example a real PlaceId, Creator Hub asset/product ID, credential or account-controlled setting), create the required typed configuration/interface and safe fallback, document the precise deployment input, and continue all work that does not require that value.

The owner has granted standing creative and technical authority for ordinary design, balance, architecture and implementation decisions within the Ruin Season V1 scope. Do not convert those decisions into approval requests. Do not repeatedly retry a denied action; use another permitted approach and keep progressing.

Only isolate the specific operation that genuinely cannot proceed because it requires an unavailable external account action, credential, legal clearance, or a destructive action that would irreversibly discard user data. Continue every independent task and leave a precise external-dependency note; do not halt the project.



## Current Owner Delegation — precedence over older approval wording

The Project Owner's latest instruction grants Codex full creative and technical authority to complete Ruin Season V1. For V1 game design, map content, authored templates, mechanics, balance and numerical tuning, architecture, feature behavior, asset concepts, implementation and integration choices, Codex selects and implements the best coherent solution without requesting another owner approval. This newer delegation supersedes older vault passages that require a fresh owner approval for ordinary in-scope design or tuning values. Preserve approved project canon where coherent; where a conflict must be resolved to finish V1, select the strongest solution, document the rationale, reconcile dependent systems and continue.

This delegation does not fabricate real Roblox PlaceIds, Creator Hub asset/product IDs, credentials, actual product prices, legal clearances, account actions or Studio/test execution evidence. Build the full implementation and typed configuration/fallback around those external values, isolate only the affected external action, and continue all independent work. Do not mark a map, system or release gate verified until the relevant validation has actually run.

## 3. Required operating rules

- The project is **Ruin Season**. `Afterlife` is the existing GitHub repository name, not the current game title.
- Use the two existing repositories as separate responsibilities: vault = design/decision/knowledge authority; game repo = executable source and project assets. Keep meaningful implementation status synchronized back to the vault.
- Stable five-map IDs are not display names and must not be renamed casually.
- `Pillar` and `SurvivalPillar` are separate concepts. The latest open map identity parity branch uses `Pillar = Monster|Disaster`, `SurvivalPillar = MonsterSurvival|DisasterSurvival`, and `ControllerMode = EmbodiedHunter|EnvironmentController`. An earlier lobby draft uses `EmbodiedMonster`; reconcile that mismatch and use one canonical enum across every runtime and lobby consumer.
- Keep the two gameplay pillars mechanically distinct: embodied monster hunter vs player-controlled environmental disaster.
- Preserve 1v1 completion on all five maps. Required objectives must be solo-completable and must not require simultaneous co-op.
- Keep all gameplay/economy authority on the server. Client code submits intent; server validates player, role, phase, identity, target, distance, line of sight, cooldown, rate limits, inventory and objective state.
- The owner has authorized Codex to create and tune all missing map content, authored templates, version bundles and runtime dependencies without further design approval. Treat in-scope creative choices as owner-approved. Complete the real authoring and runtime validation work; set `RuntimeReady=true` only when the generated/authored artifacts satisfy the actual runtime gates. A catalog entry, manifest, greybox, or preview alone does not make a map production-ready. Missing external platform identifiers must not block the rest of map implementation.
- Full V1 shop/catalog and end-to-end purchase/ownership/equip/recovery are mandatory launch scope per the latest owner instruction. Older notes saying commerce is optional/open/disabled are superseded for V1 scope. Do not fabricate platform IDs, prices, product grants, legal clearances, or final asset approvals.
- Do not claim a test passed because a test file exists or a PR description says it was authored. Record whether it is authored, registered, executed, passed, and run in Studio separately.

## 4. Integration strategy

Create or continue a dedicated integration branch/worktree after checking the current base and the specific branches needed for the next integration increment. Never do integration work directly on `main`. Do not require a complete audit of every active PR branch before beginning; expand branch inspection as dependencies are reached. The PR branch map and known conflict areas in `02_LIVE_REPOSITORY_STATE.md` are navigation aids and may be stale.

Reconcile the draft branches as source material; do not blindly merge every PR. In particular:

- PR #14 is an independent five-map MatchPlace implementation branch and overlaps the later #17/#24/#25+ chain.
- PR #19 and PR #26 both contain results/reward/return integration on different ancestry. Compare them and select/reconcile one coherent implementation; do not duplicate their services.
- PR #34 contains a map manifest compiler but its own description says it is not integrated into the active #24 MapLoader/MatchPlace stack.
- PR #32 claims OD-070 approval, but OD-070 was not present in the vault's decision register at the 2026-12-27 snapshot. Follow the latest verifiable owner direction and canonical decision register; do not invent an approval record. This does not authorize stopping unrelated implementation.
- PR #5/#7/#10 establish the shop / Junction / matchmaking base; PR #12/#13/#20/#22/#23 are a dependent lobby branch.
- PR #16/#21/#33/#34 form a separate map authoring/compiler chain.

Preserve all useful code and tests from the active stacks, including changes not described in the short summaries. Update `README.md`, status documents and vault traceability only after the integrated code and verification state is known.

## 5. Definition of done

The task is not done when all draft PRs are merged. It is done only when:

1. The actual connected vault and repository agree on current owner decisions, stable identifiers, architecture, and implementation status.
2. The complete V1 player journey works: lobby → party/map selection/matchmaking → exact reserved MatchPlace map → playable match → immutable results/rewards → party-aware return/rematch/queue.
3. All five maps are fully authored, runtime-ready, and individually verified in 1v1 and larger supported populations.
4. Both threat pillars are playable with distinct, readable mechanics and counterplay.
5. The full launch shop catalog is complete and every listed launch product has a real, tested acquisition/grant/ownership/equip/recovery path.
6. Build, static validation, automated tests, multi-client Studio scenarios, and launch configuration checks pass.
7. Remaining external dependencies are precisely identified, isolated to the affected deployment operation and documented. Never label an unverified item complete; continue all implementable work instead of waiting for owner intervention.

## Owner ratification — current authored V1 design corpus (28 December 2026)

The Project Owner has ratified the design choices and authored specifications in the current Ruin Season V1 design corpus in the canonical Obsidian vault. Treat the current V1 map dossiers/manifests, threat and Survivor mechanics, lobby/party/matchmaking and post-match flows, objectives/resources/crafting/shelters, combat/state/results/rewards/progression/persistence, shop experience, UI/accessibility, art/model/animation/audio/VFX/material direction, and their supporting architecture/API/production specifications as owner-approved design direction. Do not stop for per-document, per-feature, per-map, per-ability or ordinary numerical-balance approval. This includes documented proposed/provisional design values where the only missing gate was owner design approval.

OD-070 is ratified: party membership is atomic for queue admission and continuity, but a party member may be selected as the match's sole human Threat Controller; the remaining admitted members play as Survivors in the same match. Assign roles against the final authoritative roster. Preserve the 2–12 match cap, exactly one human Threat Controller, 1–11 Survivors, whole-group admission and OD-069's no-player-role-choice rule. This supersedes only OD-067's Survivor-only party-role restriction.

This ratification applies to the current V1 corpus, not archived/legacy material or explicitly post-V1/deferred ideas. It approves design direction only; it does not certify code, authored Studio templates, runtime readiness, tests, Studio execution, multiplayer playtesting, publication or deployment. Never invent PlaceIds, asset/product IDs, platform prices, credentials, legal clearances or verification evidence. Continue implementation and verification without waiting for further routine owner approval.



## Blanket owner approval — authored Ruined Season V1 documentation (28 December 2026)

The Project Owner has approved all authored current Ruined Season V1 design documentation and the design choices expressed in it, including map dossiers/manifests, all five Threats, Survivor mechanics, lobby/party/matchmaking, objectives/resources/crafting/shelters, combat/state/escape/outcomes, results/rewards/progression, shop/economy, architecture/API contracts, art/model/material/animation/audio/VFX/UI/accessibility, and production/QA/operations handoffs. Previously proposed/provisional in-scope V1 design choices are approved; fill TBDs and reconcile alternatives with creative/technical judgment without seeking routine owner approval. The canonical detailed precedence and cross-reference record is in the Obsidian vault at `Architecture/2026-12-28 Ruined Season Authored V1 Documentation Cross-Reference and Blanket Approval.md`.

This does not promote legacy/archive/research or post-V1 expansion ideas into V1, override explicit invariants except the specific OD-070 supersession, or certify code/assets/tests/Studio/runtime readiness/publication. Never invent platform IDs, prices, credentials, licensing or verification evidence. Keep the implementation and evidence gates truthful.
