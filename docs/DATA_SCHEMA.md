# Data Schemas (`DATA_SCHEMA.md`)

All gameplay balancing, map layouts, and audio mappings live in plain-text JSON under `/data/`. Every PR runs automated JSON validation in `.github/workflows/ci.yml`.

---

## 1. Vehicle Definition Schema (`/data/vehicles/<id>.json`)

### 1.1 Field Specification
| Field | Type | Required | Description |
| --- | --- | --- | --- |
| `id` | `string` | Yes | Unique vehicle identifier (`jeep`, `tank`, `asv`, `helicopter`, or Phase 2 IDs). |
| `display_name` | `string` | Yes | Player-facing label shown in the Vehicle Bay UI. |
| `phase` | `int` | Yes | `1` (MVP) or `2` (Expansion). |
| `hp` | `int` | Yes | Maximum hit points on the 1000 HP reference scale (`jeep: 180`, `helicopter: 220`, `tank: 750`, `asv: 1000`). |
| `speed` | `float` | Yes | Maximum movement speed in `m/s`. |
| `accel` | `float` | Yes | Acceleration rate in `m/s²`. |
| `turn_rate` | `float` | Yes | Hull turning speed in `deg/s` (or yaw rate for Helicopter). |
| `armor_class` | `string` | Yes | Enum: `"fragile"`, `"light"`, `"medium"`, `"heavy"`. |
| `armor_percent` | `float` | Yes | Fractional armor mitigation in `[0.0, 0.9]` (`jeep: 0.05`, `helicopter: 0.10`, `tank: 0.35`, `asv: 0.50`). |
| `water_speed_multiplier` | `float` | No | Optional water float speed multiplier (`0.30` for `jeep` = 70% slower in deep water; `0.0` for non-floating ground units). |
| `can_carry_flag` | `bool` | Yes | Must be `true` **only** for `jeep`. |
| `can_clear_mines` | `bool` | Yes | Must be `true` **only** for `helicopter`. |
| `fuel_max` | `float` | Yes | Maximum fuel units (rebalanced for 150–240s active movement). |
| `fuel_drain_move_per_sec` | `float` | Yes | Fuel consumed per second while actively moving (`fuel_max / drain` in `[150s, 240s]`). |
| `fuel_drain_idle_per_sec` | `float` | Yes | Fuel consumed per second while idle (`0.0` in MVP so idle/bay vehicles never drain). |
| `vision_radius` | `float` | Yes | Fog of War vision radius in meters (`jeep: 34.0`, `helicopter: 30.0`, `tank: 24.0`, `asv: 18.0`). |
| `role_tag` | `string` | No | Tactical role badge shown in Vehicle Bay (`FLAG CARRIER`, `ALL-ROUNDER`, `BREACHER`, `MINE CLEARER`). |
| `ammo_primary` | `int` | Yes | Maximum primary weapon rounds. |
| `ammo_secondary` | `int` | Yes | Maximum secondary/special charges (mines, missiles, bursts). |
| `domain` | `string` | Yes | Movement domain enum: `"ground"`, `"air"`, `"water"`. |
| `visual_scene_path` | `string` | Yes | Godot resource path (`res://...`) mounted under `VisualRoot` (empty string `""` falls back to primitive graybox mesh). |
| `sfx_keys` | `object` | Yes | Map of logical action names (`engine_loop`, `fire_primary`, `fire_secondary`, `destroy`, `hit`) to keys in `data/audio_manifest.json`. |
| `turret_turn_rate` | `float` | No | Optional independent turret rotation speed (`deg/s`, used by `tank`). |
| `structure_damage_multiplier` | `float` | No | Optional multiplier vs. destructible structures (default `1.0`, `2.5` for `asv`). |
| `min_forward_speed` | `float` | No | Phase 2 reserved: minimum airspeed for non-hover `jet` (default `0.0`). |
| `vertical_boost_capacity` | `float` | No | Phase 2 reserved: boost energy for `jetpack_trooper` (default `0.0`). |

### 1.2 Valid Example — `data/vehicles/jeep.json`
```json
{
  "id": "jeep",
  "display_name": "Recon Jeep",
  "phase": 1,
  "hp": 1,
  "speed": 24.0,
  "accel": 18.0,
  "turn_rate": 165.0,
  "armor_class": "fragile",
  "can_carry_flag": true,
  "can_clear_mines": false,
  "fuel_max": 100.0,
  "fuel_drain_move_per_sec": 1.6,
  "fuel_drain_idle_per_sec": 0.15,
  "ammo_primary": 120,
  "ammo_secondary": 3,
  "domain": "ground",
  "structure_damage_multiplier": 0.15,
  "visual_scene_path": "",
  "sfx_keys": {
    "engine_loop": "jeep_engine_loop",
    "fire_primary": "jeep_mg_fire",
    "fire_secondary": "jeep_turbo_boost",
    "hit": "impact_light",
    "destroy": "explosion_small"
  }
}
```

