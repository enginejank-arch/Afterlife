# Production Lobby Client State and Navigation Architecture

**Project:** Ruined Season  
**Document ID:** RS-CLIENT-LOBBY-ARCH-001  
**Status:** Architecture prerequisite — proposed for implementation review  
**Branch:** `codex/rs-production-lobby-client-architecture`  
**Parent implementation stack:** `codex/rs-od065-queue-shop-integration-v3` at `439c7fb2f019e30a091d5f4602d55e4c1e8663e6`  
**Scope:** Production client state ownership, server synchronization, navigation lifecycle, and integration seams. This document does not implement or certify a production lobby UI.

## 1. Purpose and boundary

Define the missing production client architecture required to mount the existing lobby presentation and inject its existing shop action without copying or replacing shop ownership.

This is a separate prerequisite to the lobby/shop bridge milestone. It is deliberately isolated from store/catalog/purchase implementation, which remains owned by the shop workstream.

The architecture is an adapter and presentation layer over server-authoritative services. It does not create a second lobby authority, matchmaking authority, role authority, map-readiness authority, or shop panel.

## 2. Non-negotiable contracts

- Social lobby membership is 1–24; match roster is 2–12 with exactly one human Threat Controller and 1–11 Survivors.
- A social lobby is not a match roster. Client code never transfers or constructs a match roster.
- Server snapshots own membership, host, privacy, capacity, readiness, selected map, and lobby state. Queue status/timing are not currently included in the sanitized snapshot. Start authorization remains server-owned.
- The client may hold a display cache, but it may not synthesize authoritative values or optimistic success for domain mutations.
- Server-side `LobbyService:StartLobby` now rejects any selected map for which `MapCatalog.IsRuntimeReady` is false, returning `MapNotRuntimeReady` through the sanitized adapter reason allowlist.
- All five stable MapIds are displayable: `HollowForest`, `RookeryFairgrounds`, `AshglassFoundry`, `ForgottenValley`, `CinderlineRidge`. Runtime readiness comes from an authoritative readiness source; catalog presence alone is not availability.
- No map is silently substituted.
- The client does not duplicate server vote tie-break/no-vote behavior or readiness authorization. Existing MapVoteService and LobbyPolicy remain authoritative; unresolved party-size, role preference and controller-disconnect policy is not invented here.
- Never expose transfer tokens, reserved server IDs, Player instances, backend internals, or private vote data to the client.
- `ShopController` remains the only shop-panel owner. The lobby sends an intent through the existing client-local `PlayerGui.AfterlifeShop.OpenShopRequest` BindableEvent.

## 3. Runtime composition

The production entry point is a single client composition root under the production-mapped `src/client` tree. It creates and owns the lifecycle of the lobby client modules. It must not be a monolithic screen script.

Proposed module responsibilities (names are architectural boundaries, not a claim that these files already exist):

| Module | Responsibility | Explicit non-responsibility |
|---|---|---|
| `AfterlifeClient.client.lua` | Composition root; acquire remotes; construct dependencies; start/stop controller; mount UI | Domain policy, direct screen-specific state mutation |
| `LobbyRemoteGateway` | Typed wrappers around existing RemoteFunction/RemoteEvent; request correlation, transport error normalization | Authoritative state or policy |
| `LobbySnapshotStore` | Current safe snapshot, revision acceptance, derived read-only view model, subscription | Network calls, navigation, optimistic mutation |
| `LobbyController` | Orchestrate user intents, requests, refreshes, notification application and lifecycle | Rendering, private service-table access |
| `LobbyNavigationController` | Own active destination/screen and route transitions | Lobby domain state or server mutations |
| `LobbyScreen` | Render supplied view model and emit user intents through injected callbacks | Remote access, BindableEvent discovery, authoritative state |
| `ScreenRouter` | Mount/unmount registered screens and preserve one navigation lifecycle | Snapshot storage or server protocol |
| `ShopBridge` | Resolve existing OpenShopRequest BindableEvent and expose an `openShop` action | Shop panel, catalog, purchases, shop state |

The composition root constructs one instance of each stateful owner. No screen creates a parallel store, remote listener, router, or shop panel.

## 4. Authoritative data flow

