# Arcade Vehicle Addon (Placeholder)

This directory is reserved for the vendored **MIT-licensed** arcade vehicle suspension framework targeting RayCast3D-based ground vehicles (Jeep, ASV):

- **Upstream Target:** `HaileNegash/godot4-vehicle-framework`
- **License:** MIT (retain upstream `LICENSE` file when vendoring)
- **Planned Phase:** Phase 2 (Core 4-Unit Prototype)

## Vendoring Rules
1. Only vendor MIT-compatible source files and retain the original license/attribution notice.
2. Keep vendored code cleanly isolated inside `addons/arcade_vehicle/` so game-specific vehicle controllers live in `src/vehicles/` and load parameters from `data/vehicles/*.json`.
3. Do not reference visual meshes or hardcoded audio paths inside physics/suspension scripts.