### 1.3 Valid Example — `data/vehicles/asv.json`
```json
{
  "id": "asv",
  "display_name": "Heavy Breacher ASV",
  "phase": 1,
  "hp": 220,
  "speed": 9.0,
  "accel": 6.5,
  "turn_rate": 75.0,
  "armor_class": "heavy",
  "can_carry_flag": false,
  "can_clear_mines": false,
  "fuel_max": 140.0,
  "fuel_drain_move_per_sec": 1.4,
  "fuel_drain_idle_per_sec": 0.2,
  "ammo_primary": 36,
  "ammo_secondary": 6,
  "domain": "ground",
  "structure_damage_multiplier": 2.5,
  "visual_scene_path": "",
  "sfx_keys": {
    "engine_loop": "asv_engine_loop",
    "fire_primary": "asv_mortar_fire",
    "fire_secondary": "asv_mine_deploy",
    "hit": "impact_heavy",
    "destroy": "explosion_large"
  }
}
```

---

## 2. Map Definition Schema (`/data/maps/<map_id>.json`)

### 2.1 Field Specification
| Field | Type | Required | Description |
| --- | --- | --- | --- |
| `map_id` | `string` | Yes | Unique map ID matching filename (e.g. `map_01_coastal_bastion`). |
| `display_name` | `string` | Yes | Human-readable map title in Map Select UI. |
| `tile_size_m` | `float` | Yes | World-space width/depth of each square grid tile in meters (MVP standard: `10.0`). |
| `grid_width` | `int` | Yes | Number of columns in `grid`. |
| `grid_height` | `int` | Yes | Number of rows in `grid`. |
| `tile_legend` | `object` | Yes | Single-character code -> tile semantic type (`ground`, `wall_solid`, `wall_destructible`, `deep_water`, `bridge_destructible`, `base_floor`, `bunker_wall`). |
| `grid` | `array<string>` | Yes | Row-major 2D tile grid (`grid_height` strings, each of length `grid_width`). |
| `team_bases` | `array<object>` | Yes | Per-team base metadata (`team_id`, `center_tile: [x, z]`, `capture_pad_tile: [x, z]`, `command_core_tile: [x, z]`). |
| `flag_vaults` | `array<object>` | Yes | Per-team flag vault (`team_id`, `tile: [x, z]`, `vault_door_tile: [x, z]`, `vault_door_hp: int`). |
| `spawn_bays` | `array<object>` | Yes | Per-team Resupply/Vehicle Bay (`team_id`, `tile: [x, z]`, `exit_facing_deg: float`). |
| `destructible_walls` | `array<object>` | Yes | Metadata overrides or default HP for destructible wall segments (`id`, `tile: [x, z]`, `hp: int`). |
| `destructible_bridges` | `array<object>` | Yes | Bridge spans (`id`, `tiles: [[x, z], ...]`, `hp: int`, `repairable: bool`). |
| `turrets` | `array<object>` | Yes | Automated turrets (`id`, `team_id`, `tile: [x, z]`, `turret_type: "anti_ground" | "anti_air" | "dual"`, `hp: int`, `range_m: float`). |
| `deep_water_channels` | `array<object>` | Yes | Named deep-water zones reserved for Phase 2 Submarine routing (`id`, `nav_lanes: [[x, z], ...]`, `min_depth_m: float`). |

