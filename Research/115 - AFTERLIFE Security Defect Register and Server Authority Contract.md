# 115 — AFTERLIFE Security Defect Register and Server-Authority Contract

**Date:** 2026-12-28  
**Owner:** Agent 6 — Security and Exploit Prevention  
**Status:** Source review and focused interaction-boundary remediation. Runtime integration, Studio execution, and live exploit verification remain separate gates.

## Scope and repository truth

The review distinguishes the current main branch from parallel implementation branches. On main, the only inbound remote handler found in the source inventory is ReplicatedStorage/AfterlifeRemotes/LobbyRequest (RemoteFunction, handled by WaitingRoomServer.OnServerInvoke). LobbyNotification is server-to-client. The MatchPlace client protocol is a design draft on main, not a live inbound match remote.

The Agent 2 implementation branch adds the gameplay services and trusted interaction adapter. The Agent 4 branch adds the client match snapshot publisher and a client controller that listens for server events. The Agent 6 source fix is based on the Agent 2 branch and is intentionally not a replacement for Agent 1's runtime composition or Agent 2's Threat authorization.

## Remote and input surface inventory

| Surface | Direction / caller | Server boundary | Security status |
|---|---|---|---|
| AfterlifeRemotes/LobbyRequest | Client → server | WaitingRoomServer.OnServerInvoke | Strict action/field schemas, profile-session gate, per-action token bucket and action-specific service authorization present. Keep rate-limit and host/ownership checks covered by regression tests. |
| AfterlifeRemotes/LobbyNotification | Server → selected clients | FireClient | Outbound lobby/member snapshots; recipient selection is member-scoped in the server adapter. |
| RuinedSeasonRemotes/MatchSnapshot | Server → client | MatchSnapshotPublisher on Agent 4 branch | Recipient gate requires explicit roster membership; source review found PublishAll and PublishPlayer broadcast to every connected player. Agent 4 coordination required. |
| RuinedSeasonRemotes/MatchNotification | Server → client | MatchSnapshotPublisher on Agent 4 branch | Phase notification broadcast has the same recipient-gating requirement. |
| RuinedSeasonRemotes/MatchStatusResponse | Server → client | Publisher creates the remote | No inbound status-request handler is present in the inspected publisher/client slice. |
| Server-created ProximityPrompt.Triggered | Client-originated engine activation → server callback | Objective / escape adapters | Prompt activation alone is not trusted. Require player membership, role, current match/phase, alive character, range, line of sight, cooldown/rate limit, movement trust, and server-authored target/progress. |
| TrustedInteractionAdapter.HandleInteraction | Server adapter entry; future unified intent route | Registered target + match context + policy + movement validator + service adapter | Agent 6 fix reserves request identity before yielding work, verifies MatchId + MapId + MapVersion, bounds envelope shape, checks movement trust, and clears match-scoped state on teardown. |

No OnServerEvent handlers or client FireServer / InvokeServer calls were found in the inspected MatchPlace client source. The proposed unified MatchIntent protocol remains design-only on the inspected branch set. Re-run the inventory whenever the runtime composition branch is rebased or the protocol is implemented.

## Security defect register

| ID | Priority | Finding | State / owner |
|---|---|---|---|
| SEC-001 | High | TrustedInteractionAdapter wrote its idempotency record only after invoking downstream services. Concurrent duplicate request IDs could both cross the outer adapter before either was recorded. | Fixed in this branch; exploit regression test added. |
| SEC-002 | High | The interaction adapter had a permanent 512-operation ceiling and DestroyMatch did not clear operation/cooldown ledgers. | Fixed in this branch: bounded larger ledger, terminal-record expiry, and match teardown cleanup. |
| SEC-003 | Medium | Interaction match-context validation compared MatchId and MapVersion but omitted MapId. | Fixed in this branch; exploit regression test added. |
| SEC-004 | Medium | Interaction envelope accepted unrecognized fields. | Fixed in this branch with an exact field allowlist and bounded canonicalization. |
| SEC-005 | High | Agent 4 snapshot publisher sent MatchSnapshot and MatchNotification to every connected player, without requiring roster membership. | Fix proposed in owner-based PR #75; pending Agent 4 review and Studio delivery tests. |
| SEC-006 | High | MovementValidator exists only on its B3 branch and is not wired into the inspected MatchPlace composition. Objective interaction on the B3 branch requires movement trust; the Agent 2 generic trusted adapter did not. | Partially addressed in SEC-001 branch by fail-closed MovementValidator:IsTrusted dependency. Agent 1 must wire the validator/policy provider before trusted gameplay is production-ready. |
| SEC-007 | Medium | MovementValidator uses client-owned character root observations as a detection signal. The implementation is a horizontal movement heuristic and intentionally excludes vertical motion; it is not proof of server-authoritative physics. | Open integration/tuning gate — add state-aware policies and staging tests. |
| SEC-008 | High | MatchPlace bootstrap inspected on Agent 2 branch starts backend/arrival/profile/monetization services but does not yet construct the full gameplay/Threat runtime graph. | Open — Agent 1 owns composition; security review must be repeated on the composed graph. |
| SEC-009 | Medium | Resource, inventory, and crafting operation ledgers have finite capacities. Their bounds and cleanup/reconciliation behavior need load tests and match-end cleanup verification; never solve capacity by dropping uncertain/pending records. | Open — follow-up load/lifecycle audit. |
| SEC-010 | Medium | MovementValidator source contained an undeclared matchId identifier in validatePolicy's returned table. | Removed in B3 child PR #76; pending owner review and Luau analyzer verification. |

