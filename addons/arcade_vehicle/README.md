# Arcade Vehicle Addon (`addons/arcade_vehicle`)

Clean-room **MIT-licensed** RayCast3D 4-wheel arcade suspension helper for Godot 4.8 (Jolt Physics 3D), following the raycast spring-damper wheel patterns popularized by `HaileNegash/godot4-vehicle-framework`.

## Contents
- `LICENSE`: MIT license and attribution notice.
- `arcade_wheel_ray.gd` (`class_name ArcadeWheelRay`): Individual `RayCast3D` wheel computing spring compression, spring-damper vertical force, ground contact normal, and lateral traction factor.
- `arcade_suspension_rig.gd` (`class_name ArcadeSuspensionRig`): 4-wheel rig (`FL`, `FR`, `RL`, `RR`) managing wheel rays, computing aggregate suspension lift, ground normal, chassis pitch/roll response, and traction multiplier.

## Decoupling Guarantee
- Zero references to `MeshInstance3D`, materials, `VisualRoot`, or audio paths.
- Consumed by `JeepController` and `ASVController` in `src/vehicles/` with vehicle stats loaded from `data/vehicles/*.json`.
