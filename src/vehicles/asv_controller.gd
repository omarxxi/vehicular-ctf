class_name ASVController
extends VehicleBase
## Heavy Breacher ASV controller: heaviest ground armor, slowest speed,
## 2.5x structural damage siege mortar, and rear landmine deployment hook.

const MAX_ACTIVE_MINES: int = 6
const MINE_DROP_BEHIND_DISTANCE: float = 2.6

## Emitted when the ASV deploys a landmine; @map-objectives Landmine manager
## can connect to spawn the physical mine entity and enforce team caps.
signal mine_deploy_requested(p_team_id: int, p_player_id: int, world_pos: Vector3)

var suspension_rig: ArcadeSuspensionRig = null
var mine_deployer_callback: Callable = Callable()
var deployed_mine_positions: Array[Vector3] = []


func _init() -> void:
	vehicle_id = &"asv"
	primary_cooldown_sec = 1.5
	secondary_cooldown_sec = 1.2


func _ready() -> void:
	super._ready()
	_ensure_asv_nodes()


func _ensure_asv_nodes() -> void:
	var existing_rig: Node = get_node_or_null("SuspensionRig")
	if existing_rig is ArcadeSuspensionRig:
		suspension_rig = existing_rig as ArcadeSuspensionRig
	else:
		suspension_rig = ArcadeSuspensionRig.new()
		suspension_rig.name = "SuspensionRig"
		suspension_rig.wheelbase_half_length = 1.75
		suspension_rig.track_half_width = 1.25
		suspension_rig.rest_length = 0.80
		suspension_rig.spring_stiffness = 62.0
		suspension_rig.spring_damping = 11.0
		suspension_rig.lateral_grip = 0.95
		add_child(suspension_rig)

	var ground_mask: int = (1 << (DataTypes.LAYER_TERRAIN_GROUND - 1)) | (1 << (DataTypes.LAYER_WALLS_STRUCTURES - 1))
	suspension_rig.set_ray_collision_mask(ground_mask)
	suspension_rig.add_ray_exception(self)


func _apply_movement(delta: float, move_input: Vector2, _aim_dir: Vector3) -> void:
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

	var max_speed: float = stats.speed if stats != null else 9.0
	var accel_rate: float = stats.accel if stats != null else 6.5
	var turn_deg: float = stats.turn_rate if stats != null else 75.0
	var traction: float = float(susp.get("traction_ratio", 1.0))
	if traction <= 0.0 and is_on_floor():
		traction = 1.0
	var effective_traction: float = maxf(0.4, traction)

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
	# Heavy Siege Mortar / Breacher Cannon (2.5x structural damage).
	var forward: Vector3 = -global_transform.basis.z
	forward.y = 0.0
	var mortar_dir: Vector3 = (forward.normalized() + Vector3(0.0, 0.12, 0.0)).normalized()
	_spawn_projectile({
		"direction": mortar_dir,
		"speed": 42.0,
		"damage": 165.0,
		"weapon_class": &"asv_mortar",
		"structure_damage_multiplier": structure_damage_multiplier,
		"can_clear_mines": false,
		"gravity_scale": 0.55,
		"max_lifetime": 3.2,
		"impact_sfx_key": &"impact_heavy",
	})
	_emit_sfx(_get_sfx_key(&"fire_primary", &"asv_mortar_fire"), true)


func _fire_secondary() -> void:
	var rear_dir: Vector3 = global_transform.basis.z
	rear_dir.y = 0.0
	var drop_pos: Vector3 = global_position + rear_dir.normalized() * MINE_DROP_BEHIND_DISTANCE
	drop_pos.y = global_position.y

	if deployed_mine_positions.size() >= MAX_ACTIVE_MINES:
		deployed_mine_positions.pop_front()
	deployed_mine_positions.append(drop_pos)

	mine_deploy_requested.emit(team_id, player_id, drop_pos)
	if mine_deployer_callback.is_valid():
		mine_deployer_callback.call(team_id, player_id, drop_pos)
	_emit_sfx(_get_sfx_key(&"fire_secondary", &"asv_mine_deploy"), true)


func _build_fallback_stats() -> DataTypes.VehicleData:
	var v: DataTypes.VehicleData = super._build_fallback_stats()
	v.id = &"asv"
	v.display_name = "Heavy Breacher ASV"
	v.hp = 220
	v.speed = 9.0
	v.accel = 6.5
	v.turn_rate = 75.0
	v.armor_class = DataTypes.ARMOR_HEAVY
	v.can_carry_flag = false
	v.can_clear_mines = false
	v.fuel_max = 140.0
	v.fuel_drain_move_per_sec = 1.4
	v.fuel_drain_idle_per_sec = 0.2
	v.ammo_primary = 36
	v.ammo_secondary = 6
	v.domain = DataTypes.DOMAIN_GROUND
	v.structure_damage_multiplier = 2.5
	return v


func _get_collider_size() -> Vector3:
	return Vector3(2.9, 1.8, 4.6)


func _populate_placeholder_visuals(visual_root: Node3D) -> void:
	var hull := MeshInstance3D.new()
	hull.name = "ASVHull"
	var hull_box := BoxMesh.new()
	hull_box.size = Vector3(2.85, 1.4, 4.5)
	hull.mesh = hull_box
	hull.material_override = _make_team_material(team_id, 0.85)
	visual_root.add_child(hull)

	var mortar_housing := MeshInstance3D.new()
	mortar_housing.name = "ASVMortarHousing"
	var m_box := BoxMesh.new()
	m_box.size = Vector3(1.4, 0.55, 1.8)
	mortar_housing.mesh = m_box
	mortar_housing.position = Vector3(0.0, 0.9, -0.4)
	mortar_housing.material_override = _make_team_material(team_id, 0.6)
	visual_root.add_child(mortar_housing)
