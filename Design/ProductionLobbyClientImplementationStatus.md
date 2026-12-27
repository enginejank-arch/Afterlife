# Production Lobby Client Implementation Status

**Project:** Ruined Season  
**Document ID:** RS-CLIENT-LOBBY-IMPL-001  
**Branch:** `codex/rs-production-lobby-client-runtime`  
**Implementation PR:** [#13](https://github.com/enginejank-arch/Afterlife/pull/13)  
**Architecture PR:** [#12](https://github.com/enginejank-arch/Afterlife/pull/12)  
**Tracking issue:** [#11](https://github.com/enginejank-arch/Afterlife/issues/11)  
**Status:** First integrated client/server tranche committed; runtime verification remains open.

## Implemented source

- `src/client/AfterlifeClient.client.lua`: production client composition root. It constructs and tears down one gateway, snapshot store, controller, navigation controller, screen router and shop bridge.
- `src/client/Lobby/LobbyRemoteGateway.lua`: calls the deployed `LobbyRequest` RemoteFunction and subscribes to `LobbyNotification`.
- `src/client/Lobby/LobbySnapshotStore.lua`: copies only safe snapshot fields, validates lobby/member invariants and duplicate identities, rejects malformed member rows, rejects stale/equal revisions, and rejects notification snapshots for a different lobby identity. Pre-restore notifications are buffered and reconciled only after an authenticated restore confirms the same lobby. Explicit authenticated restore/create/join responses may establish a new lobby identity.
- `src/client/Lobby/LobbyController.lua`: maps UI operations to the server allowlist; separates transport status from authoritative lobby data; forwards store updates to subscribers; restores the caller's current lobby on startup; validates the server map catalog projection; and gates map vote/start actions on server-published readiness.
- `src/client/Lobby/LobbyNavigationController.lua` and `ScreenRouter.lua`: one navigation owner and one mounted production lobby screen.
- `src/client/Lobby/ShopBridge.lua`: bounded lookup of `PlayerGui.AfterlifeShop.OpenShopRequest`; fires the existing client-local BindableEvent. It does not create or own a shop panel.
- `src/client/Lobby/Screens/LobbyScreen.lua`: public/private lobby creation, public discovery/join, private join by supplied lobby ID, member/readiness display, set-ready, leave, explicit lobby refresh, host private invite grant by online UserId, server map catalog refresh, map vote start/cast/status refresh, and host start action when the selected map is server-reported runtime-ready.
- `src/server/Services/WaitingRoomServer.lua`: adds authenticated `GetMyLobby` and safe `GetMapCatalog` read actions; permits these and other read-only lobby/catalog queries before profile loading completes; adds the sanitized `MapNotRuntimeReady` reason.
- `src/server/Services/MultiplayerConfig.lua`: adds rate limits for the two read actions.
- `src/server/Services/LobbyService.lua`: `StartLobby` checks `MapCatalog.IsRuntimeReady` before locking a lobby.
- `src/server/Services/MapVoteService.lua`: rejects vote creation when no V1 map is runtime-ready and rejects votes for non-ready maps.
- `tests/LobbySnapshotStoreTest.server.lua`: eleven self-test cases for snapshot acceptance, stale/equal revision rejection, cross-lobby notification rejection, explicit identity switch, malformed payload rejection, public list sorting and identity-guarded clearing.
- `tests/MapCatalogRuntimeReadinessTest.server.lua`: asserts the exact five-map V1 catalog, current not-ready baseline, and fail-closed map vote creation.
- `tests/ShopBridgeTest.client.lua`: verifies ShopBridge fires the existing named BindableEvent and does not create/duplicate a shop panel in an isolated test PlayerGui.
- `test.project.json`: registers the snapshot-store, map-readiness and client shop-bridge suites alongside the existing matchmaking tests.

## Wire contracts

The original 14 WaitingRoomServer actions remain intact. Two authenticated/read-only actions were added:
- `GetMyLobby`: derives the caller's lobby from the authenticated Player and returns only that caller's snapshot, or success with no snapshot when the caller is not in a lobby.
- `GetMapCatalog`: returns a sorted safe projection containing MapId, DisplayName, Pillar, ThreatArchetypeId, ControllerMode and RuntimeReady. It does not expose manifest paths or server internals.

The actual `LobbyService.copySnapshot` payload contains `Id`, `HostUserId`, `Privacy`, `Capacity`, `MapId`, `State`, `Revision`, `Members`, `CreatedAt` and `UpdatedAt`; member rows contain `UserId`, `JoinOrder`, `JoinedAt` and `Ready`. Internal queue fields `QueueStatus` and `QueueQueuedAt` are not currently included in the sanitized lobby snapshot.

## Map readiness and matchmaking boundary

The current server-only MapCatalog lists all five V1 map identities and sets every `RuntimeReady=false`. The UI now reads that state from `GetMapCatalog`; it does not duplicate readiness metadata. All five are currently displayed as unavailable. MapVoteService rejects starting a vote when no maps are ready and rejects a vote for an unavailable map. LobbyService independently rejects `StartLobby` for any selected map that is not runtime-ready.

Queue enqueue/dequeue/status actions and queue fields remain absent from the current client adapter and sanitized lobby snapshot. No queue UI is enabled. Social lobby membership is never treated as the match roster.

## Explicit gaps / no invented behavior

1. Queue client action/payload/status contract, party subgroup queueing and queue lifecycle remain incomplete in the parent OD-065 implementation.
2. Map readiness can now be read, but all five maps remain not runtime-ready; map assets/runtime work must be completed before map voting or match launch can proceed.
3. Private invite grant and private join use an online UserId and shared LobbyId; no friend discovery or invite delivery/notification mechanism is invented.
4. Lobby readiness policy is still server-owned and marked provisional in MultiplayerConfig; the client displays the server's Ready values but does not define new launch policy.
5. Public lobby discovery and map catalog refresh are manual; no polling cadence is invented.
6. The UI displays numeric UserIds because the server snapshot does not include display names. No unverified identity mapping is inferred.
7. Existing server map vote tie/no-vote behavior remains owned by MapVoteService; the client does not reproduce or override it.

## Verification status

- [x] Source contract and Rojo mapping audit.
- [x] Production modules added under the active `src/client` folder mapping.
- [x] Revision/identity fencing and store subscription propagation implemented.
- [x] Authenticated current-lobby restore action implemented and called on startup.
- [x] Safe server map catalog/readiness projection implemented.
- [x] Map vote UI wired to existing server actions and readiness checks.
- [x] Server-side runtime-readiness gates implemented for map vote and StartLobby.
- [x] Shop bridge points at the existing ShopController-owned BindableEvent.
- [x] Snapshot-store, map readiness and client shop-bridge self-test sources registered in `test.project.json`.
- [ ] Luau parser/type-check execution.
- [ ] Execute all registered self-tests in Roblox Studio.
- [ ] Studio client/server create, discover, join, private invite, ready, leave, refresh, map vote and start-rejection tests.
- [ ] Out-of-order notification/request race tests in Studio.
- [ ] Shop button opens the existing ShopController panel exactly once.
- [ ] Touch, gamepad and keyboard navigation/focus tests at supported resolutions.
- [ ] Host departure, reconnect and multiple-client tests.
- [ ] Multi-client and 24-member social-lobby crowd test.
- [ ] Queue protocol integration after server queue adapter work is complete.

No production runtime or Studio verification is claimed by this status document.
