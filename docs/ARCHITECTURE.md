# System Architecture (`ARCHITECTURE.md`)

**Engine:** Godot 4.8-stable (GDScript, Jolt Physics 3D)  
**Design Principle:** Plain-text, data-driven, strictly decoupled modules so parallel Antigravity Web workstreams never collide on `.tscn` files or hardcode asset paths.

---

## 1. Node & Folder Ownership Map

| Directory | Workstream Owner | Responsibility | Key Scripts / Scenes (Planned for Phase 2) |
| --- | --- | --- | --- |
| `src/autoload/` | `@camera-ui-ai` | Global singletons registered in `project.godot` | `GameEvents.gd`, `AudioManager.gd`, `MatchState.gd`, `DataRegistry.gd`, `InputConfig.gd` |
| `src/vehicles/` | `@vehicles` | `VehicleBase` physics/logic controllers, weapon/mine components, `VisualRoot` primitive/model swapper | `vehicle_base.gd`, `jeep_controller.gd`, `tank_controller.gd`, `asv_controller.gd`, `helicopter_controller.gd`, `projectile.gd`, `landmine.gd` |
| `src/maps/` | `@map-objectives` | Runtime JSON map loader (`MapBuilder`), CSG/StaticBody3D tile instancer, destructible walls/bridges, base turrets | `map_builder.gd`, `destructible_structure.gd`, `base_turret.gd`, `resupply_bay.gd` |
| `src/objectives/` | `@map-objectives` | CTF flag state machine, Flag Vault, Capture Pad, Match Win/Timer arbiter | `flag_controller.gd`, `flag_vault.gd`, `capture_pad.gd`, `match_controller.gd` |
| `src/camera/` | `@camera-ui-ai` | Tactical chase/isometric follow camera with zoom clamp, screen shake, and split-screen viewport rigging | `tactical_camera.gd`, `split_screen_manager.gd` |
| `src/ui/` | `@camera-ui-ai` | Main menu, vehicle bay selector, HUD (HP/fuel/ammo/score/timer), minimap, pause & keybinding remapper | `hud.gd`, `minimap.gd`, `vehicle_bay_ui.gd`, `main_menu.gd`, `input_remap_menu.gd` |
| `src/ai/` | `@camera-ui-ai` | PvCPU finite-state machine bot controller (vehicle selection, lane navigation, turret breaching, Jeep flag runs) | `bot_brain.gd`, `bot_navigation.gd`, `bot_combat.gd` |
| `src/audio/` | `@camera-ui-ai` | Audio manifest loader helpers and pooled spatial `AudioStreamPlayer3D` wrapper | `spatial_sfx_pool.gd` |
| `addons/arcade_vehicle/` | `@vehicles` | Vendored MIT RayCast3D arcade suspension (`HaileNegash/godot4-vehicle-framework`) | Vendored MIT addon files + `LICENSE` |
| `data/` | Cross-stream (per subfolder) | JSON definitions (`data/vehicles/*.json`, `data/maps/*.json`, `data/audio_manifest.json`) | Pure JSON data |
| `tests/` | `@verifier` | GUT unit and headless integration tests | `tests/unit/`, `tests/integration/` |

---

## 2. Autoload Event Bus (`GameEvents`)

`src/autoload/game_events.gd` is registered as the `GameEvents` autoload. Systems communicate **exclusively via typed signals** on `GameEvents` rather than hardcoded node paths (`get_node("/root/...")`).

```gdscript
# Canonical cross-module signal contract (Phase 2 implementation target)
extends Node

## Emitted when any team's flag transitions between VAULT, CARRIED, DROPPED, RETURNED, SCORED.
signal flag_state_changed(team_id: int, new_state: StringName, carrier_id: int, world_pos: Vector3)

## Emitted when a player or bot vehicle reaches 0 HP or crashes from fuel depletion.
signal unit_destroyed(unit_id: int, team_id: int, vehicle_type: StringName, killer_id: int, world_pos: Vector3)

## Emitted when a destructible wall, bridge, turret, vault_door, or command_core is destroyed.
signal structure_destroyed(structure_id: StringName, structure_type: StringName, team_id: int, world_pos: Vector3)

## Emitted whenever a team scores a flag capture.
signal score_updated(team_id: int, new_score: int, score_limit: int)

## Emitted when a player requests to enter, exit, or swap vehicles at their Home Base Bay.
## action: &"enter" | &"exit" | &"swap"
signal vehicle_bay_requested(player_id: int, team_id: int, action: StringName)

## Emitted by any gameplay or UI node to play a logical sound key from data/audio_manifest.json.
signal sfx_requested(event_key: StringName, world_pos: Vector3, is_spatial: bool)
```

