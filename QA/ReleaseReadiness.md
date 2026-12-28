# AFTERLIFE / RUIN SEASON — QA release-readiness report

**Audited integration head:** 84e195bc227afca2d49cbc7d8237f7f70a92d588
**QA branch:** qa/agent5-release-validation-20261228
**Assessment date:** 2026-12-28
**Decision:** **NO-GO — executed failures and Roblox external gates remain open**

## Current inventory

- Three Rojo projects are present: Junction/default, MatchPlace, and isolated test-only.
- Latest Agent 1 integration head contains **78 server test Scripts and 78 registered test paths**.
- Source and registration sets match exactly: no missing paths, unregistered sources or duplicates.
- Required coverage contracts span runtime integration, admission/transfer, gameplay/Threat, maps, results/rewards, persistence/recovery and client snapshot/publication for Agents 1–4.
- The test project currently has no redundant explicit Script class metadata on .server.lua file mappings. The QA verifier now rejects redundant class declarations if they recur.

## Executed CI evidence

The first full independent-gate run on the earlier 76-suite checkpoint (workflow run 52274373822) produced:

| Gate | Result | Executed evidence |
|---|---|---|
| Mapping and registration | **PASS** | 76/76 scripts registered; all three project mappings resolved; coverage contracts present. |
| Luau syntax | **FAIL** | Official compiler reported MatchBackend.lua line 854 expected ')' for pcall opened at 722, identifier error at 858, and unexpected end at 884. |
| Rojo builds | **PARTIAL FAIL** | default.project.json and match.project.json built; test.project.json failed because a file mapping declared Script explicitly while .server.lua already implied Script. Latest integration test.project.json removed this redundancy; fresh proof required. |
| Lune sandbox scripts | **FAIL** | 30/76 passed; 46/76 non-passing. Failure classes below. |
| Static lint/format/type | Advisory | Completed, but warning-level diagnostics are not execution passes. |

### Lune result breakdown from saved per-script logs

- 17 unsupported fake Roblox Instance classes (BindableEvent, StringValue, ParticleEmitter, Humanoid).
- 3 managed scheduler/yield limitations.
- 2 source parse failures in MatchBackend-dependent suites.
- 3 table freeze / readonly mutation exceptions.
- 21 remaining assertion, contract or other runtime failures requiring owner triage.

The 17 fake class cases and 3 scheduler cases are emulator blockers, not passes. The syntax, readonly, assertion and other runtime failures also remain failures until resolved. The updated Lune runner classifies known emulator limitations as blocked and includes them in the failing overall gate; it never upgrades them to passes.

## Findings for owning agents

- **Agent 1:** MatchBackend.RetryFailedPlayers has an official Luau parse failure in the audited run. MatchBackend-dependent transfer and party suites fail to require the module. Fix in the owner branch; QA does not edit this service.
- **Agent 1:** MatchmakingPolicy whole-party deferral, queue publish fencing, return failure policy and ReturnToHubCoordinator assertions did not satisfy the audited tests. Reconcile contracts and fixtures with the owning code.
- **Agent 2:** GameplayCatalog recipe count, MatchOutcomeCoordinator candidate readiness, MatchResultsRewardIntegration finalization status, RewardService recovery status and Threat ability reservation/initialization require review.
- **Agent 3 / Agent 1 map contract:** MapResourceDefinitionCompiler, MapInteractionManifestResolver and MapLoader readiness assertions require review against current map identity and compiler contracts.
- **Lune emulator:** BindableEvent, StringValue, ParticleEmitter, Humanoid and yielding threads are unsupported in the current fake runtime for these cases. Keep those suites explicitly engine-required until a sound emulator extension or Studio runner exists.

## External release gates

| Gate | Status |
|---|---|
| Roblox Studio Play/Run engine execution for all mapped Scripts | Unverified |
| StudioTestService / Team Test multi-client admission and disconnect/rejoin | Unverified |
| Dedicated published test-universe reserved-server and TeleportAsync recovery | Unverified |
| DataStore lease fencing, ordered mutations, durable results/rewards and shutdown | Unverified |
| MessagingService queue delivery, retries and duplicate delivery | Unverified |
| Physical five-map assets, interaction markers, collision and spawn inspection | Unverified |
| Client UX, input, accessibility, device and streaming review | Unverified |
| Approved PlaceIds, policy values, reward and monetization configuration | Unverified |

Use an isolated test universe for Studio API/DataStore access; Roblox warns Studio can access the same DataStores as the live experience when API access is enabled. Verify reserved-server transfers in a dedicated published test universe.

## Release decision

**NO-GO.** Do not merge or publish based on authored tests, a source compile, Rojo output or Lune emulation alone. Resolve application failures with the owning agents, execute the latest 78-suite CI run, then obtain Roblox Studio engine, dedicated test-universe service, map-content and UX evidence.
