# 119 - AFTERLIFE Durable Result-Key Discovery and DataStore Request Budget Gates

**Prepared:** 2026-12-28  
**Repository:** enginejank-arch/Afterlife  
**Base:** 5156ce1e4114267a9f39773ba290710250a3649b  
**Prior implementation:** Agent 7 PR #85 / Research/115; current Agent 2 FinalizationIntent repository

## Design objective

Rediscover durable result aggregates after a server restart without a second DataStore index or dual-write consistency risk. Key discovery uses the same DataStore as the immutable Result, FinalizationIntent, reward ledger and return ledger.

## Implemented

1. The repository accepts explicit key prefix, reverse MatchId parser and StandardList/StandardRead/StandardWrite budget callbacks. Discovery is opt-in and requires the full dependency set.
2. ListMatchIds calls ListKeysAsync(prefix,pageSize,cursor or empty,excludeDeleted=true), safely reads DataStoreKey.KeyName, validates prefix and parser output, validates MatchId, and round-trips through the existing KeyBuilder. Malformed identities fail closed as RecoveryRequired.
3. Page sizes are bounded 1–50. Empty pages with continuation cursors are retained and callers resume from that cursor rather than assuming completion.
4. GetAsync is preflight-gated by StandardRead, UpdateAsync by StandardRead plus StandardWrite, and ListKeysAsync by StandardList. Missing, invalid or exhausted budget observations defer the request. Budget preflight is not a reservation.
5. MatchResultsStoreProvider validates ListKeysAsync, requires explicit MatchIdFromKey and ReturnFailurePolicy, and supplies modern DataStore request-budget callbacks.
6. A new registered test covers multi-page discovery, empty-page continuation, deleted-key exclusion, canonical key identity and budget exhaustion. Provider tests validate the exact request categories.

## Roblox Creator Hub research cross-reference

- DataStore.ListKeysAsync: https://create.roblox.com/docs/reference/engine/classes/DataStore
- DataStoreKeyPages: https://create.roblox.com/docs/reference/engine/classes/DataStoreKeyPages
- DataStoreKey.KeyName: https://create.roblox.com/docs/reference/engine/classes/DataStoreKey
- DataStoreService:GetRequestBudgetForRequestType: https://create.roblox.com/docs/reference/engine/classes/DataStoreService
- DataStoreRequestType (StandardRead, StandardWrite, StandardList): https://create.roblox.com/docs/reference/engine/enums/DataStoreRequestType
- Data store errors and limits: https://create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits

These are cross-referenced with Research/33, Research/34 and Research/115. The prior PR #85 code is selectively ported; current FinalizationIntent, Result, RewardPlan, GrantDeliveryLedger, ReturnLedger and aggregate validation remain intact.

## Integration boundary

The prior recovery worker/scheduler is not wired by this PR. Future composition must inject the same exact result repository into MatchResultsService, RewardService, ReturnToHubCoordinator and the recovery worker. BuildReturnContext and store config are still owner-controlled inputs. No new index DataStore, schema or guessed key encoding is created.

## Verification boundary

PR CI runs on this branch. Lune is not Roblox Studio; no live DataStore, TeleportService, MessagingService, reserved-server, multiplayer or published-server verification is claimed.