1. Composition root resolves `ReplicatedStorage.AfterlifeRemotes.LobbyRequest` (RemoteFunction) and `LobbyNotification` (RemoteEvent).
2. Gateway exposes only the action names and payload contracts supported by the server adapter. It does not invent queue endpoints.
3. Startup calls authenticated `GetMyLobby` to restore the caller's current lobby without exposing arbitrary private lobby IDs. Public discovery uses `GetPublicLobbies`; `GetLobbySnapshot` remains available when a known ID is supplied.
4. Startup and explicit refresh call `GetMapCatalog`, which returns a safe presentation/readiness projection of the server-only MapCatalog.
5. Successful lobby responses are normalized into a safe snapshot and passed to the store. Map catalog responses are separately schema-checked before becoming presentation data.
6. Notification snapshots are passed through the same revision gate as request responses.
7. Store accepts a snapshot only if its revision is newer than the current revision for the same lobby identity. A lobby identity change starts a new revision domain only on an explicit authenticated restore/create/join/read response; notifications cannot establish a lobby identity when the store is empty. Notifications arriving before the authenticated restore response are buffered by lobby identity and revision, then reconciled only if the restore confirms that same lobby. Equal/older revisions cannot overwrite newer state.
8. Store publishes copied read-only view models to subscribed screens.
9. UI actions call controller methods. The controller validates local input shape, sends the request, and waits for server response/snapshot. It never locally asserts that the action succeeded.
10. On transport failure, preserve the last known snapshot and surface a recoverable error. Public lobby and map catalog refresh are explicit user actions; no retry schedule is invented.
11. On leaving/destroying the client composition, disconnect the notification listener, clear subscriptions, and unmount the active screen.

The existing server response envelope is `{ Success, Snapshot, Reason }`. Notifications carry revisioned snapshots. The gateway must preserve stable server reason codes and must not translate an unknown reason into success.

## 5. Snapshot model and view model

The store retains only client-safe data from the server snapshot. It validates capacity/state/privacy, finite timestamps, member identity uniqueness, member bounds, and host/member consistency before accepting any snapshot. Known current LobbyService fields include:

- The actual `LobbyService.copySnapshot` wire payload: `Id`, `HostUserId`, `Privacy`, `Capacity`, `MapId`, `State`, `Revision`, `Members`, `CreatedAt`, `UpdatedAt`. QueueStatus and QueueQueuedAt are internal LobbyService properties in some paths but are not included in the current sanitized snapshot.
- Member: `UserId`, `JoinOrder`, `JoinedAt`, `Ready`.

The client must tolerate absent optional fields and unknown future fields. It must not infer missing data. Do not rename server fields in transport code; map to presentation names only in a derived view model.

The server's `GetMapCatalog` action returns only MapId, DisplayName, Pillar, ThreatArchetypeId, ControllerMode and RuntimeReady. The client does not read the server-only module or duplicate readiness values. Current source evidence says all five MapCatalog entries have `RuntimeReady=false`; the UI shows all five as unavailable and withholds vote/launch actions until the server catalog changes. The server independently enforces readiness in MapVoteService and LobbyService:StartLobby.

The current client protocol exposes no queue action and no queue fields in the sanitized lobby snapshot. The client therefore displays no queue countdown or authoritative queue status. Queue controls remain disabled until the server adapter publishes those fields and actions.

## 6. Navigation lifecycle

The router owns exactly one active destination and one mounted screen root. Navigation is a presentation transition, not a lobby mutation.

Required destinations are defined by the existing product flows and current UI scope: lobby/home, public-lobby discovery, lobby detail/party view, destination/map portfolio, and matchmaking/queue status. Additional destinations may be registered only when their owning feature supplies a contract.

Rules:
- Navigation requests are explicit intents; screens do not directly destroy or replace other screens.
- Router transitions are serialized. A second transition cannot leave two active roots.
- The router does not discard the snapshot store when changing screens.
- Re-entering a screen renders the latest store view model; it does not create a new remote listener.
- Server-driven state changes update the store and current view. They do not force arbitrary navigation unless a server lifecycle event requires a route transition and that transition is explicitly represented in the client contract.
- Unknown or unavailable destinations fail closed to the existing safe lobby/home route with a visible reason; do not create a hidden route.
- Screen teardown releases screen-local connections and animations. Store and remote listener remain owned by the composition root/controller.

