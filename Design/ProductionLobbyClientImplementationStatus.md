# Production Lobby Client Implementation Status

**Project:** Ruined Season  
**Document ID:** RS-CLIENT-LOBBY-IMPL-001  
**Branch:** `codex/rs-production-lobby-client-runtime`  
**Parent:** draft architecture PR #12  
**Status:** First implementation tranche committed; Studio verification and several protocol/UI gaps remain.

## Implemented source

- `src/client/AfterlifeClient.client.lua`: production client composition root. It constructs and tears down one gateway, snapshot store, controller, navigation controller, screen router and shop bridge.
- `src/client/Lobby/LobbyRemoteGateway.lua`: calls the existing `LobbyRequest` RemoteFunction and subscribes to `LobbyNotification`. It sends no invented action names.
- `src/client/Lobby/LobbySnapshotStore.lua`: copies only safe snapshot fields, rejects malformed member rows, rejects stale/equal revisions, and rejects notification snapshots for a different lobby identity. Identity changes are allowed only on explicit create/join/read operations.
- `src/client/Lobby/LobbyController.lua`: maps UI operations to the deployed WaitingRoomServer allowlist, keeps request status separate from authoritative lobby data, and forwards store changes to subscribers.
- `src/client/Lobby/LobbyNavigationController.lua` and `ScreenRouter.lua`: one navigation owner and one mounted lobby screen.
- `src/client/Lobby/ShopBridge.lua`: bounded lookup of `PlayerGui.AfterlifeShop.OpenShopRequest`; fires the existing client-local BindableEvent. Does not create or own a shop panel.
- `src/client/Lobby/Screens/LobbyScreen.lua`: public/private lobby creation, public lobby discovery, public join, private join by supplied lobby ID, member/readiness display, set-ready, leave, snapshot refresh, host private invite grant by online UserId, and the five V1 destination identities.
- `src/server/Services/LobbyService.lua`: `StartLobby` now checks `MapCatalog.IsRuntimeReady` before locking a lobby; non-ready destinations return `MapNotRuntimeReady`.
- `src/server/Services/WaitingRoomServer.lua`: safely exposes the new `MapNotRuntimeReady` rejection reason.
- `tests/LobbySnapshotStoreTest.server.lua`: eight self-test cases for snapshot acceptance, stale/equal revision rejection, cross-lobby notification rejection, explicit identity switch, malformed payload rejection, public list sorting and identity-guarded clearing.
- `tests/MapCatalogRuntimeReadinessTest.server.lua`: asserts the exact five-map V1 catalog and current not-ready baseline.
- `test.project.json`: registers both new contract suites alongside the existing matchmaking tests.

## Verified against source contracts

The current `WaitingRoomServer` action allowlist is CreateLobby, JoinLobby, JoinPrivateLobby, LeaveLobby, UpdateLobbySettings, SetReady, GrantPrivateInvite, StartMapVote, CastMapVote, GetMapVote, GetPublicLobbies, GetLobbySnapshot, StartLobby and CancelStart.

The actual `LobbyService.copySnapshot` payload contains `Id`, `HostUserId`, `Privacy`, `Capacity`, `MapId`, `State`, `Revision`, `Members`, `CreatedAt` and `UpdatedAt`; member rows contain `UserId`, `JoinOrder`, `JoinedAt` and `Ready`. Internal queue fields `QueueStatus` and `QueueQueuedAt` are not currently included in the sanitized snapshot. Queue actions are not exposed by WaitingRoomServer.

The current server-only MapCatalog lists all five V1 map identities and sets every `RuntimeReady=false`. The client cannot require that server-only module or obtain live readiness through the current remote protocol. The UI therefore shows all five identities and the launch control is fail-closed in the client until a trusted readiness contract is exposed.

## Explicit gaps / no invented behavior

1. There is no authenticated current-player-lobby lookup action. `GetLobbySnapshot` requires a known LobbyId. After a client reconnect/rejoin, this client cannot restore a private or public current lobby without a separately approved server protocol extension. A create attempt may be rejected as AlreadyInLobby; the client must display the rejection rather than infer the hidden lobby ID.
2. Queue enqueue/dequeue/status actions and queue fields are absent from the current client adapter and sanitized snapshot. No queue UI is enabled.
3. Map-vote UI is not yet wired, although the controller supports the existing server vote actions. No map can be selected from this first UI tranche.
4. Private lobby invite grant and private join are supported by controller/UI using a supplied online UserId and shared LobbyId; no friend discovery or invite delivery/notification mechanism is invented.
5. Map launch is intentionally blocked by the client controller because the client has no authoritative map-runtime readiness contract. A server-side gate is now implemented in LobbyService:StartLobby and returns MapNotRuntimeReady when the selected MapCatalog entry is not runtime-ready. Runtime execution/testing of this gate remains pending.
6. Public lobby discovery is manual refresh; no polling policy is invented.
7. The UI displays numeric UserIds because the server snapshot does not include display names. No unverified identity mapping is inferred.

## Verification status

- [x] Source contract and Rojo mapping audit.
- [x] Production modules added under the active `src/client` folder mapping.
- [x] Revision/identity fencing and store subscription propagation implemented.
- [x] Shop bridge points at the existing ShopController-owned BindableEvent.
- [x] Snapshot-store self-test source registered in `test.project.json`.
- [ ] Luau parser/type-check execution.
- [ ] Execute all eight snapshot-store tests in Roblox Studio.
- [ ] Studio client/server create, discover, join, private invite, ready, leave and refresh tests.
- [ ] Out-of-order notification/request race tests in Studio.
- [ ] Shop button opens the existing ShopController panel exactly once.
- [ ] Touch, gamepad and keyboard navigation/focus tests at supported resolutions.
- [ ] Disconnect/rejoin and host departure tests.
- [x] Server-side runtime-readiness gate for StartLobby is implemented; runtime test remains pending.
- [ ] Multi-client and 24-member social-lobby crowd test.
- [ ] Queue protocol integration after server adapter work is complete.

No production runtime or Studio verification is claimed by this status document.
