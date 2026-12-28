# Agent 07 — Audio Identity, Cue Semantics and Production Backlog

**Project:** Ruin Season  
**Date:** 28 December 2026  
**Status:** Agent 07 working specification; not owner-approved final audio canon  
**Branch:** `agent07/ruin-season-audio-runtime-foundation-2026-12-28`

## 1. Authority and evidence boundary

This specification extends the owner-approved cinematic stylized survival-horror direction without replacing it. The Art Direction Bible requires atmospheric depth with gameplay legibility, controlled effects, distinct map identities and fair threat presentation. The five map dossiers define proposed map-specific threats, hazard families and counterplay. They remain design/content specifications, not proof of runtime behavior.

The canonical Audio Design index requires semantic cue IDs, intent, priority, cooldown/rate limits, mix/privacy constraints and non-audio equivalents. The 26 December controller review records the old controller as prototype-only, unintegrated and untested, with placeholder SoundIds and defects in master gain, overlapping ducking, proximity privacy, polyphony and cleanup. The 27 December audio batch contains seven written production briefs, not recordings.

**No audio recording, Roblox asset ID, licensed source, import, or production-ready cue is established by this work.** The new catalog keeps every SoundId unset.

## 2. Existing audio source inventory

The game repository contains 28 modules under `prototypes/audio/`. They remain outside runtime mappings and must not be treated as implemented audio playback.

| Module | Existing responsibility | Disposition |
|---|---|---|
| AFTERLIFEAudioController | Legacy playback/controller prototype | Preserve; do not promote without defect fixes |
| AFTERLIFE_SoundDesignCatalog | Older cue recipes and sound design | Historical reference; reconcile naming |
| AcousticMaterialProfiles | Material response policy | Reuse candidate after surface contract review |
| AcousticZoneDirector | Interior/exterior zone blend | Prototype; inspect legacy SoundGroup dependency |
| AmbienceDensityBudget | Ambient event fatigue budget | Reuse candidate |
| AudioAccessibilityMap | Captions and visual-equivalent map | Reuse candidate; reconcile with current HUD |
| AudioCueScheduler | Cue cooldown/concurrency/phase adapter | Reuse candidate; requires manifest contract |
| AudioEventBudget | Per-listener event budget | Reuse candidate |
| AudioMixPolicy | Original mix resolver | Reference; replace known master/UI preference defects |
| AudioOcclusionDirector | Client occlusion/filter behavior | Prototype; inspect per-frame/performance and privacy assumptions |
| AudioVariationPool | Controlled take selection | Reuse candidate after approved assets exist |
| AuthoredSilenceDirector | Reversible ambience dropouts | Reuse candidate; only server-confirmed state |
| EnvironmentalMemoryDirector | Sparse map ambience selection | Reuse candidate; non-informational only |
| EnvironmentalSoundscape | Legacy adaptive ambience playback | Preserve; placeholder assets and lifecycle review required |
| FootstepVariationSelector | Step variation policy | Reuse candidate after movement event authority review |
| LowHealthCuePolicy | Rate-limited health cues | Candidate; current approved health bands required |
| MapSoundscapeState | Map ambience policy | Incomplete V1 coverage (only two map IDs) |
| ObjectiveAudioDirector | Objective/interaction playback | Preserve; old cue/event contract needs reconciliation |
| ObjectiveMilestonePolicy | Sparse objective milestones | Reuse candidate; authoritative progress only |
| RadioDispatchPolicy | Captioned radio queue | Candidate; only if radio events exist in gameplay contract |
| ShelterAcousticBlend | Shelter/exterior blend policy | Reuse candidate; never imply invulnerability |
| SoundscapeManifest | Legacy cue/phase manifest | Useful source; explicitly says not to build new systems on legacy SoundGroup routing |
| SoundscapeTransitionPolicy | Ambient transition policy | Candidate; approved snapshots only |
| SurfaceFootstepPolicy | Surface-to-cue policy | Candidate; surface must come from approved movement data |
| SurvivorBodyAudio | Movement/body playback | Preserve; client bootstrap and asset dependencies missing |
| ThreatAudioDirector | Threat presentation | Preserve; event/phase authority and privacy review required |
| ThreatProximityCuePolicy | Coarse perception-band selection | Reuse candidate; do not pass raw distances or hidden positions |
| WardenSignatureAudio | Warden-specific playback | Preserve; exact-distance prototype API must not be promoted |

The vault-side current `RuinedSeasonAudioController.lua` is a separate source artifact from the historical game-repository `AFTERLIFEAudioController.lua`. Keep their provenance distinct.

