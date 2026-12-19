# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.6.0] - 2026-12-19 — Family-Ready Visual, Environment & Procedural Audio Upgrade

### Added & Improved
- **Stylized Low-Poly Tactical Models & Visual Manifest (`data/visual_manifest.json`, `src/visuals/visual_manifest.gd`, `assets/models/`):**
  - Replaced plain graybox `VisualRoot` placeholders with multi-part PBR `.tscn` scenes (matte armor, metallic barrels, tinted glass, emissive headlights/beacons, faction stripes) while keeping automatic `.glb` override priority intact:
    - Vehicles: `assets/models/vehicles/{jeep,tank,asv,helicopter}.tscn` with spinning/steering wheels, Tank turret sync + barrel recoil kick, and spinning Helicopter main/tail rotors.
    - Structures: `assets/models/structures/{flag_building,turret_base,radar_node}.tscn` with faction tinting and `RadarDish` spinning faster (`0.7` → `2.6 rad/s`) when captured.
  - Added deterministic, non-blocking, shadowless (`cast_shadow = OFF`, capped `<= 36` props/map) `EnvironmentScatter` along perimeter/wall edges (biome-tinted pine/scrub trees, boulders, sandbag walls, and concrete jersey barriers).
- **Lighting, Atmosphere, Terrain Noise & Combat VFX (`src/maps/lighting_manager.gd`, `src/maps/terrain_detail.gdshader`, `src/vehicles/projectile.gd`, `src/vehicles/vehicle_base.gd`):**
  - Enabled **ACES Filmic** tonemapping + biome-matched distance fog (`coastal` haze, `desert` dust, `night` blue) in `LightingManager`.
  - Added world-space procedural value-noise shader (`src/maps/terrain_detail.gdshader`) on ground and high-ground tiles.
  - Upgraded combat VFX with multi-layer explosions (flash sphere + dark smoke puff + expanding ring), homing missile smoke trails, moving vehicle dust/wake puffs, and `< 50%` / `< 25%` HP damage smoke & sparks.
- **Procedural `.wav` SFX Generator (`tools/generate_sfx.py`, `assets/audio/sfx/*.wav`, `data/audio_manifest.json`):**
  - Built a stdlib-only Python synthesizer (`wave`, `math`, `random`, `struct`) and generated **19 crisp retro-military `.wav` files** (`mg_fire`, `tank_cannon`, `missile_launch`, `aa_lock_beep`, `explosion_small`, `explosion_large`, `hit_armor`, `capture_tick`, `capture_complete`, `flag_pickup`, `flag_score`, `bailout`, `vehicle_loss_laugh`, `ui_hover`, `ui_click`, `ui_deploy`, `ui_back`, `heli_rotor_loop`, `engine_hum_loop`) wired across 48 cues in `data/audio_manifest.json` (with graceful `.ogg` music fallback preserved).
- **Headless Tests (`tests/integration/test_m6_family_polish.gd`):**
  - Verified all 19 generated RIFF `.wav` files + `AudioManager` manifest loading, all 8 `VisualManifest` stylized `.tscn` scenes, ACES tonemapping + biome fog, `terrain_detail.gdshader`, and non-blocking shadowless `EnvironmentScatter` on `map_02_canyon_run`.

## [0.5.0] - 2026-12-19 — Option B: Unified Master Theme, Swappable 9-Slice HUD Skins, Dual-Mode 2D/3D Portrait & Art/Audio Pipeline

### Added & Improved
- **Unified Master Tactical Theme (`ui/themes/master_tactical_theme.tres`):**
  - Created a single shared MGS1-inspired obsidian/amber/phosphor-green master `Theme` and applied it across all 9 UI scripts (Main Menu, Map Setup, Barracks, Settings, Pause, Post-Match, Scoreboard, Vehicle Bay Dossier, and Match HUD).
- **Dota 2-Style Swappable HUD Skin Architecture (`data/hud_skins.json`, `src/ui/hud_skin_manager.gd`, `src/autoload/profile_manager.gd`, `src/ui/settings_menu.gd`):**
  - Built a data-driven HUD skin manifest with 3 crisp procedural **9-slice `StyleBoxTexture`** starter skins (10px margins, `TILE_FIT`, zero blurry stretching at 1080p/1440p):
    - `tactical_mgs1` (**Tactical MGS1 Default** — unlocked by default)
    - `olive_field` (**Olive Field** — unlocked at **Sergeant** rank)
    - `desert_steel` (**Desert Steel** — unlocked by winning all desert-biome maps, dynamically discovered from map metadata)
  - Extended `ProfileManager` (`user://profile.json`) backward-compatibly with `unlocked_hud_skins`, `active_hud_skin`, `won_maps`, `dev_unlock_all_hud_skins` preview toggle, and post-`v1.0` cosmetic `.pck` loader (`HudSkinManager.load_cosmetic_skin_pck()`).
  - Added live **HUD SKIN** selector with preview swatch and unlock condition badges in `Settings -> VIDEO`.
