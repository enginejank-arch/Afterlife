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
- Server snapshots own membership, host, privacy, capacity, readiness, selected map, queue status, queue timing, and start authorization.
- The client may hold a display cache, but it may not synthesize authoritative values or optimistic success for domain mutations.
- All five stable MapIds are displayable: `HollowForest`, `RookeryFairgrounds`, `AshglassFoundry`, `ForgottenValley`, `CinderlineRidge`. Runtime readiness comes from an authoritative readiness source; catalog presence alone is not availability.
- No map is silently substituted.
- No tie-break, no-vote, readiness, role preference, party-size, or controller-disconnect policy is defined here.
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
2. Gateway exposes only the action names and payload contracts actually supported by the deployed server adapter. It does not invent queue endpoints.
3. Controller requests an initial snapshot using the existing `GetLobbySnapshot` action where the player has a current lobby; public discovery uses the existing `GetPublicLobbies` action.
4. Successful responses are normalized into a safe snapshot and passed to the store.
5. Notification snapshots are passed through the same revision gate as request responses.
6. Store accepts a snapshot only if its revision is newer than the current revision for the same lobby identity. A lobby identity change starts a new revision domain. Equal/older revisions cannot overwrite newer state.
7. Store publishes immutable read-only view models to subscribed screens.
8. UI actions call controller methods. The controller validates local input shape, sends the request, and waits for server response/snapshot. It never locally asserts that the action succeeded.
9. On transport failure, preserve the last known snapshot, surface a recoverable error, and request reconciliation. Do not fabricate a rollback snapshot or claim server state changed.
10. On leaving/destroying the client composition, disconnect the notification listener, cancel owned tasks, clear subscriptions, and unmount the active screen.

The existing server response envelope is `{ Success, Snapshot, Reason }`. Notifications carry revisioned snapshots. The gateway must preserve stable server reason codes and must not translate an unknown reason into success.

## 5. Snapshot model and view model

The store retains only client-safe data from the server snapshot. Known current LobbyService fields include:

- Lobby: `Id`, `HostUserId`, `Privacy`, `Capacity`, `MapId`, `State`, `Revision`, `Members`, `CreatedAt`, `UpdatedAt`, `QueueStatus`, `QueueQueuedAt`.
- Member: `UserId`, `JoinOrder`, `JoinedAt`, `Ready`.

The client must tolerate absent optional fields and unknown future fields. It must not infer missing data. Do not rename server fields in transport code; map to presentation names only in a derived view model.

The five-destination view model contains stable MapId, approved display name, pillar, paired threat/controller label, and availability state only when backed by the authoritative catalog/readiness contract. Current source evidence says all five MapCatalog entries have `RuntimeReady=false`; the UI must show truthful unavailable/not-runtime-ready states until server readiness changes. Do not make a queue action appear enabled merely because a destination card is visible.

Queue countdown display is derived from server-authored queue timestamps/status and a synchronized server time value if the server exposes one. Client wall-clock time is never used to decide launch or queue expiry. If no authoritative remaining-time field exists, display queue state without inventing a countdown.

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
| Read current lobby | `GetLobbySnapshot` | Reconcile through revision gate |
| Start/cancel lobby flow | `StartLobby`, `CancelStart` | Server authorization is final |

Important: the current OD-065 queue implementation explicitly says WaitingRoomServer/client queue actions are not wired. This architecture does not pretend queue requests exist. Before enabling queue controls, the server adapter must publish the accepted queue action names, payloads, response envelope, snapshot fields, and authorization rules. Until then, queue UI is informational/disabled with a clear not-integrated state.

## 8. Shop bridge

The production composition root constructs a ShopBridge and injects `actions.onShop` into the lobby screen.

ShopBridge:
1. Resolves `PlayerGui.AfterlifeShop.OpenShopRequest` as a client-local BindableEvent using a bounded wait/availability check.
2. Exposes one `openShop()` callback to the lobby presentation.
3. Fires the existing BindableEvent only from a user-initiated shop action.
4. Reports unavailable bridge state to the controller/view if the event is not present; it does not create a second shop UI or silently open a prototype panel.

No lobby screen performs direct global lookup of the shop event. No shop state is duplicated in the lobby store. The independent persistent shop entry and physical JunctionShopCounter remain intact.

## 9. Error, race and lifecycle handling