## 3. Five-map acoustic identity

These are original direction proposals aligned to each map's existing fantasy. They are not new mechanics. Ambient cues must not masquerade as footsteps, threats, objectives, hazards or route-state changes.

### 3.1 The Hollow Forest — `HollowForest` / The Warden

**Core acoustic promise:** a dense, damp forest wrapped around an abandoned research-industrial footprint. Quiet gaps, soft canopy movement and restrained facility hum make the space feel watchful without creating false threat signals.

- **Bed:** soft canopy air, sparse foliage movement, rare distant organic texture, low research-facility electrical hum.
- **Material foley:** damp soil compression, leaf litter, root/packed earth, wet stone, weathered metal and interior concrete.
- **Landmark texture:** a distant antenna/electrical resonance may establish the facility silhouette, but must not announce an objective state.
- **Threat identity:** the Warden uses controlled breath/organic-mechanical friction and a narrow, deliberate movement signature. Avoid a generic roar or continuous heartbeat.
- **Ability mapping:** Scent Trace = short broad-sector confirmation; Pounce = distinct wind-up then compact release/recovery; Root Snare = local ground disturbance only when the trap is legitimately perceptible; Echo Howl = distant signature with coarse sector meaning; Shadow Step = paired entry/exit cues with no exact hidden-position reveal.
- **Counterplay:** all warnings follow actual server-owned ability phase and match the approved animation/visual tell. Miss/recovery must not sound like a successful hit.

### 3.2 Rookery Fairgrounds — `RookeryFairgrounds` / The Bellman

**Core acoustic promise:** a shuttered midway where mechanical remnants, canvas and distant metal resonance create uncertainty. The Bellman is the only source allowed to create deliberately misleading audio, and every lure must have a stable, learnable signature.

- **Bed:** wind through canvas, sparse ride-frame creaks, distant metallic resonance, low midway air; no cheerful carnival music or playful crowd loop.
- **Material foley:** faded timber, metal ride frames, canvas, ticket-booth surfaces, concrete and maintenance flooring.
- **Threat identity:** Bellman signature combines a restrained tolling resonance and aged mechanical cadence. It must not be confused with ordinary ride machinery.
- **Ability mapping:** Tolling Bell = unmistakable bell strike plus broad marked pressure-sector equivalent; Mirror Lure = a distinct non-critical lure signature that cannot impersonate trusted UI; Ride Reversal = mechanical clank plus route-state visual; Showtime = short committed attack onset aligned with spotlight/stance telegraph.
- **Counterplay:** never fake objective completion, Survivor UI, trusted system text or an unearned extraction cue. A lure must be verifiable through another channel.

### 3.3 Ashglass Foundry — `AshglassFoundry` / The Breaker

**Core acoustic promise:** heavy, heat-worn industrial spaces with furnace pressure, metal strain and compact impacts. Physical weight comes from timing and material body, not uncontrolled bass.

- **Bed:** furnace pressure, sparse steam release, distant casting/mechanism movement, ash/wind through large halls.
- **Material foley:** metal grating, concrete, refractory floor, timber/utility interior and controlled debris contact.
- **Threat identity:** the Breaker has a heavy, mechanically loaded movement signature. Avoid the same footstep or attack transient used by the Warden/Bellman.
- **Ability mapping:** Grounding Blow = loaded foot plant/short warning followed by restrained impact; Ripper Charge = rev/shoulder-set onset and lane-aligned release; Forge Lock = mechanical locking sequence with alternate-route UI; Tempered Hide = restrained heat/metal tension state, not an invulnerability flourish.
- **Counterplay:** no heavy transient may imply a hit unless the authoritative combat event confirms it. Ambient steam/heat cues remain separate from Breaker ability cues.

### 3.4 The Forgotten Valley — `ForgottenValley` / The Tempest

**Core acoustic promise:** exposed valley weather, rain, floodwater, damaged utility infrastructure and warm shelter contrast. The Tempest is a human environmental controller, not an embodied creature.

- **Bed:** broad valley wind, restrained rain texture, rare distant structure strain, utility hum/alarms only when the map state warrants them.
- **Material foley:** wet pavement, shallow water, gravel, timber, metal and interior floor transitions.
- **Controller identity:** a pressure-front/weather motif built from wind and infrastructure resonance, not a monster vocalization.
- **Hazard mapping:** Pressure Front = forecast band; Flash Flood = rising-water/flow signature; Grid Blackout = electrical interruption cue; Structural Shock = creak/dust/impact family tied to the marked hazard. Each requires the authored visual forecast and response window.
- **Counterplay:** audio must not imply a flood level, damage amount, strike location or countdown not supplied by the authoritative hazard state. A safe route remains readable with audio muted.

