# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.5] - 2026-12-18 — Tactical UI, 1000 HP Scale, Fog of War, Neutral Objectives & Audio Overhaul

### Added
- **ADR-001 (`docs/adr/001-tactical-camera-fow-1000hp.md`) & Audio Guide (`docs/AUDIO_GUIDE.md`):** Locked in pulled-back tactical camera (FPV discarded), 1000 HP reference scale + armor % + weapon-vs-target damage matrix, 1200 HP Flag Building gate, Jeep `0.30x` water float, 1P/2P bridge destructibility rule, M3 Driver Bailout contract, and `TACTICAL CUES` / `CLASSIC FULL` / `OFF` classical war music modes.
- **1000 HP Scale, Damage Matrix & Jeep Water Float (`src/vehicles/vehicle_base.gd`, `jeep_controller.gd`, `data/vehicles/*.json`):** Rebalanced `jeep` (180 HP / 5% armor / 34m vision / `0.30x` water float + visual pontoons), `helicopter` (220 HP / 10% / 30m), `tank` (750 HP / 35% / 24m), and `asv` (1000 HP / 50% / 18m).
- **1200 HP Flag Building & Mode-Specific Bridges (`src/maps/destructible_structure.gd`, `map_builder.gd`, `data/maps/map_01_coastal_bastion.json`):** Flag Buildings set to `1200 HP` gating Jeep flag pickup; bridges destructible in `1P vs CPU` and invulnerable in `2P Split-Screen`.
- **Fog of War & 25s Neutral Objectives (`src/maps/fog_of_war.gd`, `src/objectives/capture_node.gd`):** Wider `TacticalCamera` (`[26m, 56m]`, default `38m`), outer terrain apron, per-team FoW, and 25.0s hold Central Radar (`48m` vision) + 2 Firing Towers (`30m` vision + auto-fire).
- **Tactical Menus, Settings & C&C Dashboard (`src/ui/`):** Dark gunmetal `tactical_theme.tres`, Main Menu, `MapSetupMenu`, 4-tab `SettingsMenu` (`CONTROLS`, `VIDEO`, `SOUND` w/ Music Mode, `HELP`) persisted to `user://settings.cfg`, C&C `MatchHUD` (single shared top bar in 2P, hidden while Vehicle Bay is open), `MinimapOverlay`, FIFO `AnnouncerService`, and `UnitLostOverlay` skull/laugh.
- **Headless Tests (`tests/unit/test_capture_node_and_fow.gd`):** Verified 1000 HP schema, weapon damage matrix, 1200 HP Flag Building gate, Jeep water float `0.30x`, 1P/2P bridge invulnerability, fuel bounds & idle/bay halt, 25s CaptureNode + contest, FoW, Announcer FIFO, and M2.5 audio manifest keys.

### Fixed
- **Fuel Drain Rebalance & Idle/Bay Fix:** Verified fuel drains strictly by `delta` during active movement (`150–240s` endurance), stops draining while idle or parked on a `ResupplyBay`, and refills to 100% immediately on deploy.
- **Interactive Vehicle Bay (`src/ui/vehicle_bay_ui.gd`):** Fixed mouse click / `[1]`–`[4]` / D-pad selection & deploy focus, shrink-wrapped modal height, added live `DataRegistry` stat cards with bar gauges & role tags, and added `[B]` quick-bay reopen.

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
