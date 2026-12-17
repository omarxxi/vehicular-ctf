# AGENTS.md — Workspace Rules for Antigravity Web Agents

All automated agents and human contributors working in this repository **must** follow these non-negotiable rules.

---

## 1. Clean-Room Development Only
- **Zero proprietary binaries, decompiled code, copyrighted names, or copied assets.**
- This project is a 100% original clean-room 3D vehicular Capture-the-Flag (CTF) game inspired by the asymmetrical mechanics of classic 1990s vehicular CTF games.
- All code, 3D models, textures, maps, audio, UI, and documentation must be original or permissively licensed (CC0 / MIT / Apache-2.0) with proper attribution retained.
- Never reference, embed, or link to proprietary ROMs, ISOs, extracted assets, or copyrighted trademarks in game content, code, or filenames.

## 2. Plain-Text Workflow (No Local MCP Assumptions)
- Do **not** assume a local Godot GUI editor or local MCP server is running.
- All repository edits must be clean, deterministic, plain-text files:
  - `.gd` (GDScript)
  - `.tscn` (Godot text scenes)
  - `.tres` (Godot text resources)
  - `.json` (data-driven vehicle stats, map layouts, audio manifest)
  - `.cfg` (Godot export presets and configuration)
  - `.md` / `.yml` (documentation and CI workflows)
- Keep gameplay stats, map definitions, and audio mappings in `/data/` JSON files so changes remain small, diffable, and conflict-free across parallel agents.

## 3. Git Branching & Commit Conventions
- **Strict Branch Rule:**
  - `main` — protected release branch. **Never push directly to `main`.**
  - `develop` — protected integration branch. **Never push directly to `develop`.**
  - Every task must run on a dedicated branch created from `develop`:
    - Feature work: `feat/<stream>-<task>` (e.g., `feat/vehicles-jeep-controller`, `feat/maps-graybox-loader`)
    - Maintenance / setup / CI / docs: `chore/<task>` (e.g., `chore/phase0-bootstrap`)
    - Bug fixes: `fix/<stream>-<task>`
  - Merge into `develop` via Pull Request only after CI checks pass.
- **Conventional Commits:**
  - Every commit message must use Conventional Commits prefixes:
    - `feat:` — new gameplay, engine, or UI capability
    - `fix:` — bug fix
    - `docs:` — documentation or ADR updates
    - `chore:` — tooling, CI, repo maintenance, or dependencies
    - `test:` — unit or integration tests

## 4. Strict Architecture Decoupling
- **Physics & Logic vs. Visuals:**
  - Physics and gameplay logic nodes must **never** directly reference visual `MeshInstance3D`, material, or texture nodes/paths.
  - All visual representations (placeholder primitives in MVP, low-poly `.glb`/`.gltf` models in Phase 2) must live under a dedicated child node named `VisualRoot`.
- **Decoupled Audio Routing:**
  - Gameplay and UI scripts must **never** hardcode audio file paths (e.g., `res://assets/audio/...`).
  - All audio playback routes exclusively through the `AudioManager` autoload using logical string keys defined in `data/audio_manifest.json`.
  - Audio output must route to the configured buses in `default_bus_layout.tres`: `Master` -> `Music`, `SFX`, `UI`, `Voice`.

## 5. Audio Format Standards
- **`.ogg` (Ogg Vorbis):** Required for all music tracks and looping ambience.
- **`.wav` (Uncompressed PCM):** Required for short, rapid-fire sound effects (gunfire, explosions, UI clicks, hit feedback).

## 6. Workstream Ownership (Parallel Agent Boundaries)
To minimize `.tscn` and file merge conflicts across parallel Antigravity Web workstreams:

| Workstream | Owned Paths |
| --- | --- |
| `@orchestrator` | `docs/`, `project.godot`, `default_bus_layout.tres`, `AGENTS.md`, `CHANGELOG.md`, PR merges |
| `@vehicles` | `src/vehicles/`, `data/vehicles/`, `addons/arcade_vehicle/` |
| `@map-objectives` | `src/maps/`, `src/objectives/`, `data/maps/` |
| `@camera-ui-ai` | `src/camera/`, `src/ui/`, `src/ai/`, `src/audio/`, `src/autoload/`, `data/audio_manifest.json` |
| `@verifier` | `tests/`, `.github/workflows/`, `export_presets.cfg` |

- Changes affecting core mechanics, engine versions, or cross-stream contracts require a short ADR under `docs/adr/00X-title.md`.

## 7. Engine & Quality Baseline
- **Target Engine:** Godot 4.8-stable (GDScript).
- **Physics Engine:** Jolt Physics 3D (`physics/3d/physics_engine="Jolt Physics"`).
- **Display Baseline:** `1920x1080` viewport with `canvas_items` stretch mode and `expand` aspect.
- Every PR must pass headless Godot import/syntax validation and JSON schema validation in `.github/workflows/ci.yml`.