- Request completion order is not snapshot order; revision gating is mandatory.
- A stale notification cannot overwrite a newer request snapshot.
- A stale request response cannot overwrite a newer notification.
- A response for a different lobby identity cannot be merged into the current lobby.
- Duplicate user submissions are guarded while the same mutation is in flight; server idempotency remains a server responsibility.
- A failed request leaves authoritative state unchanged in the client store.
- A successful mutation without a snapshot triggers a reconciliation read; it does not synthesize a new snapshot.
- Remote disconnect or malformed payload moves transport status to degraded and triggers bounded retry/reconciliation; it does not erase the last safe snapshot.
- Every connection/task is owned by the composition lifecycle and is disconnected/cancelled on teardown.
- Client validation is UX hardening only; server validation remains mandatory.

## 10. Suggested source layout

Implement only after this architecture is reviewed against the exact deployed source stack:

```text
src/client/
  AfterlifeClient.client.lua
  Lobby/
    LobbyRemoteGateway.lua
    LobbySnapshotStore.lua
    LobbyController.lua
    LobbyNavigationController.lua
    LobbyViewModel.lua
    ShopBridge.lua
    Screens/
      ScreenRouter.lua
      LobbyScreen.lua
      PublicLobbyScreen.lua
      DestinationPortfolioScreen.lua
      QueueStatusScreen.lua
```

This is a proposed layout, not a statement that any listed module exists. The implementation must reuse the existing prototype presentation where compatible and must not copy the rejected monolithic PR #1 client root.

## 11. Implementation sequence and gates

1. **Source reconciliation:** verify the exact base branch contains the current server adapter and ShopController; inspect live source files and Rojo mapping before writing modules.
2. **Gateway and store:** implement protocol wrappers, safe snapshot normalization, identity/revision fencing, subscription cleanup, and tests.
3. **Controller:** wire only currently supported server actions; add explicit disabled/unavailable handling for unwired queue operations.
4. **Navigation:** implement one router/controller lifecycle; migrate compatible prototype screens behind injected view models/actions.
5. **ShopBridge:** inject `actions.onShop` and verify it fires the existing BindableEvent without creating another panel.
6. **Production mapping:** add modules under the active `src/client` mapping only after all dependencies exist.
7. **Verification:** Luau/static checks; automated contract tests; Roblox Studio client/server session; join/leave/settings/readiness/map vote; out-of-order notifications; lobby identity switch; remote failure/reconnect; shop open from lobby; mobile/gamepad/keyboard focus; teardown/rejoin.

No step is complete merely because files compile or are mapped. End-to-end evidence is required.

## 12. Explicitly unresolved — do not guess

- Queue client action names and payloads until WaitingRoomServer publishes them.
- Party subgroups within a shared social lobby and the queue adapter that preserves them.
- Public/private vote contexts, eligible voters, duration, tie-break and no-vote behavior.
- Readiness semantics beyond the existing server `Ready` field.
- Host migration and host-disconnect behavior.
- Controller preference/fairness presentation and role eligibility UX.
- Controller disconnect, post-roster-lock transfer and return-to-hub navigation policy.
- Exact destination availability contract and when a map becomes runtime-ready.
- Exact public/private lobby creation payload semantics if they differ from the deployed adapter.

These are dependencies for feature completion, not opportunities for client-side invention.

## 13. Acceptance checklist

- [ ] One production composition root owns all lobby client modules.
- [ ] Exactly one remote notification subscription exists for the lobby lifecycle.
- [ ] Request responses and notifications share identity/revision fencing.
- [ ] UI renders only safe server-derived state and explicit local transport status.
- [ ] No client-authored membership, readiness, map availability, queue timing, roles, roster, or start authorization.
- [ ] All five destinations are represented with truthful readiness.
- [ ] Navigation transitions are serialized and do not recreate the store/remote listener.
- [ ] Existing prototype screens are reused only where their contract matches this document.
- [ ] PR #1 monolithic client is not promoted as-is.
- [ ] Lobby SHOP action invokes the existing `OpenShopRequest` BindableEvent through an injected callback.
- [ ] ShopController remains the only shop-panel owner.
- [ ] Queue controls remain disabled until the server queue adapter contract is wired.
- [ ] Automated and Roblox Studio verification evidence is attached.
- [ ] Canonical Obsidian traceability matrix and implementation status are updated.

## 14. Relationship to other work

- Parent product architecture: RS-LOBBY-MATCH-ARCH-001 (historical vault filename contains OD-067).
- Matchmaking implementation: PR #10 / OD-065 queue foundation; explicitly not yet client-wired.
- Shop-area implementation: Junction shop-area branch and existing ShopController; this document consumes its bridge only.
- Five-map runtime readiness: all current MapCatalog entries are not runtime-ready; this client architecture does not change map content gates.
- This document is a separate prerequisite for the lobby/shop navigation integration. It does not close the broader five-map matchmaking issue.