## Verified positive controls in inspected source

- WaitingRoomServer validates the invoking Player, exact action fields, profile-loaded state, input bounds, and per-action token-bucket rate limits; host checks and service-side state remain in server services.
- InventoryService.ApplyInventoryTransaction checks player inventory ownership, canonical transaction payload, source-service allowlist, expected revision, and operation replay. The state replacement and ledger write are a non-yielding commit boundary.
- ResourceService marks a node Claimed and records a Pending operation before the inventory transaction; a second collector sees the claim rather than winning the same node.
- CraftingService.CommitCraft records Committing before the inventory transaction and uses the same operation ID for reconciliation.
- ShelterService checks reservation ownership, validates placement server-side, consumes a server-defined buildable token, and only then invokes the server structure spawner. Structure damage requires a registered server source and deduplicates effect IDs.
- CombatService rejects client-provided damage fields and looks up damage/effect configuration from its server catalog, then checks target roster/role/participant state.
- ThreatService.RequestAbility derives Threat identity from server role service, checks map catalog, current phase, and request identity, and generates effect operation IDs server-side. Threat authorization remains Agent 2-owned.
- Escape checks role, match, phase, extraction readiness, participant state, server-observed range, line of sight and server-generated operation identity.

These are source-level controls; they are not a substitute for executable tests and integrated runtime verification.

## Persistence, matchmaking and transfer review

- Player profiles use the server-only DataStore `AFTERLIFE_PlayerProfiles_v1`, per-user keys, a FIFO per-user mutation queue, and a session lock containing JobId, a server-generated lease token and expiry. Each owned-session mutation rechecks the exact lease token and expiry inside UpdateAsync; renewal and release are token-fenced. Public safeProfile projections do not include SessionLock, lease token, purchase receipts or private reward ledgers.
- Match transfers use a DataStore-backed MatchRecordRepository. MatchBackend checks the host against the current lobby snapshot, connected roster, selected map readiness, StartToken and prepared record. TeleportOptions carries only MatchId and LobbyId; the private StartToken and reserved-server identity are not placed in TeleportData.
- MatchArrivalService checks GetJoinData source PlaceId and GameId, resolves the durable transfer by LobbyId/MatchId and the actual PrivateServerId, validates map runtime readiness, and relies on MatchBackend.RecordArrival to verify roster inclusion before admitting. TeleportData is a lookup hint, not admission proof.
- The global matchmaking queue uses DataStore UpdateAsync as its authoritative ledger, including a fenced WorkerLease, reservation acknowledgements and dispatch/unlock outboxes. MessagingService is documented and used as a wake-up transport rather than queue authority.
- Match results/rewards use an explicitly configured durable store provider and a per-match serialized repository with immutable result/reward fingerprints and claim leases. Reward and return work keeps uncertain states pending for reconciliation.
- No MemoryStoreService API use was identified in the inspected Agent 2 source tree. This is a source inventory finding, not a claim that no future or uninspected branch uses MemoryStore.

## Server-authority contract