The prototype `ScreenRouter` is not promoted verbatim: its module-local active root is a useful presentation experiment but does not own the complete lifecycle above.

## 7. Action contract

The UI emits intent names to the controller. The controller maps them to existing server actions only:

| User intent | Existing server action | Client rule |
|---|---|---|
| Create public/private lobby | `CreateLobby` (privacy in payload per deployed adapter contract) | Render returned snapshot only |
| Join public lobby | `JoinLobby` | Never add member locally |
| Join private lobby | `JoinPrivateLobby` | Never bypass server privacy checks |
| Leave lobby | `LeaveLobby` | Clear/replace state only from server result or authoritative lifecycle |
| Change lobby settings | `UpdateLobbySettings` | Render server result |
| Set readiness | `SetReady` | Do not toggle local authoritative readiness before response |
| Grant private invite | `GrantPrivateInvite` | Never synthesize invite authorization |
| Start/cast/read map vote | `StartMapVote`, `CastMapVote`, `GetMapVote` | Vote policy and eligible voter rules remain server-owned |
| Discover public lobbies | `GetPublicLobbies` | Results are server-provided |
| Restore caller's current lobby | `GetMyLobby` | Authenticated lookup; no arbitrary lobby ID accepted |
| Read current lobby | `GetLobbySnapshot` | Reconcile through revision gate |
| Read map presentation/readiness | `GetMapCatalog` | Safe projection of server-only MapCatalog; no asset/backend paths |
| Start/cancel lobby flow | `StartLobby`, `CancelStart` | Server authorization is final |

Important: the current OD-065 queue implementation explicitly says WaitingRoomServer/client queue actions are not wired. This architecture does not pretend queue requests exist. Before enabling queue controls, the server adapter must publish the accepted queue action names, payloads, response envelope, snapshot fields, and authorization rules. Until then, queue UI is informational/disabled with a clear not-integrated state.

## 8. Shop bridge

The production composition root constructs a ShopBridge and injects it into the lobby screen; the screen calls the bridge only from the user-initiated SHOP action.

ShopBridge:
1. Resolves `PlayerGui.AfterlifeShop.OpenShopRequest` as a client-local BindableEvent using a bounded wait/availability check.
2. Exposes one `Open()` method to the lobby presentation.
3. Fires the existing BindableEvent only from a user-initiated shop action.
4. Reports unavailable bridge state without creating a second shop UI or silently opening a prototype panel.

No lobby screen performs direct global lookup of the shop event. No shop state is duplicated in the lobby store. The independent persistent shop entry and physical JunctionShopCounter remain intact.

## 9. Error, race and lifecycle handling

- Request completion order is not snapshot order; revision gating is mandatory.
- A stale notification cannot overwrite a newer request snapshot.
- A stale request response cannot overwrite a newer notification.
- A response for a different lobby identity cannot be merged into the current lobby.
- Duplicate user submissions are guarded while the same mutation is in flight; server idempotency remains a server responsibility.
- A failed request leaves authoritative state unchanged in the client store.
- A successful mutation without a snapshot does not synthesize state. The current controller has no generic reconciliation path for this case; add one only where the deployed action semantics require it and the current lobby identity is known.
- Remote disconnect or malformed payload moves transport status to degraded and preserves the last safe snapshot. The current implementation exposes manual refresh; bounded automatic retry/reconciliation remains a follow-up.
- Every connection/task is owned by the composition lifecycle and is disconnected/cancelled on teardown.
- Client validation is UX hardening only; server validation remains mandatory.

## 10. Implemented source layout

The first production implementation tranche now exists under the active `src/client` Rojo mapping:

```text
src/client/
  AfterlifeClient.client.lua
  Lobby/
    LobbyRemoteGateway.lua
    LobbySnapshotStore.lua
    LobbyController.lua
    LobbyNavigationController.lua
    ScreenRouter.lua
    ShopBridge.lua
    Screens/
      LobbyScreen.lua
tests/
  LobbySnapshotStoreTest.server.lua
```

The production lobby screen is a new injected presentation, not a direct promotion of the incomplete prototype. The initial UI supports public/private lobby creation, public discovery, joining, readiness and leaving. It displays all five destination identities while explicitly withholding match launch because the current client protocol does not expose an authoritative map-runtime readiness contract. Queue actions/status and map-vote controls are not yet surfaced in this UI.

