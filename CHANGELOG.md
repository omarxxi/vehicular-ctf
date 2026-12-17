# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-12-17 — Playable Vertical Slice

### Added
- **Main Match Orchestrator (`src/main.tscn`, `src/main.gd`):**
  - Launch overlay with `1P vs CPU`, `2P Split-Screen`, and `Quit` targeting `map_01_coastal_bastion`.
  - Full runtime wiring of `MapBuilder`, dual `FlagController`s, `MatchController`, `SplitScreenManager`, `TacticalCamera`, `MatchHUD`, toggleable `MinimapOverlay`, `VehicleBayUI`, `Landmine` deployment, and Team Red `BotBrain` in `1P vs CPU` mode.
  - `Esc` / Gamepad Start pause overlay (`Resume`, `Restart`, `Main Menu`) and Post-Match victory screen (`Rematch`, `Main Menu`).
- **Milestone 1 Core Systems (merged on `develop @ 55dd790`):**
  - 4 MVP vehicles (`jeep`, `tank`, `asv`, `helicopter`), MIT `addons/arcade_vehicle/` RayCast3D suspension, `VehicleBase` (`VisualRoot` isolation), `Projectile`, and remappable `VehicleInput`.
  - Symmetric 48×32 `map_01_coastal_bastion.json`, `MapBuilder`, `DestructibleStructure`, `BaseTurret`, `ResupplyBay`, `Landmine` (Heli-only clear), `FlagController` (Jeep-only carry), and `MatchController`.
  - `TacticalCamera`, `SplitScreenManager`, `MatchHUD`, `MinimapOverlay`, `VehicleBayUI`, 6-state `BotBrain`, `SpatialSfxPool`, and manifest-driven `AudioManager` (51 entries).
- **Automated Verification:**
  - Added headless integration smoke test (`tests/integration/test_vertical_slice_smoke.gd`) verifying `src/main.tscn` 1P vs CPU launch, physics stepping, P1/P2 input conflict-freedom, pause/resume, and clean teardown.

## [0.0.1] - 2026-12-17

### Added
- Initialized repository structure with `main` (releases) and `develop` (integration) branches.
- Configured `project.godot` for Godot 4.8-stable (GDScript), `1920x1080` scalable viewport (`canvas_items` / `expand`), and Jolt Physics 3D.
- Added `default_bus_layout.tres` with 4 audio buses routed to `Master` (`Music`, `SFX`, `UI`, `Voice`).
- Created project directory skeleton (`/docs`, `/addons/arcade_vehicle`, `/src/*`, `/data/*`, `/assets/*`, `/tests/*`, `/.github/workflows`).
- Added `AGENTS.md`, `docs/PROJECT_CHARTER.md`, `docs/PROGRESS_LOG.md`, and `data/audio_manifest.json`.
- Added GitHub Actions CI workflow (`.github/workflows/ci.yml`) and minimal Windows Desktop `export_presets.cfg`.
