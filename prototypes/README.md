# AFTERLIFE Prototype Library

Expandable intake and preservation home for authored Lua/Luau prototypes in the game-source repository.

## Status boundary

Files here are **prototypes, not runtime-integrated** unless explicitly reviewed and promoted into `src/`. Rojo project mappings intentionally exclude this directory. Presence here does not mean tested, Studio-verified, production-ready, or shipped.

## Layout

- `audio/` — audio policies, cue catalogs, soundscape state, scheduling, and directors.
- `client/ui/` — reusable UI components, screen composition, navigation, and HUD screens.
- `client/hud/` — future HUD widgets, controllers, and view models.
- `client/animation/` — future client animation and presentation adapters.
- `shared/` — pure types, schemas, constants, and deterministic helpers genuinely shared across runtime sides.
- `tools/` — offline authoring, validation, conversion, and content-pipeline utilities.
- `experiments/` — isolated experiments without a stable subsystem home.
- `catalog.json` — machine-readable intake register with origin paths and original Git blob SHAs.

## Add more indefinitely

Add each new module under the closest subsystem directory. For a new domain, create a lowercase directory, add a README, and register the module in `catalog.json`. Keep filenames stable and focused; avoid overwriting unrelated prototypes.

Record purpose, execution side, dependencies, authoritative state owner, status, known limitations, source references, asset/license requirements, promotion blockers, and intended runtime destination.

## Promotion workflow

1. Review against current Architecture and API Contracts in the Obsidian vault.
2. Reconcile interfaces with existing server modules and client/shared ownership boundaries.
3. Resolve placeholders, mock dependencies, unapproved policies, and asset/license blockers.
4. Promote only approved coherent modules into the appropriate `src/` location.
5. Update Rojo project mappings only when runtime composition is ready.
6. Record verification honestly; source presence is not Studio execution or production proof.

## Migration provenance

This initial migration preserves all 36 executable files found under `Code/` in `enginejank-arch/obsidian-afterlife`. Seventeen legacy files under the vault's root `Audio/` are exact duplicates of canonical `Code/Audio/` files and were not duplicated. Original vault paths and blob SHAs are recorded in `catalog.json`.

The vault remains the home for research, design rationale, and architecture. This repository is the home for executable game source and its reviewable prototype intake.
