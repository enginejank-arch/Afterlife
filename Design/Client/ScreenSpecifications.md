# AFTERLIFE Screen Specifications — Design Draft

**Status:** Design-only; no client UI source exists.

This file is the screen-by-screen production brief. Each screen must render server-authoritative snapshots and show explicit Pending/Rejected/Conflict/Unavailable states.

## Screens
1. Lobby — party, ready, map vote, queue and transfer.
2. Match Loading — arrival, profile loading, map loading and runtime readiness remain distinct.
3. Role Reveal — private final role assignment and role controls.
4. Active HUD — phase, timer, role, objective, contextual interaction and threat warning.
5. Objective Board — dependency graph, optional objectives, extraction readiness and contribution.
6. Inventory — match-local items, weight, quick slots and pending use.
7. Crafting — preview, ingredients, server commit and result.
8. Shelter Placement — BuildableKit preview, legal footprint, reserve/commit.
9. Threat Ability Controls — ability definition, resource, cooldown and telegraph state.
10. Pings — voice-independent communication and rate limits.
11. Downed/Revive — only if owner approves downed/revive for V1.
12. Final Objective/Extraction — team readiness separate from individual escape.
13. Results — immutable team outcome and individual outcome.
14. Reward Delivery — PlanDurable vs Pending vs Applied.
15. Return — per-player ReturnId and arrival confirmation.
16. Recovery Overlay — same OperationId status; no duplicate semantic request.
17. Settings/Accessibility — local presentation preferences only.

See Research/95 for exact server dependencies, failure states and acceptance requirements.
