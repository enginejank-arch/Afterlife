# 36 - AFTERLIFE Animation, Audio and Visual Effects Production Bible

**Prepared:** 2026-12-26  
**Status:** Production research and asset specification; no animation IDs, sound IDs or VFX assets are approved.  
**Purpose:** Turn the broad animation/audio guidance into an asset pipeline, naming standard, state matrix and quality gate for AFTERLIFE.

## 1. Official Roblox references

- [Animation overview](https://create.roblox.com/docs/animation)
- [Animation Editor](https://create.roblox.com/docs/animation/editor)
- [Use animations](https://create.roblox.com/docs/animation/using)
- [Animation events](https://create.roblox.com/docs/animation/events)
- [Inverse Kinematics](https://create.roblox.com/docs/animation/inverse-kinematics)
- [Humanoid reference](https://create.roblox.com/docs/reference/engine/classes/Humanoid)
- [Animator reference](https://create.roblox.com/docs/reference/engine/classes/Animator)
- [Audio overview](https://create.roblox.com/docs/audio)
- [Audio objects](https://create.roblox.com/docs/audio/objects)
- [Sound](https://create.roblox.com/docs/sound)
- [Lighting and effects](https://create.roblox.com/docs/environment)

Recheck the current Creator Hub API and publishing requirements before implementation.

## 2. Animation production pipeline

1. Lock rig type, skeleton hierarchy and scale conventions.
2. Define the gameplay state and the animation's purpose.
3. Create a reference sheet and pose thumbnails.
4. Block timing with clear anticipation, action and recovery.
5. Refine arcs, weight shifts, foot contact and silhouette.
6. Add event markers for presentation-only events.
7. Test blending against every state that can interrupt it.
8. Publish under the correct creator/group and verify permissions.
9. Register the real animation asset ID and metadata.
10. Test replication, latency, respawn, avatar scale and low frame rate.
11. Approve the clip and record version/history.

Animation never authorizes damage, objective progress or other game outcomes. Server-side gameplay logic owns hit windows and validation. A marker can trigger a local impact sound/VFX at a designed frame, but it cannot be trusted as the damage decision.

## 3. Naming and registry schema

Suggested naming:
`AL_<Role>_<Action>_<Variant>_<Rig>_vNN`

Examples (names only, not published assets):
- `AL_Survivor_Idle_Base_R15_v01`
- `AL_Survivor_Interact_Repair_R15_v01`
- `AL_Threat_Attack_Heavy_R15_v01`

Asset registry fields:
- LogicalName
- AssetType
- AssetId (blank until actually published)
- Creator/Group owner
- RigType
- Priority
- Looping
- Expected duration
- Markers and marker parameters
- Required gameplay state
- Allowed interruption states
- Replication expectations
- Audio/VFX dependencies
- Version and approval status
- Test evidence and known issues

Never place fake-looking numeric IDs in the registry.

## 4. State and priority matrix

Create a formal matrix before the library grows.

| Layer | Examples | Loop? | Interrupt policy |
|---|---|---:|---|
| Core locomotion | idle, walk, run | Yes | Replaced by higher-priority action |
| Movement modifier | crouch, injured, sprint | Usually | State-driven |
| Upper-body action | carry, repair, use item | No/looped hold | Cancel on damage/invalid state |
| Full-body action | vault, fall, knockdown | No | Explicit transition |
| Attack | windup, strike, recovery | No | Server-approved combat state |
| Reaction | hit, stagger, get-up | No | Priority over ordinary locomotion |
| Emote/social | optional lobby gestures | Yes/no | Never blocks urgent gameplay |

Priority labels and actual Roblox AnimationPriority values must be selected after testing the chosen rig and default Animate behavior. Do not blindly copy a generic matrix.

## 5. AFTERLIFE animation inventory

### Survivor
- Idle variations and breathing.
- Walk, run, sprint, stop, turn and direction changes.
- Crouch idle/move if approved.
- Injured locomotion if the health model includes it.
- Pick up, inspect, carry, drop and deposit resource.
- Repair, build, reinforce and interact with shelter.
- Craft at a station.
- Open, close, push, pull and operate map objects.
- Revive/help if a downed state is approved.
- Escape interaction and escape success.
- Hit reaction, fall, knockdown, get-up and defeat.

### Warden / Disaster Controller
- Idle, stalk, patrol, chase, turn and recovery.
- Ability preparation/telegraph.
- Ability execution and cooldown recovery.
- Miss, blocked, interrupted and hit reaction.
- Environmental interaction.
- Victory/defeat result presentation.

Specific ability animations must wait until the owner approves each ability's mechanics, tell, counterplay and timing.

### Shared and lobby
- Spawn/arrival.
- Ready/map vote gesture only if it adds clarity.
- Match transition.
- Results presentation.
- Optional emotes only after scope approval.

## 6. Animation markers

Suggested marker vocabulary:
- Footstep with surface parameter.
- Cloth/gear rustle.
- Tool contact.
- Door latch.
- Object release.
- Cosmetic impact.
- Camera cue.
- Vocalization cue.

Rules:
- Use AnimationTrack:GetMarkerReachedSignal for local presentation synchronization.
- Disconnect marker listeners when tracks/controllers are replaced.
- Validate marker names and parameters.
- Avoid placing authoritative server decisions inside a client marker callback.
- For important replicated actions, the server emits a confirmed state event and clients play the appropriate presentation.

## 7. IK and procedural presentation

Use IKControl selectively:
- Hand reaches for a handle or tool.
- Hand placement on a carry prop.
- Foot alignment on slopes/uneven surfaces.
- Head/upper-body look direction.
- Contextual contact with a door or station.

Quality safeguards:
- Validate rig chain root, end effector and target.
- Add constraints to prevent unnatural joint rotations.
- Fade IK in/out rather than snapping.
- Disable or reduce expensive IK when not visible or not needed.
- Test different avatar proportions.
- Do not use IK to conceal poor map collision or bad interaction placement.

## 8. Audio system architecture

Separate audio by purpose and priority:
- Master
- Music
- World ambience
- Threat cues
- Survivor movement/effort
- Interaction and objective
- UI
- Voice (only if voice features are approved)

Prefer the current Roblox audio-object system for new advanced routing after reviewing its APIs. Legacy Sound/SoundGroup patterns may remain valid in existing code, but do not start a new pipeline on deprecated/discouraged patterns without checking current docs.

Spatial design:
- Positional sound for world sources attached to 3D objects/Attachments.
- Non-positional sound for global score/UI.
- Use rolloff, distance, emitter size and routing intentionally.
- Use occlusion/reverb where they improve space without hiding critical information.
- Keep essential cues readable on speakers as well as headphones.

## 9. AFTERLIFE sound cue map

| Event | Audio role | Fairness rule |
|---|---|---|
| Threat movement | Identity/proximity texture | Cue strength must match actual game rules |
| Threat ability windup | Telegraph | Must be audible and/or visually represented |
| Survivor footstep | Movement/surface feedback | Avoid leaking hidden location unfairly |
| Resource pickup | Confirmation | Short, low fatigue |
| Objective progress | Feedback | Do not obscure danger cues |
| Objective blocked | Explanation | Pair with visible reason |
| Objective completed | Team confirmation | Consistent across maps |
| Escape available | High-priority announcement | Same timing for all eligible players |
| Match phase change | Shared transition | Avoid excessive stingers |
| UI action | Confirmation/error | Distinct but restrained |

## 10. VFX and lighting rules

- VFX should reinforce state, not replace it.
- Avoid continuous high-count particles for ambient dressing.
- Use distance and visibility gating for non-critical effects.
- Make telegraphs readable at low graphics settings.
- Avoid excessive bloom, motion blur, flashing and high-contrast flicker.
- Preserve dark-horror atmosphere without making objectives impossible to read.
- Provide visual cues for audio-critical events.
- Profile dynamic lights, particle emitters, transparency overdraw and post-processing on target devices.
- Reuse effects and clean up temporary instances.

References:
- [Lighting and effects](https://create.roblox.com/docs/environment)
- [Performance design](https://create.roblox.com/docs/performance-optimization/design)
- [MicroProfiler](https://create.roblox.com/docs/performance-optimization/microprofiler)

## 11. Animation/audio QA checklist

- Correct rig and ownership permissions.
- No broken joints or unexpected scaling.
- No foot sliding beyond accepted tolerance.
- No visual state contradicts server state.
- Interruptions and death/disconnect clean up tracks.
- Marker events do not duplicate after replay.
- Sound does not stack indefinitely.
- Threat cues remain distinguishable under ambience.
- Volume settings work and persist only if approved.
- Critical information is not audio-only.
- Effects remain legible on low graphics and small displays.
- Performance checked with many characters and active effects.
- Test on phone, tablet, desktop and console where supported.

## 12. Later ideas

- Layered breathing that responds to approved stamina/injury states.
- Surface-specific footstep library.
- Threat-specific sonic identity.
- Procedural hand placement for interactions.
- Camera response profiles with comfort settings.
- Adaptive ambience based on match phase.
- Diegetic light flicker as a threat tell, only if fair and deterministic.

These are experiments, not approved mechanics or assets.
