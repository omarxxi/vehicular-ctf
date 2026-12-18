# Game Design & Technical Specification (`SPEC.md`)

**Project:** Vehicular CTF (Clean-Room 3D Action CTF)  
**Target Engine:** Godot 4.8-stable (GDScript, Jolt Physics 3D)  
**Primary Platform:** Windows (`x86_64`) MVP -> Android & macOS (Phase P7)

---

## 1. Core Game Loop & Win/Loss Conditions

### 1.1 Match Lifecycle
1. **Pre-Match Setup:**
   - Select **Mode:** `PvCPU` (1P vs. AI Bot) or `Local 2P Split-Screen` (P1 vs. P2).
   - Select **Map:** `map_01_coastal_bastion` or `map_02_canyon_run`.
   - Select **Match Rules:** Default `score_limit = 3` captures, `match_time_limit_sec = 600` (10 minutes), `allow_base_annihilation = true`.
2. **Bay Spawn Phase:**
   - Both teams start inside their Home Base Vehicle Bay (`team_id = 0` Blue, `team_id = 1` Red).
   - Each player chooses one of the 4 MVP vehicles from their bay roster (`jeep`, `tank`, `asv`, `helicopter`) and deploys onto the battlefield.
3. **Active Combat & CTF Loop:**
   - Breach enemy defenses (turrets, destructible walls, bridges, bunker vault doors) using combat vehicles (`tank`, `asv`, `helicopter`).
   - Clear enemy landmines blocking lanes using the `helicopter`.
   - Deploy the fragile `jeep` to enter the enemy Flag Vault, pick up the enemy flag, and sprint back to the Home Base Capture Zone.
   - Return to the Home Base Resupply Bay at any time to refuel, rearm, repair, or swap vehicles without losing a life.
4. **Destruction & Respawn:**
   - If a player's active vehicle is destroyed, the player returns to the Home Base Vehicle Bay after a **3.0-second** respawn cooldown.
   - MVP vehicles have **unlimited respawns per type** (configurable via match rule `vehicle_stock_limit = -1` for MVP; optional finite-stock mode for Base Annihilation).
5. **Match End & Summary:**
   - Triggered immediately on win condition; displays captures, kills, structures destroyed, and match duration with Rematch / Map Select / Main Menu options.

### 1.2 Flag State Machine
Each team owns one flag (`team_id = 0` or `1`). Valid states and transitions:

```text
VAULT  --[enemy Jeep touches unlocked vault]-->  CARRIED
CARRIED --[carrier Jeep reaches home capture pad]-->  SCORED  -->  VAULT (after 2.0s reset)
CARRIED --[carrier Jeep destroyed]-->  DROPPED
DROPPED --[enemy Jeep touches dropped flag]-->  CARRIED
DROPPED --[owning team vehicle touches OR 15.0s drop timer expires]-->  RETURNED  -->  VAULT
```

- **Flag Building Rule (ADR-001):** Each team's flag is locked inside a destructible **`1200 HP` Flag Building** (`structure_type = "vault_door"` / `"flag_building"`). Destroying that building exposes the flag so **only the enemy Jeep** (`can_carry_flag = true`) can pick it up and return it.
- **Bridge Destruction Rule:** Enabled in **`1P vs CPU`** (strategic route denial), disabled (`is_invulnerable = true`) in **`2P Split-Screen`** so local PvP stays fast and fun.
- **Capture Requirement:** A team can score with the enemy flag even if their own flag is currently `DROPPED` or `CARRIED` (configurable `require_home_flag = false` in MVP to keep pace fast and arcade-like).