- **Dual-Mode Vehicle Status Portrait Dashboard (`src/ui/vehicle_portrait_widget.gd`, `src/ui/hud.gd`, `src/ui/settings_manager.gd`):**
  - Added a Dota 2-style vehicle status portrait cluster to `MatchHUD` showing active vehicle silhouette/model, dynamic HP damage shift (green → amber → red + cracked/scorched overlay layers), armor rating, weapons, ammo, and `km/h` speedometer.
  - Implemented both **`3D LIVE`** (throttled compact `160x112` `SubViewport` turntable) and **`2D PAPERDOLL`** modes, plus **`AUTO`** mode (default) that monitors rolling FPS after a `3.0s` warmup (ignoring pauses) and automatically falls back to `2D PAPERDOLL` if `< 55 FPS` is sustained for `3.0s`, showing `"HUD portrait switched to 2D for performance"`.
- **Art & Audio Pipeline Polish (`data/audio_manifest.json`, `docs/ASSET_PIPELINE.md`):**
  - Added `turret_lock` and `driver_bailout` cues to `data/audio_manifest.json` and documented the clean-room `.glb` `VisualRoot`, `AudioManager` bus routing, and 9-slice HUD skin `.pck` pipeline in `docs/ASSET_PIPELINE.md`.
- **Headless Tests (`tests/integration/test_m5_art_audio_ui_skins.gd`):**
  - Verified unified master theme, 9-slice `StyleBoxTexture` generation, backward-compatible `ProfileManager` skin migration + Sergeant/desert-biome unlocks, `2D`/`3D`/`AUTO` portrait fallback logic, and `audio_manifest.json` completeness.

## [0.4.2] - 2026-12-19 — MGS1-Inspired Left-Vertical Main Menu, Sliding Sub-Menus & Extended Match Timers

### Added & Improved
- **MGS1-Inspired Left-Vertical Main Menu (`src/ui/main_menu.gd`, `src/main.gd`):**
  - Replaced the flat main menu with a clean-room tactical-espionage left-vertical menu featuring a procedural obsidian/amber/crimson radar + CRT scanlines + hairline framing brackets + scrolling telemetry backdrop (`MGSBackdropCanvas`).
  - Added a crisp left vertical accent bar, 8 stacked uppercase menu entries (`1P VS CPU`, `2P SPLIT-SCREEN`, `MAPS / MATCH SETUP`, `BARRACKS / PROFILE`, `SOLO TRIALS`, `SETTINGS`, `HOW TO PLAY`, `QUIT`), a smooth `Tween`-gliding horizontal highlight strip with UI audio hooks, top-right Profile Rank/XP badge, and bottom-right contextual description + `v0.4.2` stamp.
  - Full mouse hover/click, keyboard (`W`/`S`/Arrows/`Enter`), and gamepad (`D-pad`/`A`) support.
- **Sliding Sub-Menu Transitions (`src/ui/map_setup_menu.gd`, `src/ui/barracks_menu.gd`, `src/ui/settings_menu.gd`):**
  - Added smooth `0.22s` `TRANS_CUBIC` / `EASE_OUT` slide-in transitions on all sub-menus while guaranteeing immediate `visible = false` and `MOUSE_FILTER_IGNORE` cleanup on close/`Esc`.
- **Extended Match Timer Options & `UNLIMITED` Mode (`src/ui/map_setup_menu.gd`, `src/objectives/match_controller.gd`, `src/ui/hud.gd`, `src/main.gd`):**
  - Expanded Match Setup timer options to `5 MIN`, `10 MIN`, `15 MIN`, `20 MIN`, `30 MIN` (`1800s`), and **`UNLIMITED`** (`0.0` sentinel).
  - Updated `MatchController` so `UNLIMITED` matches never trigger timeout or overtime, and updated both 1P `MatchHUD` and 2P shared top bar to render `∞ UNLIMITED`.
- **Headless Tests (`tests/integration/test_m42_mgs_menu_and_timer.gd`):**
  - Verified all 8 left-vertical menu entries, focus highlight & description updates, `30 MIN` and `UNLIMITED` timer options, zero timeout in `UNLIMITED` mode, and clean submenu `MOUSE_FILTER_IGNORE` cleanup.

## [0.4.1] - 2026-12-19 — Bay Fire Lockout, Pause Menu Z-Order & Two-Column Tactical Dossier Vehicle Bay

### Fixed & Improved
- **Bay Firing Suppression & `0.25s` Deploy Fire Lockout (`src/vehicles/vehicle_base.gd`, `src/main.gd`):**
  - Locked human vehicles inside `is_in_bay = true` while `VehicleBayUI` is open so clicking bay controls never fires weapons or moves the vehicle.
  - Added `arm_deploy_fire_lockout(0.25)` + button-release guard (`_require_fire_release`) on every newly deployed vehicle so clicking `DEPLOY VEHICLE` or pressing `Enter`/`LMB` never leaks a shot on frame 1.
  - Added `_purge_projectiles_and_vfx()` on match start, reset, and bay deployment so zero stray projectiles ever appear at spawn.
- **Pause Menu (`Esc`) Always Above Vehicle Bay (`src/main.gd`):**
  - Enforced explicit `z_index` hierarchy (`VehicleBayUI: 20`, `ScoreboardOverlay: 40`, `PauseOverlay: 100`, `PostMatchUI: 110`, `MapSetup/Barracks: 140`, `SettingsMenu: 150`) plus `_pause_overlay.move_to_front()` on pause so `Esc` always opens `SYSTEM PAUSED` cleanly above the Vehicle Bay with zero click bleed-through.
