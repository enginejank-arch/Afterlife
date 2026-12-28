# AFTERLIFE — Roblox Movement Trust, Network Ownership and OD-070 Party Role Reconciliation

**Research date:** 28 December 2026  
**Scope:** Roblox Creator Hub security guidance cross-referenced against AFTERLIFE's server movement validator and owner-approved initial party role policy.

## Primary Roblox guidance

1. [Securing the client-server boundary](https://create.roblox.com/docs/scripting/security/client-server-boundary)
   - Client-triggered actions must be validated on the server for context/permission, type/structure, value and frequency.
   - Rate limits must be enforced server-side, including for ProximityPrompt and other engine events, not only RemoteEvents.
   - Critical interactions must not rely on client-owned state or a client-side cooldown.
2. [Network ownership, movement validation, and physics](https://create.roblox.com/docs/scripting/security/network-ownership)
   - A client with network ownership controls the physics simulation for the owned assembly; exploiters can manipulate character movement and unanchored assemblies.
   - Distance/time movement heuristics need to account for latency, movement modes and legitimate teleport/exemption behavior. Roblox describes leaky-bucket style accumulators as a useful approach for burst/sustained violation tracking.
   - There is no universal movement validator. Tolerances must be tuned to each game's approved movement model; simple fixed speed thresholds can falsely flag legitimate players.
3. [Security and cheat mitigation tactics](https://create.roblox.com/docs/scripting/security/security-tactics)
   - The server is the source of truth for critical simulation state and decisions.
   - Assume client input, client-owned physics and engine interaction events can be manipulated. Use server-side validation and proportional/reversible enforcement.
4. [RunService](https://create.roblox.com/docs/reference/engine/classes/RunService)
   - Server runtime sampling can use server-only simulation events; Heartbeat runs after physics simulation and provides elapsed time. Selection of Heartbeat/PreSimulation/PostSimulation should follow the semantics required by the validator.

## AFTERLIFE source cross-reference

- `src/server/Services/MovementValidator.lua` performs server-observed movement sampling and uses injected policy evaluation, per-character movement context and violation handling.
- `GameplayRuntimeFactory.lua` creates MovementValidator inside the exact admitted match runtime. It supplies the configured sample interval, maximum sample gap, exemption duration, policy provider and violation handler from an injected owner-approved configuration.
- `MatchService:BindMovementValidator` binds the same validator to ObjectiveInteractionAdapter and EscapeCoordinator; failed second binding rolls the first binding back.
- `ObjectiveInteractionAdapter`, `EscapeCoordinator` and `TrustedInteractionAdapter` consume the server trust boundary for proximity-sensitive interactions. Those adapters retain their own authoritative permission, line-of-sight/context and rate-limit checks.
- MatchPlace readiness requires the MovementValidator module; the gameplay factory fails closed if the injected movement policy/config is incomplete.

## Configuration boundary

Do not add a guessed global WalkSpeed, maximum burst distance, sample cadence, exemption duration, teleport grace or enforcement penalty. These must be explicitly supplied by the approved, map-/mode-aware runtime policy binding. A validator being present does not prove that its policy is production-approved or calibrated; it proves only that the server trust boundary has a runtime owner.

Movement evidence should be treated proportionally and reversibly. A single sample anomaly must not silently create permanent punishment. The owner callback owns violation classification and consequence; the validator owns evidence capture and bounded movement context.

## OD-070 owner decision reconciliation

The canonical Obsidian mirror decision register at PR #107 head `ac5218eba130ebb28716e499c685a9725c507a12` marks OD-070 Approved. Vault PR #109 head `b418f0c1d66d40f2721562cd2d68bbd47cad7de9` provides the code reference.

Approved rule:
- Party identity controls atomic admission/continuity, not initial Threat-role exclusion.
- After the final authoritative roster is formed, any one admitted party member may be selected as the sole Threat; all other group members remain Survivors in the same match.
- Keep exactly one human Threat and 1–11 Survivors in a 2–12 roster.
- Active public backfill remains Survivor-only under OD-067 and requires explicit server-authored BackfillOpen and exactly one existing Threat.

Implementation cross-reference: `Design/OD-070-PartyRoleEligibilityReconciliation.md` and `Design/Agent1RuntimeIntegrationConflictRegister.md` C17.

## Verification boundary

Current code changes and QA suite registration are source-level evidence. They are not a Studio runtime, multiplayer, false-positive calibration, exploit simulation or human-playtest result. Those remain separate verification and release gates.
