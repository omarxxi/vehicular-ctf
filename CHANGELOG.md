# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.0.1] - 2026-12-17

### Added
- Initialized repository structure with `main` (releases) and `develop` (integration) branches.
- Configured `project.godot` for Godot 4.8-stable (GDScript), `1920x1080` scalable viewport (`canvas_items` / `expand`), and Jolt Physics 3D.
- Added `default_bus_layout.tres` with 4 audio buses routed to `Master` (`Music`, `SFX`, `UI`, `Voice`).
- Created project directory skeleton (`/docs`, `/addons/arcade_vehicle`, `/src/*`, `/data/*`, `/assets/*`, `/tests/*`, `/.github/workflows`).
- Added `AGENTS.md`, `docs/PROJECT_CHARTER.md`, `docs/PROGRESS_LOG.md`, and `data/audio_manifest.json`.
- Added GitHub Actions CI workflow (`.github/workflows/ci.yml`) and minimal Windows Desktop `export_presets.cfg`.