- **Two-Column Tactical Dossier Vehicle Bay (`src/ui/vehicle_bay_ui.gd`):**
  - Overhauled `VehicleBayUI` into a military-industrial dark gunmetal two-column dashboard with amber hazard-stripe framing, procedural camo/team-tinted vehicle silhouette preview (`VehiclePreviewCanvas`), color-coded stat bars (`HP`, `ARMOR`, `SPD km/h`, `VISION`, `FUEL`), 2×2 unit card grid, tactical traits & `+/-` stat delta comparison panel, inline Camo/Sidegrade selectors, and prominent `DEPLOY VEHICLE [E / ENTER]` footer bar.
- **Headless Tests (`tests/integration/test_m41_bay_input_pause_ui.gd`):**
  - Added integration tests verifying bay fire suppression, `0.25s` + release deploy lockout, zero projectiles on match start, strict Pause/Settings `z_index` layering, and two-column Dossier UI structure.

## [0.4.0] - 2026-12-19 — Milestone 4: Non-Gacha / Non-FOMO Progression Suite

### Added
- **Local Profile & Persistence (`src/autoload/profile_manager.gd`, `data/progression.json`):**
  - Added `ProfileManager` autoload persisting to `user://profile.json` (`schema_version: 1`) with safe migration/fallbacks, tracking account XP, permanent military rank, per-vehicle mastery (Levels 1–10), unlocked camos/flairs/emblems, Solo Trial medals/times, achievements, local map leaderboards, and lifetime career stats.
  - Enforced strict **zero gacha / zero loot boxes / zero expiring seasons / zero FOMO timers** policy in `data/progression.json`.
- **Military Rank Ladder & Post-Match XP (`src/ui/post_match_ui.gd`):**
  - Added transparent post-match XP calculation (Flag Captures, Flag Building Breaches, 15s Objective Holds, Enemy Units Destroyed, Victory Bonus, Solo Trial Bonus) advancing through 10 permanent ranks (`Private` → `Commander-General`) with Main Menu profile rank badge and Post-Match XP/unlocks breakdown.
- **Vehicle Mastery Camos & Balanced Sidegrades (`src/vehicles/vehicle_base.gd`, `src/ui/vehicle_bay_ui.gd`, `src/ui/map_setup_menu.gd`):**
  - Added Levels 1–10 per-vehicle mastery unlocking 5 `VisualRoot`-only camos and balanced tactical sidegrades (every buff paired with a trade-off, zero P2W) plus a `LOADOUTS: STANDARD / CUSTOM` Match Setup toggle keeping 2P split-screen symmetric by default.
- **Radio Flair, Skull Emblems & Platform-Ready Achievements (`src/progression/achievement_service.gd`, `src/audio/announcer_service.gd`, `src/ui/unit_lost_overlay.gd`, `src/ui/barracks_menu.gd`):**
  - Added unlockable Radio Flair callout prefixes/sign-offs, stylized Skull Emblem palettes/frames, 7 platform-ready achievements (`ach_first_flag` .. `ach_commander_general`) with an optional external adapter hook, and the 5-tab **Barracks / Profile** menu.
- **Solo Challenge Trials & Live `Tab` Scoreboard (`data/trials.json`, `src/ui/scoreboard_overlay.gd`):**
  - Added 4 bite-sized Solo Challenge Trials (`Speed Extract`, `Zero Deaths Victory`, `Demolition Run — No ASV`, `Night Recon Raid`) with Bronze/Silver/Gold medals, live in-match **`Tab`** scoreboard, and per-map local leaderboards.
- **Headless Tests (`tests/integration/test_m4_progression_suite.gd`):**
  - Verified zero-gacha policy, profile save/reload/migration, rank & mastery promotions, balanced sidegrades vs `STANDARD` mode, and idempotent achievement persistence.

## [0.3.1] - 2026-12-19 — Capture Pacing (15s), Jeep Shoreline Exit, Night Headlights/FoW, Subtle Weather & F3 Perf HUD

### Fixed & Improved
- **Neutral Capture Time (`25s` → `15s`) (`src/objectives/capture_node.gd`, `data/maps/*.json`, `src/ui/settings_menu.gd`):**
  - Lowered `CaptureNode.DEFAULT_CAPTURE_DURATION_SEC` and all 8 map JSONs (`capture_duration_sec`) from `25.0s` to `15.0s` for snappier mid-map pacing.
- **Jeep Shoreline Climb-Out (`src/vehicles/jeep_controller.gd`):**
  - Raised Jeep buoyant float height in `deep_water` to `y = -0.15m` and added automatic shoreline climb-out assist (`_attempt_shoreline_climb_from_water` / `apply_shoreline_lift`) probing `LAYER_TERRAIN_GROUND` (never solid `WS` walls) so floating Jeeps return seamlessly onto land/shallow-water decks on all maps.
- **Night Mode Auto-Headlights & Tighter FoW (`src/vehicles/vehicle_base.gd`, `src/main.gd`):**
  - Tightened unlit `night` Fog of War vision radius by `38%` (`0.62x` base) while headlights restore significant forward vision (`+7m` to `+15m`).
  - Auto-enabled forward `SpotLight3D` headlights on spawn for `night` maps (still toggleable via `L`), scaled `spot_range`/`spot_angle` proportionally to each vehicle's `vision_radius` (Jeep longest beam, Helicopter down-forward searchlight, Tank medium, ASV shorter), and kept headlight shadows OFF on `Low`/`Medium` (ON only on `High`).
