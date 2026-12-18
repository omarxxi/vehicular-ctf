class_name HelicopterController
extends VehicleBase
## Attack Helicopter controller: air-domain unit hovering at y = 6.0m with
## omnidirectional 2D strafe, ONLY unit allowed to detect and clear landmines
## (can_clear_mines = true), and mandatory crash within 2.0s on 0 fuel.

const HOVER_ALTITUDE_M: float = 6.0
const ALTITUDE_SPRING_SPEED: float = 10.0
const CRASH_DURATION_SEC: float = 2.0
const MINE_SCANNER_RADIUS_M: float = 22.0

signal mine_detected(mine_node: Node3D)
signal mine_lost(mine_node: Node3D)

var is_crashing: bool = false
var crash_timer: float = 0.0
var mine_scanner_area: Area3D = null
var detected_mines: Array[Node3D] = []


func _init() -> void:
	vehicle_id = &"helicopter"
	primary_cooldown_sec = 0.14
	secondary_cooldown_sec = 1.2


func _ready() -> void:
	super._ready()
	_ensure_helicopter_nodes()
	if global_position.y < HOVER_ALTITUDE_M * 0.5:
		global_position.y = HOVER_ALTITUDE_M


func _ensure_helicopter_nodes() -> void:
	var existing_scanner: Node = get_node_or_null("MineScannerArea")
	if existing_scanner is Area3D:
		mine_scanner_area = existing_scanner as Area3D
	else:
		mine_scanner_area = Area3D.new()
		mine_scanner_area.name = "MineScannerArea"
		var col := CollisionShape3D.new()
		col.name = "MineScannerShape"
		var sphere := SphereShape3D.new()
		sphere.radius = MINE_SCANNER_RADIUS_M
		col.shape = sphere
		mine_scanner_area.add_child(col)
		add_child(mine_scanner_area)

	mine_scanner_area.collision_layer = 0
	mine_scanner_area.collision_mask = 0
	mine_scanner_area.set_collision_mask_value(DataTypes.LAYER_MINES, true)
	if not mine_scanner_area.area_entered.is_connected(_on_scanner_area_entered):
		mine_scanner_area.area_entered.connect(_on_scanner_area_entered)
	if not mine_scanner_area.area_exited.is_connected(_on_scanner_area_exited):
		mine_scanner_area.area_exited.connect(_on_scanner_area_exited)
	if not mine_scanner_area.body_entered.is_connected(_on_scanner_body_entered):
		mine_scanner_area.body_entered.connect(_on_scanner_body_entered)
	if not mine_scanner_area.body_exited.is_connected(_on_scanner_body_exited):
		mine_scanner_area.body_exited.connect(_on_scanner_body_exited)


func get_detected_mines() -> Array[Node3D]:
	var valid: Array[Node3D] = []
	for m: Node3D in detected_mines:
		if is_instance_valid(m):
			valid.append(m)
	detected_mines = valid
	return detected_mines


const MIN_YAW_RATE_DEG: float = 110.0
const MAX_YAW_RATE_DEG: float = 140.0
const DEFAULT_YAW_RATE_DEG: float = 125.0
const MAX_BANK_ROLL_RAD: float = 0.24
const MAX_BANK_PITCH_RAD: float = 0.16