### Signal Ownership Flow
```mermaid
flowchart LR
    V["VehicleBase / Weapons"] -->|unit_destroyed, sfx_requested, vehicle_bay_requested| GE["GameEvents Autoload"]
    M["MapBuilder / Structures"] -->|structure_destroyed, sfx_requested| GE
    O["FlagController / MatchController"] -->|flag_state_changed, score_updated, sfx_requested| GE
    GE -->|sfx_requested| AM["AudioManager Autoload"]
    GE -->|score_updated, flag_state_changed, unit_destroyed| UI["HUD / Minimap"]
    GE -->|flag_state_changed, structure_destroyed| AI["BotBrain (PvCPU)"]
```

---

## 3. `VehicleBase` Decoupled Contract (Physics vs. `VisualRoot`)

Per `AGENTS.md`, physics and gameplay logic nodes **never** reference visual meshes, materials, or audio file paths directly.

### 3.1 Canonical Scene Tree for Every Vehicle
```text
VehicleRoot (CharacterBody3D or RigidBody3D w/ RayCast3D rig — script: vehicle_base.gd or subclass)
├── CollisionShape3D          # Simple primitive collider (BoxShape3D / CapsuleShape3D)
├── SuspensionRig (Node3D)    # Optional: 4x RayCast3D wheels for ground vehicles (Jeep, ASV)
├── WeaponHardpoint (Marker3D)# Projectile spawn transform (or child of TurretPivot for Tank)
├── TurretPivot (Node3D)      # Optional: independent Y-axis aim pivot (Tank)
├── InteractionArea (Area3D)  # Detects flag pickup, bay zone, mine triggers
└── VisualRoot (Node3D)       # STRICTLY VISUAL ONLY — loaded dynamically from vehicle JSON `visual_scene_path`
    └── <Placeholder CSG/MeshInstance3D in MVP OR .glb model in Phase 2>
```

### 3.2 Composition & Inheritance Rules
- **Base Class (`VehicleBase`):**
  - Loads all stats at spawn from `DataRegistry.get_vehicle_data(vehicle_id)` (`data/vehicles/<id>.json`).
  - Owns universal state: `hp`, `hp_max`, `fuel`, `fuel_max`, `ammo_primary`, `ammo_secondary`, `team_id`, `player_id`, `can_carry_flag`, `can_clear_mines`, `domain`.
  - Instantiates the visual scene specified by `visual_scene_path` as a child of `VisualRoot`. If `visual_scene_path` is empty or missing in MVP graybox mode, spawns a team-colored primitive `MeshInstance3D` under `VisualRoot`.
  - Exposes virtual hooks for subclasses:
    - `_apply_movement(delta: float, move_input: Vector2, aim_dir: Vector3) -> void`
    - `_fire_primary() -> void`
    - `_fire_secondary() -> void`
    - `_on_fuel_depleted() -> void`
- **MVP Subclasses:**
  - `JeepController` (`CharacterBody3D` or `RayCast3D` arcade rig via `addons/arcade_vehicle/`): high speed, turbo secondary, flag carrier attachment marker.
  - `TankController`: hull steering + independent `TurretPivot` tracking `aim_dir`, ballistic cannon.
  - `ASVController`: heavy damped `RayCast3D` rig, siege mortar, landmine spawner.
  - `HelicopterController`: `CharacterBody3D` hovering at fixed altitude layer (`y = 6.0m`), 2D strafe velocity, mine-detection scanner `Area3D`, crash-on-empty-fuel override.
- **Phase 2 Expansion Compatibility:**
  - `domain` (`"ground" | "air" | "water"`) drives collision layer/mask assignment at spawn so `Submarine` (`water`) and `Jet` (`air`) drop into `VehicleBase` without changing `FlagController`, `AudioManager`, or `HUD`.