- **Subtle Rain & Wind Visual Overhaul (`src/ui/rain_droplet_overlay.gd`, `src/maps/weather_manager.gd`, `src/main.gd`):**
  - Replaced intrusive full-viewport white 3D rain streaks (`budget = 0`) with a lightweight screen-margin `RainDropletOverlay` (outer 16% edges only, keeping the center tactical view crisp and unobstructed).
  - Cut 3D `WINDY` streaks by `>= 75%` (`Low: 0`, `Medium: 20`, `High: 40`, softer alpha) while driving environmental wind cues via accelerated directional scrolling on `water_surface.gdshader` (`wave_speed_a`, `wave_speed_b`, `foam_strength`) and preserving Helicopter wind-drift physics.
- **`map_02_canyon_run` Performance & Built-In `F3` FPS Overlay (`src/infantry/infantry_unit.gd`, `src/maps/base_turret.gd`, `src/objectives/capture_node.gd`, `src/vehicles/projectile.gd`, `src/ui/hud.gd`):**
  - Replaced recursive `get_children()` tree scans with cached Godot group lookups (`"vehicles"`, `"drivers"`, `"infantry"`, `"projectiles"`) + staggered `0.20s` AI target scan timers, and disabled shadow casting on `InfantryUnit` placeholder meshes.
  - Added a toggleable **`F3`** performance debug overlay in `MatchHUD` displaying live `FPS`, frame time (`ms`), active `VEH` / `INF` / `PROJ` counts, `map_id`, `time_of_day`, and `weather`.
- **Headless Tests (`tests/integration/test_m31_weather_night_jeep_perf.gd`):**
  - Added 15 new integration assertions covering 15s capture, Jeep shoreline climb, Night headlights/FoW scaling, droplet Rain / reduced Wind, shadowless cached-group infantry, and `F3` perf overlay.

## [0.2.7] - 2026-12-18 — 3-Map Pack (36x22 & 40x26), Two-Tier Elevation, Friendly-Fire Fix, Speedometer & Aggressive AI

### Fixed & Added
- **Friendly-Fire Towers & Persistent Bullets (`src/vehicles/projectile.gd`, `src/vehicles/auto_free_vfx.gd`, `src/maps/base_turret.gd`, `src/objectives/capture_node.gd`):**
  - Added explicit same-team vehicle AND structure friendly-fire guards (`_is_friendly_target()`) in both `Projectile.is_valid_target()` and `_handle_hit()` so allied towers can never damage their own Flag Building, Command Core, or turrets.
  - Added unobstructed line-of-sight raycasts (`_has_clear_line_of_sight()`) to `BaseTurret` and `CaptureNode` (ignoring `RP` ramps) so turrets never shoot into their own walls.
  - Moved `_elapsed += delta` unconditionally to the top of `Projectile._physics_process()` (hard cap `3.0s`) and replaced `SceneTreeTimer` lambdas with self-contained `AutoFreeVFX` nodes so bullets and flashes never stick on screen.
- **Two-Tier Elevation (`HG` / `RP`) & Cross-Tier Shooting (`src/maps/map_builder.gd`, `src/vehicles/vehicle_base.gd`, `src/vehicles/projectile.gd`):**
  - Added `high_ground` (`H`, `y = +4.0m` plateau with below-deck cliff LOS face) and wide smooth `ramp` (`R`, 20m wide, `21.8°` slope in group `elevation_ramps`) tiles; set `floor_max_angle = 42°` so Tanks and ASVs climb cleanly.
  - Standing on `HG` grants `+20%` Fog of War `vision_radius`; cross-elevation shots auto-solve 3D vertical pitch toward target center-mass (`+0.8m` Y) and ignore `RP` ramp colliders.
- **6 New Symmetric Maps (`data/maps/`):**
  - Added `36×22` (compact) and `40×26` (medium) variants of **Canyon Crossing** (`desert`/`day`/`windy`), **Fortress Divide** (`desert`/`dusk`/`clear`), and **Coastal Pass** (`coastal`/`day`/`rain`) with rotational symmetry (`<= 1.0 tile` objective delta) and automatic Map Selector registration.
- **History-Only Bridge Destruction & Mode Selector (`src/ui/map_setup_menu.gd`, `src/main.gd`):**
  - Added Match Mode selector (`SKIRMISH / CTF`, `2P SPLIT-SCREEN`, `HISTORY (COMING SOON)` disabled) and enforced `map_builder.set_bridges_destructible(_selected_mode == MODE_HISTORY)`.
- **Live `km/h` Dashboard Speedometer (`src/ui/hud.gd`, `src/main.gd`):**
  - Added live `SPD: XX km/h` (`round(horiz_speed_mps * 3.6)`) readout and compact bar gauge to both 1P and 2P Split-Screen dashboards.
- **Aggressive `BotBrain` & Cliff-Edge Ramp Routing (`src/ai/bot_brain.gd`, `src/main.gd`):**
  - Lowered retreat thresholds to `< 20%` HP/fuel, added fair FoW last-known-contact sweep, rotated across all 4 vehicles (`tank`, `asv`, `helicopter`, `jeep`), and added `resolve_navigation_waypoint()` routing via nearest `RP` ramp when crossing elevation tiers.
- **Headless Integration Tests (`tests/integration/test_m27_maps_elevation_ai.gd`):** Added 7 deterministic integration tests wired into `tests/run_tests.gd`.

## [0.3.0] - 2026-12-18 — Milestone 3: Living Battlefield