func _apply_movement(delta: float, move_input: Vector2, aim_dir: Vector3) -> void:
	if is_crashing:
		_step_fuel_crash(delta)
		return

	var max_speed: float = stats.speed if stats != null else 20.0
	var accel_rate: float = stats.accel if stats != null else 22.0
	var raw_turn_deg: float = stats.turn_rate if (stats != null and stats.turn_rate > 0.0) else DEFAULT_YAW_RATE_DEG
	var turn_deg: float = clampf(raw_turn_deg, MIN_YAW_RATE_DEG, MAX_YAW_RATE_DEG)

	# Omnidirectional 2D air strafe on XZ plane.
	var wish_dir := Vector3(move_input.x, 0.0, -move_input.y)
	if wish_dir.length() > 1.0:
		wish_dir = wish_dir.normalized()

	var target_horiz: Vector3 = wish_dir * max_speed + Vector3(wind_drift_vector.x, 0.0, wind_drift_vector.z)
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	horiz = horiz.move_toward(target_horiz, accel_rate * delta)
	velocity.x = horiz.x
	velocity.z = horiz.z

	# Maintain fixed hover altitude at y = 6.0m.
	var altitude_error: float = HOVER_ALTITUDE_M - global_position.y
	velocity.y = clampf(altitude_error * ALTITUDE_SPRING_SPEED, -12.0, 12.0)

	# Smoothly yaw nose toward aim vector (capped 110-140 deg/s, zero wobble).
	var flat_aim := Vector3(aim_dir.x, 0.0, aim_dir.z)
	if flat_aim.length_squared() < 0.0001 and wish_dir.length_squared() > 0.01:
		flat_aim = wish_dir
	if flat_aim.length_squared() > 0.0001:
		flat_aim = flat_aim.normalized()
		var target_yaw: float = atan2(-flat_aim.x, -flat_aim.z)
		var diff: float = angle_difference(rotation.y, target_yaw)
		if absf(diff) >= 0.004:
			var max_yaw_step: float = deg_to_rad(turn_deg) * delta
			rotation.y = wrapf(rotation.y + move_toward(0.0, diff, max_yaw_step), -PI, PI)

	# Gentle banking roll/pitch on VisualRoot tied to local velocity
	var vr: Node3D = get_node_or_null("VisualRoot") as Node3D
	if vr != null and is_instance_valid(vr):
		var local_vel: Vector3 = global_transform.basis.inverse() * Vector3(velocity.x, 0.0, velocity.z)
		var speed_denom: float = maxf(max_speed, 1.0)
		var target_roll: float = clampf(-local_vel.x / speed_denom, -1.0, 1.0) * MAX_BANK_ROLL_RAD
		var target_pitch: float = clampf(local_vel.z / speed_denom, -1.0, 1.0) * MAX_BANK_PITCH_RAD
		var bank_blend: float = clampf(delta * 6.5, 0.0, 1.0)
		vr.rotation.z = lerpf(vr.rotation.z, target_roll, bank_blend)
		vr.rotation.x = lerpf(vr.rotation.x, target_pitch, bank_blend)

	move_and_slide()


