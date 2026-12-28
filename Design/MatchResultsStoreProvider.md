# Ruined Season — MatchResultsStoreProvider

**Status:** Implemented as a fail-closed configurable provider; production configuration absent and runtime composition pending.

## Purpose and ownership

MatchResultsStoreProvider opens the platform DataStore selected by explicit server configuration and gives MatchResultsRepository the store/key/schema/claim-lease dependencies. It does not own result, reward or return records; MatchResultsRepository remains the sole per-match aggregate writer.

## Required configuration

No production values are supplied by this module. Construction requires a server-only configuration with all of:

- `StoreName`
- `Scope`
- `KeyPrefix`
- `SchemaVersion`
- `ClaimLeaseSeconds`

Missing values cause `Open()` to return unavailable before DataStoreService is called. There is no implicit default store name, scope, namespace, schema or lease duration.

## API

- `Open()` validates configuration, obtains exactly the configured DataStore and verifies GetAsync/UpdateAsync.
- `GetReadiness()` reports whether the store contract is available.
- `GetRepositoryDependencies()` supplies Store, KeyBuilder, SchemaVersion and ClaimLeaseSeconds for MatchResultsRepository after a successful open.
- `GetStoreIdentity()` exposes non-handle configuration metadata for diagnostics.
- `Destroy()` closes the provider object idempotently; the platform DataStore itself is not destroyed.

The generated key is the explicitly configured prefix plus the validated MatchId. The provider does not invent a store identity or write to the store.

## Integration status

- Source module exists on draft PR #42.
- Seven deterministic tests are authored and registered in test.project.json.
- Current MultiplayerConfig does not yet provide the required production MatchResultsStore settings; the provider therefore remains unavailable until those settings are approved and configured.
- MatchPlaceBootstrap does not yet construct the full gameplay/results/return service graph.
- No live DataStore test, Studio run, publishing or deployment has occurred.
