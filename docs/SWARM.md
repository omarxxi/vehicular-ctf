# Swarm Orchestration & Worker Roles (`SWARM.md`)

This repository is developed by **5 non-overlapping, web-safe Antigravity roles** targeting **Godot 4.8-stable (GDScript)**.

> **Zero Local MCP Dependency:** All workers edit deterministic plain-text files (`.gd`, `.tscn`, `.tres`, `.json`, `.cfg`, `.md`) on isolated Git branches and rely on headless Godot 4.8 CI validation (`.github/workflows/ci.yml`).

---

## 1. Worker Role Matrix & Strict Path Ownership

| Role | Owned Paths (Exclusive Write Scope) | Primary Deliverables |
| --- | --- | --- |
| **`@orchestrator`** *(Lead)* | `project.godot`, `default_bus_layout.tres`, `AGENTS.md`, `CHANGELOG.md`, `docs/`, `src/autoload/game_events.gd`, `src/autoload/data_types.gd`, `src/autoload/data_registry.gd`, `src/main.tscn`, `src/main.gd` | Interface stubs on `develop`, PR reviews, conflict resolution, and merges into `develop`. Does **not** write feature code unless resolving cross-stream merge conflicts. |
| **`@vehicles`** | `src/vehicles/`, `data/vehicles/`, `addons/arcade_vehicle/` | `VehicleBase`, arcade 4-wheel RayCast3D suspension controller for Jeep & ASV (MIT patterns from `HaileNegash/godot4-vehicle-framework`), independent-turret Tank controller, hovering Helicopter controller, fuel/ammo consumption, placeholder colored `VisualRoot` meshes, and remappable InputMap bindings (KB/M + Gamepad). |
| **`@map-objectives`** | `src/maps/`, `src/objectives/`, `data/maps/` | Runtime JSON-to-CSG `MapBuilder` loading `map_01_coastal_bastion.json`, destructible walls/bridges/bunkers, automated base turrets, home-base resupply pads, landmine logic (clearable **only** by Helicopter), and strict CTF flag state machine (pickup/carry restricted to **Jeep only**). |
| **`@camera-ui-ai`** | `src/camera/`, `src/ui/`, `src/ai/`, `src/audio/`, `src/autoload/audio_manager.gd`, `data/audio_manifest.json` | Angled overhead follow camera, 1080p+ scalable HUD (minimap, HP/ammo/fuel, vehicle bay selector, score/timer), local 2P split-screen `SubViewport` manager, basic PvCPU bot AI, and `AudioManager` autoload with bus routing + placeholder SFX hooks. |
| **`@verifier`** | `tests/`, `.github/workflows/`, `export_presets.cfg` | Headless unit & integration tests verifying CTF flag rules (non-Jeep pickup rejected), mine clearing (non-Heli rejected), JSON schema validity, `AudioManager` missing-key safety, and green Windows Desktop (`x86_64`) export CI. |

---

## 2. Hard Rules for All Workers

1. **Branch Naming:**
   - Every worker creates their Milestone branch from `develop`:
     - `@vehicles` -> `feat/vehicles-m1`
     - `@map-objectives` -> `feat/maps-m1`
     - `@camera-ui-ai` -> `feat/ui-ai-m1`
     - `@verifier` -> `feat/tests-m1`
   - Never push directly to `main` or `develop`.
2. **Strict Path Isolation:**
   - Never edit files outside your owned paths.
   - If you need a new signal on `GameEvents`, a new `project.godot` setting/InputMap entry, or a change to `DataTypes`, **stop and request the contract change through `@orchestrator`**.
3. **Architecture & Clean-Room Compliance (`AGENTS.md`):**
   - Zero proprietary binaries, copyrighted names, or copied assets.
   - Physics/logic nodes never reference visual meshes directly; all visuals live under a child `VisualRoot` node.
   - Audio routes exclusively through `GameEvents.sfx_requested` / `AudioManager` using keys from `data/audio_manifest.json` (`.ogg` music, `.wav` rapid-fire SFX).
4. **Required Worker Completion Report:**
   Every worker must report back to `@orchestrator` with:
   - **(a) Files added/changed** (exact repo-relative paths + branch/commit hash).
   - **(b) Contract deviations or blockers** (any requested changes to `GameEvents`, `DataTypes`, or `project.godot`).
   - **(c) Verification checks performed** (JSON validation, headless Godot syntax/import check, unit test results, or CI link).

---

## 3. Milestone 1 Kickoff Coordination Order

1. **`@orchestrator` (Pre-Flight — Complete on `develop` before dispatch):**
   - Land `/docs/SWARM.md`, `src/autoload/game_events.gd`, `src/autoload/data_types.gd`, `src/autoload/data_registry.gd`, `src/autoload/audio_manager.gd` (stub), `src/main.tscn`, and `project.godot` autoload/collision-layer wiring on `develop`.
2. **Parallel Wave 1 (All 4 Workers Branch from `develop`):**
   - `@vehicles` (`feat/vehicles-m1`)
   - `@map-objectives` (`feat/maps-m1`)
   - `@camera-ui-ai` (`feat/ui-ai-m1`)
   - `@verifier` (`feat/tests-m1`)
3. **Integration & Merge Gate (`@orchestrator`):**
   - Review each PR for path-ownership compliance and green CI (`Validate Data & Godot Project`).
   - Merge into `develop` in dependency order: `@vehicles` + `@map-objectives` -> `@camera-ui-ai` -> `@verifier`, then verify the Windows Desktop (`x86_64`) export artifact succeeds on `develop`.