### 2.2 Valid Example — Excerpt for `data/maps/map_01_coastal_bastion.json`
```json
{
  "map_id": "map_01_coastal_bastion",
  "display_name": "Coastal Bastion",
  "tile_size_m": 10.0,
  "grid_width": 48,
  "grid_height": 32,
  "tile_legend": {
    ".": "ground",
    "#": "wall_solid",
    "D": "wall_destructible",
    "~": "deep_water",
    "B": "bridge_destructible",
    "0": "base_floor_blue",
    "1": "base_floor_red"
  },
  "grid": [
    "################################################",
    "#000000............~~~~~~~~~~............111111#",
    "#000000............~~~~~~~~~~............111111#"
  ],
  "team_bases": [
    {
      "team_id": 0,
      "center_tile": [4, 16],
      "capture_pad_tile": [5, 16],
      "command_core_tile": [2, 16]
    },
    {
      "team_id": 1,
      "center_tile": [43, 16],
      "capture_pad_tile": [42, 16],
      "command_core_tile": [45, 16]
    }
  ],
  "flag_vaults": [
    {
      "team_id": 0,
      "tile": [3, 8],
      "vault_door_tile": [5, 8],
      "vault_door_hp": 300
    },
    {
      "team_id": 1,
      "tile": [44, 23],
      "vault_door_tile": [42, 23],
      "vault_door_hp": 300
    }
  ],
  "spawn_bays": [
    {
      "team_id": 0,
      "tile": [4, 20],
      "exit_facing_deg": 90.0
    },
    {
      "team_id": 1,
      "tile": [43, 11],
      "exit_facing_deg": 270.0
    }
  ],
  "destructible_walls": [
    {
      "id": "blue_outer_gate_n",
      "tile": [9, 8],
      "hp": 200
    }
  ],
  "destructible_bridges": [
    {
      "id": "north_bridge",
      "tiles": [[21, 9], [22, 9], [23, 9], [24, 9], [25, 9], [26, 9]],
      "hp": 350,
      "repairable": false
    },
    {
      "id": "south_bridge",
      "tiles": [[21, 22], [22, 22], [23, 22], [24, 22], [25, 22], [26, 22]],
      "hp": 350,
      "repairable": false
    }
  ],
  "turrets": [
    {
      "id": "blue_vault_turret_1",
      "team_id": 0,
      "tile": [7, 6],
      "turret_type": "dual",
      "hp": 140,
      "range_m": 42.0
    },
    {
      "id": "red_vault_turret_1",
      "team_id": 1,
      "tile": [40, 25],
      "turret_type": "dual",
      "hp": 140,
      "range_m": 42.0
    }
  ],
  "deep_water_channels": [
    {
      "id": "central_strait",
      "nav_lanes": [[23, 2], [23, 16], [23, 29]],
      "min_depth_m": 12.0
    }
  ]
}
```
*(Note: Full map JSON files authored in Phase 2 will contain all 32 rows in `grid` matching `grid_height = 32`.)*

---

## 3. Audio Manifest Schema (`/data/audio_manifest.json`)

### 3.1 Field Specification
| Field | Type | Required | Description |
| --- | --- | --- | --- |
| `schema_version` | `string` | Yes | Semantic version of the manifest schema (`"0.1.0"`). |
| `buses` | `array<string>` | Yes | Valid Godot Audio Bus names matching `default_bus_layout.tres`. |
| `entries` | `object` | Yes | Dictionary mapping logical `event_key` -> entry object below. |

Each `entries[event_key]` object contains:
| Field | Type | Required | Description |
| --- | --- | --- | --- |
| `path` | `string` | Yes | Godot resource path (`res://assets/audio/...`). `.ogg` for `Music`/ambience; `.wav` for short rapid-fire `SFX`/`UI`. |
| `bus` | `string` | Yes | Target audio bus (`"Music"`, `"SFX"`, `"UI"`, `"Voice"`). |
| `volume_db` | `float` | Yes | Gain offset in decibels (e.g. `0.0`, `-6.0`). |
| `max_distance` | `float` | Yes | Spatial attenuation cutoff in meters (`0.0` for non-spatial 2D/UI/Music sounds). |
| `loop` | `bool` | Yes | Whether the stream loops continuously. |

### 3.2 Valid Example — `data/audio_manifest.json`
```json
{
  "schema_version": "0.1.0",
  "buses": ["Master", "Music", "SFX", "UI", "Voice"],
  "entries": {
    "music_battle_theme": {
      "path": "res://assets/audio/music/battle_theme.ogg",
      "bus": "Music",
      "volume_db": -8.0,
      "max_distance": 0.0,
      "loop": true
    },
    "jeep_mg_fire": {
      "path": "res://assets/audio/sfx/jeep_mg_fire.wav",
      "bus": "SFX",
      "volume_db": -3.0,
      "max_distance": 65.0,
      "loop": false
    },
    "tank_cannon_fire": {
      "path": "res://assets/audio/sfx/tank_cannon_fire.wav",
      "bus": "SFX",
      "volume_db": 0.0,
      "max_distance": 110.0,
      "loop": false
    },
    "asv_mine_deploy": {
      "path": "res://assets/audio/sfx/asv_mine_deploy.wav",
      "bus": "SFX",
      "volume_db": -2.0,
      "max_distance": 45.0,
      "loop": false
    },
    "explosion_large": {
      "path": "res://assets/audio/sfx/explosion_large.wav",
      "bus": "SFX",
      "volume_db": 1.5,
      "max_distance": 140.0,
      "loop": false
    },
    "flag_taken_voice": {
      "path": "res://assets/audio/voice/flag_taken.wav",
      "bus": "Voice",
      "volume_db": 0.0,
      "max_distance": 0.0,
      "loop": false
    },
    "ui_bay_select": {
      "path": "res://assets/audio/ui/bay_select.wav",
      "bus": "UI",
      "volume_db": -4.0,
      "max_distance": 0.0,
      "loop": false
    }
  }
}
```
