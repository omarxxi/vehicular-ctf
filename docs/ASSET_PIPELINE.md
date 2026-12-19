# Clean-Room Art (`.glb`) & Audio Pipeline Guide

This guide documents how to swap placeholder graybox meshes and silent/placeholder audio cues for final clean-room assets **without modifying any GDScript physics, hitbox, or combat logic**.

## 1. `.glb` Vehicle & Structure Swap Pipeline (`VisualRoot`)
- All physics, collision shapes, raycasts, and weapon hardpoints live on the parent `CharacterBody3D` / `StaticBody3D` (`VehicleBase`, `InfantryUnit`, `BaseTurret`, `CaptureNode`).
- Visual meshes live exclusively inside the child **`VisualRoot`** (`Node3D`) node.
- To replace a vehicle's placeholder mesh with a clean-room `.glb` model:
  1. Export your `.glb` oriented facing **`-Z`** (Godot forward), scale `1.0 = 1m`, pivot at ground center `(0, 0, 0)`.
  2. Place it under `assets/models/vehicles/<id>.glb` (or a thin `.tscn` wrapper referencing the `.glb`).
  3. Set `"visual_scene_path": "res://assets/models/vehicles/<id>.glb"` in `data/vehicles/<id>.json`.
  4. `VehicleBase._rebuild_visual_root()` loads `visual_scene_path` automatically when present and applies equipped **Mastery Camo** tints non-destructively to child `MeshInstance3D` materials.

## 2. Audio Manifest & Bus Routing (`data/audio_manifest.json`)
- All audio plays exclusively through the **`AudioManager`** autoload using logical keys defined in `data/audio_manifest.json` — never hardcoded file paths in gameplay scripts.
- **Format policy:**
  - `.ogg` for music tracks, engine loops, and weather ambience (`Music` / `SFX` buses).
  - `.wav` for short, rapid-fire SFX (`SFX` / `UI` / `Voice` buses).
- **Audio Buses (`default_bus_layout.tres`):** `Master` → `Music`, `SFX`, `UI`, `Voice` (independently persisted in `user://settings.cfg` via `SettingsManager`).
- Missing `.ogg`/`.wav` files on disk are handled safely by `AudioManager` (zero runtime crashes in headless or graybox builds).

## 3. Swappable HUD Skins & Post-`v1.0` `.pck` Packs (`data/hud_skins.json`)
- All HUD skins share a **single canonical `MatchHUD` scene** styled dynamically at runtime by `HudSkinManager`.
- Panel borders use crisp **9-slice `StyleBoxTexture`** assets (`10px` margins, `AXIS_STRETCH_MODE_TILE_FIT`) so edges remain razor-sharp at 1080p and 1440p.
- Future post-`v1.0` cosmetic skin packs can be loaded via `HudSkinManager.load_cosmetic_skin_pck(path)` (`ProjectSettings.load_resource_pack(path, false)`) — strictly cosmetic, non-gacha, and non-FOMO.
