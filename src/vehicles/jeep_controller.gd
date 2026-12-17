class_name JeepController
extends VehicleBase
## Recon Jeep controller: fastest ground unit, 1-hit fragile armor, ONLY unit
## allowed to carry the enemy flag (can_carry_flag = true).
## Uses ArcadeSuspensionRig (RayCast3D 4-wheel suspension) and Turbo Boost secondary.

const TURBO_SPEED_MULTIPLIER: float = 1.45
const TURBO_DURATION_SEC: float = 2.0
const TURBO_EXTRA_FUEL_PER_SEC: float = 3.5

var suspension_rig: ArcadeSuspensionRig = null
var flag_mount: Marker3D = null
var is_turbo_active: bool = false
var _turbo_timer: float = 0.0


func _init() -> void:
	vehicle_id = &"jeep"
	primary_cooldown_sec = 0.12
	secondary_cooldown_sec = 2.2


func _ready() -> void:
	super._ready()
	_ensure_jeep_nodes()


func _ensure_jeep_nodes() -> void:
	var existing_rig: Node = get_node_or_null("SuspensionRig")
	if existing_rig is ArcadeSuspensionRig:
		suspension_rig = existing_rig as ArcadeSuspensionRig
	else:
		suspension_rig = ArcadeSuspensionRig.new()
		suspension_rig.name = "SuspensionRig"
		suspension_rig.wheelbase_half_length = 1.25
		suspension_rig.track_half_width = 0.90
		suspension_rig.rest_length = 0.70
		suspension_rig.spring_stiffness = 46.0
		suspension_rig.spring_damping = 6.5
		suspension_rig.lateral_grip = 0.90
		add_child(suspension_rig)

	var ground_mask: int = (1 << (DataTypes.LAYER_TERRAIN_GROUND - 1)) | (1 << (DataTypes.LAYER_WALLS_STRUCTURES - 1))
	suspension_rig.set_ray_collision_mask(ground_mask)
	suspension_rig.add_ray_exception(self)

	var existing_mount: Node = get_node_or_null("FlagMount")
	if existing_mount is Marker3D:
		flag_mount = existing_mount as Marker3D
	else:
		flag_mount = Marker3D.new()
		flag_mount.name = "FlagMount"
		flag_mount.position = Vector3(0.0, 1.35, 0.75)
		add_child(flag_mount)


func _apply_movement(delta: float, move_input: Vector2, _aim_dir: Vector3) -> void:
	if is_turbo_active:
		_turbo_timer -= delta
		fuel = maxf(0.0, fuel - TURBO_EXTRA_FUEL_PER_SEC * delta)
		if _turbo_timer <= 0.0 or fuel <= 0.0:
			is_turbo_active = false
			_turbo_timer = 0.0

	var susp: Dictionary = {}
	if suspension_rig != null:
		susp = suspension_rig.step_suspension(delta, move_input.y, move_input.x)

	if is_fuel_depleted:
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= DEFAULT_GRAVITY * delta
		move_and_slide()
		return

	var base_speed: float = stats.speed if stats != null else 24.0
	var max_speed: float = base_speed * (TURBO_SPEED_MULTIPLIER if is_turbo_active else 1.0)
	var accel_rate: float = (stats.accel if stats != null else 18.0) * (1.35 if is_turbo_active else 1.0)
	var turn_deg: float = stats.turn_rate if stats != null else 165.0

	var traction: float = float(susp.get("traction_ratio", 1.0))
	if traction <= 0.0 and is_on_floor():
		traction = 1.0
	var effective_traction: float = maxf(0.35, traction)

	if absf(move_input.x) > 0.01:
		var turn_sign: float = -1.0 if move_input.y >= -0.05 else 1.0
		rotate_y(deg_to_rad(turn_deg) * move_input.x * turn_sign * effective_traction * delta)

	var forward: Vector3 = -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()

	var target_vel: Vector3 = forward * (move_input.y * max_speed)
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	horiz = horiz.move_toward(target_vel, accel_rate * effective_traction * delta)
	velocity.x = horiz.x
	velocity.z = horiz.z

	if not is_on_floor():
		velocity.y -= DEFAULT_GRAVITY * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	move_and_slide()


func _fire_primary() -> void:
	var fire_dir: Vector3 = -global_transform.basis.z
	fire_dir.y = 0.0
	fire_dir = fire_dir.normalized()
	_spawn_projectile({
		"direction": fire_dir,
		"speed": 65.0,
		"damage": 8.0,
		"weapon_class": &"light_mg",
		"structure_damage_multiplier": structure_damage_multiplier,
		"can_clear_mines": false,
		"max_lifetime": 1.6,
		"impact_sfx_key": &"impact_light",
	})
	_emit_sfx(_get_sfx_key(&"fire_primary", &"jeep_mg_fire"), true)


func _fire_secondary() -> void:
	if is_fuel_depleted:
		return
	is_turbo_active = true
	_turbo_timer = TURBO_DURATION_SEC
	_emit_sfx(_get_sfx_key(&"fire_secondary", &"jeep_turbo_boost"), true)


func _on_fuel_depleted() -> void:
	super._on_fuel_depleted()
	is_turbo_active = false
	_turbo_timer = 0.0


func _build_fallback_stats() -> DataTypes.VehicleData:
	var v: DataTypes.VehicleData = super._build_fallback_stats()
	v.id = &"jeep"
	v.display_name = "Recon Jeep"
	v.hp = 1
	v.speed = 24.0
	v.accel = 18.0
	v.turn_rate = 165.0
	v.armor_class = DataTypes.ARMOR_FRAGILE
	v.can_carry_flag = true
	v.can_clear_mines = false
	v.fuel_max = 100.0
	v.fuel_drain_move_per_sec = 1.6
	v.fuel_drain_idle_per_sec = 0.15
	v.ammo_primary = 120
	v.ammo_secondary = 3
	v.domain = DataTypes.DOMAIN_GROUND
	v.structure_damage_multiplier = 0.15
	return v


func _get_collider_size() -> Vector3:
	return Vector3(1.9, 1.2, 3.2)


func _populate_placeholder_visuals(visual_root: Node3D) -> void:
	var chassis := MeshInstance3D.new()
	chassis.name = "JeepChassis"
	var body_box := BoxMesh.new()
	body_box.size = Vector3(1.85, 0.75, 3.1)
	chassis.mesh = body_box
	chassis.position = Vector3(0.0, 0.0, 0.0)
	chassis.material_override = _make_team_material(team_id, 1.0)
	visual_root.add_child(chassis)

	var rollbar := MeshInstance3D.new()
	rollbar.name = "JeepCabin"
	var cab_box := BoxMesh.new()
	cab_box.size = Vector3(1.4, 0.45, 1.2)
	rollbar.mesh = cab_box
	rollbar.position = Vector3(0.0, 0.55, 0.15)
	rollbar.material_override = _make_team_material(team_id, 0.75)
	visual_root.add_child(rollbar)