func _step_fuel_crash(delta: float) -> void:
	crash_timer += delta
	rotate_y(deg_to_rad(360.0) * delta)
	velocity.x = lerpf(velocity.x, 0.0, clampf(delta * 2.0, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, 0.0, clampf(delta * 2.0, 0.0, 1.0))
	velocity.y = -(HOVER_ALTITUDE_M / CRASH_DURATION_SEC) * 1.4
	move_and_slide()

	if crash_timer >= CRASH_DURATION_SEC or global_position.y <= 0.5:
		_destroy(-1)


func _on_fuel_depleted() -> void:
	is_crashing = true
	crash_timer = 0.0


func refill(hp_delta: float, fuel_delta: float, ammo_p: int, ammo_s: int) -> bool:
	var changed: bool = super.refill(hp_delta, fuel_delta, ammo_p, ammo_s)
	if fuel > 0.0 and is_crashing and not is_destroyed:
		is_crashing = false
		crash_timer = 0.0
	return changed


func _fire_primary() -> void:
	if is_crashing:
		return
	# Nose autocannon angled downward to engage ground targets and clear landmines.
	var forward: Vector3 = -global_transform.basis.z
	forward.y = 0.0
	var fire_dir: Vector3 = (forward.normalized() + Vector3(0.0, -0.32, 0.0)).normalized()
	_spawn_projectile({
		"direction": fire_dir,
		"speed": 68.0,
		"damage": 34.0,
		"weapon_class": &"autocannon",
		"structure_damage_multiplier": structure_damage_multiplier,
		"can_clear_mines": can_clear_mines,
		"max_lifetime": 1.8,
		"impact_sfx_key": &"impact_light",
	})
	_emit_sfx(_get_sfx_key(&"fire_primary", &"heli_autocannon_fire"), true)


func _fire_secondary() -> void:
	if is_crashing:
		return
	# Anti-ground micro-missiles: burst of 2 offset laterally.
	var forward: Vector3 = -global_transform.basis.z
	forward.y = 0.0
	var fire_dir: Vector3 = (forward.normalized() + Vector3(0.0, -0.26, 0.0)).normalized()
	var right: Vector3 = global_transform.basis.x.normalized()
	for side: float in [-0.8, 0.8]:
		var proj: Projectile = _spawn_projectile({
			"direction": fire_dir,
			"speed": 56.0,
			"damage": 85.0,
			"weapon_class": &"micro_missile",
			"structure_damage_multiplier": structure_damage_multiplier,
			"can_clear_mines": false,
			"max_lifetime": 2.4,
			"impact_sfx_key": &"impact_medium",
		})
		proj.global_position += right * side
	_emit_sfx(_get_sfx_key(&"fire_secondary", &"heli_missile_fire"), true)


func _on_scanner_area_entered(area: Area3D) -> void:
	_register_detected_mine(area)


func _on_scanner_area_exited(area: Area3D) -> void:
	_unregister_detected_mine(area)


func _on_scanner_body_entered(body: Node3D) -> void:
	_register_detected_mine(body)


func _on_scanner_body_exited(body: Node3D) -> void:
	_unregister_detected_mine(body)


func _register_detected_mine(node: Node3D) -> void:
	if node == null or detected_mines.has(node):
		return
	detected_mines.append(node)
	mine_detected.emit(node)


func _unregister_detected_mine(node: Node3D) -> void:
	if node == null or not detected_mines.has(node):
		return
	detected_mines.erase(node)
	mine_lost.emit(node)


func _build_fallback_stats() -> DataTypes.VehicleData:
	var v: DataTypes.VehicleData = super._build_fallback_stats()
	v.id = &"helicopter"
	v.display_name = "Attack Helicopter"
	v.hp = 55
	v.speed = 20.0
	v.accel = 22.0
	v.turn_rate = 210.0
	v.armor_class = DataTypes.ARMOR_LIGHT
	v.can_carry_flag = false
	v.can_clear_mines = true
	v.fuel_max = 90.0
	v.fuel_drain_move_per_sec = 2.2
	v.fuel_drain_idle_per_sec = 0.9
	v.ammo_primary = 160
	v.ammo_secondary = 8
	v.domain = DataTypes.DOMAIN_AIR
	v.min_forward_speed = 0.0
	v.structure_damage_multiplier = 1.0
	return v


func _get_collider_size() -> Vector3:
	return Vector3(2.4, 1.5, 4.2)


func _populate_placeholder_visuals(visual_root: Node3D) -> void:
	var fuselage := MeshInstance3D.new()
	fuselage.name = "HeliFuselage"
	var body_box := BoxMesh.new()
	body_box.size = Vector3(1.5, 1.1, 3.6)
	fuselage.mesh = body_box
	fuselage.material_override = _make_team_material(team_id, 1.0)
	visual_root.add_child(fuselage)

	var rotor := MeshInstance3D.new()
	rotor.name = "HeliMainRotor"
	var rotor_box := BoxMesh.new()
	rotor_box.size = Vector3(4.8, 0.08, 0.35)
	rotor.mesh = rotor_box
	rotor.position = Vector3(0.0, 0.85, 0.0)
	rotor.material_override = _make_team_material(team_id, 0.45)
	visual_root.add_child(rotor)
