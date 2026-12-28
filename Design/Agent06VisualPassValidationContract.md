# Agent 06 — Five-Map Visual Pass Safety Validation Contract

**Date:** 2026-12-28  
**Status:** Implemented as a read-only Studio validator; execution not performed  
**Script:** `studio/ValidateFiveMapVisualPass.lua`  
**Prerequisite:** Run `studio/BuildFiveMapGreyboxes.lua`, then `studio/BuildFiveMapVisualPass.lua` in Studio.

## Purpose

Protect the boundary between decorative visual greybox dressing and gameplay-authoritative map content. The visual pass is prototype-only and must never silently become production geometry or create hidden interactions.

## Enforced invariants

- Exactly the five V1 MapIds are present, each once.
- Every map has a `VisualPass_PrototypeOnly` folder.
- Folder and map status remain `PrototypeOnly` and `RuntimeReady=false`.
- Every decorative BasePart has `PrototypeOnly=true`.
- Decorative BaseParts have `CanCollide=false`, `CanTouch=false`, and `CanQuery=false`.
- No executable scripts, prompts, click detectors or Sound instances exist under the visual pass.
- No descendant names resemble gameplay-critical spawn, objective, extraction, resource, shelter, hazard, threat, controller or interaction markers.
- Prototype lights have shadows disabled.
- Reports part, light, GUI and transparent-part counts for later performance review.

## Explicit non-claims

A passing result does not establish:
- visual quality or compliance with every map brief;
- grayscale, color-vision or phone-scale readability;
- actual device performance;
- collision, traversal, navigation, objective or hazard correctness;
- approved material values or production asset rights;
- production map readiness or integration;
- a completed Studio test, because this script has not been executed.

No polygon, texture, light-count or memory thresholds are imposed here. Those require an approved device baseline and measured evidence.

## Ownership

Agent 06 owns visual-pass isolation and visual readability requirements. Agent 03 owns map manifests, physical map content and MapLoader contracts. Agent 04 owns client presentation and runtime UI. Agent 05 owns gameplay semantics. Agent 08 may review evidence only within the active QA authorization boundary.

## Verification record

- Source committed: yes.
- Static source inspection: authored script reviewed.
- Roblox Studio execution: not performed.
- Result: not yet verified.