### Added
- **Enemy Infantry Subsystem (`src/infantry/infantry_unit.gd`, `data/infantry.json`):**
  - Data-driven `InfantryUnit` supporting 5 clean-room archetypes (`rifleman`, `heavy`, `at_trooper`, `aa_trooper`, `defensive`) with decoupled `VisualRoot` placeholders, Fog of War compliance, flat-plane (`y = 1.2m`) projectiles for ground combat, and short-range homing AA for `aa_trooper`.
- **1-HP Driver / Pilot Bailout (`src/infantry/driver_unit.gd`, `src/vehicles/vehicle_base.gd`, `src/vehicles/vehicle_input.gd`, `src/main.gd`):**
  - Locked ADR-001 bailout contract: press `X` / Gamepad Y (`p1_bailout` / `p2_bailout`) to eject a `1 HP` `DriverUnit` (`can_capture_nodes = true`, `can_enter_bay = true`, `can_carry_flag = false`) armed with a vehicle-specific sidearm.
  - Explicitly rejected by `FlagController` (Jeep-only flag rule preserved); any hit or deep water kills the 1-HP driver immediately and triggers the Skull & Laugh loss overlay.
- **Destructible Rubble / Debris (`src/maps/destructible_structure.gd`):**
  - Destroyed walls, Flag Buildings, and turrets spawn low-profile, non-blocking `RubbleMound` `Area3D` soft cover (`0.75x` ground speed trim, zero solid collision so corridors and flag routes can never soft-lock).
- **Night Mode, Toggleable Headlights & Lightweight Weather (`src/maps/weather_manager.gd`, `src/vehicles/vehicle_base.gd`, `src/ui/map_setup_menu.gd`, `data/audio_manifest.json`):**
  - Added forward `SpotLight3D` headlights to every vehicle toggled with `L` / `K` / Left-Stick (`toggle_headlights`), extending forward Night vision when ON and keeping units stealthier when OFF.
  - Added `CLEAR`, `RAIN`, and `WINDY` weather presets selectable in Match Setup with strict quality-tier fairness invariance (`-12%` vision in `RAIN` and gentle Helicopter wind drift in `WINDY` identical across `Low`/`Medium`/`High`, while camera-local `GPUParticles3D` scale `0 / 200 / 450` drops).
- **Handcrafted Desert Map (`data/maps/map_02_canyon_run.json`, `src/maps/map_builder.gd`, `src/autoload/data_types.gd`):**
  - Added `Canyon Run` (`map_02_canyon_run`) desert canyon map with sandstone flanking lanes, ASV shortcut walls, `shallow_water` fords, `deep_water` oasis pockets, Tier-1 Radar + 2 Firing Towers, 6 Tier-2 base defense turrets, 8 perimeter infantry units, and warm desert distance fog.
- **Headless Integration Tests (`tests/integration/test_m3_living_battlefield.gd`):** Added 5 deterministic integration tests wired into `tests/run_tests.gd`.

## [0.2.6.5] - 2026-12-18 — Tier-2 AP/Homing AA, Two Water Types, Flat Combat Plane & 1:1 Timer

### Fixed & Improved
- **Tier-2 Base Turrets: Armor-Piercing DPS & Homing AA (`data/turrets.json`, `src/maps/base_turret.gd`, `src/vehicles/projectile.gd`, `src/vehicles/vehicle_base.gd`):**
  - Added dedicated `turret_ap` (`1.0x` vs `ARMOR_HEAVY`) and `turret_aa_missile` (`1.15x` vs `ARMOR_LIGHT`) weapon classes so Tier-2 `anti_ground` and `dual` towers destroy an unescorted `1000 HP` ASV in ~4.3–4.5 seconds (`~221–231` effective DPS).
  - Added optional homing steering (`homing_target`, `homing_turn_rate_deg = 185 deg/s`) to `Projectile` so Tier-2 `anti_air` and `dual` towers launch high-speed (`90 m/s`) homing AA missiles against airborne Helicopters.
- **No Water Barriers + Two Water Types (`src/maps/map_builder.gd`, `data/maps/map_01_coastal_bastion.json`, `src/vehicles/vehicle_base.gd`, `src/vehicles/jeep_controller.gd`):**
  - Removed horizontal `LAYER_WATER_SURFACE` collision mask from all ground vehicles and flattened `deep_water` surface detectors (zero vertical barrier walls).
  - Added `shallow_water` (`"s"`) drivable ford tiles (lighter blue-teal surface + solid `LAYER_TERRAIN_GROUND` floor) across the central crossing so all ground units cross safely; unsupported `deep_water` (`"~"`) now kills non-Jeep ground units instantly (triggering Skull & Laugh) while Jeep floats at `0.30x` speed with a `-2.0m` abyss catch-plane clamp.
- **Flat Combat Plane & Reliable Bridge-to-Tower Hits (`src/vehicles/vehicle_base.gd`, `src/vehicles/projectile.gd`, `src/objectives/capture_node.gd`):**
  - Flattened ground-vehicle projectiles to `y = 1.2m` with `velocity.y = 0.0`, ignored `LAYER_TERRAIN_GROUND` / `LAYER_WATER_SURFACE` on flat-plane shots (eliminating bridge-curb misfires), and extended Tier-1 `CaptureNode` `TowerHitbox` colliders to `y = 0.0..8.0m`.
