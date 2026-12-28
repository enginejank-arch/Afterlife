# OD-065/066 Matchmaking Implementation Status

**Branch:** `codex/rs-od069-existing-forming-fill` (stacked on party-aware queue admission PR #15, itself based on durable queue foundation PR #10)  
**Status:** Partial source implementation; not operational  
**Authority:** Canonical Obsidian decisions OD-060 and OD-065–OD-069  
**V1 scope:** Five dedicated map/threat pairings only. Post-V1 expansion candidates are excluded from MapCatalog and queue admission.

## Implemented in this tranche

- `MultiplayerConfig`: 1–24 social-lobby members, 2–12 match participants, exactly one Threat Controller, target/preferred 12 and 30-second fill.
- `MapCatalog`: stable five-map V1 IDs and paired pillars/controllers; all entries explicitly remain `RuntimeReady=false`.
- `LobbyPolicy`: separate social-lobby capacity and match roster limits; five-map identity validation.
- `MapVoteService`, `MapLoader`, `RoleService`, `MatchService`, `ObjectiveService`: use the shared five-map catalog rather than the former two-map allowlists.
- `PartyService` and `MatchmakingQueueAdmissionService` (PR #15): explicit party/solo group identity, 2–3 member atomic parties, queue admission/cancellation, durable queue ticket reconciliation and invalidation/enqueue-race fencing. Social lobby membership remains separate from match queue groups.
- `MatchmakingPolicy`: deterministic best-fit whole-group packing plus OD-069 `SelectExistingFormingMatch`, which selects the oldest compatible Forming reservation before new-roster construction, respects whole-party fit and queue-age ordering, rejects player role-choice fields and preserves a solo Threat-candidate slot.
- `MatchmakingQueueRepository`: one durable global queue ledger, idempotent group enqueue, duplicate-user prevention, worker lease fencing and reservation re-fencing after takeover, two-phase source-group lock acknowledgements, exact roster freeze, abort/unlock outboxes for every selected group (including unacknowledged/in-flight locks), per-group dispatch outboxes and bounded terminal-record compaction. OD-069 adds a one-player-capable initial reservation, `OpenFormingReservation`, atomic `AppendReservationGroups`, stable QueueGeneration, Forming-state lock replay and a commit gate that permits full 12 immediately or a valid 2–11 roster only at the 30-second deadline.
- `MatchmakingQueueMessagingAdapter`: source-side MessagingService lock/unlock adapter with exact JobId/PlaceId validation, PartyService lock/release calls and fenced durable acknowledgements. It is composed and started by WaitingRoomBootstrap; the queue worker replays pending lock/unlock work from the durable ledger.
- `MatchmakingQueueWorker`: single-writer leased queue loop; polls the durable ledger, replays source lock/unlock work, opens Forming reservations after complete source locks, appends whole groups to existing matches, creates new reservations, and commits at full-12 or valid 30-second expiry. It is wired into WaitingRoomBootstrap.
- `MatchRecordRepository`: Phase A sole-writer extraction preserving `AFTERLIFE_MatchTransfers_v1`, `L_<LobbyId>` and the existing record schema. MatchBackend no longer calls DataStoreService directly and receives the repository through both WaitingRoom and MatchPlace bootstraps.
- `MatchBackend`: `TeleportInitFailed` uses the fifth `TeleportOptions` argument and `GetTeleportData()` to match per-player `LaunchAttemptId`; stale failure events are ignored. `LaunchUnknown` never permits full-group relaunch; only users with confirmed per-player failures may be retried, one player per call, to the same reserved server.
- Test harness registered in `test.project.json`: 13 policy cases, 10 queue repository cases, 5 messaging-adapter cases, 3 worker cases, 6 MatchRecordRepository cases, 8 MatchBackend transfer-attempt cases and 11 queue-admission cases; all authored, none executed.

## Shop compatibility\n\nThis branch is stacked on the latest Junction shop-area integration branch and preserves ShopService, CosmeticCatalog, CatalogPublicationValidator, MonetizationService, PurchaseFingerprint, PlayerDataService, ShopController and JunctionShopAreaService. The WaitingRoomBootstrap keeps the existing shop startup order and adds source PlaceId/JobId injection. Commerce remains disabled and there are no approved live IDs or grants.\n\n## Explicitly not implemented yet

1. Published LobbyPlaceId/MatchPlaceId are still zero sentinels and all five map catalog entries remain `RuntimeReady=false`; the queue is fail-closed and cannot start in production.
2. The worker commits reservations and persists per-source-group dispatch outbox work, but no composite transfer preparation or dispatch consumer exists.
3. MatchBackend V2 composite MatchId record and subset-roster transfer facade are blocked by OD-003: Phase B is deferred until Phase A is stable and its immutable MatchId/pointer shape is evaluated/approved.
4. Production client queue status, cancellation race recovery and dispatch/transfer progress UI are incomplete.
5. MatchPlace runtime composition and complete gameplay admission remain separate work tracked by issue #96.
6. No Luau parser/type checker, Studio test, multi-server test, restart/fault-injection test or live runtime verification has been run.

## Safety gates

- Never split a queued group.
- Groups of 13–24 remain intact and deferred.
- Never treat a 24-member social lobby as one match roster.
- Never launch without at least one Survivor and exactly one human Threat Controller; role assignment is performed after complete MatchPlace admission.
- Never treat a MapCatalog entry or lobby destination as runtime readiness.
- Never dispatch a source group's players from a different JobId.
- Never mark the issue complete based on source presence or static checks alone.

## Next source milestones

A. Execute Phase A repository and MatchBackend transfer-attempt tests, then perform Luau parsing/type analysis and Studio service-double verification; establish evidence before calling Phase A stable.
B. After Phase A verification, implement OD-003 Phase B only within its approved deferred boundary: evaluate the immutable MatchId record + LobbyId pointer design, migration/recovery/rollback and retention compatibility before any composite transfer source work.  
C. Implement immutable composite MatchId preparation and a subset-roster MatchBackend facade with staged pointer/index recovery and rollback; never overload a single LobbyId record for concurrent matches.  
D. Consume dispatch outboxes with source-JobId routing, per-group claims/acks and per-player attempt correlation to the same ReservedServerId.  
E. Wire composite arrival verification to MatchPlace, then compose complete match runtime and gameplay services.  
F. Complete client queue status/cancel/progress/recovery UI.  
G. Execute Luau checks, Studio contract tests, multi-server races, worker restart, missed/duplicate message, partial arrival and legacy-transfer compatibility tests.


## Source branch and integration boundary

Implementation stack: [PR #10](https://github.com/enginejank-arch/Afterlife/pull/10) durable queue foundation; [PR #15](https://github.com/enginejank-arch/Afterlife/pull/15) party-aware admission; this OD-069 increment is stacked on PR #15. The canonical vault source is synchronized separately.

A 1–24 social lobby must not be silently treated as a single 2–12 match roster. PartyService now derives intact 2–3 member party and solo queue units. The remaining public-matchmaking blockers are runtime configuration/map readiness, composite MatchId persistence and subset-roster dispatch, production UI, and MatchPlace admission/runtime integration.


## Cross-branch decision conflict

Open PR #32 claims OD-070 party-member Threat eligibility. The canonical vault register contains no OD-070 and OD-067 still defines premade parties as Survivor-only. This implementation branch follows the canonical register; do not merge the PR #32 role-eligibility change until the Project Owner records/resolves OD-070. The no-player-role-choice condition from OD-069 is independent and remains binding.
