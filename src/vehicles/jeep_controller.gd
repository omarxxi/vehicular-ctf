class_name JeepController
extends VehicleBase
## Recon Jeep controller: fastest ground unit (24.0 m/s), 180 HP / 5% armor,
## widest vision radius (34.0m), ONLY unit allowed to carry the enemy flag
## (can_carry_flag = true), and capable of crossing deep water in float mode
## at water_speed_multiplier (0.30 = 70% slower than land speed) with visual pontoons.

const TURBO_SPEED_MULTIPLIER: float = 1.45
const TURBO_DURATION_SEC: float = 2.0
const TURBO_EXTRA_FUEL_PER_SEC: float = 3.5
const DEFAULT_WATER_SPEED_MULTIPLIER: float = 0.30

var suspension_rig: ArcadeSuspensionRig = null
var flag_mount: Marker3D = null
var water_probe_ray: RayCast3D = null
var is_turbo_active: bool = false
var is_in_water: bool = false
var _turbo_timer: float = 0.0


func _init() -> void:
	vehicle_id = &"jeep"
	primary_cooldown_sec = 0.12
	secondary_cooldown_sec = 2.2


func _ready() -> void:
	super._ready()
	_ensure_jeep_nodes()


func set_in_water(floating: bool) -> void:
	is_in_water = floating
	var visual_root: Node3D = get_node_or_null("VisualRoot") as Node3D
	if visual_root != null:
		var pontoon: Node3D = visual_root.get_node_or_null("WaterPontoonVisual") as Node3D
		if pontoon != null:
			pontoon.visible = is_in_water


func _rebuild_visual_root() -> void:
	super._rebuild_visual_root()
	var visual_root: Node3D = get_node_or_null("VisualRoot") as Node3D
	if visual_root != null:
		_ensure_water_pontoon_visual(visual_root)


func _ensure_water_pontoon_visual(visual_root: Node3D) -> void:
	if visual_root == null or visual_root.get_node_or_null("WaterPontoonVisual") != null:
		return
	var pontoon_root := Node3D.new()
	pontoon_root.name = "WaterPontoonVisual"
	pontoon_root.visible = is_in_water
	var pontoon_mat := StandardMaterial3D.new()
	pontoon_mat.albedo_color = Color(0.95, 0.72, 0.18, 1.0)
	pontoon_mat.roughness = 0.55
	for side_x: float in [-1.18, 1.18]:
		var pod := MeshInstance3D.new()
		var pod_box := BoxMesh.new()
		pod_box.size = Vector3(0.42, 0.36, 3.3)
		pod.mesh = pod_box
		pod.position = Vector3(side_x, -0.22, 0.0)
		pod.material_override = pontoon_mat
		pontoon_root.add_child(pod)
	visual_root.add_child(pontoon_root)


func get_effective_max_speed() -> float:
	var base_speed: float = stats.speed if stats != null else 24.0
	var mult: float = 1.0
	if is_in_water:
		var w_mult: float = water_speed_multiplier if water_speed_multiplier > 0.0 else DEFAULT_WATER_SPEED_MULTIPLIER
		mult *= w_mult
	elif is_turbo_active:
		mult *= TURBO_SPEED_MULTIPLIER
	return base_speed * mult


func _configure_collision_layers() -> void:
	super._configure_collision_layers()
	# Jeep floats across deep water instead of colliding with the WATER_SURFACE wall.
	set_collision_mask_value(DataTypes.LAYER_WATER_SURFACE, false)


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

	var existing_probe: Node = get_node_or_null("WaterProbeRay")
	if existing_probe is RayCast3D:
		water_probe_ray = existing_probe as RayCast3D
	else:
		water_probe_ray = RayCast3D.new()
		water_probe_ray.name = "WaterProbeRay"
		water_probe_ray.position = Vector3(0.0, 1.0, 0.0)
		water_probe_ray.target_position = Vector3(0.0, -4.0, 0.0)
		water_probe_ray.collision_mask = 1 << (DataTypes.LAYER_WATER_SURFACE - 1)
		water_probe_ray.enabled = true
		add_child(water_probe_ray)


var _last_aim_dir: Vector3 = Vector3.ZERO


func _apply_movement(delta: float, move_input: Vector2, aim_dir: Vector3) -> void:
	if aim_dir.length_squared() > 0.001:
		_last_aim_dir = Vector3(aim_dir.x, 0.0, aim_dir.z).normalized()

	var on_solid_ground: bool = false
	var g_probe: RayCast3D = get_node_or_null("GroundSupportProbe") as RayCast3D
	if g_probe != null and is_inside_tree():
		g_probe.force_raycast_update()
		on_solid_ground = g_probe.is_colliding()

	if on_solid_ground:
		# Intact bridges and terrain slabs are solid ground — never trigger deep-water float or pontoons
		set_in_water(false)
	elif water_probe_ray != null and is_inside_tree():
		water_probe_ray.force_raycast_update()
		set_in_water(water_probe_ray.is_colliding())

	if is_turbo_active:
		_turbo_timer -= delta
		fuel = maxf(0.0, fuel - TURBO_EXTRA_FUEL_PER_SEC * delta)
		if _turbo_timer <= 0.0 or fuel <= 0.0 or is_in_water:
			is_turbo_active = false
			_turbo_timer = 0.0

	var susp: Dictionary = {}
	if suspension_rig != null:
		susp = suspension_rig.step_suspension(delta, move_input.y, move_input.x)

	if is_fuel_depleted:
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_in_water and not is_on_floor():
			velocity.y -= DEFAULT_GRAVITY * delta
		elif is_in_water:
			velocity.y = clampf((-0.4 - global_position.y) * 6.0, -4.0, 4.0)
		move_and_slide()
		_enforce_abyss_floor_clamp()
		return

	var max_speed: float = get_effective_max_speed()
	var accel_rate: float = (stats.accel if stats != null else 18.0) * (1.35 if is_turbo_active else (0.55 if is_in_water else 1.0))
	var turn_deg: float = (stats.turn_rate if stats != null else 165.0) * (0.65 if is_in_water else 1.0)

	var traction: float = float(susp.get("traction_ratio", 1.0))
	if traction <= 0.0 and (is_on_floor() or is_in_water):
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

	if is_in_water:
		# Buoyant float height close to deck level (-0.15m) + automatic shoreline climb-out assist
		if move_input.y > 0.05 and _attempt_shoreline_climb_from_water(delta):
			pass
		else:
			velocity.y = clampf((-0.15 - global_position.y) * 6.5, -5.0, 5.0)
	elif not is_on_floor():
		velocity.y -= DEFAULT_GRAVITY * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	move_and_slide()
	_enforce_abyss_floor_clamp()