### 3.5 Cinderline Ridge — `CinderlineRidge` / The Wildfire

**Core acoustic promise:** exposed ridge wind, dry vegetation, distant fireline and containment activity. It must sound unlike Forgotten Valley: less rain/utility resonance, more wind/fuel/ember texture.

- **Bed:** ridge wind, sparse dry vegetation movement, distant contained crackle and low-density containment equipment texture.
- **Material foley:** gravel, stone, dry soil, timber ranger-station interiors and approved metal equipment.
- **Controller identity:** a moving fireline/pressure identity built from wind direction, ember texture and fire spread, never a humanoid roar.
- **Hazard mapping:** Wind Shift = forecast change; Spot Fire = localized ignition warning; Smoke Surge = marked route warning; firebreak/containment = restrained confirmation only after server-owned state change.
- **Counterplay:** do not use undifferentiated “fire loudness” for all hazard states. Smoke must not obscure the visual route equivalent. Do not imply a route is blocked unless the hazard state says so.

## 4. Threat and controller identity matrix

| Threat | Signature material | Presence | Wind-up/forecast | Active/release | Recovery/expiry |
|---|---|---|---|---|---|
| Warden | organic friction + restrained metal/forest resonance | sparse, coarse band | breath/friction onset | compact pounce/ability release | softened organic settle |
| Bellman | tolling metal + aged mechanism | distant signature, never generic ride noise | distinct bell/spotlight/stance | short theatrical mechanical release | single decay/ride mechanism settle |
| Breaker | heavy metal/industrial load | weight and mechanical strain | foot plant/rev/raised-body load | compact low-mid impact | heavy settle with silence window |
| Tempest | wind pressure + water + utility resonance | broad weather phase, not monster presence | forecast and affected sector | hazard-state change | rain/wind recede or event expiry |
| Wildfire | ridge wind + ember/fuel crackle | fireline ambience only | wind/spot/smoke forecast | bounded ignition/spread | containment/expiry/recovery |

Do not reuse a generic growl, footstep, attack transient or “danger drone” across all five. Shared bus routing and production tooling are acceptable; signatures are not interchangeable.

## 5. Gameplay semantic cue rules

- Event IDs represent authoritative game events, not animation guesses, client distance checks or local sound callbacks.
- A cue's semantic meaning must not claim more than the source event. Release is not proof of hit; objective interaction start is not proof of completion; extraction readiness is not individual escape.
- Threat proximity must use a coarse band already authorized for that listener. No exact distances, hidden target positions, bearings or source IDs are sent to the client by the audio relay.
- A cue must be sent only to players authorized to receive the underlying gameplay information. There is no general “broadcast all threat events” helper.
- Duplicate event IDs are rejected; repeated cues are rate-limited.
- Captions are generated from the semantic catalog, not from client-supplied arbitrary text.
- Critical cue priority cannot be displaced by ambient density budgets. Ambience, music and foley may yield.
- Mute/reduced-volume settings cannot remove the corresponding HUD/visual warning.
- Audio playback never advances a match phase, objective, combat result, hazard state, extraction or reward.

## 6. Music direction

Music is a sparse adaptive layer, not a continuous horror drone.

| Context | Direction | Trigger/transition rule |
|---|---|---|
| Main menu / The Junction | restrained identity motif with practical texture and room for UI | only while the relevant lobby/menu state is active |
| Map introduction | short map-specific tonal fingerprint, not a long cinematic sequence | only on approved map presentation state |
| Exploration | low-density texture or authored silence | no need for continuous music |
| Objective | restrained pulse/texture with no progress-countdown implication | only while objective state is active |
| Monster encounter | character-specific pressure layer, not shared generic chase loop | only on authoritative threat intensity/phase |
| Disaster encounter | weather/industrial rhythm derived from current map; no monster-style chase score | only on approved disaster phase |
| Critical danger | music reduces to leave room for critical cues | never replaces attack/hazard warning |
| Extraction | earned forward motion, restrained and short | only on authoritative extraction state |
| Results | concise emotional resolution | only after results are committed/presented |

No final instrumentation, tempo, key, duration, stem count or loop length is fixed here. These require owner/audio direction and actual listening tests. Avoid copyrighted trend tracks or recognizable imitation.

## 7. Technical architecture and integration contract

### Implemented in this branch

