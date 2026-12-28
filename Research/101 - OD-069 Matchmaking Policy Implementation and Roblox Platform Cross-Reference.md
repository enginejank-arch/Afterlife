# 101 — OD-069 Matchmaking Policy Implementation and Roblox Platform Cross-Reference

**Date:** 2026-12-27  
**Scope:** OD-069 implementation, current Roblox platform APIs, and AFTERLIFE source/vault reconciliation.  
**Source branch:** feature/od069-population-first-matchmaking  
**Status:** Policy module and deterministic test source authored; runtime orchestration and Roblox execution remain incomplete.

## 1. Executive result

A pure policy module is now present at src/server/Services/MatchmakingPolicy.lua, with deterministic cases at tests/MatchmakingPolicyTest.server.lua.

The module encodes:
- no player-selected role, role preference, role ticket, or role opt-in/opt-out field;
- queue units are either a solo participant or an intact 2–3 member party;
- a party is accepted or deferred as one unit;
- compatible existing Forming matches are selected before a new match should be created;
- a Forming match without a solo Threat candidate preserves one slot for a future solo candidate;
- a full valid roster may proceed to authoritative role assignment early;
- an underfilled valid roster may proceed to role assignment at the 30-second deadline if it has at least two participants;
- a stale queue generation cannot trigger the old fill timer;
- active-match backfill is not considered by this Forming-queue policy.

The module does not reserve players across servers, create durable match records, assign roles, or call TeleportService. The output RoleAssignmentReady is a precondition for calling RoleService, not proof that role assignment or match launch succeeded.

## 2. Canonical project decisions cross-referenced

| Authority | Binding rule | Implementation consequence |
|---|---|---|
| OD-060 | Match 2–12; exactly one human Threat Controller and at least one Survivor; 12 target; approx. 30-second fill | Pure fill evaluator uses 2, 12 and 30 seconds; role assignment must still commit successfully before launch |
| OD-064 | Every map supports 1v1 | One Survivor + one Threat Controller must be valid; the legacy source MinimumPlayers=8 is an implementation blocker |
| OD-065 | Whole groups are indivisible; fill compatible Forming matches first | Queue units append atomically or defer |
| OD-066 | Social lobby 1–24; match 2–12 | Existing LobbyPolicy capacity 8–12 and direct whole-lobby transfer do not yet implement this separation |
| OD-067 | Parties of 2 or 3; party members are Survivor-only; no split; active backfill only with explicit BackfillOpen | Party units are capped at 3; no party may consume the final Threat-candidate slot when none is present |
| OD-068 | Per-player continuation consent and fresh roles/MatchIds | Not implemented in this slice |
| OD-069 | Unified population-first queue; no player role choice; server RoleService assignment | No client role fields are accepted; RoleService remains the sole assignment authority |

## 3. Roblox platform facts and engineering implications

### 3.1 Cross-server temporary state

Roblox MemoryStore is the platform's shared, low-latency temporary data layer. Roblox explicitly lists matchmaking queues and match states as intended uses. Its data structures are not interchangeable:

- MemoryStoreQueue provides FIFO or priority work distribution. Reads make items temporarily invisible; removal is a separate operation. Items may become visible again after the invisibility timeout, so workers must be idempotent and account for duplicate processing.
- MemoryStoreSortedMap orders keyed entries by sort key and supports UpdateAsync for atomic per-key read/modify/write.
- MemoryStoreHashMap supports keyed records and UpdateAsync for atomic per-key read/modify/write.
- The API does not provide one transaction spanning several map/hash-map keys. Therefore claim queue unit + reserve match slot + remove queue item is not a single atomic transaction. A correct implementation needs an explicit state machine, idempotent operation IDs, reservation leases, recovery/reconciliation and generation checks.

Use MemoryStore for short-lived queue and reservation state, not as the only durable record of a launched match. Keep the existing durable MatchBackend/DataStore authority for transfer and admission until a reviewed repository extraction is completed. MemoryStore expiry must not silently erase a launched match or its result/reward obligations.

### 3.2 Teleport and destination trust

- TeleportService:TeleportAsync() is server-only and is the current group teleport API.
- TeleportOptions.ReservedServerId can target a reserved server identity; one stable identifier routes subsequent teleports to the same reserved server.
- TeleportOptions:SetTeleportData() is a transport mechanism for non-secure context only. Roblox explicitly warns that client-visible teleport data is not secure. Currency, inventory, role authority, roster membership and transfer completion must be validated against server-side durable records.
- MatchPlace must validate arrival against the existing MatchBackend record, exact roster and reserved-server identity; never trust a client role claim or teleport payload as proof.

### 3.3 Remote and Luau safety

- RemoteEvents provide asynchronous one-way client/server messaging, but Roblox states remotes are not secure by default. Every client request must be validated server-side.
- Luau --!strict mode improves static type diagnostics; it does not replace runtime validation for network and persisted data.
- MemoryStore and DataStore calls are network operations and must be wrapped in protected calls with explicit retry/recovery semantics.
- DataStore UpdateAsync callbacks cannot yield. Do not put task.wait, other yielding calls or side effects inside the transform callback.