### 1.3 Win / Loss Conditions
| Condition | Rule | Priority |
| --- | --- | --- |
| **Flag Capture Victory (Primary)** | First team to reach **3 flag captures** wins immediately. | 1 (Highest) |
| **Base Annihilation (Optional)** | If `allow_base_annihilation = true` and a team destroys the enemy Command Core (`structure_type = "command_core"`, heavily armored) OR depletes all enemy vehicle stock (when finite stock is enabled), that team wins immediately. | 2 |
| **Match Timer Expiration** | At `match_time_limit_sec` (default `600s`), the team with more flag captures wins. | 3 |
| **Overtime Tiebreaker** | If captures are tied at `0:00`, match enters Sudden Death Overtime: next flag capture wins (or highest cumulative structures + vehicles destroyed if `overtime_limit_sec = 180` expires). | 4 |

---

## 2. Strict Role Asymmetry — MVP 4-Unit Roster (1000 HP Scale)

Every MVP vehicle has a **non-overlapping tactical job** using the unified **1000 HP reference scale**, percentage armor mitigation, and per-vehicle Fog of War `vision_radius`.

| Vehicle ID | Domain | Speed | HP / Armor % | Vision | Primary Weapon | Secondary / Special | Hard Asymmetry Rule |
| --- | --- | --- | --- | --- | --- | --- | --- |
| **`jeep`** | `ground` (+ water float) | **Fastest** (`24.0 m/s`; `0.30x` float in water) | **180 HP / 5%** (`fragile`) | **34.0m** | Light MG | Turbo Boost | **ONLY unit allowed to pick up, carry, and score the enemy flag** (`can_carry_flag = true`). Crosses deep water at `30%` speed (`water_speed_multiplier = 0.30`). |
| **`helicopter`** | `air` | Fast Air Strafer (`20.0 m/s`) | **220 HP / 10%** (`light`) | **30.0m** | Mine-Clear Autocannon | Anti-Ground Micro-Missiles | **ONLY unit allowed to detect, target, and shoot/clear landmines** (`can_clear_mines = true`). Flies over water & low walls; crashes on 0 fuel. |
| **`tank`** | `ground` | Moderate (`13.0 m/s`) | **750 HP / 35%** (`medium`) | **24.0m** | 360° Independent Turret Cannon | Elevated Anti-Air Shell | All-rounder combatant; independent turret rotation decoupled from hull steering; effective vs. ground & air. |
| **`asv`** | `ground` | **Slowest** (`9.0 m/s`) | **1000 HP / 50%** (`heavy`) | **18.0m** | Heavy Siege Mortar (`2.5x` vs. structures) | **Deploy Landmine** (max 6 active/team) | Heaviest armor & primary Flag Building / wall breacher; narrowest vision radius. |

### 2.1 Damage & Armor Multipliers (`effective = base * mult * (1.0 - armor_percent)`)
| Weapon Class | vs. `fragile` (Jeep, 5%) | vs. `light` (Heli, 10%) | vs. `medium` (Tank, 35%) | vs. `heavy` (ASV, 50%) | vs. Structures (Flag Bldg / Walls / Bridges) |
| --- | --- | --- | --- | --- | --- |
| Light MG / Autocannon | `1.0x` | `1.0x` | `0.35x` | `0.20x` | `0.15x` |
| Tank Cannon | `1.25x` | `1.25x` | `1.0x` | `0.75x` | `1.0x` |
| ASV Breacher / Mortar | `1.15x` | `0.50x` | `1.0x` | `0.85x` | **`2.5x`** |
| Micro-Missiles (Heli) | `1.15x` | `0.75x` | `0.85x` | `0.65x` | `1.0x` |
| Landmine | `1.50x` | `0.0x` (airborne) | `1.0x` | `0.75x` | `0.0x` |

### 2.2 Reserved Contract for Milestone 3 — Driver Bailout
- Ejected driver has **`1 HP`**, can capture neutral Radar/Firing Towers (`25.0s` hold) and enter friendly Home Base Bays, and **strictly cannot carry the flag** (`can_carry_flag = false`).

---

## 3. Reserved Interfaces & Balance Notes — Phase 2 Expansion Units

To ensure Phase 1 contracts (`VehicleBase`, JSON schema, collision layers, map tiles) require **zero breaking refactors** in Phase 5, the following 4 expansion units are reserved now:

