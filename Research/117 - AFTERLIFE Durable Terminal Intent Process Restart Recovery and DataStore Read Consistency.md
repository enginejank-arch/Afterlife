# AFTERLIFE Durable Terminal Intent Process Restart Recovery and DataStore Read Consistency

**Date:** 2026-12-28  
**Workstream:** Agent 2 — match completion, results and recovery  
**Branch:** `codex/agent2-threat-runtime-match-completion`

## Crash-window finding

The previous terminal-result path froze a `TerminalSnapshot` in MatchService memory and retained a candidate in MatchResultsService memory. It retried persistence safely while the same process remained alive, but a MatchPlace process restart before the final Result + RewardPlan write could lose both in-memory objects. The transfer MatchRecord is not, by itself, a durable terminal outcome snapshot.

A result must not be rebuilt from the post-restart mutable SurvivorState/Objective/Threat state. Recomputing after disconnect recovery, map reload, or partial cleanup could change the terminal outcome or reward contribution facts.

## Implemented durable intent protocol

### Repository

`MatchResultsRepository` now exposes:

- `StoreFinalizationIntent(candidate, operationId)`
- `GetFinalizationIntent(matchId)`

The initial write stores one immutable candidate, its stable finalization operation ID and StoredAt under the match's existing aggregate key. The intent record is explicitly not a finalized result; `GetResult` returns Pending while the intent awaits the reward plan.

`FinalizeResult(candidate, rewardPlan, operationId, 0)` recognizes the matching stored intent and atomically upgrades the same aggregate to the final Result + RewardPlan + GrantDeliveryLedger. It clears FinalizationIntent only in that same successful write. A different candidate, result fingerprint or operation ID cannot replace the intent.

The existing finalized-result immutability checks remain. The aggregate validator accepts exactly two legal shapes:
1. A pending terminal intent with no Result, RewardPlan, grant ledger entries or return obligations.
2. A finalized Result + candidate-bound RewardPlan with validated grant and return ledgers.

Any hybrid, incomplete or mismatched shape fails closed as RecoveryRequired.

### Result service

`MatchResultsService:FinalizeMatch` now generates the finalization operation ID, stores the validated candidate as a durable intent, and only then calls RewardPolicy. If reward policy is Pending/Unavailable, the server can restart without losing the terminal candidate or operation identity.

`MatchResultsService:ResumeFinalization(matchRecord)` loads the durable intent, revalidates it against the current match record, reuses the persisted operation ID, rebuilds only the RewardPlan from that exact candidate, and commits the final Result + RewardPlan. It never calls the result candidate builder during recovery.

The service reuses one in-memory pending candidate for ordinary same-process retries and rejects changed request snapshots. On restart, recovery uses the already persisted candidate instead of trusting a new caller-supplied snapshot.

### MatchService startup recovery

`MatchOutcomeCoordinator:ValidateStoredCandidate(matchContext, candidate)` checks the stored result's MatchId/MapId/MapVersion/RosterRevision and exact currently approved policy revision, SurvivorVictoryPolicyVersion, DisconnectPolicyVersion and ResultDefinitionVersion. A changed, unapproved or unavailable policy keeps recovery blocked; it does not recalculate the winner.

`MatchService:ResumePendingFinalization()`:
1. Reads the persisted intent or already-finalized aggregate.
2. Validates exact map/roster identity and still-approved policy versions.
3. Stops timers and pauses Threat, objectives, escape, combat/revive, survivor state, hazards and wildfire through the existing pause propagation path.
4. Resumes MatchResultsService from the persisted candidate or reuses the already-finalized aggregate.
5. Activates the existing reward outbox and enters the existing Results phase through MatchService's current phase owner.
6. Keeps retryable state when a read, pause, reward handoff or Results transition is uncertain.

When no intent exists, the method returns `NotFound` and normal new-match startup can continue. Agent 1 must call this after the MatchService core runtime has been initialized and before the runtime can enter active gameplay. Pending/Unavailable must block normal start and be retried; RecoveryRequired requires explicit recovery rather than rebuilding a result.

## DataStore cache consistency finding

Roblox Creator Hub now explicitly documents that `GlobalDataStore:GetAsync()` may return a locally cached value for four seconds by default. It also documents `DataStoreGetOptions.UseCache = false` as the supported way to force a backend read, and specifically recommends bypassing the cache when verifying the result of a write whose call returned an error.