- **Projectile Lifecycle & Double-Shot Fixes (`src/vehicles/projectile.gd`, `src/vehicles/vehicle_base.gd`):**
  - Enforced unconditional `max_lifetime` cleanup even for unconfigured rounds, set `process_always = true` on `MuzzleFlashVFX`/`ImpactBurstVFX` timers, overlapped `TracerRibbon` with `ProjectileCore` seamlessly, and prevented simultaneous primary+secondary fire on the same physics tick.
- **1:1 Match Timer & Quick AI Start (`src/objectives/match_controller.gd`, `data/maps/map_01_coastal_bastion.json`, `src/ai/bot_brain.gd`):**
  - Removed duplicate `_process(delta)` tick from `MatchController` so the match countdown runs strictly 1:1 via `main.gd._physics_process(delta)`.
  - Cleared the blocking interior base wall tile directly in front of both teams' spawn bay exits (`[4,20]` and `[43,11]`) and tightened `BotBrain` stuck recovery to `0.85s` for immediate rollout.
- **Headless Integration Tests (`tests/integration/test_m265_combat_flatplane_water.gd`):** Added 6 deterministic integration tests wired into `tests/run_tests.gd`.

## [0.2.6.4] - 2026-12-18 — Bridge Physics, Damage Rebalance, Tower Tiers & BotBrain FoW Fairness

### Fixed & Improved
- **Bridge Blockers & Deep-Water Limbo (`src/maps/map_builder.gd`, `src/vehicles/jeep_controller.gd`):**
  - Disabled `LAYER_WATER_SURFACE` and `WaterBlockerShape` underneath intact `bridge_destructible` tiles (re-enabling only when a bridge is destroyed in 1P CPU mode), allowing Tank and ASV to cross bridges smoothly with zero invisible wall collisions.
  - Updated `JeepController` to check `GroundSupportProbe` (`LAYER_TERRAIN_GROUND`) before setting `is_in_water = true` (preventing bridges from activating water mode or `WaterPontoonVisual`) and added a hard abyss catch-plane clamp (`y < -2.5 -> y = -0.4, velocity.y = 0.0`).
- **1000 HP Weapon Damage Rebalance (`src/vehicles/vehicle_base.gd`, `src/vehicles/*_controller.gd`):**
  - Raised `tank_cannon` vs `ARMOR_HEAVY` to `1.0` and `light_mg`/`autocannon` vs `ARMOR_HEAVY` floor to `0.40`; rebalanced base weapon damages (Tank `205.0`, ASV mortar `165.0`, Jeep MG `28.0`, Helicopter autocannon `34.0` / micro-missiles `85.0` × 2) so Tank breaks a `1000 HP` ASV in ~10 shots and Flag Buildings visibly drain on every hit.
- **Tier 1 & Tier 2 Defensive Towers (`src/objectives/capture_node.gd`, `src/maps/base_turret.gd`, `data/turrets.json`, `data/maps/map_01_coastal_bastion.json`, `src/vehicles/projectile.gd`):**
  - Upgraded Tier 1 Neutral Firing Towers (`CaptureNode`) to destructible `800 HP` with a world-space HP bar, `TowerHitbox`, `60m` engagement range, targeting both ground and air units with real visible `Projectile` rounds (`32` dmg/shot).
  - Upgraded Tier 2 Base Defense Turrets (`BaseTurret`) to `1000 HP`, `68–74m` range, high DPS (`48–58` dmg/shot), and dedicated Anti-Air coverage at both home bases.
- **Tank Turret Responsiveness & Jeep Mouse Aim (`src/vehicles/tank_controller.gd`, `data/vehicles/tank.json`, `src/vehicles/jeep_controller.gd`):**
  - Raised Tank turret turn rate cap to `110.0 deg/s` (smoothly clamped via `angle_difference` + `move_toward` with zero wobble) and wired Jeep primary fire to respect mouse `aim_dir` when `use_mouse_aim` is enabled.
- **`BotBrain` Fog of War Fairness & Vehicle Variety (`src/main.gd`, `src/ai/bot_brain.gd`):**
  - Ticked `FogOfWarManager` before `BotBrain` and gated `has_enemy` on `fog_of_war.is_point_visible_to_team(TEAM_RED, ...)` so the CPU never cheat-tracks hidden players.
  - Added assault vehicle rotation (`Tank`, `ASV`, `Helicopter`, plus `Jeep` for exposed flags) in `BotBrain.choose_recommended_vehicle()`.
- **Headless Integration Tests (`tests/integration/test_m264_physics_combat_ai.gd`):** Added 5 deterministic headless integration tests covering all fixes and wired into `tests/run_tests.gd`.

## [0.2.6.3] - 2026-12-18 — Combat, Resupply, Flag Building, Turrets & BotBrain Stabilization

### Fixed
- **Projectile Self-Explosion & Hit Registration (`src/vehicles/projectile.gd`, `src/vehicles/vehicle_base.gd`, `src/maps/destructible_structure.gd`):**
  - Offset projectile spawn cleanly ahead of the muzzle outside the shooter's hull, passed `owner_node` before enabling `monitoring`, and added `Projectile.is_valid_target()` to ignore the shooter, its descendant colliders (`MineScannerArea`, `InteractionArea`), non-mine trigger `Area3D`s (`ResupplyBay`, `CaptureNode`, `FlagController`), and friendly units/structures.
  - Updated `DestructibleStructure.take_damage()` to accept 3-argument projectile damage calls cleanly.