| Vehicle ID | Domain | Planned Role | Reserved Contract Fields & Hooks | Hard Counter Balance |
| --- | --- | --- | --- | --- |
| **`submarine`** | `water` | Coastal flanker; navigates `deep_water` channels reserved on MVP maps (`map_01_coastal_bastion`). Fires torpedoes at bridges and coastal turrets. | `domain = "water"`, `submerged_state: bool` hook on `VehicleBase`, collision layer `WATER_UNIT`. | Cannot enter land tiles; vulnerable to Helicopter depth-charges/missiles when surfaced. `can_carry_flag = false`. |
| **`jet`** | `air` | High-speed non-hover interceptor & strafing airstrike unit. Minimum forward airspeed (cannot hover). | `domain = "air"`, `min_forward_speed: float` (0.0 for Heli, >0.0 for Jet) in vehicle JSON. | Wide turning radius makes tight base defense difficult; high fuel burn; vulnerable to AA turrets. `can_carry_flag = false`, `can_clear_mines = false`. |
| **`jetpack_trooper`** | `ground` (with vertical boost) | Agile infiltrator & C4 saboteur; hops over low walls to plant timed C4 on vaults/turrets. | `domain = "ground"`, `vertical_boost_capacity: float` optional field in vehicle JSON. | Very fragile (`25 HP`); explicitly **`can_carry_flag = false`** so Jeep remains the sole flag carrier. |
| **`mecha`** | `ground` | Heavy siege walker with dual cannons and high elevation sightline; steps over rubble/mines with heavy stomp. | `domain = "ground"`, `armor_class = "heavy"`, `can_clear_mines = false`. | Slowest sprint speed; high fuel drain; countered by coordinated Helicopter/Jet air strikes and ASV minefields. `can_carry_flag = false`. |

---

## 4. Controls Matrix (Gamepad + Keyboard & Mouse)

All bindings are registered in Godot's `InputMap` and persisted in `user://settings_input.cfg` so players can remap any action. In Local 2P Split-Screen:
- **Player 1 (`p1_*`):** Keyboard & Mouse OR Gamepad 0.
- **Player 2 (`p2_*`):** Gamepad 1 (or shared keyboard fallback preset for testing).

| Logical Action | Gamepad Default (Xbox / Standard) | Keyboard & Mouse Default | Behavior Notes |
| --- | --- | --- | --- |
| `move_forward` / `move_backward` | Left Stick Y / RT (Accel) & LT (Reverse) | `W` / `S` | Ground: throttle/reverse; Helicopter: forward/back thrust. |
| `move_left` / `move_right` | Left Stick X | `A` / `D` | Ground: steer hull; Helicopter: lateral strafe (with heading aim). |
| `turret_aim` | Right Stick X/Y | Mouse Cursor (3D ground-plane raycast) | Tank: rotates turret independently; Helicopter: faces nose toward aim vector; Jeep/ASV: optional slight gun traverse. |
| `fire_primary` | `RB` or `RT` (configurable) | Left Mouse Button (`LMB`) | Fires primary weapon; consumes `ammo_primary`. |
| `fire_secondary` | `LB` or `B` | Right Mouse Button (`RMB`) or `Space` | Jeep: Turbo; Tank: Coaxial/AA burst; ASV: Deploy Mine; Heli: Micro-Missiles. |
| `bay_interact` | `X` | `E` | Enter Home Base Resupply Bay (when inside bay trigger zone) or exit bay into battlefield. |
| `vehicle_swap_next` / `vehicle_swap_prev` | `D-Pad Right` / `D-Pad Left` | `Q` / `Tab` (or `1`–`4` direct select in bay) | Cycles available vehicles while inside Home Base Vehicle Bay. |
| `camera_zoom_in` / `camera_zoom_out` | `D-Pad Up` / `D-Pad Down` | Mouse Wheel Up / Down (or `+` / `-`) | Adjusts pulled-back tactical overhead camera height within clamped bounds (`[26m, 56m]`, default `38m`; FPV formally discarded per ADR-001). |
| `pause` | `Start` / `Menu` | `Esc` | Opens Pause / Settings overlay (pauses simulation in PvCPU and Local 2P). |
| `hud_toggle` | `Back` / `Select` | `H` | Toggles minimal HUD / minimap visibility (per charter). |