func _attempt_shoreline_climb_from_water(delta: float) -> bool:
	if not is_inside_tree() or get_world_3d() == null:
		return false
	var dss: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if dss == null:
		return false
	var fwd: Vector3 = -global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		return false
	fwd = fwd.normalized()

	# Probe slightly ahead on LAYER_TERRAIN_GROUND ONLY (never climbs WS solid walls)
	var probe_top: Vector3 = global_position + fwd * 2.2 + Vector3(0.0, 1.0, 0.0)
	var probe_bot: Vector3 = global_position + fwd * 2.2 + Vector3(0.0, -0.8, 0.0)
	var q := PhysicsRayQueryParameters3D.create(probe_top, probe_bot, 1 << (DataTypes.LAYER_TERRAIN_GROUND - 1))
	q.collide_with_areas = false
	q.collide_with_bodies = true
	q.exclude = [get_rid()]
	var hit: Dictionary = dss.intersect_ray(q)
	if hit.is_empty():
		return false
	var hit_pt: Vector3 = hit.get("position", Vector3.ZERO)
	var step_h: float = hit_pt.y - global_position.y
	if step_h >= -0.4 and step_h <= 0.85:
		return apply_shoreline_lift(hit_pt.y, delta)
	return false


func apply_shoreline_lift(deck_y: float, delta: float) -> bool:
	var target_y: float = deck_y + 0.55
	global_position.y = move_toward(global_position.y, target_y, maxf(4.5 * delta, 0.18))
	velocity.y = maxf(velocity.y, 2.8)
	if global_position.y >= deck_y + 0.35:
		set_in_water(false)
	return true


func _enforce_abyss_floor_clamp() -> void:
	# Hard catch-plane so a Jeep can NEVER fall endlessly into limbo over deep water
	if global_position.y < -2.0:
		global_position.y = -0.15
		velocity.y = 0.0
		set_in_water(true)


func _fire_primary() -> void:
	var fire_dir: Vector3 = -global_transform.basis.z
	if use_mouse_aim and _last_aim_dir.length_squared() > 0.001:
		fire_dir = _last_aim_dir
	fire_dir.y = 0.0
	fire_dir = fire_dir.normalized() if fire_dir.length_squared() > 0.001 else Vector3.FORWARD
	_spawn_projectile({
		"direction": fire_dir,
		"speed": 65.0,
		"damage": 28.0,
		"weapon_class": &"light_mg",
		"structure_damage_multiplier": structure_damage_multiplier,
		"can_clear_mines": false,
		"max_lifetime": 1.6,
		"impact_sfx_key": &"impact_light",
	})
	_emit_sfx(_get_sfx_key(&"fire_primary", &"jeep_mg_fire"), true)


func _fire_secondary() -> void:
	if is_fuel_depleted or is_in_water:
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
	v.role_tag = "FLAG CARRIER"
	v.hp = 180
	v.speed = 24.0
	v.accel = 18.0
	v.turn_rate = 165.0
	v.armor_class = DataTypes.ARMOR_FRAGILE
	v.armor_percent = 0.05
	v.water_speed_multiplier = DEFAULT_WATER_SPEED_MULTIPLIER
	v.vision_radius = 34.0
	v.can_carry_flag = true
	v.can_clear_mines = false
	v.fuel_max = 180.0
	v.fuel_drain_move_per_sec = 1.0
	v.fuel_drain_idle_per_sec = 0.0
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

	# Visual float pontoons shown only when Jeep is floating over deep water
	var pontoon_root := Node3D.new()
	pontoon_root.name = "WaterPontoonVisual"
	pontoon_root.visible = is_in_water
	var pontoon_mat := StandardMaterial3D.new()
	pontoon_mat.albedo_color = Color(0.95, 0.72, 0.18, 1.0)
	for side_x: float in [-1.18, 1.18]:
		var pod := MeshInstance3D.new()
		var pod_box := BoxMesh.new()
		pod_box.size = Vector3(0.42, 0.36, 3.3)
		pod.mesh = pod_box
		pod.position = Vector3(side_x, -0.22, 0.0)
		pod.material_override = pontoon_mat
		pontoon_root.add_child(pod)
	visual_root.add_child(pontoon_root)