- **Base Resupply / Refuel Pad (`src/maps/resupply_bay.gd`):**
  - Raised `ResupplyBay` trigger volume to `10m × 12m × 10m` (spanning `y = 0..12m`) so hovering Helicopters (`y = 6.0m`) and grounded vehicles both overlap and actively refill HP, fuel, primary ammo, and secondary ammo while strictly team-gated.
- **Flag Building World-Space HP Bar & Hit Feedback (`src/maps/map_builder.gd`, `src/maps/destructible_structure.gd`):**
  - Fixed the `damaged` signal callback signature on Flag Buildings, added a camera-facing billboarded `Label3D` (`FLAG BUILDING 1200/1200`) + world-space HP bar, and added emissive hit flash + `hit_feedback_triggered` signal.
- **Base Defensive MG & AA Turrets (`data/turrets.json`, `src/maps/base_turret.gd`, `src/maps/map_builder.gd`):**
  - Added data-driven MG (`anti_ground`), AA (`anti_air`), and `dual` turret definitions in `data/turrets.json`, rotating turret head/barrel visuals under `VisualRoot`, and real `Projectile` firing with zero self-hit through the weapon-vs-target damage matrix.
- **Active `BotBrain` Combat & Resupply Hysteresis (`src/ai/bot_brain.gd`, `src/main.gd`):**
  - Added hysteresis-based `RESUPPLY` (retreat when low, resume once topped up), stuck-state deadlock recovery (`update_navigation_tick`), and tightened target engagement.
- **Headless Integration Tests (`tests/test_m2_6_3_combat_resupply.gd`):** Added 5 deterministic headless integration tests covering all 5 fixes and wired into `tests/run_tests.gd`.

## [0.2.6.2] - 2026-12-18 — Playtest Stabilization Pass

### Fixed & Improved
- **Boot Input Registration & Boot Shadow Atlas (`src/main.gd`, `src/maps/lighting_manager.gd`):** Registered default KB/M & Gamepad bindings strictly before loading saved settings, and explicitly applied `RenderingServer.directional_shadow_atlas_set_size()` (`1024`/`2048`/`4096`) + `DirectionalLight3D` shadow mode on boot and `Settings → VIDEO` changes (default `Medium`).
- **Weighted Tank Turret Speed (`src/vehicles/tank_controller.gd`, `data/vehicles/tank.json`):** Lowered Tank turret rotation cap to `50.0 deg/s` (`angle_difference` + `move_toward`) for weighted mechanical tracking.
- **Visible Projectiles, Muzzle Flashes & Impact Bursts (`src/vehicles/projectile.gd`, `src/vehicles/vehicle_base.gd`):** Added weapon-scaled glowing emissive tracer cores + trail ribbons, brief muzzle flashes at weapon hardpoints, and expanding emissive impact/water splash bursts.
- **Strict Fire Cooldowns & Finite Ammo (`data/vehicles/*.json`, `src/vehicles/vehicle_base.gd`, `src/ui/hud.gd`):** Enforced JSON weapon cooldowns, guaranteed full `ammo_primary` and `ammo_secondary` initialization on every bay deploy (fixing Helicopter spawning with `SEC: 0`), and updated HUD to display `PRI: current/max` and `SEC: current/max`.
- **Map Boundaries & Deep-Water Sinking (`src/maps/map_builder.gd`, `src/vehicles/vehicle_base.gd`):** Added 4 invisible outer `StaticBody3D` boundary walls around the `48×32` playable grid and rapid deep-water sinking damage for non-Jeep ground units (triggering `UnitLostOverlay` Skull & Laugh cleanly) while preserving automatic Jeep `0.30x` water float + pontoons.
- **Flag Building Compounds, Animated Flag & Directional Indicator (`src/maps/map_builder.gd`, `src/objectives/flag_controller.gd`, `src/ui/minimap.gd`, `src/ui/hud.gd`):** Upgraded `1200 HP` Flag Buildings with fortified parapet geometry, pulsing roof beacon, and floating world-space HP bar; added animated glowing Flag banner + beacon light when exposed; enhanced minimap flag halos and added a top-edge directional objective indicator.
- **Smarter `BotBrain` Progression (`src/ai/bot_brain.gd`, `src/main.gd`):** Added `RESUPPLY` priority state and fixed post-beacon capture stalling so Team 2 advances directly toward the enemy Flag Building after capturing its first neutral beacon.
- **Seamless World-Space Water & Bridge Clarity (`src/maps/water_surface.gdshader`, `src/maps/map_builder.gd`):** Switched water shader to pure world-space UVs (eliminating per-tile checkerboard seams) and added raised curbs and yellow road stripes to bridge decks.
- **Regression Tests (`tests/integration/test_m262_playtest_fixes.gd`):** Added headless tests verifying empty-config default bindings, Helicopter secondary ammo on deploy, `BotBrain` post-beacon progression, Tank `<= 55 deg/s` turret cap, outer map boundaries, and `PRI/SEC current/max` HUD formatting.

## [0.2.6.1] - 2026-12-18 — Input Lockout, Mouse Aim & Idle CPU Bot Hotfix