- Shared semantic catalog in `src/shared/Audio/AudioCueCatalog.lua` (81 semantic cues).
- Proposed five-map AbilityId/phase mapping in `src/shared/Audio/AudioAbilityCueMap.lua` for 21 map-dossier abilities; it does not define timing or authorize gameplay events.
- Pure adaptive mix policy in `src/shared/Audio/AudioMixPolicy.lua`.
- Priority-aware bounded voice budget in `src/shared/Audio/AudioVoiceBudget.lua`, consumed by the client when approved recordings are available.
- Priority-aware bounded voice budget in `src/shared/Audio/AudioVoiceBudget.lua`, consumed by the client when an approved asset is available.
- Server-authorized relay in `src/server/Services/AudioCueService.lua`.
- Client presentation in `src/match/client/AudioClient.client.lua` (source authored; not mapped to StarterPlayerScripts yet).
- Shared modules are mapped into MatchPlace and the test place.
- Catalog/mix/voice-budget and server cue-policy/ability-map contract tests are registered.
- The 81-key semantic cue/asset register is recorded in `Design/Agent07_AudioAssetRegister_2026-12-28.md`.

### Not yet integrated

- MatchPlace bootstrap does not yet construct/start `AudioCueService`.
- MatchPlace project does not yet map the client presentation script.
- Agent 02/05 gameplay event owners have not yet bound phase/telegraph/objective/hazard transitions to semantic cue IDs.
- Current runtime snapshots and privacy-authorized recipient policy must be confirmed before any threat cue is emitted.
- No actual audio-object asset loader, map soundscape zone authoring, music stem manager, spatial emitter, occlusion adapter or surface-footstep runtime has been integrated.
- No actual audio asset ID exists; client AudioPlayer playback is skipped while captions remain available.
- The 81-key semantic cue/asset register is recorded in `Design/Agent07_AudioAssetRegister_2026-12-28.md`.

### Architecture constraints

- Do not build new routing on legacy SoundGroup assumptions. The existing SoundscapeManifest prototype explicitly directs future runtime work toward the current Roblox audio-object workflow. The client foundation uses the current Roblox AudioPlayer → Wire → AudioDeviceOutput graph for private 2D playback. Sound, SoundGroup and SoundEffect are discouraged in favor of audio objects; a future 3D AudioEmitter/AudioListener adapter needs a separate reviewed design.
- Do not replicate exact positions or raw distances for threat cues.
- Keep audio event delivery server-owned and per-recipient.
- Use match-scoped lifetime and destroy only service-owned remotes.
- Use bounded voice concurrency and event budgets before adding many emitters.
- Do not add per-frame raycasts for occlusion or surface detection without a performance budget and an approved data source.
- Mobile/mono profiles must preserve semantic identity, not stereo-only tricks.
- Treat client attributes for volume/profile as presentation preferences, not gameplay authority.

## 8. Audio asset inventory and provenance

**Verified current source state:** the old controller/catalog prototypes contain placeholder SoundIds. The written Batch 024 and Batch 026 notes are briefs only. The new semantic catalog intentionally has no SoundIds.

| Asset family | Required deliverable | Current status | Provenance / rights |
|---|---|---|---|
| Five map ambience beds | 5 distinct loop-safe beds plus reduced-density variants | Concept / no recording | Not supplied |
| Map local ambience | map-specific sparse local events | Concept / no recording | Not supplied |
| Survivor movement | surface-specific footstep/landing/stop foley | Written brief / no recording | Not supplied |
| Warden | presence, pounce, snare, howl, shadow-step, release/recovery | Cue spec / no recording | Not supplied |
| Bellman | bell, lure, ride reversal, Showtime, release/recovery | Cue spec / no recording | Not supplied |
| Breaker | grounding blow, charge, forge lock, tempered hide, recovery | Cue spec / no recording | Not supplied |
| Tempest | pressure, flood, blackout, structural warning, expiry | Cue spec / no recording | Not supplied |
| Wildfire | wind shift, spot fire, smoke surge, containment, expiry | Cue spec / no recording | Not supplied |
| Gameplay/UI | objective, resource, interaction, extraction, phase, results | Cue spec / no recording | Not supplied |
| Music | lobby, map, exploration, objective, danger, extraction, results | Direction only | Not supplied |
| Captions/visual equivalents | cue-to-caption and cue-to-HUD matrix | Partial client caption foundation | Visual HUD owner review required |

Every future recorded asset needs a stable AssetId, exact source/session, creator, date, version, rights/license, format/sample rate/bit depth/channel layout, duration, loop points, loudness/peak metadata, bus, map/threat assignment, source project, upload ID, approval, integration consumer and rollback/supersession reference.

Lifecycle remains: Concept → Reference → Prototype → WIP → Approved → Integrated → Retired. No entry advances based on a written brief alone.

