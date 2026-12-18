# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.5] - 2026-12-18 — Tactical UI, Fog of War, Neutral Objectives & Audio Presentation

### Added
- **ADR-001 (`docs/adr/001-tactical-camera-fow-and-neutral-nodes.md`) & Audio Guide (`docs/AUDIO_GUIDE.md`):** Formally discarded FPV in favor of pulled-back tactical overhead camera, Fog of War, per-vehicle vision radii, 25s neutral objectives, and public-domain classical war `.ogg` music slots.
- **Fog of War & Wider Camera (`src/maps/fog_of_war.gd`, `src/camera/tactical_camera.gd`, `src/maps/map_builder.gd`):** Pulled camera back (`[26m, 56m]`, default `38m`), added outer terrain apron outside the 48×32 grid, added `vision_radius` (`jeep: 34m`, `helicopter: 30m`, `tank: 24m`, `asv: 18m`), and implemented lightweight per-team Fog of War hiding enemy units/mines outside vision circles.
- **25-Second Neutral Capture Objectives (`src/objectives/capture_node.gd`):** Added 1 Central Radar (`48m` vision) and 2 symmetric Mid-Lane Firing Towers (`30m` vision + auto-fire) to `map_01_coastal_bastion.json` with uncontested 25s hold & contest pause.
- **Tactical Theme, Menus & Settings (`src/ui/tactical_theme.tres`, `settings_manager.gd`, `settings_menu.gd`, `map_setup_menu.gd`):** Dark gunmetal terminal theme, overhauled Main Menu (`MAPS / MATCH SETUP`, `HOW TO PLAY`, bottom action bar, disabled `ONLINE — COMING SOON`, `v0.2.5`), Map Selector + Rules panel, and 4-tab Settings Menu (`CONTROLS`, `VIDEO`, `SOUND`, `HELP`) persisted to `user://settings.cfg`.
- **C&C Tactical Dashboard HUD, Announcer & Unit-Lost Skull (`src/ui/hud.gd`, `minimap.gd`, `src/audio/announcer_service.gd`, `src/ui/unit_lost_overlay.gd`):** Integrated tactical radar rail with water/bridge silhouettes + FoW + objective status strip, single shared top score/timer bar in 2P Split-Screen, FIFO `AnnouncerService` with `[COMMAND]` radio subtitle toasts, procedural vector dark-tactical skull flash + `unit_lost_laugh` SFX, and 7 dynamic classical war `.ogg` music manifest keys.
- **Headless Tests (`tests/unit/test_capture_node_and_fow.gd`):** Added unit tests covering `vision_radius`, 150–240s fuel burn bounds, idle/bay fuel halt, 25s CaptureNode + contest pause, Fog of War visibility, Announcer FIFO/cooldowns, and M2.5 audio manifest keys.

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
