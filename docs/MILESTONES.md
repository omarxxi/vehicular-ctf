# Phase 2 MVP Milestones & Backlog (`MILESTONES.md`)

Atomic GitHub Issues for **Phase 2 (Core 4-Unit MVP Prototype)**, grouped by Antigravity Web workstream with clear dependencies and measurable acceptance criteria.

---

## 1. Issue Breakdown by Stream

### Core Foundations & Audio (`stream:audio` / `stream:ui-ai` autoloads)
- **[P2-A1] Implement `GameEvents` & `DataRegistry` Autoloads** (`stream:ui-ai`, `phase:p2`)
  - **Depends on:** Phase 1 Spec Approval
  - **Acceptance Criteria:**
    - `src/autoload/game_events.gd` defines all 6 canonical signals from `ARCHITECTURE.md` and is registered in `project.godot`.
    - `src/autoload/data_registry.gd` loads and validates `data/vehicles/*.json` and `data/maps/*.json` at startup with clear error logging.
    - Passes headless Godot CI check (`--headless --editor --quit`).
- **[P2-A2] Implement `AudioManager` Autoload & Placeholder Manifest Entries** (`stream:audio`, `phase:p2`)
  - **Depends on:** P2-A1
  - **Acceptance Criteria:**
    - `src/autoload/audio_manager.gd` listens to `GameEvents.sfx_requested` and routes sounds via `data/audio_manifest.json` onto `Music`, `SFX`, `UI`, and `Voice` buses.
    - Uses pooled `AudioStreamPlayer3D` (24 slots) for spatial SFX and non-spatial `AudioStreamPlayer` for UI/Voice/Music.
    - Gracefully logs a single warning if an audio file is missing on disk (zero runtime crashes).

### Vehicles (`stream:vehicles`)
- **[P2-V1] Vendor MIT `arcade_vehicle` Framework & Author 4 MVP Vehicle JSONs** (`stream:vehicles`, `phase:p2`)
  - **Depends on:** P2-A1
  - **Acceptance Criteria:**
    - MIT-licensed `HaileNegash/godot4-vehicle-framework` vendored into `addons/arcade_vehicle/` with upstream `LICENSE` preserved.
    - Valid JSON files created for `data/vehicles/jeep.json`, `tank.json`, `asv.json`, and `helicopter.json` conforming to `DATA_SCHEMA.md`.
- **[P2-V2] Implement `VehicleBase` Contract (`VisualRoot`, Fuel, Ammo, Damage)** (`stream:vehicles`, `phase:p2`)
  - **Depends on:** P2-A1, P2-V1
  - **Acceptance Criteria:**
    - `src/vehicles/vehicle_base.gd` loads stats from `DataRegistry`, spawns team-colored placeholder primitives under `VisualRoot` (zero mesh references in physics code), tracks HP/fuel/ammo, and emits `unit_destroyed` and `sfx_requested`.
    - Collision layers/masks assigned automatically from `domain` (`ground` / `air` / `water`).
- **[P2-V3] Implement Jeep (`1-hit`, Turbo) & Tank (Independent 360° Turret) Controllers** (`stream:vehicles`, `phase:p2`)
  - **Depends on:** P2-V2
  - **Acceptance Criteria:**
    - Jeep reaches `24.0 m/s`, dies on any `>= 1` damage hit, has `can_carry_flag = true`, and supports turbo secondary.
    - Tank rotates `TurretPivot` independently toward mouse raycast / right stick and fires ballistic shells damaging ground and air targets.
- **[P2-V4] Implement ASV (Breacher + Landmines) & Helicopter (Air Strafe + Mine Clearer)** (`stream:vehicles`, `phase:p2`)
  - **Depends on:** P2-V2
  - **Acceptance Criteria:**
    - ASV deals `2.5x` structural damage and deploys armed `landmine.gd` entities (max 6 active per team).
    - Helicopter hovers at `y = 6.0m`, strafes omnidirectionally, crashes within `2.0s` when `fuel == 0`, and is the **only** unit that reveals and shoots/destroys enemy landmines (`can_clear_mines = true`).

### Maps & Objectives (`stream:maps`)
- **[P2-M1] Implement `MapBuilder` Graybox Instancer & `map_01_coastal_bastion.json`** (`stream:maps`, `phase:p2`)
  - **Depends on:** P2-A1
  - **Acceptance Criteria:**
    - `src/maps/map_builder.gd` parses a `48x32` map JSON and builds `CSGBox3D`/`StaticBody3D` tiles under `VisualRoot`, including `deep_water` colliders blocking ground units and 2 destructible bridges.
    - `data/maps/map_01_coastal_bastion.json` passes CI JSON validation and renders cleanly in headless import.