---

## 5. Fuel, Ammo Depletion & Home-Base Resupply Bay Rules

### 5.1 Fuel System
- Every vehicle spawns/deploys from a bay with `fuel = fuel_max` (100% immediate refill).
- Fuel drains strictly multiplied by `delta` while actively moving (`fuel_drain_move_per_sec`), tuned so a full tank lasts **150–240 seconds** of active movement (`jeep: 180s`, `tank: 200s`, `asv: 240s`, `helicopter: 150s`).
- **Zero Idle / Bay Drain:** Fuel **stops draining** while stationary/idle (`fuel_drain_idle_per_sec = 0.0`) or while parked inside a friendly `ResupplyBay`.
- **Low Fuel Warning:** At `<= 25%` fuel, HUD pulses the fuel gauge and triggers `AudioManager` key `ui_low_fuel_warning` + `AnnouncerService` callout.
- **Fuel Depletion (`fuel == 0`):**
  - **Ground Vehicles (`jeep`, `tank`, `asv`):** Engine stalls (`speed = 0`); player may self-destruct (`bay_interact` hold `1.5s`) to respawn at bay or wait to be destroyed.
  - **Air Vehicles (`helicopter`):** Loses rotor lift and crashes within `2.0s`, triggering `unit_destroyed` (high-risk penalty for overextending air units).

### 5.2 Ammo System
- Primary (`ammo_primary`) and secondary (`ammo_secondary`) counters decrement per shot/deployment.
- At `0` ammo, firing triggers `sfx_requested(&"weapon_dry_fire", pos, true)` with no projectile spawned.
- Mines deployed by ASV count toward a per-team active cap (`max_active_mines = 6`); deploying a 7th mine automatically despawns the team's oldest mine.

### 5.3 Home-Base Resupply & Vehicle Bay
- Each Home Base contains a **Resupply / Vehicle Bay Zone** (`Area3D`, `6m x 6m`) protected by friendly base turrets and an anti-spawn-camp perimeter.
- **Passive Resupply (Drive-Through):** Entering the friendly bay zone halts fuel drain and refills HP, fuel, and ammo at rapid rates (`+40% max/sec`, full refill in `2.5s`) accompanied by `bay_resupply_tick` SFX.
- **Vehicle Swap (Bay Entry):** Pressing `bay_interact` inside the friendly bay zone (or quick-bay key at home base) opens the interactive 4-slot Vehicle Bay stat-card modal (`[1]`–`[4]`, mouse click, or D-pad) to deploy a fresh 100%-fueled vehicle.
- **Flag Carrier Bay Rule:** If a friendly Jeep enters the Home Base Capture Pad while carrying the enemy flag, the flag scores **immediately** before any bay interaction is required.

---

## 6. Fog of War & Neutral Capture Objectives (ADR-001)

- **Per-Vehicle Vision Radii (`vision_radius`):** Enemy vehicles and mines outside friendly vision circles are hidden by Fog of War (`FogOfWarManager`):
  - `jeep`: `34.0m` (widest FOV, fragile scout & flag carrier)
  - `helicopter`: `30.0m`
  - `tank`: `24.0m`
  - `asv`: `18.0m` (narrowest FOV, heavy armor)
  - Friendly Base Turrets: `32.0m`
- **25-Second Neutral Capture Nodes (`CaptureNode`):**
  - Standing inside a neutral or enemy capture ring uncontested for **`25.0s`** captures it for your team. Presence of both teams pauses progress (`CONTESTED`).
  - **Central Sonar/Radar Station (`radar`):** Grants **`48.0m`** vision radius through Fog of War.
  - **Mid-Lane Firing Towers (`firing_tower`, ×2):** Each grants **`30.0m`** vision radius and auto-fires on enemy vehicles in range.