### Fixed
- **Input Lockout, `Esc` Pause & Vehicle Switching (`src/ui/settings_menu.gd`, `src/ui/map_setup_menu.gd`, `src/ui/vehicle_bay_ui.gd`, `src/vehicles/vehicle_input.gd`, `src/main.gd`):**
  - Mounted `VehicleBayUI` directly on `HUDLayer` (anchored left/right in 2P Split-Screen) so mouse clicks, `[1]`–`[4]`, `B`, and `Deploy` are never blocked by `SubViewport` layering.
  - Set `mouse_filter = Control.MOUSE_FILTER_IGNORE` on all hidden overlays (`SettingsMenu`, `MapSetupMenu`, `VehicleBayUI`, Pause, Post-Match, Launch) and gated `SettingsMenu._input()` / `VehicleBayUI._input()` with immediate `if not visible: return`.
  - Handled `KEY_ESCAPE` in `MainMatchScene._input()` before gameplay handlers so `Esc` reliably closes active submenus or toggles Pause on/off.
  - Hardened `VehicleInput.load_bindings()` so empty or corrupted saved config entries never wipe default movement, fire, bay, or pause actions.
- **Wobbly Tank Turret & Helicopter Mouse Aim (`src/vehicles/vehicle_input.gd`, `src/vehicles/tank_controller.gd`, `src/vehicles/helicopter_controller.gd`):**
  - Replaced manual ray math with `Plane(Vector3.UP, plane_y).intersects_ray()` and added a `1.5 m` deadzone around vehicle center so the aim vector never snags on colliders or flips wildly over the unit.
  - Capped Tank `TurretPivot` angular speed to `65–85 deg/s` (`75 deg/s` default) using `angle_difference` + `move_toward` with synced `TurretVisualPivot`.
  - Capped Helicopter yaw rate to `110–140 deg/s` (`125 deg/s` default) with gentle banking roll/pitch tied to lateral velocity.
- **Idle CPU Enemy (`src/ai/bot_brain.gd`, `src/main.gd`):**
  - Fed live Team 1 enemy vehicle position and closest uncaptured neutral Radar/Tower positions into `BotBrain` every physics tick, ensured spawned CPU vehicles always have `is_in_bay = false` and active physics, and fixed forward-steering throttle so Team 2 actively patrols, contests objectives, and fires instead of stalling.
- **Regression Tests (`tests/integration/test_m261_hotfix_regressions.gd`):** Added headless integration tests verifying initial unpaused state, `Esc` pause toggle, corrupt settings guard, `VehicleBayUI` switching, clamped Tank turret rotation & cursor deadzone, and Team 2 CPU displacement in `1P vs CPU`.

## [0.2.6] - 2026-12-18 — Controls, 2P Split-Screen HUD & Tactical Lighting Pass

### Added
- **1P KB/M Mouse Aim & 2P Shared Keyboard (`src/vehicles/vehicle_input.gd`, `src/vehicles/vehicle_base.gd`):**
  - 1P KB/M raycasts the mouse cursor onto the ground/target plane so Tank turrets and Helicopter headings track the cursor smoothly (`LMB` primary, `RMB` secondary).
  - Zero-conflict 2P shared keyboard defaults (P1: `WASD` + `Q`/`E` + `F`/`G` + `B`; P2: `Arrows` + `Num7`/`Num9` or `[`/`]` + `Enter`/`R-Shift` + `Backspace`).
- **Tactical Lighting, LED Beacons, Animated Water & Video Quality Tiers (`src/maps/lighting_manager.gd`, `water_surface.gdshader`, `map_builder.gd`, `capture_node.gd`):**
  - Added `time_of_day` (`day`, `dusk`, `night`) preset support in map JSON driving `WorldEnvironment`, `DirectionalLight3D`, and subtle horizon distance fog.
  - Added warm-white/amber base interior floodlights (brightening automatically on `night`) and pulsing Red/Blue/Amber emissive LED beacons (+ short-range unshadowed `OmniLight3D`) on Flag Buildings, Radar Stations, and Firing Towers.
  - Upgraded deep-water channels with a lightweight animated Fresnel + dual-scrolling ripple + shore foam water shader.
  - Wired `Settings → VIDEO` Quality Tiers (`Low` / `Medium` / `High` + optional High-tier `SSR` toggle) while keeping `SDFGI`, `VoxelGI`, and volumetric fog strictly OFF.
- **Headless Tests (`tests/unit/test_m26_controls_and_lighting.gd`):** Verified P1 (`device = 0`) vs. P2 (`device = 1`) gamepad separation, Mouse Aim & zero-conflict shared keyboard bindings, short label formatting, `time_of_day` & Video Quality tier switching, and 2P Split-Screen HUD layout.

### Fixed
- **P2 Gamepad `Joystick 0` Bug:** Locked Player 1 gamepad bindings strictly to Device `0` and Player 2 gamepad bindings strictly to Device `1`.
- **Settings → CONTROLS UI (`src/ui/settings_menu.gd`):** Widened modal (`980x580`) with zero horizontal scrollbars, split bindings into clean `KEYBOARD / MOUSE` and `GAMEPAD` tabs with side-by-side P1/P2 columns, and formatted event names into short readable labels (`L-Stick Up`, `R-Stick Left`, `RB`, `LB`, `Mouse L`, `Space`).
- **2P Split-Screen Missing P2 HUD (`src/main.gd`, `src/ui/hud.gd`):** Mounted both P1 (Bottom-Left) and P2 (Bottom-Right) status cards on `HUDLayer` alongside the single Top-Center score/timer bar and Bottom-Center shared Minimap so both players render identically and P2 is never hidden by the Vehicle Bay.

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