### 3.3 Collision Layers (Jolt Physics 3D)
| Layer Bit | Name | Used By |
| --- | --- | --- |
| 1 | `TERRAIN_GROUND` | Ground floor, ramps, bridges |
| 2 | `WALLS_STRUCTURES` | Indestructible canyon walls, destructible walls, bunkers, turrets |
| 3 | `WATER_SURFACE` | Deep-water channels (blocks ground units; traversable by `water` units; flown over by `air` units) |
| 4 | `GROUND_VEHICLES` | Jeep, Tank, ASV (and future Jetpack Trooper, Mecha) |
| 5 | `AIR_VEHICLES` | Helicopter (and future Jet) |
| 6 | `WATER_VEHICLES` | Reserved for Phase 2 Submarine |
| 7 | `PROJECTILES` | Bullets, tank shells, mortars, missiles |
| 8 | `MINES` | ASV landmines (collides with `GROUND_VEHICLES` and Helicopter mine-clearer raycasts/projectiles) |
| 9 | `TRIGGERS` | Flag Vault, Dropped Flag, Capture Pad, Resupply Bay `Area3D`s |

---

## 4. Audio Architecture (`AudioManager`)

- **Autoload:** `src/autoload/audio_manager.gd` registered as `AudioManager`.
- **Manifest-Driven:** On `_ready()`, `AudioManager` parses `res://data/audio_manifest.json` into a dictionary keyed by `StringName`.
- **Zero Hardcoded Paths:** No script outside `AudioManager` may reference `res://assets/audio/...`. Gameplay nodes emit `GameEvents.sfx_requested.emit(&"tank_fire", global_position, true)` (or call `AudioManager.play_sfx(...)`).
- **Bus Routing (`default_bus_layout.tres`):**
  - `Master` -> `Music` (`.ogg` looping tracks), `SFX` (`.wav` spatial gameplay effects), `UI` (`.wav` non-spatial menu/HUD feedback), `Voice` (`.ogg`/`.wav` announcer cues like *"Flag Taken"*).
- **Spatial Pooling:** `AudioManager` maintains a fixed pool of `24` `AudioStreamPlayer3D` nodes (for spatial 3D SFX with `max_distance` and attenuation from the manifest) and `8` `AudioStreamPlayer` nodes (for non-spatial UI/Voice), plus `2` crossfading `AudioStreamPlayer` nodes for `Music`.
- **Graceful Placeholder Fallback:** If an audio file referenced in `data/audio_manifest.json` does not yet exist on disk during early graybox phases, `AudioManager` logs a single debug warning per key and fails silently without crashing.

---

## 5. Display & Split-Screen Architecture

- **Base Resolution:** `1920x1080`, `window/stretch/mode="canvas_items"`, `window/stretch/aspect="expand"`.
- **Single-Player (`PvCPU`) Layout:**
  ```text
  MatchRoot (Node3D)
  ├── World3D (MapBuilder, Vehicles, Objectives)
  ├── TacticalCamera3D (single full-screen Camera3D)
  └── HUDLayer (CanvasLayer — full 1080p HUD + Minimap)
  ```
- **Local 2P Split-Screen (`PvP`) Layout:**
  ```text
  MatchRoot (Node)
  ├── SharedWorld (Node3D — owns the single World3D physics & visual space)
  ├── SplitScreenContainer (HBoxContainer — horizontal side-by-side split; vertical option in settings)
  │   ├── P1ViewportContainer (SubViewportContainer, stretch=true)
  │   │   └── P1Viewport (SubViewport, world_3d = SharedWorld.get_world_3d())
  │   │       ├── P1Camera (TacticalCamera3D following P1 vehicle)
  │   │       └── P1HUD (CanvasLayer — compact P1 HP/Fuel/Ammo/Bay UI)
  │   ├── Divider (ColorRect — 4px center separator)
  │   └── P2ViewportContainer (SubViewportContainer, stretch=true)
  │       └── P2Viewport (SubViewport, world_3d = SharedWorld.get_world_3d())
  │           ├── P2Camera (TacticalCamera3D following P2 vehicle)
  │           └── P2HUD (CanvasLayer — compact P2 HP/Fuel/Ammo/Bay UI)
  └── SharedHUDLayer (CanvasLayer — top-center Scoreboard, Match Timer, Flag Status, Shared Minimap)
  ```
- **Audio Listener in Split-Screen:** In 2P split-screen, `AudioListener3D` is positioned dynamically at the midpoint between P1 and P2 (or attached to a dedicated audio focus node with boosted `max_distance`) so both players hear combat cues cleanly without jarring stereo jumps.