- **[P2-M2] Implement Destructible Structures, Bridges, Base Turrets & Resupply Bay** (`stream:maps`, `phase:p2`)
  - **Depends on:** P2-M1, P2-V2
  - **Acceptance Criteria:**
    - Destructible walls, vault doors, and bridges take weapon-typed damage (`2.5x` from ASV), disable collision on `0 HP`, and emit `structure_destroyed`.
    - Automated turrets track and fire within `range_m` on enemy units (`anti_ground`, `anti_air`, `dual`).
    - Resupply Bay refills HP/fuel/ammo at `+40%/sec` and emits `vehicle_bay_requested` on `bay_interact`.
- **[P2-M3] Implement CTF Flag State Machine & `MatchController`** (`stream:maps`, `phase:p2`)
  - **Depends on:** P2-M1, P2-M2, P2-V3
  - **Acceptance Criteria:**
    - `src/objectives/flag_controller.gd` enforces `VAULT -> CARRIED -> DROPPED -> RETURNED -> SCORED` transitions and rejects pickup by any unit with `can_carry_flag == false`.
    - `src/objectives/match_controller.gd` tracks score (first to 3), 10-minute timer, optional base annihilation, and overtime tiebreaker.

### Camera, Input & UI (`stream:ui-ai`)
- **[P2-U1] Implement Remappable InputMap (`InputConfig`) & Tactical Chase Camera** (`stream:ui-ai`, `phase:p2`)
  - **Depends on:** P2-A1
  - **Acceptance Criteria:**
    - `src/autoload/input_config.gd` registers all actions from `SPEC.md` Section 4 for Gamepad and Keyboard/Mouse and persists changes to `user://settings_input.cfg`.
    - `src/camera/tactical_camera.gd` smoothly tracks the active vehicle with zoom clamped to `[18m, 34m]`.
- **[P2-U2] Implement Minimal HUD, Vehicle Bay Selector & Main Menu** (`stream:ui-ai`, `phase:p2`)
  - **Depends on:** P2-U1, P2-M3, P2-V2
  - **Acceptance Criteria:**
    - `1920x1080` scalable HUD displays HP, fuel (with `<= 25%` warning), primary/secondary ammo, score, timer, and toggleable minimap (`hud_toggle`).
    - Vehicle Bay UI lets the player select any of the 4 MVP vehicles and deploy into the match.
    - Main Menu launches `map_01_coastal_bastion` and is set as `run/main_scene` in `project.godot`.

### QA & Automated Verification (`stream:qa`)
- **[P2-Q1] Add GUT Test Runner & Core Rules Unit/Integration Tests** (`stream:qa`, `phase:p2`)
  - **Depends on:** P2-V4, P2-M3
  - **Acceptance Criteria:**
    - Headless unit tests in `tests/unit/` verify: only Jeep can pick up flag; only Helicopter can clear mines; Jeep dies in 1 hit; ASV applies `2.5x` structure damage; flag state machine transitions cleanly.
    - `.github/workflows/ci.yml` executes the headless test suite on every PR to `develop`.

---

## 2. Copy-Pasteable `gh issue create` Backlog Script

Run from the repository root after authenticating `gh`:

```bash
#!/usr/bin/env bash
set -euo pipefail

# 1. Ensure standard labels exist
gh label create "stream:vehicles" --color "1D76DB" --description "Vehicle physics, weapons, and data" --force
gh label create "stream:maps"     --color "0E8A16" --description "MapBuilder, structures, turrets, CTF objectives" --force
gh label create "stream:ui-ai"    --color "5319E7" --description "Autoloads, camera, HUD, menus, input, bot AI" --force
gh label create "stream:audio"    --color "D93F0B" --description "AudioManager, audio manifest, buses, SFX/music" --force
gh label create "stream:qa"       --color "FBCA04" --description "GUT tests, CI pipeline, export verification" --force
gh label create "phase:p2"        --color "C2E0C6" --description "Phase 2: Core 4-Unit MVP Prototype" --force

# 2. Create Phase 2 MVP Issues
gh issue create \
  --title "[P2-A1] Implement GameEvents & DataRegistry autoloads" \
  --label "stream:ui-ai,phase:p2" \
  --body "Implement \`src/autoload/game_events.gd\` (all 6 canonical signals from \`docs/ARCHITECTURE.md\`) and \`src/autoload/data_registry.gd\` (JSON loader/validator for \`data/vehicles/*.json\` and \`data/maps/*.json\`). Register both in \`project.godot\`."

gh issue create \
  --title "[P2-A2] Implement AudioManager autoload & manifest routing" \
  --label "stream:audio,phase:p2" \
  --body "Depends on P2-A1. Implement \`src/autoload/audio_manager.gd\` consuming \`data/audio_manifest.json\`, listening to \`GameEvents.sfx_requested\`, pooling 24 \`AudioStreamPlayer3D\` nodes, routing to \`Music/SFX/UI/Voice\` buses, and gracefully handling missing placeholder files."

gh issue create \
  --title "[P2-V1] Vendor MIT arcade_vehicle addon & author 4 MVP vehicle JSONs" \
  --label "stream:vehicles,phase:p2" \
  --body "Depends on P2-A1. Vendor \`HaileNegash/godot4-vehicle-framework\` (MIT, retain LICENSE) into \`addons/arcade_vehicle/\` and create valid \`data/vehicles/{jeep,tank,asv,helicopter}.json\` files per \`docs/DATA_SCHEMA.md\`."

gh issue create \
  --title "[P2-V2] Implement VehicleBase contract (VisualRoot, fuel, ammo, damage)" \
  --label "stream:vehicles,phase:p2" \
  --body "Depends on P2-A1, P2-V1. Implement \`src/vehicles/vehicle_base.gd\` with strict \`VisualRoot\` decoupling, Jolt collision layer assignment by \`domain\`, HP/fuel/ammo tracking, and \`GameEvents\` signal emission."

gh issue create \
  --title "[P2-V3] Implement Jeep (1-hit, turbo) & Tank (independent turret) controllers" \
  --label "stream:vehicles,phase:p2" \
  --body "Depends on P2-V2. Implement \`jeep_controller.gd\` (fastest ground unit, 1-hit armor, \`can_carry_flag=true\`, turbo) and \`tank_controller.gd\` (360-deg independent \`TurretPivot\`, ground/air cannon)."

gh issue create \
  --title "[P2-V4] Implement ASV (breacher + mines) & Helicopter (air strafe + mine clearer)" \
  --label "stream:vehicles,phase:p2" \
  --body "Depends on P2-V2. Implement \`asv_controller.gd\` (2.5x structural damage, deployable landmines capped at 6/team) and \`helicopter_controller.gd\` (air strafe at y=6m, crash on 0 fuel, sole unit with \`can_clear_mines=true\`)."

gh issue create \
  --title "[P2-M1] Implement MapBuilder graybox instancer & map_01_coastal_bastion.json" \
  --label "stream:maps,phase:p2" \
  --body "Depends on P2-A1. Implement \`src/maps/map_builder.gd\` to parse 2D JSON tile grids into \`CSGBox3D\`/\`StaticBody3D\` primitives under \`VisualRoot\`, and author \`data/maps/map_01_coastal_bastion.json\` per \`docs/MAP_DESIGN.md\`."

gh issue create \
  --title "[P2-M2] Implement destructible structures, bridges, turrets & resupply bay" \
  --label "stream:maps,phase:p2" \
  --body "Depends on P2-M1, P2-V2. Implement \`destructible_structure.gd\` (walls, vault doors, bridges), \`base_turret.gd\` (anti_ground/anti_air/dual), and \`resupply_bay.gd\` (+40%/sec refill + bay entry signal)."

gh issue create \
  --title "[P2-M3] Implement CTF flag state machine & MatchController" \
  --label "stream:maps,phase:p2" \
  --body "Depends on P2-M1, P2-M2, P2-V3. Implement \`src/objectives/flag_controller.gd\` (VAULT->CARRIED->DROPPED->RETURNED->SCORED, Jeep-only pickup) and \`match_controller.gd\` (first to 3 captures, 10m timer, base annihilation, overtime)."

gh issue create \
  --title "[P2-U1] Implement InputConfig (Gamepad + KB/M) & TacticalCamera3D" \
  --label "stream:ui-ai,phase:p2" \
  --body "Depends on P2-A1. Register all InputMap actions from \`docs/SPEC.md\` Section 4 with persistence in \`user://settings_input.cfg\`, and implement \`src/camera/tactical_camera.gd\` with clamped zoom [18m, 34m]."

gh issue create \
  --title "[P2-U2] Implement 1080p HUD, Vehicle Bay selector & Main Menu" \
  --label "stream:ui-ai,phase:p2" \
  --body "Depends on P2-U1, P2-M3, P2-V2. Implement \`hud.gd\` (HP/fuel/ammo/score/timer + toggleable minimap), \`vehicle_bay_ui.gd\` (4-unit selector), and \`main_menu.gd\` wired as \`run/main_scene\` in \`project.godot\`."

gh issue create \
  --title "[P2-Q1] Add headless GUT unit/integration tests for CTF & asymmetry rules" \
  --label "stream:qa,phase:p2" \
  --body "Depends on P2-V4, P2-M3. Add headless tests under \`tests/unit/\` verifying Jeep-only flag pickup, 1-hit Jeep death, Heli-only mine clearing, ASV 2.5x structure damage, and flag state transitions. Wire test execution into \`.github/workflows/ci.yml\`."
```
