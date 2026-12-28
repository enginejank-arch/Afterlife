# OD-070 — Party Role Eligibility Reconciliation

**Status:** Implemented in PR #69 source; runtime execution and integrated verification remain pending.  
**Owner decision authority:** Project Owner.  
**Canonical evidence:** Obsidian mirror PR #107, consolidated decision register at commit `ac5218eba130ebb28716e499c685a9725c507a12`, file `Architecture/2026-12-26 Ruined Season Consolidated Owner Decision Brief and Approval Register.md`.  
**Implementation cross-reference:** Obsidian mirror PR #109, head `b418f0c1d66d40f2721562cd2d68bbd47cad7de9`.  
**Game integration:** `enginejank-arch/Afterlife`, PR #69.

## Approved rule

OD-070 makes role eligibility independent from atomic party identity. A member of any admitted intact party may be selected as the match's sole human Threat Controller during initial final-roster role selection. All other admitted participants, including the other members of that party, become Survivors in the same MatchId. The final roster remains exactly one Threat and 1–11 Survivors, with a 2–12 player envelope.

OD-070 supersedes only OD-067's former initial-formation Survivor-only party-role restriction. It does not supersede:

- OD-065 atomic group admission/reservation: all members of an admitted party enter the same match or none do.
- OD-067 party-size and complete-group fit rules.
- OD-067 active public-backfill gate: backfill requires explicit server-owned `BackfillOpen`, an existing sole Threat Controller, and Survivor-only incoming eligibility.
- OD-068 verified post-match party continuity and per-member opt-in/return constraints.

No client role preference, party leader flag, queue ticket value or client-supplied assignment can choose the Threat. RoleService selects from the authoritative, completed roster using its persistent fairness history.

## Implementation on PR #69

| Layer | File | OD-070 behavior |
|---|---|---|
| Queue group normalization | `src/server/Services/MatchmakingPolicy.lua` | Accepts current `ControllerOrSurvivor` parties and legacy `SurvivorOnly` party tickets; normalizes complete parties to `ControllerOrSurvivor` for initial formation. Solo tickets remain explicitly controller-eligible. |
| Queue ticket authoring | `src/server/Services/PartyService.lua` | Emits `ControllerOrSurvivor` for whole party groups; GroupId, generation, revision and complete member list remain atomic. |
| MatchPlace admission | `src/server/Services/MatchService.lua` | Validates group identity and exact group size, then calls `ResolveInitialRoleEligibility` for every final-roster entry. Legacy Party `SurvivorOnly` transfer metadata is normalized; unsupported role-choice values fail closed. |
| Role assignment | `src/server/Services/RoleService.lua` | Receives the final roster's candidate map and chooses exactly one Threat via the existing persistent role-history/fairness transaction; every other participant receives Survivor. Party identity is not consulted as an exclusion. |
| Immutable result validation | `src/server/Services/ResultValidator.lua` | Preserves exact PartyGroups and roster identity while allowing one Threat member within a party; global roster invariants continue to require one Threat and 1–11 Survivors. |
| Post-match continuity | `src/server/Services/PartyContinuityPolicy.lua` | Allows a complete, returned party group to remain continuous regardless of whether a member was Threat or Survivor. All original member identities and individual completed returns remain mandatory. |

## Regression coverage

- `tests/MatchmakingPolicyTest.server.lua`: intact party-only 12-player formation, legacy `SurvivorOnly` ticket normalization, atomic whole-party Forming-match fill.
- `tests/PartyServiceGroupSnapshotTest.server.lua`: queue snapshot retains complete party identity and emits controller-eligible metadata.
- `tests/MatchServiceInitialRoleEligibilityTest.server.lua`: current and legacy party metadata normalize; solo contract remains explicit; unknown/client preference values are rejected.
- `tests/PartyContinuityPolicyTest.server.lua`: a returned party containing the prior Threat remains eligible for the same intact continuity group; generation, membership and return-ledger checks remain enforced.
- `tests/ResultBuilderValidatorTest.server.lua`: a valid immutable result containing one Threat inside an intact party is accepted; global single-Threat/roster invariants remain.

All paths are registered in `test.project.json` and the QA coverage contract. Registration and source validation are not equivalent to executing these suites. Roblox Studio/TestEZ and multiplayer role-selection evidence are still required.

## Separate active-backfill requirement

OD-070 applies to initial roster formation only. Do not reuse the initial role-normalization helper for Active backfill. Any future Active backfill implementation must require a server-owned explicit `BackfillOpen == true`, exactly one existing Threat Controller, available capacity, and an incoming Survivor-only group. The current Forming-match allocator is not an Active backfill implementation; it must not be described as one.

## Release boundary

This source reconciliation does not certify role-history DataStore operation, map runtime readiness, production queue worker activation, cross-lobby reservation/dispatch, MatchPlace bootstrap composition, PlaceId configuration, Studio deployment or human playtest. Missing production inputs remain fail-closed.
