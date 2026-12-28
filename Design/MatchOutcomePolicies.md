# Ruined Season — Match Outcome Policy Foundation

**Status:** Implemented policy modules on an unmerged draft branch; runtime composition and Studio verification pending.

## Ownership

- MatchService remains the sole owner of match phase and final outcome commitment.
- SurvivorStateService remains the canonical per-user participation state and revision owner.
- DisconnectPolicy evaluates disconnect, verified rejoin, grace-expiry and infrastructure-recovery decisions. It does not mutate participant state or timers.
- SurvivorVictoryPolicy evaluates one immutable participant snapshot. It does not mutate participants or finalize the result aggregate.
- The results/reward repository remains the durable owner of the immutable outcome and delivery obligations.

## V1 victory rule

RS_SVP_AT_LEAST_ONE_ESCAPED_CANDIDATE_V1 is a versioned implementation candidate based on the recommended AtLeastOneEscaped rule. It is not activated in MatchService; the precise victory threshold remains an owner-policy approval gate. One or more individually escaped Survivors produce team SurvivorVictory. Other players retain their own individual states; a single escape never rewrites the whole roster.

Extraction readiness is not an escape. Only the canonical participant state Escaped, committed through EscapeCoordinator and SurvivorStateService, counts.

The policy keeps the result pending while a disconnect, reconnect, downed-state or infrastructure-recovery decision remains unresolved. A terminal infrastructure failure or pre-start abort is AbortedNoContest. If the extraction deadline expires without an individual escape, or all Survivors reach terminal non-escaped states, the result is ThreatVictory.

## Disconnect policy

DisconnectPolicy.Evaluate returns the exact action/state tuple and has no hidden timers. The caller supplies a server-owned GraceDeadline; no client can select it.

- Survivor disconnect: DisconnectedPending; the match continues.
- Threat disconnect: pause the entire match during the grace interval.
- Verified rejoin: require exact match/map/roster identity, dedicated admission verification and a fresh profile lease; restore the canonical pre-disconnect state.
- Survivor grace expiry: mark only that participant terminal; do not infer a team result.
- Threat grace expiry: forfeit to Survivors.
- Infrastructure failure: RecoveryPending, never a player forfeit.
- Pre-start disconnect: AbortedNoContest, not a normal win/loss.

Grace duration, deadline creation and retry scheduling remain external server configuration/operations responsibilities and are intentionally not hard-coded by the policy module.

## Verification boundary

The two self-test scripts are added to test.project.json. They are authored but have not been executed in Roblox Studio. The modules are not yet wired into MatchPlace composition or MatchService. Map readiness, production readiness and release status are unchanged.
