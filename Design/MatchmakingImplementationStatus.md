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
- `MatchmakingQueueMessagingAdapter`: source-side MessagingService lock/unlock adapter with exact JobId/PlaceId validation, PartyService lock/release calls and fenced durable acknowledgements. It is authored but not yet composed into WaitingRoomBootstrap or invoked by a worker.
- `MatchmakingQueueRepositoryV2Test`, `MatchmakingQueueMessagingAdapterTest` and `test.project.json`: Studio-run contract test harness. Current authored cases: 13 policy cases, 10 repository cases, 5 messaging-adapter cases and 11 queue-admission cases; none are claimed as executed.

## Shop compatibility\n\nThis branch is stacked on the latest Junction shop-area integration branch and preserves ShopService, CosmeticCatalog, CatalogPublicationValidator, MonetizationService, PurchaseFingerprint, PlayerDataService, ShopController and JunctionShopAreaService. The WaitingRoomBootstrap keeps the existing shop startup order and adds source PlaceId/JobId injection. Commerce remains disabled and there are no approved live IDs or grants.\n\n## Explicitly not implemented yet

1. Party/solo queue admission is wired through WaitingRoomServer, but the production client queue controls and full user-facing queue status/recovery UI remain incomplete.
2. The source-side MessagingService lock/unlock adapter is authored but not composed. MessagingService worker/poller, publication/retry orchestration, durable polling worker and restart recovery are not implemented.
3. OD-069's existing-Forming selection and repository append lifecycle are implemented as policy/repository APIs, but no worker invokes them yet.
4. Composite `M_<MatchId>` record repository and MatchBackend V2 subset-roster facade are not implemented.
5. Dispatch outbox is persisted but not consumed by a source-server transfer adapter.
6. Exact per-player transfer attempt IDs, LaunchUnknown handling, arrival verification and composite completion are not integrated.
7. MatchPlace runtime composition remains separate work tracked by issue #96.
8. No Luau parser/type checker, Studio test, multi-server test, restart/fault-injection test or live runtime verification has been run.

## Safety gates

- Never split a queued group.
- Groups of 13–24 remain intact and deferred.
- Never treat a 24-member social lobby as one match roster.
- Never launch without at least one Survivor and exactly one human Threat Controller; role assignment is performed after complete MatchPlace admission.
- Never treat a MapCatalog entry or lobby destination as runtime readiness.
- Never dispatch a source group's players from a different JobId.
- Never mark the issue complete based on source presence or static checks alone.

## Next source milestones

A. Compose the source-side MessagingService adapter and implement the cross-server worker that invokes existing-Forming selection, opens Forming reservations, appends complete groups and commits at the full/30-second gates.  
B. Add durable polling, missed-message replay, worker restart recovery and source-side unlock handling.  
C. Implement composite match record writer and MatchBackend V2 subset-roster transfer facade, preserving legacy `L_<LobbyId>` records.  
D. Consume dispatch outbox with per-player attempt identity, LaunchUnknown and arrival reconciliation.  
E. Complete production client queue controls/status/recovery UI and MatchPlace runtime composition.  
F. Execute Luau checks, Studio contract tests, multi-server races, worker restart, missed/duplicate message, partial arrival and legacy transfer compatibility tests.


## Source branch and integration boundary

Implementation stack: [PR #10](https://github.com/enginejank-arch/Afterlife/pull/10) durable queue foundation; [PR #15](https://github.com/enginejank-arch/Afterlife/pull/15) party-aware admission; this OD-069 increment is stacked on PR #15. The canonical vault source is synchronized separately.

A 1–24 social lobby must not be silently treated as a single 2–12 match roster. PartyService now derives intact 2–3 member party and solo queue units. The remaining public-matchmaking blockers are worker orchestration, cross-server source locking, durable subset-roster transfer and MatchPlace admission/runtime integration.


## Cross-branch decision conflict

Open PR #32 claims OD-070 party-member Threat eligibility. The canonical vault register contains no OD-070 and OD-067 still defines premade parties as Survivor-only. This implementation branch follows the canonical register; do not merge the PR #32 role-eligibility change until the Project Owner records/resolves OD-070. The no-player-role-choice condition from OD-069 is independent and remains binding.
