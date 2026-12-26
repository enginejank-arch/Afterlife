# AFTERLIFE Client Architecture — Design Draft

**Status:** Design-only; no src/client or src/shared exists in current source tree.

## Module graph
ClientBootstrap; ScreenRouter; SnapshotStore; IntentGateway; InputRouter; AccessibilitySettings; ClientDiagnostics; LobbyController; MatchLoadingController; RoleRevealController; MatchHUDController; ObjectiveBoardController; InventoryController; CraftingController; ShelterPlacementController; ThreatAbilityController; PingWheelController; CameraController; AudioController; AnimationStateController; ResultsController; ReturnController.

## State ownership
Server owns every gameplay fact. Client owns presentation settings, input mapping, local menu state and cached safe snapshots only. Client predictions are non-authoritative and must reconcile to server response.

## Screens
Lobby -> MatchLoading -> RoleReveal -> ActiveMatch -> FinalObjective/Extraction -> Results -> Return -> Lobby. Recovery overlays may appear without discarding the underlying screen state.

## Accessibility
Text/UI scale, high contrast, color-independent status, captions, visual equivalents for critical audio, reduced motion/shake, low-effects mode, separate audio mixes, touch-safe layout and gamepad focus navigation. No mandatory voice chat.

## Platform input
Use Roblox InputContext/InputAction/InputBinding and PreferredInput. One semantic action maps to keyboard/mouse, gamepad and touch. Device changes and orientation changes update hints/layout without changing gameplay semantics.

## Authority
No client setter for role, health, damage, inventory, objective progress, resource yield, crafting result, shelter placement success, escape, match outcome or reward. All client requests pass through the versioned MatchIntent protocol.

See Research/92 and MatchRemoteProtocol.md. Not runtime-ready.
