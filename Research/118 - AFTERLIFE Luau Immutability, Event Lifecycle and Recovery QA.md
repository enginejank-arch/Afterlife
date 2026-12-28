# 118 - AFTERLIFE Luau Immutability, Event Lifecycle and Recovery QA

**Prepared:** 2026-12-28  
**Repository:** enginejank-arch/Afterlife  
**Runtime integration:** Agent 1 PR #69  
**QA follow-up:** Agent 7 PR #87  
**Evidence:** [GitHub Actions #52281461803](https://github.com/enginejank-arch/Afterlife/actions/runs/52281461803)  
**Execution environment:** Lune 0.11.2 / lune-test 0.3.2 Roblox API emulation, not Roblox Studio.

## QA history
- #52277658130: 79 scripts; 35 passed, 22 failed, 22 blocked.
- #52279458663: 82 scripts; 37 passed, 20 failed, 25 blocked.
- #52280436618: 83 scripts; 41 passed, 20 failed, 22 blocked.
- #52281461803: 83 scripts; 40 passed, 24 failed, 19 blocked.
Blocked tests reflect unsupported fake Instance classes and Lune scheduler limitations; they are not passes.

## Corrections
- Recursive snapshot freezing in SurvivorStateService and ThreatService now avoids freezing already-frozen child tables.
- RewardPolicy returns its already-deep-frozen config copy instead of re-freezing the root.
- SurvivorStateService now creates a real Roblox BindableEvent for StateChanged; service test doubles inject CreateSignal.
- ThreatService exposes validated RosterRevision in its immutable snapshot.
- MarkDisconnectedTerminal checks the stable operation ledger before current-state eligibility, preserving AlreadyApplied for exact replay and Conflict for changed payload under the same operation ID.

## Regression coverage
SurvivorStateService tests inject the signal factory in all instances, provide Phase in all match contexts, assert immutable nested snapshots, and verify disconnect terminal replay plus changed-payload conflict. RewardPolicy tests exercise detached immutable config ownership. Agent 1 has already corrected the stale ThreatService no-replay counter assertion in its current branch.

## Remaining QA
The latest run #52281461803 reports 40/83 passing, 24 failing and 19 blocked. Remaining failures include catalog/map/resource contract mismatches, fake Model/Instance identity, transfer/result/reward/outcome integration, movement validation and Threat target eligibility. Production server authorization, fail-closed readiness and Roblox identity checks must not be weakened to satisfy emulator gaps.

## Roblox Creator Hub references
- Luau tables: https://create.roblox.com/docs/luau/tables — permanent table freezing and guarded recursive-freeze patterns.
- table.isfrozen: https://create.roblox.com/docs/reference/engine/libraries/table.
- DataStore ListKeysAsync: https://create.roblox.com/docs/reference/engine/classes/DataStore.
- DataStoreKeyPages: https://create.roblox.com/docs/reference/engine/classes/DataStoreKeyPages.
- DataStoreService request budgets: https://create.roblox.com/docs/reference/engine/classes/DataStoreService.
- DataStoreRequestType: https://create.roblox.com/docs/reference/engine/enums/DataStoreRequestType.
- Data store listing/cache: https://create.roblox.com/docs/cloud-services/data-stores/versioning-listing-and-caching.
- Data store errors/limits: https://create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits.

Cross-reference Research/33, Research/34, Research/114–116 and Agent 7 PR #85/Research/115. Durable result-key discovery must preserve Agent 2's FinalizationIntent aggregate rather than wholesale replacing MatchResultsRepository.

## Release gates
MatchPlace bootstrap remains fail-closed pending an approved dependency graph. PlaceIds, result DataStore identity/scope/prefix/schema/claim lease, return policy, recovery cadence, BuildReturnContext, reward eligibility/value and real map assets require canonical inputs. Lune is not Studio; no live DataStore, TeleportService, MessagingService, reserved-server or published-server verification is claimed.