## 9. Prioritized backlog

| Priority | Work item | Owner / dependency | Acceptance evidence |
|---|---|---|---|
| P0 | Confirm MatchPlace audio bootstrap and service lifecycle | Agent 04 / Agent 01 | one service constructed, started, destroyed exactly once |
| P0 | Bind semantic events to actual server-owned gameplay transitions | Agents 02/05 | exact event-to-cue map, stale/rejected suppression |
| P0 | Approve cue visibility/recipient rules | Agent 01/02/05 | no hidden-player or controller information leak |
| P0 | Add critical visual equivalents and captions to HUD | Agent 06 | mute/mono/mobile comprehension tests |
| P0 | Test semantic catalog, mix policy and relay privacy | Agent 08 | executed automated test evidence |
| P1 | Reconcile existing 28 prototype modules with new runtime catalog | Agent 04/07 | module disposition and promoted/rejected record |
| P1 | Create original recording plan for threat/critical cues | Agent 07 / owner | source and rights records |
| P1 | Create map-specific ambience beds and local layers | Agent 07 / Agent 06 | five distinct approved soundscape packages |
| P1 | Add bounded event budget, polyphony and cancellation | Agent 04/07 | overlap/load/cleanup tests |
| P1 | Add surface-aware footstep adapter from approved movement data | Agent 04/05/07 | material/mono/mobile test matrix |
| P1 | Add spatial emitter and occlusion adapter | Agent 04/07 | privacy, path, device and performance validation |
| P2 | Adaptive music stem controller | Agent 07 / Agent 05 | transition and fatigue review |
| P2 | Radio dispatch, lore fragments and creator moments | Agent 02/05/07 | only after core gameplay cues and caption parity |
| P2 | Post-match sonic identity and cosmetic audio | Agent 01/07 | non-pay-to-win, loudness and licensing review |

## 10. Acceptance criteria

- Every registered cue has a stable ID, caption/visual classification, priority, map/role scope and explicit asset lifecycle status.
- All five map sound families are perceptibly different in stereo and mono.
- Warden, Bellman and Breaker are distinguishable without relying only on loudness or generic growls.
- Tempest and Wildfire read as environmental controllers rather than embodied monsters.
- Every critical warning is available with audio muted.
- No false cue claims damage, completion, route blockage, extraction or match result.
- No audio relay payload includes exact position, distance, target identity or source user ID.
- Duplicate/stale event handling and service cleanup are deterministic.
- Critical cues remain intelligible on phone speakers and under simultaneous ambience/music.
- No production asset is approved without provenance, rights and import/integration evidence.

## 11. Verification status

| Item | Status |
|---|---|
| Source modules authored | DONE |
| Shared modules mapped in MatchPlace/test place | DONE |
| Catalog/mix test source registered | DONE — authored/registered only |
| Luau syntax/type check | NOT TESTED |
| Rojo MatchPlace/test build | NOT TESTED |
| Automated test execution | NOT TESTED |
| MatchPlace server bootstrap integration | BLOCKED — composition handoff required |
| MatchPlace client mapping/integration | BLOCKED — runtime bootstrap not ready |
| Roblox Studio / multiplayer audio test | NOT TESTED |
| Recording/import/licensing | BLOCKED — no source assets supplied |
| Five-map acoustic listening acceptance | NOT TESTED |

## 12. Knowledge preservation

Retain the 28 original audio prototype modules and their provenance. Classify pure policies (material profiles, event budget, accessibility map, variation pool, silence director, objective milestone, proximity policy, shelter blend) as **adaptable patterns** pending review. Classify old playback controllers and map-specific prototypes as **project-specific case studies** until their dependencies and defects are resolved. The new semantic catalog/relay is **project-bound implementation**. Any untested cue timing or sound design idea remains **unverified/experimental**.

## 13. Orchestrator decisions and handoffs

- Agent 01: confirm integration sequencing and cross-agent ownership; no gameplay policy is changed here.
- Agent 02: confirm approved cue triggers and exact threat/disaster state semantics.
- Agent 04: select final MatchPlace composition point and current audio-object adapter.
- Agent 05: confirm cue timing matches actual counterplay windows; do not create new mechanics from sound.
- Agent 06: define visual equivalents and HUD caption presentation consistent with the Art Direction Bible.
- Agent 08: add execution coverage, mono/mobile/mute scenarios, privacy tests and runtime evidence.
- Project owner: approve final sound identity and actual asset rights/provenance; no sound IDs are fabricated.

**Final state:** audio foundation code exists on an isolated branch. It is not yet an integrated or verified production audio system.