## 4. Project source discrepancies identified

The inspected main branch source contains:
- RoleService.lua: already chooses a Threat server-side using RoleHistoryStore compare-and-commit; no player-facing role choice API is present in this module.
- MultiplayerConfig.lua: MinimumPlayers remains 8 and validation hard-codes 8/10/12.
- LobbyPolicy.lua: social lobby capacity is still 8–12 and direct CanStart uses the same capacity envelope.
- MapLoader.lua and MatchService.lua: only ForgottenValley and HollowForest are accepted.
- WaitingRoomBootstrap.server.lua: constructs LobbyService, MapVoteService, MatchBackend, MatchCoordinator and WaitingRoomServer; no MatchmakingService or PartyService is constructed.
- MatchCoordinator.lua and MatchBackend.lua: existing transfer APIs are keyed around LobbyId/StartToken and the entire validated lobby snapshot. They do not yet expose a queue-created immutable subset roster API.
- MatchPlaceBootstrap.server.lua: current composition does not construct/start MatchRuntimeService, RoleService, MapLoader, ObjectiveService, MatchService or RewardService.

These are not fixed merely by adding a pure queue policy. The runtime needs a deliberate contract migration.

## 5. Required next implementation sequence

1. Social lobby/party model: separate social-lobby membership (1–24) from atomic party units (2–3). Do not treat a 24-member social lobby as one match party.
2. Cross-server queue repository: design unit and Forming-match records, idempotent claims, reservation lease, queue generation, cancellation and crash recovery. Use per-key UpdateAsync only with a state machine that reconciles partial commits.
3. MatchmakingService: poll/claim queue units, fill oldest compatible Forming matches first, preserve whole parties, reserve a solo Threat candidate slot, and enforce the 30-second deadline.
4. Durable subset-roster transfer API: extend MatchBackend/MatchCoordinator to freeze an exact selected roster independent of the originating social lobby's full membership. Preserve existing historical DataStore IDs/schema unless a migration is separately approved.
5. Role eligibility handoff: persist the server-derived solo Threat candidate set with the frozen roster. RoleService must choose only from eligible solo participants; no role tickets or client role preference.
6. MatchPlace composition: construct all consumers before MatchArrivalService starts producing events; integrate the role/map/objective/match/reward runtime and pre-start abort handling.
7. Five-map readiness: add all five stable IDs to the catalog and map/controller contracts, but keep a map unavailable until its server-owned template, objective graph, manifest and controller implementation validate. Never substitute a different map silently.
8. Verification: run Luau parsing/type analysis, deterministic service tests, multi-server MemoryStore race/recovery tests, TeleportService transfer tests in a published test universe, and Roblox Studio integration/playtests only when the actual Studio/MCP environment is connected.

## 6. Source references

Official Roblox Creator Hub:
- [Memory Stores](https://create.roblox.com/docs/cloud-services/memory-stores)
- [Memory Store Queue](https://create.roblox.com/docs/cloud-services/memory-stores/queue)
- [Memory Store Sorted Map](https://create.roblox.com/docs/cloud-services/memory-stores/sorted-map)
- [MemoryStoreHashMap API](https://create.roblox.com/docs/reference/engine/classes/MemoryStoreHashMap)
- [MemoryStoreQueue API](https://create.roblox.com/docs/reference/engine/classes/MemoryStoreQueue)
- [MemoryStoreSortedMap API](https://create.roblox.com/docs/reference/engine/classes/MemoryStoreSortedMap)
- [Teleport between places](https://create.roblox.com/docs/projects/teleport)
- [TeleportOptions API](https://create.roblox.com/docs/reference/engine/classes/TeleportOptions)
- [Remote events and callbacks](https://create.roblox.com/docs/scripting/events/remote)
- [Luau type checking](https://create.roblox.com/docs/luau/type-checking)
- [Data stores](https://create.roblox.com/docs/cloud-services/data-stores)

Project references:
- Research/85 — MatchBackend single-writer ownership, transfer attempt correlation and partial-arrival recovery.
- Research/86 — MatchPlace construction/start order, pre-start roster loss and return recovery.
- Research/99 — ordered V1 readiness gates and human playtest entry criteria.
- Vault RS-LOBBY-MATCH-ARCH-001 — five-map social lobby and matchmaking architecture.
- Vault owner decisions OD-060 through OD-069.

## 7. Verification truth

- [x] Current role-assignment, lobby, transfer, bootstrap and map-loading source inspected.
- [x] Official Roblox MemoryStore, TeleportService, RemoteEvent, Luau and DataStore references cross-referenced.
- [x] Pure matchmaking policy module authored.
- [x] Deterministic test cases authored.
- [ ] Luau parser/type analysis executed.
- [ ] Deterministic test suite executed in Roblox.
- [ ] Cross-server queue races and reservation recovery tested.
- [ ] MatchBackend/MatchCoordinator subset-roster API implemented.
- [ ] MatchPlace runtime composition implemented.
- [ ] Roblox Studio/MCP integration verified.
- [ ] End-to-end multiplayer playtest authorized and completed.

This research note distinguishes code that exists from runtime behavior that has not been integrated or verified.
