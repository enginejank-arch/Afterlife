# AFTERLIFE

Roblox asymmetric multiplayer survival horror.

## Repository status

This repository contains the initial server-side multiplayer foundation. It is not a complete or production-ready V1.

## Source layout

- `src/server/Services/MultiplayerConfig.lua` — centralized multiplayer limits and startup validation gates.
- `src/server/Services/LobbyPolicy.lua` — shared lobby constraints and structural validation.
- `src/server/Services/LobbyService.lua` — authoritative in-memory lobby lifecycle, membership, invitations, readiness, start locking, and transfer-state transitions.
- `default.project.json` — Rojo mapping for the server source tree.

## Runtime integration boundary

The lobby service is constructed by a server bootstrap and receives Roblox services through dependency injection. The current configuration intentionally uses a provisional `AllReady` policy and an invalid `MatchPlaceId = 0` sentinel; the latter must be replaced with the published MatchPlace ID before operational startup. The next required modules are the durable MatchBackend, MatchCoordinator, WaitingRoomServer adapter, validated configuration, and bootstrap lifecycle.

The service deliberately does not reserve servers, teleport players, assign roles, persist records, award rewards, or claim transfer completion. Those responsibilities belong to separately specified systems.

## Explicit unresolved decisions

- Readiness: the service refuses to start until `ReadinessPolicy = "AllReady"` is explicitly injected. This is a conservative implementation gate, not a claim that the design owner approved the policy.
- Production PlaceIds: must come from the published Roblox experience; none are fabricated.
- Transfer recovery: requires a durable backend and idempotency keyed by the exact lobby ID and start token.
- Empty-lobby behavior: an empty Open lobby closes; an empty Transferring lobby remains Transferring with no host until trusted completion.
- AI threat fallback, Blackout rules, and Hollow Forest capture/elimination remain design decisions.

## Development policy

No automated test suite or test-first workflow is being added under the current project directive. Code status must be described honestly: committed does not mean executed in Roblox Studio or production-verified. Human playtesting is reserved for after a complete, operational, monetized V1 exists.
