# Agent 07 — Audio Runtime Foundation

**Project:** Ruin Season  
**Branch:** `agent07/ruin-season-audio-runtime-foundation-2026-12-28`  
**Base:** Agent 04 integration foundation PR #82 head `1d9088cd33e96105abcade1080ef6e58eb981cca`  
**Status:** Initial source implementation; runtime integration and Studio verification pending.

## Authority and evidence

The current vault audio design index requires semantic cue IDs, mix/privacy constraints and non-audio equivalents. The canonical prototype review states that existing prototypes are excluded from runtime, contain placeholder SoundIds, have overlapping duck-timer, master-bus, cleanup and privacy issues, and have not been runtime-tested.

The owner-approved Art Direction Bible requires cinematic stylized survival horror, atmosphere with legibility, restrained effects, and fair gameplay information. The map portfolio confirms the five stable MapIds and the 1v1 baseline. The code authority explicitly says prototype code must be reviewed, approved, integrated and verified before runtime promotion.

This tranche implements a new runtime foundation without promoting old prototypes or fabricating recordings.

## Implemented source

- `src/shared/Audio/AudioCueCatalog.lua`
  - Semantic cue registry for five map sound families, Warden/Bellman/Breaker, Tempest/Wildfire and common match/gameplay events.
  - All entries explicitly have `AssetId=nil`, `AssetStatus="Concept"`, and `PrototypeOnly=true`. Each cue records intent, bus, priority, cooldown, mix behavior, 2D spatial mode, recipient-scoped privacy and caption/visual-equivalent metadata.
  - Caption strings are available without sound playback.
- `src/shared/Audio/AudioAbilityCueMap.lua`
  - Proposed mapping for 21 Monster/Disaster abilities from the five map dossiers.
  - Maps only named event phases; does not create events or define warning timing.
- `src/shared/Audio/AudioMixPolicy.lua`
  - Pure adaptive mix resolver for Headphones, Speakers, Mobile and Mono profiles.
  - Separates Music, Ambience, WorldSFX, Character, Threat, Critical and UI buses.
  - Critical/UI buses are not state-ducked; explicit user volume preferences still apply.
  - Finite/range checks and defensive fallbacks.
- `src/shared/Audio/AudioVoiceBudget.lua`
  - Priority-aware voice admission with bounded total/per-bus concurrency and lower-priority preemption.
- `src/server/Services/AudioCueService.lua`
  - Server-owned RemoteEvent creation and per-player semantic cue delivery.
  - Pure request validation for map/ability scope and privacy fields.
  - Requires explicit recipient selection by trusted server callers.
  - Rejects exact positions, distances and target/source user IDs.
  - Supports only coarse Distant/Nearby/Immediate bands for catalog-authorized threat presence cues.
  - Deduplicates event IDs and applies per-player cue rate limiting.
- `src/match/client/AudioClient.client.lua`
  - Client-side caption and optional playback presentation.
  - Captions remain visible even when audio volume is zero or recordings are missing.
  - AudioPlayer playback is skipped unless a valid approved asset ID is present.
  - Does not infer threat distance or target position from client state.
  - Applies the bounded voice budget when a valid approved recording is available.

- `Design/Agent07_AudioAssetRegister_2026-12-28.md` records all 81 semantic cue keys as Concept with no source recordings or Roblox IDs.
- Two contract test suites are authored and registered in `test.project.json`; neither has been executed.

## Important integration boundary

The current Agent 04 foundation has a MatchPlace server composition root and a shared MatchPlace project mapping, but the audio service is not yet constructed by that root and the client script is not yet mapped into the MatchPlace place. This is deliberate: current match gameplay service composition and snapshot authority are being reconciled in parallel. Do not wire the client to guessed or pre-authoritative gameplay signals.

Next integration requires:
1. Agent 04/01 to confirm the final MatchPlace composition point and service lifetime.
2. Agent 02/05 to publish approved server-owned cue triggers from match phase, threat telegraph, objective and hazard transitions.
3. Agent 06 to align visual equivalents with caption semantics and HUD treatment.
4. Agent 08 to register and execute server/client tests, including privacy, voice-budget and device profiles.
5. Audio assets to be original, commissioned or licensed, with provenance and approval recorded before SoundIds are populated.

## Verification truth

Source files have been authored on the isolated branch. No Luau analyzer, Rojo build, automated test, Roblox Studio session, multiplayer session or real audio playback test has been executed. The client and server service are not yet wired into the MatchPlace runtime. This is a foundation, not a production-ready audio system.