`MatchResultsRepository` now constructs `DataStoreGetOptions` with `UseCache = false` and passes it to `GetAsync` in `_read`. This is used for unknown-write reconciliation and finalization-intent discovery. The extra backend reads consume DataStore budget; they are intentionally limited to explicit recovery/read operations rather than added to per-frame paths.

Official references:
- [DataStoreGetOptions.UseCache](https://create.roblox.com/docs/reference/engine/classes/DataStoreGetOptions) — false bypasses the local cache and fetches the latest backend value.
- [Data store versioning, listing and caching](https://create.roblox.com/docs/cloud-services/data-stores/versioning-listing-and-caching) — default GetAsync cache lasts four seconds; use UseCache=false for immediate verification after write errors.
- [GlobalDataStore:GetAsync](https://create.roblox.com/docs/reference/engine/classes/GlobalDataStore) — GetAsync parameters and cache behavior.
- [Data stores](https://create.roblox.com/docs/cloud-services/data-stores) — UpdateAsync callbacks cannot yield and are the safe transform path for shared multi-server writes.
- [Player data and purchasing implementation](https://create.roblox.com/docs/cloud-services/data-stores/player-data-purchasing) — per-key serial request queues maintain operation order across retries.

The earlier cross-domain security and result identity references remain applicable:
- [Securing the client-server boundary](https://create.roblox.com/docs/scripting/security/client-server-boundary)
- [Network ownership](https://create.roblox.com/docs/physics/network-ownership)
- [Task scheduler](https://create.roblox.com/docs/performance-optimization/microprofiler/task-scheduler)

## Regression coverage

- `MatchResultsRepositoryTest`: durable intent storage, GetResult Pending state, fresh Repository instance restart, same operation ID and candidate, atomic upgrade to Result + RewardPlan, changed-intent conflict, and read-after-unknown-write reconciliation.
- `MatchResultsServiceTest`: a new service instance calls ResumeFinalization, does not rebuild the candidate, and reuses the operation ID captured by the first process.
- `MatchOutcomeCoordinatorTest`: stored candidate must match the currently approved policy revision and implementation versions.
- `MatchServiceResultHandoffTest`: fresh MatchService freezes the reconstructed runtime and proceeds to Results using a recovered terminal intent; no intent permits normal startup.
- `ResultBuilderValidatorTest`: candidate MapVersion must match the immutable MatchRecord map version.
- `test.project.json` remains 52 registered suites, and all registered source paths were present in the branch tree at the time of the latest check.

## Integration requirements for Agent 1

The MatchPlace lifecycle must:
1. Construct MatchService and all core services using the latest Agent 2 source contract.
2. Initialize the exact map and canonical participant/objective/Threat services.
3. Invoke `MatchService:ResumePendingFinalization()` before MatchRuntimeService can start/advance gameplay.
4. If it returns `true, "NotFound"`, continue normal startup.
5. If it returns Pending/Unavailable or false, keep the runtime from starting and use the injected bounded recovery scheduler.
6. If it transitions to Results, do not run the normal Preparation/Active gameplay start path.
7. Never call BuildCandidate or recompute a winner to recover a stored intent.

This method is intentionally exposed for Agent 1 to place at the correct composition/lifecycle boundary; Agent 2 does not create a competing MatchRuntimeService or MatchPlaceBootstrap owner.

## Verification status and limits

- CI compiles Luau, builds the three Rojo project manifests, and validates unique test registration. It does not execute TestEZ scripts.
- The service tests are deterministic source fixtures, not runtime proof of DataStore's actual error/consistency behavior.
- No Roblox Studio, multi-client, live DataStore, TeleportService, publishing or deployment is claimed.
- A process crash before the first durable terminal intent write cannot be reconstructed from volatile memory; the system keeps the match frozen while that write is uncertain, but true crash recovery begins only after the intent has reached durable storage.
- No owner policy values are changed. AtLeastOneEscaped, disconnect policy/grace, Threat tuning and reward amounts/eligibility remain gated.
- Live Obsidian is not connected in this session. This document is committed to the repository Research tree and indexed there; it is not claimed as a direct write to the Obsidian vault.
