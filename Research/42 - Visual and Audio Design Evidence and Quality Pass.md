# 42 - Visual and Audio Design Research: Evidence, Production Rules and Idea-Bank Quality Pass

**Date:** 2026-12-26  
**Companion libraries:** Research/23 (1,030 visual prompts) and Research/24 (1,020 audio prompts).  
**Purpose:** connect the large idea inventories to Roblox engine capabilities, platform constraints, player comprehension and repeatable production tests.

## Part A — Visual design research

### What Roblox's own guidance establishes

- Roblox says fast first-time user experiences matter because players can join and leave easily; long tutorials can cause players to bounce. Use visual teaching and familiar genre conventions. [Design for Roblox](https://create.roblox.com/docs/production/game-design/design-for-roblox)
- Roblox's UI/UX guidance says UI is information design as well as art. Prioritize information hierarchy, attention, visual language, conventions and consistency; poor UI can frustrate players and harm retention. [UI and UX design](https://create.roblox.com/docs/production/game-design/ui-ux-design)
- Adaptive design should respond to screen size, orientation and input type, with input fluidity, responsive layout, dynamic sizing and legibility. [Adaptive design guidelines](https://create.roblox.com/docs/production/publishing/adaptive-design)
- Lighting can be designed through color, intensity, shadows, appearance and environment. [Global lighting](https://create.roblox.com/docs/environment/lighting)
- Roblox materials carry both appearance and physical behavior; custom materials can carry a coherent art direction across reused assets. [Materials](https://create.roblox.com/docs/parts/materials)
- Performance and low-end-device support are essential, not optional polish. [Recommended strategies](https://create.roblox.com/docs/get-started/strategies)

### Visual design principles ranked by practical leverage

| Priority | Design principle | Why it matters | Test |
|---:|---|---|---|
| 1 | One-second premise readability | Player should understand what the experience is before joining | Ask a new player to describe the thumbnail and first scene |
| 2 | First-action visibility | Reduces hesitation and early bounce | Time to first meaningful input |
| 3 | Silhouette hierarchy | Players identify targets, routes and roles at a glance | Screenshot at phone-size and grayscale |
| 4 | High-contrast objective language | Makes the next action obvious | Objective comprehension without verbal help |
| 5 | Stable color semantics | Same color means same category across UI/world | Error rate in quick recognition test |
| 6 | Landmark navigation | Reduces map confusion and increases spatial memory | Route completion without map overlay |
| 7 | Distinctive environment identity | Makes screenshots and creator clips recognizable | Blind recognition from cropped image |
| 8 | Avatar readability | Social identity and team recognition | Identify player/team at distance |
| 9 | Motion used as feedback | Communicates state changes and rewards | Can players tell success/failure without sound? |
| 10 | UI safe-area discipline | Avoids mobile controls and notches obscuring information | Test multiple aspect ratios |
| 11 | Consistent interaction affordances | Players recognize buttons, prompts and purchasable items | First-time interaction success |
| 12 | Reward reveal hierarchy | Makes meaningful reward moments legible | Recognition and recall after reveal |
| 13 | Controlled visual density | Protects focus in high-action scenes | Objective tracking under visual load |
| 14 | Readable VFX duration | Prevents effects from masking play | Time until screen clears after effect |
| 15 | Distinct social spaces | Encourages gathering and self-expression | Voluntary dwell and interaction rate |
| 16 | Theme-consistent materials | Makes world feel intentional | Style consistency audit |
| 17 | Lighting supports gameplay | Atmosphere without hiding hazards | Visibility under lowest graphics settings |
| 18 | Seasonal reskin with stable navigation | Adds freshness without relearning | Task completion before/after event skin |
| 19 | Shareable composition | Supports creator clips and screenshots | Clip crop remains understandable in 9:16 |
| 20 | Low-cost spectacle | Preserves frame rate on mobile | Frame time, memory and load-time budget |

### 30 high-value visual concepts to prioritize from the 1,030-item bank

1. A unique skyline silhouette visible from the spawn point.
2. A single hero landmark that doubles as a navigation compass.
3. Color-coded objective states paired with icons and text, never color alone.
4. Three-tier visual hierarchy: immediate danger, current objective, optional detail.
5. A first-30-second guided sightline toward the core activity.
6. An avatar preview stage with flattering, neutral lighting.
7. A low-clutter social plaza with visible activity zones.
8. A clean spectator camera composition for creator clips.
9. A compact reward reveal with item silhouette, rarity label and source.
10. A map transition that preserves orientation.
11. Material palettes that distinguish safe, interactive and hazardous surfaces.
12. Directional lighting that guides movement without hiding enemies.
13. A consistent shape language for teams/classes/roles.
14. Mobile-first typography with tested minimum legibility.
15. Responsive HUD layouts for touch, gamepad and mouse.
16. A visible progress arc that communicates the next milestone.
17. A cosmetic preview that shows the item under actual game lighting.
18. A readable lobby-to-match transition with clear countdown state.
19. A low-effects mode that preserves gameplay information.
20. A high-contrast accessibility mode with redundant cues.
21. A distinct seasonal color story that leaves core UI colors unchanged.
22. A clean end-of-round scoreboard with one clear winner/goal summary.
23. A compact team lineup moment before competitive rounds.
24. A world map with landmark-based navigation instead of tiny labels.
25. A distinctive fail/retry visual that makes the next attempt obvious.
26. A simple rarity animation that does not obscure the actual item.
27. A player-made display area that encourages social comparison without paywalling basic identity.
28. A consistent icon family for currency, objectives, equipment and status.
29. A camera-safe zone around action for vertical video crops.
30. A performance tier that reduces particles, shadows and post-processing while retaining visual clarity.

These are selected design directions, not validated retention interventions. A/B test clarity and preference separately.

## Part B — Audio design research

### What Roblox's own guidance establishes

- Roblox's Sound Design case study combines a 2D ambient soundbed with localized 3D spot ambiences to create a varied soundscape; it describes 1 soundbed, 2 dialogue tracks, 3 music tracks, 10 scripted events and 50 3D sounds in one example environment. [Sound design case study](https://create.roblox.com/docs/resources/beyond-the-dark/sound-design)
- Sound objects placed in SoundService/Workspace behave as non-positional background audio; sounds parented to parts or attachments can be positional. [Sound objects](https://create.roblox.com/docs/sound/objects)
- Roblox's 3D audio tutorial describes directional sound for environmental loops, situational cues and object interaction feedback. [Add 3D audio](https://create.roblox.com/docs/tutorials/use-case-tutorials/audio/add-3D-audio)
- SoundGroups provide centralized mix control; dynamic effects can shape ambience and manage loudness. [Sound](https://create.roblox.com/docs/sound) and [Sound groups](https://create.roblox.com/docs/sound/groups)
- SoundService exposes spatial audio behavior such as volumetric emission and distance attenuation. [SoundService reference](https://create.roblox.com/docs/reference/engine/classes/SoundService)

### Audio design principles ranked by practical leverage

| Priority | Audio principle | Why it matters | Test |
|---:|---|---|---|
| 1 | Critical cue clarity | Players hear the important event among competing sounds | Cue recognition under full mix |
| 2 | Visual equivalent for critical audio | No player should lose essential information when muted | Mute test |
| 3 | Mix hierarchy | UI, gameplay, ambience and music do not fight | Full-scene mix review |
| 4 | Independent volume controls | Players can tailor fatigue and accessibility | Settings persistence test |
| 5 | Spatial source consistency | Directional audio matches actual source | Blind direction test |
| 6 | Distinct UI confirmation | Actions feel responsive | Repeated interaction test |
| 7 | Soft fail-state feedback | Failure is clear without becoming irritating | 20-minute playtest |
| 8 | Low-fatigue ambience | Long sessions remain comfortable | 30-minute fatigue test |
| 9 | Controlled music transitions | Emotional pacing follows gameplay | Transition seam review |
| 10 | Dynamic ducking | Dialogue and critical cues remain audible | Dialogue-under-combat test |
| 11 | Mono compatibility | Phone speakers do not lose essential cues | Mono fold-down |
| 12 | Loudness consistency | No surprise spikes | Peak/loudness audit |
| 13 | Audio event cooldowns | Repeated actions do not create sound spam | High-frequency stress test |
| 14 | Distance attenuation | Nearby sources feel nearby; distant sources recede | Movement-distance test |
| 15 | Reverb matches space | Interiors and exteriors feel distinct | A/B room comparison |
| 16 | Signature game sound | Builds recognizable sonic identity | Blind sound recognition |
| 17 | Reward sound restraint | Rare moments feel special without manipulative overload | Reward frequency review |
| 18 | Voice intelligibility | Player communication remains clear | Voice-under-mix test |
| 19 | Caption/visual cue support | Accessibility and muted play | No-audio usability test |
| 20 | Licensed-asset hygiene | Avoids takedowns and replacement debt | Asset provenance audit |

### 30 high-value audio concepts to prioritize from the 1,020-item bank

1. A short, soft, unmistakable confirmation sound for successful interaction.
2. A different but non-punitive sound for an invalid action.
3. A low-frequency but restrained objective-complete cue.
4. A spatial landmark sound that helps orient players.
5. A layered lobby bed with subtle localized activity sounds.
6. Distinct ambience zones that crossfade instead of abruptly stopping.
7. A signature round-start cue with a readable visual countdown.
8. A clear round-end cue that does not mask voice chat.
9. A short reward reveal sound with no excessive loudness spike.
10. A rare-item cue that remains fair and does not imply false odds.
11. A footstep material system that distinguishes surfaces without becoming noisy.
12. A proximity cue that is spatially truthful and not exploitable.
13. A gentle low-health warning paired with a visual state.
14. A directional environmental warning paired with an icon.
15. A music layer that changes with objective phase.
16. A short transition sting for map changes.
17. A quiet idle loop for social spaces.
18. A localized machine/prop sound that rewards exploration.
19. A clean interaction sound for opening and closing shop panels.
20. A subtle equip/unequip sound.
21. A distinct party-join sound that does not interrupt conversation.
22. A co-op success sound with shared visual confirmation.
23. A restrained fail/retry cue that encourages another attempt.
24. A readable audio signature for each game mode.
25. A sound family for collectible categories.
26. A non-intrusive seasonal sound layer that can be disabled.
27. A dedicated dialogue/voice bus with ducking.
28. A mono-safe mix for phone speakers.
29. A reduced-audio mode that preserves only critical gameplay information.
30. A creator-capture mix preset with controlled music and clear game effects.

## Part C — Refining the 2,050-item idea banks

The current inventories have more than 1,000 numbered entries each, but many are generated by combining a smaller set of design patterns with different contexts. Do not mistake combinatorial expansion for 2,050 unique research discoveries.

For each entry, add the following fields during future curation:
- Unique concept ID and category.
- Player problem or emotional job.
- Genre/context fit.
- Source/rationale (official design guidance, observed competitor, creator example, or hypothesis).
- Visual/audio implementation cost.
- Mobile/performance/accessibility risks.
- Testable player outcome.
- Prototype status and measured result.
- Duplicate/similarity cluster.

### Quality gate

Score each idea 1–5 on:
1. Player clarity.
2. Distinctiveness.
3. Emotional/functional value.
4. Genre fit.
5. Mobile and low-end feasibility.
6. Accessibility.
7. Creator/share potential.
8. Production cost.
9. Testability.
10. Evidence strength.

Promote only high-scoring, testable concepts into a curated shortlist. Keep the full idea bank as an inspiration pool; do not delete ideas solely because they are untested.

## Source register

- [Roblox Design for Roblox](https://create.roblox.com/docs/production/game-design/design-for-roblox)
- [Roblox UI/UX design](https://create.roblox.com/docs/production/game-design/ui-ux-design)
- [Roblox adaptive design](https://create.roblox.com/docs/production/publishing/adaptive-design)
- [Roblox global lighting](https://create.roblox.com/docs/environment/lighting)
- [Roblox materials](https://create.roblox.com/docs/parts/materials)
- [Roblox recommended strategies](https://create.roblox.com/docs/get-started/strategies)
- [Roblox sound design case study](https://create.roblox.com/docs/resources/beyond-the-dark/sound-design)
- [Roblox sound objects](https://create.roblox.com/docs/sound/objects)
- [Roblox 3D audio tutorial](https://create.roblox.com/docs/tutorials/use-case-tutorials/audio/add-3D-audio)
- [Roblox SoundGroups](https://create.roblox.com/docs/sound/groups)
- [Roblox SoundService](https://create.roblox.com/docs/reference/engine/classes/SoundService)
