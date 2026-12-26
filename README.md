# AFTERLIFE

Roblox asymmetric multiplayer survival horror.

## Repository status

This repository contains the initial server-side multiplayer foundation. It is not a complete or production-ready V1.

## Source layout

- `src/server/Services/MultiplayerConfig.lua` — centralized multiplayer limits, provisional readiness/rate-limit values, and startup validation gates.
- `src/server/Services/LobbyPolicy.lua` — shared lobby constraints and structural validation.
- `src/server/Services/LobbyService.lua` — authoritative in-memory lobby lifecycle, membership, invitations, readiness, map selection, start locking, and transfer-state transitions.
- `src/server/Services/MapVoteService.lua` — server-authoritative map voting and tie resolution.
- `src/server/Services/MatchBackend.lua` — durable transfer records, ReservedServerId routing, and arrival reconciliation.
- `src/server/Services/MatchCoordinator.lua` — start authorization, transfer guards, and reconciliation.
- `src/server/Services/WaitingRoomServer.lua` — strict remote schemas, rate limiting, and safe client notifications.
- `src/server/Services/MatchArrivalService.lua` — MatchPlace admission against durable transfer records.
- `src/server/Services/RoleService.lua` — fair threat assignment using a required atomic HistoryStore interface.
- `src/server/WaitingRoomBootstrap.server.lua` — shared service construction and shutdown.
- `src/match/MatchPlaceBootstrap.server.lua` — reserved MatchPlace arrival bootstrap.
- `match.project.json` — separate Rojo MatchPlace mapping.
- `default.project.json` — Rojo mapping for the server source tree.

## Runtime integration boundary

The lobby service is constructed by a server bootstrap and receives Roblox services through dependency injection. MatchBackend uses the modern ReservedServerId + TeleportAsync path and requires a durable transfer record. RoleService requires an atomic cross-server HistoryStore, which is not implemented yet. The current configuration intentionally uses provisional AllReady, invitation TTL, and rate-limit values. MatchPlaceId = 0 is an invalid sentinel and must be replaced with the published MatchPlace ID before operational startup. Remaining V1 systems include atomic role-history storage, match runtime/state machine, map loading, objectives, Warden and Disaster Controller gameplay, inventory/resources/crafting/shelters, player profile persistence, rewards/economy, and idempotent monetization receipt processing.

The service deliberately does not reserve servers, teleport players, assign roles, persist records, award rewards, or claim transfer completion. Those responsibilities belong to separately specified systems.

## Explicit unresolved decisions

- Readiness: the service refuses to start until `ReadinessPolicy = "AllReady"` is explicitly injected. This is a conservative implementation gate, not a claim that the design owner approved the policy.
- Production PlaceIds: must come from the published Roblox experience; none are fabricated.
- Transfer recovery: requires a durable backend and idempotency keyed by the exact lobby ID and start token.
- Empty-lobby behavior: an empty Open lobby closes; an empty Transferring lobby remains Transferring with no host until trusted completion.
- AI threat fallback, Blackout rules, and Hollow Forest capture/elimination remain design decisions.

## Development policy

No automated test suite or test-first workflow is being added under the current project directive. Code status must be described honestly: committed does not mean executed in Roblox Studio or production-verified. Human playtesting is reserved for after a complete, operational, monetized V1 exists.