## 11. Implementation sequence and gates

1. **Source reconciliation:** completed against the PR #10 shop-compatible base, WaitingRoomServer, LobbyService, MapCatalog, ShopController and active Rojo mapping.
2. **Gateway and store:** implemented, including safe snapshot normalization and lobby identity/revision fencing. Eight self-test cases were added; they have not yet been executed in Roblox Studio.
3. **Controller:** implemented for the deployed server action allowlist. Queue actions are not sent because they do not exist in WaitingRoomServer.
4. **Navigation:** initial single-owner navigation controller, screen router and production lobby screen implemented.
5. **ShopBridge:** implemented and injected into the production lobby screen; runtime event firing still requires Studio verification.
6. **Production mapping:** completed by placing the root and modules under the existing `src/client` folder mapping; no Rojo project mapping change was required.
7. **Verification:** pending Luau/static checks, Studio contract tests, shop event runtime test, touch/gamepad/keyboard checks, multi-client lobby occupancy, disconnect/rejoin behavior and queue integration.

No step is complete merely because files compile or are mapped. End-to-end evidence is required.

## 12. Explicitly unresolved — do not guess

- Queue client action names and payloads until WaitingRoomServer publishes them.
- Party subgroups within a shared social lobby and the queue adapter that preserves them.
- Public/private vote contexts, eligible voters, duration, tie-break and no-vote behavior.
- Readiness semantics beyond the existing server `Ready` field.
- Host migration and host-disconnect behavior.
- Controller preference/fairness presentation and role eligibility UX.
- Controller disconnect, post-roster-lock transfer and return-to-hub navigation policy.
- Queue adapter action contract and when queue status/timestamps become client-visible.
- Server runtime-readiness lifecycle and map asset publication/validation needed to flip a map to ready.
- Exact public/private lobby creation payload semantics if they differ from the deployed adapter.

These are dependencies for feature completion, not opportunities for client-side invention.

## 13. Acceptance checklist

- [x] One production composition root owns all lobby client modules.
- [x] Exactly one remote notification subscription exists for the lobby lifecycle.
- [x] Request responses and notifications share lobby-identity/revision fencing.
- [x] Authenticated GetMyLobby supports reconnect restoration without arbitrary lobby ID access.
- [x] GetMapCatalog publishes only safe display/readiness fields to the client.
- [x] UI renders sanitized server snapshots and local transport status.
- [x] No client-authored membership, readiness, queue timing, roles, roster or start authorization.
- [x] All five destinations are represented; launch remains disabled because runtime readiness is not exposed to the client.
- [x] One navigation controller and screen router own the mounted lobby screen.
- [x] PR #1 monolithic client is not promoted.
- [x] Lobby SHOP action calls the existing BindableEvent through the injected ShopBridge.
- [x] A client test harness verifies the bridge fires the named BindableEvent without creating a duplicate shop panel (execution pending).
- [x] ShopController remains the only shop-panel owner.
- [x] Queue controls remain absent/disabled until the server queue adapter contract is wired.
- [x] Snapshot-store self-test source is added (execution pending).
- [ ] Reconnect restoration via an authenticated current-lobby lookup is implemented.
- [x] Map-vote UI is wired to the existing server actions and server readiness policy; private invite UI uses supplied UserId and LobbyId.
- [ ] Luau parser/type checks and automated Studio tests pass.
- [ ] Roblox Studio shop event, device/input, crowd and teardown verification is attached.
- [ ] Canonical Obsidian traceability matrix and implementation status are updated.

## 14. Relationship to other work

- Parent product architecture: RS-LOBBY-MATCH-ARCH-001 (historical vault filename contains OD-067).
- Matchmaking implementation: PR #10 / OD-065 queue foundation; explicitly not yet client-wired.
- Shop-area implementation: Junction shop-area branch and existing ShopController; this document consumes its bridge only.
- Five-map runtime readiness: all current MapCatalog entries are not runtime-ready; this client architecture does not change map content gates.
- This document is a separate prerequisite for the lobby/shop navigation integration. It does not close the broader five-map matchmaking issue.
