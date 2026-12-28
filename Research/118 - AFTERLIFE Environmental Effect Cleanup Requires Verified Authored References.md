# AFTERLIFE Environmental Effect Cleanup Requires Verified Authored References

**Date:** 2026-12-28  
**Workstream:** Agent 2 — Threat gameplay and reversible environmental effects  
**Implementation:** `src/server/Services/MapHazardService.lua`  
**Regression:** `tests/MapHazardPauseTest.server.lua`

## Source audit finding

ThreatAbilityRuntime and ThreatService already retain uncertain effect/telegraph outcomes and delegate environmental-effect ownership to MapHazardService. MapHazardService owns the reversible effect ledger, expiry clock, physical adapter pause/resume, and match teardown.

A failure-path weakness remained in `ClearHazard` and `DestroyMatch`: both retrieved the authored definition and region, then evaluated `definition.Clear` before validating that the definition and region still existed. Also, `Clear` returning an explicit false result was not distinguished from a successful undo as long as the protected call itself did not throw. In some cases this could throw outside the cleanup pcall boundary or mark an environmental effect Cleared despite an explicit failed undo.

## Implemented change

### ClearHazard

Before invoking the reversible adapter, it now requires:
- a table effect definition with a callable `Clear`;
- a non-nil Instance region with a live parent;
- a successful protected call;
- a return value that is not explicit `false`.

Missing adapter/region, thrown adapter errors or explicit undo failure returns Unavailable with a stable reason. The authoritative effect record remains in its current non-Cleared state; the region effect index is not removed and no Cleared event is emitted. Repeated cleanup can retry after the authored reference/adapter failure is repaired.

An already-Cleared effect remains idempotent and returns AlreadyApplied.

### DestroyMatch

Match teardown now performs the same preflight checks for each active effect and does not remove the match ledger until every reversible active effect has been successfully undone. It returns false with an effect-specific cleanup reason when a required adapter or region is missing or its Clear callback fails. Previously completed clears remain idempotently skipped on a retry.

The change does not invent an alternative undo operation or forcibly destroy affected geometry. It preserves the recovery obligation.

## Regression coverage

The existing registered `MapHazardPauseTest.server.lua` now exercises:
- a committed active hazard with a missing authored Clear definition;
- an explicit Clear callback failure returning false;
- a missing authored region reference;
- confirmation the effect remains Active and is not falsely marked Cleared;
- successful cleanup after restoring the definition/region;
- DestroyMatch refusing teardown when an adapter is missing, followed by successful retry after restoration.

This is deterministic service-double coverage. It is compiled by CI but was not executed in TestEZ or Studio during this pass.

## Roblox engineering cross-reference

- [Client-server security](https://create.roblox.com/docs/scripting/security/client-server-boundary): client requests are not permission to mutate arbitrary replicated Instances; validate identity and server-owned state before mutations.
- [Network ownership](https://create.roblox.com/docs/physics/network-ownership): client-owned physics may be manipulated; hazard and movement outcomes must be server-owned.
- [Task scheduler](https://create.roblox.com/docs/performance-optimization/microprofiler/task-scheduler): schedule simulation-dependent work in appropriate phases and avoid adding unbounded per-frame cleanup polling.
- [Data stores best practices](https://create.roblox.com/docs/cloud-services/data-stores/best-practices): persistent operations should remain explicit, idempotent and retryable. This informs the same cleanup contract: never declare success when a reversible side effect is uncertain.

The platform references provide engineering principles; they do not verify physical map effects in Studio.

## Remaining verification

- Execute MapHazardPauseTest and related Threat suites through TestEZ on a supported Roblox test runner.
- Validate all five maps' physical adapters, anchored geometry, collisions, and restoration after expiration/interruption/close in Roblox Studio.
- Confirm Agent 3's authored references remain stable and the effect adapters are version-pinned.
- No production map or ability tuning is approved by this cleanup change.
