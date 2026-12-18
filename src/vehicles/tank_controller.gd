class_name TankController
extends VehicleBase
## Battle Tank controller: all-rounder combatant with hull steering decoupled
## from an independent 360-degree TurretPivot capable of engaging ground and air targets.

const DEFAULT_TURRET_TURN_RATE_DEG: float = 110.0
const MAX_TURRET_TURN_RATE_DEG: float = 110.0

var turret_pivot: Node3D = null
var _turret_visual_pivot: Node3D = null
var turret_turn_rate_deg: float = DEFAULT_TURRET_TURN_RATE_DEG


func _init() -> void:
	vehicle_id = &"tank"
	primary_cooldown_sec = 1.35
	secondary_cooldown_sec = 0.85


func _ready() -> void:
	super._ready()
	_ensure_tank_nodes()
	if stats != null and stats.turret_turn_rate > 0.0:
		turret_turn_rate_deg = clampf(stats.turret_turn_rate, 30.0, MAX_TURRET_TURN_RATE_DEG)


func load_vehicle_data(id: StringName = &"") -> void:
	super.load_vehicle_data(id)
	if stats != null and stats.turret_turn_rate > 0.0:
		turret_turn_rate_deg = clampf(stats.turret_turn_rate, 30.0, MAX_TURRET_TURN_RATE_DEG)


func _ensure_tank_nodes() -> void:
	var existing_pivot: Node = get_node_or_null("TurretPivot")
	if existing_pivot is Node3D:
		turret_pivot = existing_pivot as Node3D
	else:
		turret_pivot = Node3D.new()
		turret_pivot.name = "TurretPivot"
		turret_pivot.position = Vector3(0.0, 0.75, 0.0)
		add_child(turret_pivot)

	# Mount WeaponHardpoint onto TurretPivot so shots follow independent turret yaw.
	if weapon_hardpoint != null and weapon_hardpoint.get_parent() != turret_pivot:
		weapon_hardpoint.reparent(turret_pivot, false)
	if weapon_hardpoint != null:
		weapon_hardpoint.position = Vector3(0.0, 0.15, -2.5)


func get_turret_yaw() -> float:
	if turret_pivot == null:
		return global_rotation.y
	return turret_pivot.global_rotation.y


func get_turret_aim_direction() -> Vector3:
	if turret_pivot == null:
		var fallback: Vector3 = -global_transform.basis.z
		fallback.y = 0.0
		return fallback.normalized()
	var dir: Vector3 = -turret_pivot.global_transform.basis.z
	dir.y = 0.0
	return dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD


func _apply_movement(delta: float, move_input: Vector2, aim_dir: Vector3) -> void:
	_update_turret_rotation(delta, aim_dir)
	super._apply_movement(delta, move_input, aim_dir)


func _update_turret_rotation(delta: float, aim_dir: Vector3) -> void:
	if turret_pivot == null or delta <= 0.0:
		return
	var flat_aim := Vector3(aim_dir.x, 0.0, aim_dir.z)
	if flat_aim.length_squared() < 0.0001:
		return
	flat_aim = flat_aim.normalized()

	var target_world_yaw: float = atan2(-flat_aim.x, -flat_aim.z)
	var hull_yaw: float = global_rotation.y
	var target_local_yaw: float = wrapf(target_world_yaw - hull_yaw, -PI, PI)
	var diff: float = angle_difference(turret_pivot.rotation.y, target_local_yaw)
	# Ignore sub-degree micro-jitter
	if absf(diff) < 0.004:
		return
	var max_step: float = deg_to_rad(clampf(turret_turn_rate_deg, 30.0, MAX_TURRET_TURN_RATE_DEG)) * delta
	var step: float = move_toward(0.0, diff, max_step)
	turret_pivot.rotation.y = wrapf(turret_pivot.rotation.y + step, -PI, PI)
	if _turret_visual_pivot != null and is_instance_valid(_turret_visual_pivot):
		_turret_visual_pivot.rotation.y = turret_pivot.rotation.y


func _fire_primary() -> void:
	var fire_dir: Vector3 = get_turret_aim_direction()
	_spawn_projectile({
		"direction": fire_dir,
		"speed": 62.0,
		"damage": 205.0,
		"weapon_class": &"tank_cannon",
		"structure_damage_multiplier": structure_damage_multiplier,
		"can_clear_mines": false,
		"max_lifetime": 2.4,
		"impact_sfx_key": &"impact_medium",
	})
	_emit_sfx(_get_sfx_key(&"fire_primary", &"tank_cannon_fire"), true)


func _fire_secondary() -> void:
	# Elevated anti-air lead shell / coaxial burst capable of intercepting helicopters at y = 6m.
	var flat_dir: Vector3 = get_turret_aim_direction()
	var elevated_dir: Vector3 = (flat_dir + Vector3(0.0, 0.24, 0.0)).normalized()
	_spawn_projectile({
		"direction": elevated_dir,
		"speed": 74.0,
		"damage": 75.0,
		"weapon_class": &"tank_cannon",
		"structure_damage_multiplier": structure_damage_multiplier,
		"can_clear_mines": false,
		"max_lifetime": 2.0,
		"impact_sfx_key": &"impact_medium",
	})
	_emit_sfx(_get_sfx_key(&"fire_secondary", &"tank_coax_fire"), true)


func _build_fallback_stats() -> DataTypes.VehicleData:
	var v: DataTypes.VehicleData = super._build_fallback_stats()
	v.id = &"tank"
	v.display_name = "Battle Tank"
	v.hp = 120
	v.speed = 13.0
	v.accel = 10.0
	v.turn_rate = 105.0
	v.turret_turn_rate = 180.0
	v.armor_class = DataTypes.ARMOR_MEDIUM
	v.can_carry_flag = false
	v.can_clear_mines = false
	v.fuel_max = 120.0
	v.fuel_drain_move_per_sec = 1.8
	v.fuel_drain_idle_per_sec = 0.2
	v.ammo_primary = 40
	v.ammo_secondary = 16
	v.domain = DataTypes.DOMAIN_GROUND
	v.structure_damage_multiplier = 1.0
	return v


func _get_collider_size() -> Vector3:
	return Vector3(2.6, 1.5, 4.0)


func _populate_placeholder_visuals(visual_root: Node3D) -> void:
	var hull := MeshInstance3D.new()
	hull.name = "TankHull"
	var hull_box := BoxMesh.new()
	hull_box.size = Vector3(2.6, 0.9, 3.9)
	hull.mesh = hull_box
	hull.material_override = _make_team_material(team_id, 0.95)
	visual_root.add_child(hull)

	_turret_visual_pivot = Node3D.new()
	_turret_visual_pivot.name = "TurretVisualPivot"
	_turret_visual_pivot.position = Vector3(0.0, 0.72, 0.0)
	visual_root.add_child(_turret_visual_pivot)

	var turret := MeshInstance3D.new()
	turret.name = "TankTurretPlaceholder"
	var turret_box := BoxMesh.new()
	turret_box.size = Vector3(1.6, 0.65, 1.9)
	turret.mesh = turret_box
	turret.material_override = _make_team_material(team_id, 0.72)
	_turret_visual_pivot.add_child(turret)

	var barrel := MeshInstance3D.new()
	barrel.name = "TankBarrelPlaceholder"
	var barrel_box := BoxMesh.new()
	barrel_box.size = Vector3(0.24, 0.24, 2.2)
	barrel.mesh = barrel_box
	barrel.position = Vector3(0.0, 0.06, -1.65)
	barrel.material_override = _make_team_material(team_id, 0.5)
	_turret_visual_pivot.add_child(barrel)