1. **Identity:** derive Player, UserId, party, roster, role, team and profile identity from server-owned services. Never accept client-supplied identity as an authorization fact.
2. **World identity:** resolve target instances from a server-built registry. Require the registry target to remain inside the active map model. Compare MatchId, MapId and MapVersion on every cross-service request.
3. **Eligibility:** recheck active match admission, participant state, role, phase, pause state, ownership, cooldown, distance and line of sight at the authoritative mutation boundary.
4. **Movement:** treat character positions as untrusted input. Require a server-owned movement-trust decision for proximity-sensitive actions; use server-authoritative simulation where supported. MovementValidator is a detection/mitigation heuristic until server ownership and state-aware policies are demonstrated.
5. **Mutation:** clients submit intent only. The server computes progress, item deltas, craft outputs, placement transforms, damage, status effects, extraction, rewards and outcomes.
6. **Idempotency:** bind each stable operation ID to a canonical payload. Reserve in-flight IDs before any yielding callback. Same ID + same payload returns the same pending/terminal result; same ID + changed payload conflicts. Never issue a new operation ID to resolve an uncertain result.
7. **Concurrency:** claim scarce resources before yielding. Apply inventory changes at a non-yielding commit boundary under expected revision. Do not delete Pending/uncertain ledger entries to make room.
8. **Rate limiting:** apply server-side per-player and per-action limits before expensive validation or DataStore/MemoryStore work. Clean ephemeral limiter state on PlayerRemoving and match teardown.
9. **Replication:** publish safe projections only to authenticated/admitted recipients. Do not replicate private transfer data, profile lease tokens, operation ledgers, private lobby metadata or another player's role/hidden information.
10. **Persistence:** DataStore/MemoryStore keys, schemas, lease tokens, fencing and transaction decisions are server-only. Treat teleport data as untrusted hints; independently validate durable transfer records, place/server identity, expiry, roster and one-time admission.
11. **Observability:** log bounded reason codes and operation IDs, never credentials or raw private payloads. Keep audit logs useful without leaking session secrets.
12. **Release gate:** no system is considered secure because a module exists. Require the full composition, automated Luau analysis, Studio multi-client tests, exploit regression suite, and staging validation.

## Replication and hidden-state review

RoleService stores assignments in server-side match tables and resolves roles through GetPlayerRole/IsThreat/IsSurvivor; the inspected RoleService does not publish role attributes to Player Instances. MatchService maintains the authoritative snapshot server-side. The publisher's per-player projection includes only OwnRole, but prior recipient selection leaked match metadata to non-roster players; PR #75 gates every publisher send path on RosterUserIds. Admission/profile attributes visible to clients are coarse status flags and timestamps/reasons, not transfer tokens or private persistence state. Map template/marker attributes are authored gameplay configuration, not secret credentials.

## Tests and execution status

tests/TrustedInteractionAdapterSecurityTest.server.lua adds regression cases for:
- two concurrent requests with the same ID while the first downstream operation yields;
- stable replay after successful completion;
- MapId mismatch despite matching MatchId and MapVersion;
- rejection of unknown request envelope fields;
- fail-closed movement trust;
- clearing operation/cooldown records on DestroyMatch.

The test is authored as a server Script for the repository's Rojo/Studio test project. It has not been executed in Roblox Studio or a live server from this environment. A test file existing is not evidence of a passing execution.

## Required coordination

- **Agent 1:** inject and start MovementValidator from the authoritative MatchPlace composition root; provide reviewed policy for all movement states; call ResetPlayer/GrantExemption only from authorized server recovery/ability paths; verify all gameplay services share the same MatchId/MapId/MapVersion and admission state.
- **Agent 2:** preserve ThreatService ownership. Ensure all ability executor callbacks validate target instance identity, current phase/map version and server-observed range/line of sight; run all Threat/Combat exploit tests in the composed runtime.
- **Agent 4:** change snapshot publication to require roster/admission membership for both snapshot and phase notification recipients. Add regression tests proving an unadmitted player receives no match identity, state, role or objective information.
- **B3 / MovementValidator owner:** correct the strict-mode matchId reference; publish a server-owned, state-aware movement policy and execute movement tests. Do not treat horizontal speed-only checks as a general anti-teleport/flight solution.

## Evidence and known limitations

This review used the tracked source trees and test scripts on main, Agent 2, Agent 4 and B3 feature branches. It did not connect to a live Roblox Studio session, run a real multi-client exploit test, run Luau analyzer/TestEZ, inspect live DataStore/MemoryStore instances, or validate production teleport behavior. The tracked Research/Design files were available through GitHub; a live Obsidian vault connector was not available in this session.
