# Research/113 — AFTERLIFE Disconnect Transition Replay, Grace Expiry Recovery and Pause Reconciliation

**Date:** 28 December 2026  
**Branch:** `codex/agent2-threat-runtime-match-completion`  
**Authority:** OD-021/022/023 provide semantic boundaries only. This note does not approve a disconnect policy version, grace duration, retry interval or attempt ceiling.

## 1. Defect and root cause

The previous MatchService flow committed `DisconnectedUserIds[userId] = true` before `MatchOutcomeCoordinator:HandleDisconnect` had durably committed the participant's pending state. The coordinator can legitimately return Pending when policy configuration, canonical participant/objective snapshots, or SurvivorState persistence is unavailable. A later PlayerRemoving replay then saw the duplicate marker and returned without retrying the missing transition.

A related recovery gap existed after the grace timer fired: a transient policy/state failure could consume the one timer callback without retaining a replayable terminalization obligation. Timer delivery slightly before the authoritative grace boundary also needed to be treated as an early callback, not final completion.

## 2. Stable request identity

`MatchService:_startDisconnectRecovery` creates one per-user pending request with MatchId/UserId, one server-generated DisconnectId, one OccurredAt timestamp, the Player instance needed by the policy adapter, and the eventual policy revision and grace deadline pinned by MatchOutcomeCoordinator on the first complete policy read.

The request is preserved while the coordinator returns Pending/Unavailable/RecoveryPending. Retrying reuses the same ID, occurrence time, policy revision and computed deadline. If the policy revision or configured grace-derived deadline changes, the existing request stays Pending rather than silently moving the player's grace window.

The duplicate-disconnect marker is committed only after a canonical outcome action and participant transition have been accepted. Before retrying, MatchService reconciles an already-terminal participant state so a completed escape/elimination/disconnect cannot strand the request.

## 3. Bounded recovery contract

The MatchService constructor accepts `ScheduleDisconnectRecoveryRetry`; if not supplied, it can use the existing injected cleanup retry adapter as a compatibility fallback. The scheduler contract is:

```lua
ScheduleDisconnectRecoveryRetry(retryKey, attempt, callback) -> scheduled: boolean, reason?
```

- Retry key: `disconnect-recovery:<MatchId>` (one recovery stream per active match).
- Attempt: monotonically increases per scheduling attempt; the retry ceiling/backoff remains owned by injected configuration.
- Callback: re-enters `MatchService:RetryPendingDisconnects()`.
- One retry pass processes pending player transitions in sorted UserId order, then unresolved Threat pause propagation, then grace expiry obligations and missing timer schedules.
- Retry exhaustion does not delete pending state or manufacture a terminal result. It leaves an explicit recovery-pending/exhausted state and exposes `RetryPendingDisconnects()` for an operator/supervisor/manual recovery trigger.

The retry coordinator must be injected by Agent 1's per-match composition root; it must use the same bounded scheduler policy and cleanup lifetime as the rest of the active runtime. Do not create a private unbounded loop, fixed polling timer or hardcoded attempt ceiling in MatchService.

## 4. Grace-expiry and early timer behavior

The expiry event is keyed by the same DisconnectId and grace deadline. When the callback runs:
1. MatchService validates the exact stored event identity.
2. It marks the timer callback as consumed before calling canonical policy/state code.
3. Any pause propagation, policy, canonical snapshot or terminal participant-state Pending response stores `GraceExpiryPending=true` and schedules the same per-match recovery stream.
4. RetryPendingDisconnects re-enters `HandleDisconnectGraceExpired` with the same identity.
5. A successful ThreatForfeit or Survivor terminal transition marks the expiry obligation complete; final match resolution still goes through MatchService/MatchOutcomeCoordinator and durable results.

If the callback is early and the candidate policy returns `StaleOrEarlyGraceExpiry`, MatchService re-arms the same DisconnectId/grace deadline. It must not mark the event terminal or extend its deadline. Reconnect removes the pending disconnect/expiry record only after MatchOutcomeCoordinator validates exact admission, profile lease, MapVersion and RosterRevision.

## 5. Threat disconnect pause convergence

A Threat departure must pause all domains before the grace window becomes an active match-time pause:
- ThreatService request/telegraph state;
- ThreatAbilityRuntime resource/cooldown clocks and embodied Threat movement;
- ObjectiveService mutations;
- SurvivorStateService transitions (except the disconnect/reconnect/grace operations needed for recovery);
- EscapeCoordinator extraction;
- CombatService effects and revive clocks;
- MapHazardService active effect hooks and hazard expiry timers;
- WildfireSpreadService pending spread timers.

Any failed domain pause/resume remains visible as `PausePropagationPending` and is retried before grace-expiry outcome evaluation. Active map effect adapters expose reversible Pause/Resume hooks; Root Snare unregisters touch triggers and restores its current Survivor movement changes during pause, while resumable effects restore only their owned active state.

## 6. Regression coverage

`MatchServiceDisconnectRecoveryTest.server.lua` covers:
- pending canonical participant persistence does not commit the duplicate marker;
- retry uses the same DisconnectId, OccurredAt, policy revision and GraceDeadline;
- bounded scheduler exhaustion retains the request and manual RetryPendingDisconnects completes it;
- a consumed grace timer whose canonical policy action is Pending remains retryable;
- an early grace callback re-arms the same identity/deadline instead of completing it.

Additional coverage in the Agent 2 branch covers all 21 Threat/catalog/effect pairings, active-effect pause/resume across the map catalog, pause-domain fail-closed rollback, corrupted Threat cooldown ledger, and per-map Threat orchestration.

## 7. Integration ownership

- **Agent 1 / PR #69:** inject `ScheduleDisconnectRecoveryRetry(key, attempt, callback)` from the bounded retry scheduler into MatchService. Keep MatchService as the sole phase/outcome owner and GameplayRuntimeService as the per-reserved-server lifecycle owner. No duplicate retry scheduler.
- **Agent 2 / PR #66:** owns MatchService disconnect policy orchestration, Threat service/effect behavior and the immutable result handoff.
- **Agent 3 / PR #63:** owns authored five-map world assets and version-pinned regions.
- **Agent 4:** owns Survivor warning/counterplay presentation.
- **Project owner:** must approve executable disconnect policy version and grace configuration before production readiness. The candidate DisconnectPolicy and SurvivorVictoryPolicy remain rejected by the production provider.

## 8. Verification truth

The current `test.project.json` registers 52 server suites and every mapped source path was checked present on the branch. The tests have been authored and registered, **not executed**. GitHub Actions run [#52271252571](https://github.com/enginejank-arch/Afterlife/actions/runs/52271252571) passed pinned Luau CLI 0.751 compilation, Rojo 7.8.1 builds of default/match/test projects, and validation of the 52 registered test paths on source head `6e405fbcfe231fb0241a045218e2c45c8568cc66`. It does not run TestEZ or Roblox Studio. No Luau parse/type check, TestEZ, Rojo build, Studio, multiplayer, DataStore/TeleportService, publish or deployment result is claimed. The five maps and 21 Threat profiles remain non-production until approved configuration/content and Studio gates are satisfied.
