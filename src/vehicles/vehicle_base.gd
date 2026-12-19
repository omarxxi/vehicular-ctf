class_name VehicleBase
extends CharacterBody3D
## Base class for all Vehicular CTF units (Jeep, Tank, ASV, Helicopter, and Phase 2 units).
## Loads stats from DataRegistry (with safe headless fallback), configures Jolt collision
## layers from DataTypes, tracks hp/fuel/ammo, and strictly isolates visuals under VisualRoot.

const LOW_FUEL_THRESHOLD_RATIO: float = 0.25
const DEFAULT_GRAVITY: float = 24.0

@export var vehicle_id: StringName = &"jeep"
@export var team_id: int = DataTypes.TEAM_BLUE
@export var player_id: int = 0
@export var is_player_controlled: bool = false

var stats: DataTypes.VehicleData = null
var hp: float = 1.0
var hp_max: float = 1.0
var fuel: float = 100.0
var fuel_max: float = 100.0
var ammo_primary: int = 0
var ammo_primary_max: int = 0
var ammo_secondary: int = 0
var ammo_secondary_max: int = 0
var can_carry_flag: bool = false
var can_clear_mines: bool = false
var domain: StringName = DataTypes.DOMAIN_GROUND
var armor_class: StringName = DataTypes.ARMOR_FRAGILE
var armor_percent: float = 0.05
var water_speed_multiplier: float = 0.0
var structure_damage_multiplier: float = 1.0
var vision_radius: float = 24.0

## Phase 2 reserved hook for Submarine.
var submerged_state: bool = false

var is_destroyed: bool = false
var is_fuel_depleted: bool = false
var is_in_bay: bool = false
var is_on_resupply_bay: bool = false
var low_fuel_warned: bool = false

## External control inputs (used by AI bots or automated tests when is_player_controlled == false).
var external_move_input: Vector2 = Vector2.ZERO
var external_aim_dir: Vector3 = Vector3.ZERO
var external_fire_primary: bool = false
var external_fire_secondary: bool = false

var primary_cooldown_sec: float = 0.25
var secondary_cooldown_sec: float = 0.75
var _primary_timer: float = 0.0
var _secondary_timer: float = 0.0

signal bailout_requested(vehicle: VehicleBase)

var weapon_hardpoint: Marker3D = null
var interaction_area: Area3D = null
var headlight_spot: SpotLight3D = null
var aim_camera: Camera3D = null
var use_mouse_aim: bool = false
var headlights_enabled: bool = false
var rubble_speed_multiplier: float = 1.0
var wind_drift_vector: Vector3 = Vector3.ZERO
var _manual_aim_yaw: float = 0.0
var _has_manual_aim: bool = false


func _ready() -> void:
	floor_max_angle = deg_to_rad(42.0)
	add_to_group("vehicles")
	_ensure_canonical_nodes()
	load_vehicle_data(vehicle_id)
	if is_player_controlled:
		VehicleInput.ensure_actions_registered()


func load_vehicle_data(id: StringName = &"") -> void:
	if id != &"":
		vehicle_id = id

	var loaded: DataTypes.VehicleData = null
	if is_inside_tree():
		var registry: Node = get_node_or_null("/root/DataRegistry")
		if registry != null and registry.has_method("get_vehicle_data"):
			loaded = registry.call("get_vehicle_data", vehicle_id)

	stats = loaded if loaded != null else _build_fallback_stats()

	hp_max = float(maxi(1, stats.hp))
	hp = hp_max
	fuel_max = maxf(1.0, stats.fuel_max)
	fuel = fuel_max
	ammo_primary_max = maxi(0, stats.ammo_primary)
	ammo_primary = ammo_primary_max
	ammo_secondary_max = maxi(0, stats.ammo_secondary)
	ammo_secondary = ammo_secondary_max
	if stats.fire_cooldown_primary > 0.0:
		primary_cooldown_sec = stats.fire_cooldown_primary
	if stats.fire_cooldown_secondary > 0.0:
		secondary_cooldown_sec = stats.fire_cooldown_secondary
	can_carry_flag = stats.can_carry_flag
	can_clear_mines = stats.can_clear_mines
	domain = stats.domain if stats.domain != &"" else DataTypes.DOMAIN_GROUND
	armor_class = stats.armor_class if stats.armor_class != &"" else DataTypes.ARMOR_FRAGILE
	armor_percent = clampf(stats.armor_percent, 0.0, 0.90)
	water_speed_multiplier = clampf(stats.water_speed_multiplier, 0.0, 1.0)
	structure_damage_multiplier = stats.structure_damage_multiplier if stats.structure_damage_multiplier > 0.0 else 1.0
	vision_radius = stats.vision_radius if stats.vision_radius > 0.0 else 24.0

	is_destroyed = false
	is_fuel_depleted = false
	low_fuel_warned = false

	_configure_collision_layers()
	_rebuild_visual_root()
	configure_headlight_for_vehicle()


var active_camo_id: String = "default"
var active_sidegrade_modifiers: Dictionary = {}


func apply_progression_loadout(camo_def: Dictionary, sidegrade_mods: Dictionary) -> void:
	active_camo_id = str(camo_def.get("id", "default"))
	active_sidegrade_modifiers = sidegrade_mods.duplicate(true)

	# 1. Apply balanced tactical sidegrade modifiers (empty dict in STANDARD mode)
	if not active_sidegrade_modifiers.is_empty():
		var hp_mult: float = clampf(float(active_sidegrade_modifiers.get("hp_max_mult", 1.0)), 0.70, 1.30)
		var fuel_mult: float = clampf(float(active_sidegrade_modifiers.get("fuel_max_mult", 1.0)), 0.70, 1.40)
		var ap_mult: float = clampf(float(active_sidegrade_modifiers.get("ammo_primary_mult", 1.0)), 0.65, 1.40)
		var as_mult: float = clampf(float(active_sidegrade_modifiers.get("ammo_secondary_mult", 1.0)), 0.65, 1.60)
		var cd_mult: float = clampf(float(active_sidegrade_modifiers.get("primary_cooldown_mult", 1.0)), 0.75, 1.35)
		var struct_mult: float = clampf(float(active_sidegrade_modifiers.get("structure_damage_mult", 1.0)), 0.75, 1.35)
		var spd_mult: float = clampf(float(active_sidegrade_modifiers.get("speed_mult", 1.0)), 0.75, 1.25)
		var acc_mult: float = clampf(float(active_sidegrade_modifiers.get("accel_mult", 1.0)), 0.75, 1.25)

		hp_max = maxf(1.0, roundf(hp_max * hp_mult))
		hp = hp_max
		fuel_max = maxf(10.0, fuel_max * fuel_mult)
		fuel = fuel_max
		ammo_primary_max = maxi(1, int(roundf(float(ammo_primary_max) * ap_mult)))
		ammo_primary = ammo_primary_max
		ammo_secondary_max = maxi(0, int(roundf(float(ammo_secondary_max) * as_mult)))
		ammo_secondary = ammo_secondary_max
		primary_cooldown_sec = maxf(0.05, primary_cooldown_sec * cd_mult)
		structure_damage_multiplier *= struct_mult
		if stats != null:
			var cloned := DataTypes.VehicleData.new()
			cloned.id = stats.id
			cloned.display_name = stats.display_name
			cloned.hp = int(hp_max)
			cloned.speed = stats.speed * spd_mult
			cloned.accel = stats.accel * acc_mult
			cloned.turn_rate = stats.turn_rate
			cloned.turret_turn_rate = stats.turret_turn_rate
			cloned.armor_class = stats.armor_class
			cloned.armor_percent = stats.armor_percent
			cloned.can_carry_flag = stats.can_carry_flag
			cloned.can_clear_mines = stats.can_clear_mines
			cloned.fuel_max = fuel_max
			cloned.fuel_drain_move_per_sec = stats.fuel_drain_move_per_sec
			cloned.fuel_drain_idle_per_sec = stats.fuel_drain_idle_per_sec
			cloned.ammo_primary = ammo_primary_max
			cloned.ammo_secondary = ammo_secondary_max
			cloned.domain = stats.domain
			cloned.water_speed_multiplier = stats.water_speed_multiplier
			cloned.structure_damage_multiplier = structure_damage_multiplier
			cloned.vision_radius = stats.vision_radius
			cloned.fire_cooldown_primary = primary_cooldown_sec
			cloned.fire_cooldown_secondary = secondary_cooldown_sec
			cloned.visual_scene_path = stats.visual_scene_path
			cloned.sfx_keys = stats.sfx_keys.duplicate()
			stats = cloned

	# 2. Apply cosmetic camo livery strictly to VisualRoot materials (never touches physics/hitboxes)
	_apply_camo_to_visual_root(camo_def)


func _apply_camo_to_visual_root(camo_def: Dictionary) -> void:
	var blend: float = clampf(float(camo_def.get("blend", 0.0)), 0.0, 0.85)
	if blend <= 0.001:
		return
	var visual_root: Node3D = get_node_or_null("VisualRoot") as Node3D
	if visual_root == null:
		return
	var tint_arr: Variant = camo_def.get("tint", [1.0, 1.0, 1.0])
	var tint_col := Color.WHITE
	if tint_arr is Array and (tint_arr as Array).size() >= 3:
		tint_col = Color(float(tint_arr[0]), float(tint_arr[1]), float(tint_arr[2]), 1.0)
	var rough: float = clampf(float(camo_def.get("roughness", 0.65)), 0.05, 1.0)
	var metal: float = clampf(float(camo_def.get("metallic", 0.15)), 0.0, 1.0)
	_tint_visual_subtree(visual_root, tint_col, blend, rough, metal)


func _tint_visual_subtree(node: Node, tint_col: Color, blend: float, rough: float, metal: float) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override is StandardMaterial3D:
			var dup: StandardMaterial3D = (mi.material_override as StandardMaterial3D).duplicate()
			dup.albedo_color = dup.albedo_color.lerp(tint_col, blend)
			dup.roughness = rough
			dup.metallic = metal
			mi.material_override = dup
	elif node is CSGShape3D:
		var csg := node as CSGShape3D
		if csg.material is StandardMaterial3D:
			var dup2: StandardMaterial3D = (csg.material as StandardMaterial3D).duplicate()
			dup2.albedo_color = dup2.albedo_color.lerp(tint_col, blend)
			dup2.roughness = rough
			dup2.metallic = metal
			csg.material = dup2
	for child: Node in node.get_children():
		_tint_visual_subtree(child, tint_col, blend, rough, metal)


const DEPLOY_FIRE_LOCKOUT_SEC: float = 0.25

var _deploy_fire_lockout_timer: float = 0.0
var _require_fire_release: bool = false


func arm_deploy_fire_lockout(duration_sec: float = DEPLOY_FIRE_LOCKOUT_SEC) -> void:
	_deploy_fire_lockout_timer = maxf(_deploy_fire_lockout_timer, maxf(0.0, duration_sec))
	_require_fire_release = true


func is_fire_locked_out() -> bool:
	return _deploy_fire_lockout_timer > 0.0 or _require_fire_release


func _physics_process(delta: float) -> void:
	if is_destroyed or is_in_bay:
		return

	_primary_timer = maxf(0.0, _primary_timer - delta)
	_secondary_timer = maxf(0.0, _secondary_timer - delta)
	_deploy_fire_lockout_timer = maxf(0.0, _deploy_fire_lockout_timer - delta)

	var move_input: Vector2 = _read_move_input()
	var aim_dir: Vector3 = _read_aim_direction(delta)
	var wants_primary: bool = _read_fire_primary()
	var wants_secondary: bool = _read_fire_secondary()

	if _require_fire_release and not wants_primary and not wants_secondary:
		_require_fire_release = false

	_update_fuel(delta, move_input)
	_apply_movement(delta, move_input, aim_dir)
	_check_deep_water_sinking(delta)
	_tick_visual_animations_and_vfx(delta, move_input)

	if not is_fire_locked_out():
		if wants_primary and _primary_timer <= 0.0:
			try_fire_primary()
		elif wants_secondary and _secondary_timer <= 0.0:
			try_fire_secondary()

	if is_player_controlled:
		var hl_act: StringName = VehicleInput.get_player_action_name(player_id, &"toggle_headlights")
		if InputMap.has_action(hl_act) and Input.is_action_just_pressed(hl_act):
			toggle_headlights()
		var bail_act: StringName = VehicleInput.get_player_action_name(player_id, &"bailout")
		if InputMap.has_action(bail_act) and Input.is_action_just_pressed(bail_act):
			request_bailout()


func set_headlights(enabled: bool) -> void:
	headlights_enabled = enabled
	if headlight_spot != null and is_instance_valid(headlight_spot):
		headlight_spot.visible = headlights_enabled


func toggle_headlights() -> bool:
	set_headlights(not headlights_enabled)
	return headlights_enabled


func configure_headlight_for_vehicle(quality_tier: String = "Medium") -> void:
	if headlight_spot == null or not is_instance_valid(headlight_spot):
		return
	# Scale beam range & cone angle proportionally to each vehicle's vision_radius
	headlight_spot.spot_range = clampf(vision_radius * 1.15, 20.0, 44.0)
	if domain == DataTypes.DOMAIN_AIR:
		# Helicopter downward-forward searchlight cone
		headlight_spot.position = Vector3(0.0, -0.4, -1.6)
		headlight_spot.rotation_degrees = Vector3(-34.0, 0.0, 0.0)
		headlight_spot.spot_angle = 46.0
		headlight_spot.light_energy = 4.2
	elif vehicle_id == &"jeep":
		headlight_spot.position = Vector3(0.0, 0.85, -1.8)
		headlight_spot.rotation_degrees = Vector3(-10.0, 0.0, 0.0)
		headlight_spot.spot_angle = 42.0
		headlight_spot.light_energy = 3.8
	elif vehicle_id == &"asv":
		headlight_spot.position = Vector3(0.0, 0.95, -2.0)
		headlight_spot.rotation_degrees = Vector3(-14.0, 0.0, 0.0)
		headlight_spot.spot_angle = 28.0
		headlight_spot.light_energy = 3.2
	else:
		headlight_spot.position = Vector3(0.0, 0.90, -1.9)
		headlight_spot.rotation_degrees = Vector3(-12.0, 0.0, 0.0)
		headlight_spot.spot_angle = 34.0
		headlight_spot.light_energy = 3.5
	# Keep headlight shadows OFF on Low/Medium to protect FPS; allow on High only
	headlight_spot.shadow_enabled = (quality_tier == "High")
	headlight_spot.visible = headlights_enabled


func get_effective_vision_radius(weather_vision_mult: float = 1.0, is_night: bool = false) -> float:
	var base: float = vision_radius * clampf(weather_vision_mult, 0.5, 1.5)
	if is_inside_tree() and global_position.y >= 3.0 and domain == DataTypes.DOMAIN_GROUND:
		base *= 1.20
	if is_night:
		# Night mode tightens unlit ambient vision by 38% (0.62x); headlights restore forward reach
		var unlit: float = base * 0.62
		if headlights_enabled:
			return unlit + clampf(vision_radius * 0.42, 7.0, 15.0)
		return unlit
	return base


func request_bailout() -> void:
	if is_destroyed or is_in_bay:
		return
	bailout_requested.emit(self)


func try_fire_primary() -> bool:
	if is_destroyed or is_in_bay or is_fire_locked_out() or _primary_timer > 0.0:
		return false
	if ammo_primary <= 0:
		_primary_timer = primary_cooldown_sec
		_emit_sfx(&"weapon_dry_fire", true)
		return false
	ammo_primary -= 1
	_primary_timer = primary_cooldown_sec
	_barrel_recoil_offset = 0.55
	_fire_primary()
	return true


func try_fire_secondary() -> bool:
	if is_destroyed or is_in_bay or is_fire_locked_out() or _secondary_timer > 0.0:
		return false
	if ammo_secondary <= 0:
		_secondary_timer = secondary_cooldown_sec
		_emit_sfx(&"weapon_dry_fire", true)
		return false
	ammo_secondary -= 1
	_secondary_timer = secondary_cooldown_sec
	_fire_secondary()
	return true


func take_damage(amount: float, weapon_class: StringName = &"default", killer_id: int = -1) -> float:
	if is_destroyed or is_in_bay or amount <= 0.0:
		return 0.0

	var final_damage: float = compute_effective_damage(amount, weapon_class, armor_class, armor_percent)
	if final_damage <= 0.0:
		return 0.0

	hp = maxf(0.0, hp - final_damage)
	if hp <= 0.0:
		_destroy(killer_id)
	else:
		_emit_sfx(_get_sfx_key(&"hit", &"impact_light"), true)
	return final_damage


func refill(hp_delta: float, fuel_delta: float, ammo_p: int, ammo_s: int) -> bool:
	if is_destroyed:
		return false

	var changed: bool = false
	if hp_delta > 0.0 and hp < hp_max:
		hp = minf(hp_max, hp + hp_delta)
		changed = true
	if fuel_delta > 0.0 and fuel < fuel_max:
		fuel = minf(fuel_max, fuel + fuel_delta)
		changed = true
		if fuel > 0.0:
			is_fuel_depleted = false
		if fuel > fuel_max * LOW_FUEL_THRESHOLD_RATIO:
			low_fuel_warned = false
	if ammo_p > 0 and ammo_primary < ammo_primary_max:
		ammo_primary = mini(ammo_primary_max, ammo_primary + ammo_p)
		changed = true
	if ammo_s > 0 and ammo_secondary < ammo_secondary_max:
		ammo_secondary = mini(ammo_secondary_max, ammo_secondary + ammo_s)
		changed = true

	if changed:
		_emit_sfx(&"bay_resupply_tick", true)
	return changed


func request_bay_action(action: StringName) -> void:
	var events: Node = _get_game_events()
	if events != null and events.has_signal("vehicle_bay_requested"):
		events.emit_signal("vehicle_bay_requested", player_id, team_id, action)


static func compute_effective_damage(
	base_amount: float,
	weapon_class: StringName,
	target_armor_class: StringName,
	target_armor_percent: float = 0.0
) -> float:
	if base_amount <= 0.0:
		return 0.0
	var mult: float = get_damage_multiplier(weapon_class, target_armor_class)
	var mitigation: float = 1.0 - clampf(target_armor_percent, 0.0, 0.90)
	return base_amount * mult * mitigation


static func get_damage_multiplier(weapon_class: StringName, target_armor: StringName) -> float:
	match weapon_class:
		&"light_mg", &"autocannon":
			match target_armor:
				DataTypes.ARMOR_FRAGILE, DataTypes.ARMOR_LIGHT:
					return 1.0
				DataTypes.ARMOR_MEDIUM:
					return 0.55
				DataTypes.ARMOR_HEAVY:
					return 0.40
		&"tank_cannon", &"turret_ap":
			match target_armor:
				DataTypes.ARMOR_FRAGILE, DataTypes.ARMOR_LIGHT:
					return 1.25
				DataTypes.ARMOR_MEDIUM:
					return 1.0
				DataTypes.ARMOR_HEAVY:
					return 1.0
		&"turret_aa_missile":
			match target_armor:
				DataTypes.ARMOR_FRAGILE:
					return 1.0
				DataTypes.ARMOR_LIGHT:
					return 1.15
				DataTypes.ARMOR_MEDIUM:
					return 0.85
				DataTypes.ARMOR_HEAVY:
					return 0.75
		&"asv_mortar", &"breacher":
			match target_armor:
				DataTypes.ARMOR_FRAGILE:
					return 1.15
				DataTypes.ARMOR_LIGHT:
					return 0.50
				DataTypes.ARMOR_MEDIUM:
					return 1.0
				DataTypes.ARMOR_HEAVY:
					return 0.85
		&"micro_missile":
			match target_armor:
				DataTypes.ARMOR_FRAGILE:
					return 1.15
				DataTypes.ARMOR_LIGHT:
					return 0.75
				DataTypes.ARMOR_MEDIUM:
					return 0.85
				DataTypes.ARMOR_HEAVY:
					return 0.65
		&"landmine":
			match target_armor:
				DataTypes.ARMOR_FRAGILE:
					return 1.50
				DataTypes.ARMOR_LIGHT:
					return 0.0
				DataTypes.ARMOR_MEDIUM:
					return 1.0
				DataTypes.ARMOR_HEAVY:
					return 0.75
	return 1.0


## Virtual hooks overridden by vehicle subclasses.
func _apply_movement(delta: float, move_input: Vector2, _aim_dir: Vector3) -> void:
	if is_fuel_depleted:
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= DEFAULT_GRAVITY * delta
		move_and_slide()
		return

	var max_speed: float = (stats.speed if stats != null else 12.0) * clampf(rubble_speed_multiplier, 0.35, 1.0)
	var accel_rate: float = stats.accel if stats != null else 10.0
	var turn_deg: float = stats.turn_rate if stats != null else 120.0

	if absf(move_input.x) > 0.01:
		var turn_sign: float = -1.0 if move_input.y >= -0.05 else 1.0
		rotate_y(deg_to_rad(turn_deg) * move_input.x * turn_sign * delta)

	var forward: Vector3 = -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var target_vel: Vector3 = forward * (move_input.y * max_speed)
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	horiz = horiz.move_toward(target_vel, accel_rate * delta)
	velocity.x = horiz.x
	velocity.z = horiz.z

	if not is_on_floor():
		velocity.y -= DEFAULT_GRAVITY * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	move_and_slide()


func _fire_primary() -> void:
	pass


func _fire_secondary() -> void:
	pass


func _on_fuel_depleted() -> void:
	velocity.x = 0.0
	velocity.z = 0.0


func _build_fallback_stats() -> DataTypes.VehicleData:
	var v := DataTypes.VehicleData.new()
	v.id = vehicle_id
	v.display_name = String(vehicle_id).capitalize()
	v.phase = 1
	v.hp = 1
	v.speed = 15.0
	v.accel = 12.0
	v.turn_rate = 120.0
	v.armor_class = DataTypes.ARMOR_FRAGILE
	v.can_carry_flag = false
	v.can_clear_mines = false
	v.fuel_max = 100.0
	v.fuel_drain_move_per_sec = 1.5
	v.fuel_drain_idle_per_sec = 0.15
	v.ammo_primary = 50
	v.ammo_secondary = 5
	v.domain = DataTypes.DOMAIN_GROUND
	v.structure_damage_multiplier = 1.0
	return v


func _get_collider_size() -> Vector3:
	return Vector3(2.2, 1.4, 3.6)


func _populate_placeholder_visuals(visual_root: Node3D) -> void:
	var body_mesh := MeshInstance3D.new()
	body_mesh.name = "PlaceholderBody"
	var box := BoxMesh.new()
	box.size = _get_collider_size()
	body_mesh.mesh = box
	body_mesh.material_override = _make_team_material(team_id)
	visual_root.add_child(body_mesh)


func _update_fuel(delta: float, move_input: Vector2) -> void:
	if is_fuel_depleted or stats == null or is_in_bay or is_on_resupply_bay:
		return
	if delta <= 0.0:
		return

	var is_moving: bool = move_input.length_squared() > 0.01
	if not is_moving:
		return

	var drain_rate: float = maxf(0.0, stats.fuel_drain_move_per_sec)
	fuel = maxf(0.0, fuel - drain_rate * delta)

	if not low_fuel_warned and fuel <= fuel_max * LOW_FUEL_THRESHOLD_RATIO:
		low_fuel_warned = true
		_emit_sfx(&"ui_low_fuel_warning", false)

	if fuel <= 0.0:
		is_fuel_depleted = true
		_on_fuel_depleted()


func _destroy(killer_id: int = -1) -> void:
	if is_destroyed:
		return
	is_destroyed = true
	hp = 0.0
	velocity = Vector3.ZERO
	_emit_sfx(_get_sfx_key(&"destroy", &"explosion_medium"), true)
	_emit_unit_destroyed(killer_id)


func _spawn_projectile(params: Dictionary) -> Projectile:
	var proj := Projectile.new()
	var fire_dir: Vector3 = params.get("direction", -global_transform.basis.z)
	if fire_dir.length_squared() < 0.0001:
		fire_dir = -global_transform.basis.z
	fire_dir = fire_dir.normalized()

	var base_pos: Vector3 = weapon_hardpoint.global_position if weapon_hardpoint != null else global_position
	# Offset cleanly ahead of the muzzle (>= 1.6m) so the projectile starts well outside the shooter's AABB
	var spawn_pos: Vector3 = base_pos + fire_dir * 1.8
	# Cross-elevation pitch auto-solve: if a 3D target_pos is supplied (or an enemy unit sits along our aim
	# line on a different height tier), solve the 3D vector to target center-mass (+0.8m Y).
	# Otherwise keep same-elevation ground shots on the crisp flat combat plane (base_y + 1.2m).
	var is_ballistic: bool = float(params.get("gravity_scale", 0.0)) > 0.0
	var is_homing: bool = params.has("homing_target")
	if domain == DataTypes.DOMAIN_GROUND and not is_ballistic and not is_homing:
		var combat_y: float = 1.2 if global_position.y < 2.0 else (global_position.y + 1.2)
		var flat_dir := Vector3(fire_dir.x, 0.0, fire_dir.z)
		if flat_dir.length_squared() < 0.0001:
			flat_dir = -global_transform.basis.z
			flat_dir.y = 0.0
		flat_dir = flat_dir.normalized()
		spawn_pos = Vector3(base_pos.x, combat_y, base_pos.z) + flat_dir * 1.8

		var solved_target: Variant = params.get("target_pos", null)
		if solved_target == null:
			solved_target = _find_aligned_elevation_target(spawn_pos, flat_dir)
		if solved_target is Vector3:
			var t_pt: Vector3 = (solved_target as Vector3) + Vector3(0.0, 0.8, 0.0)
			if absf(t_pt.y - spawn_pos.y) > 0.65:
				fire_dir = (t_pt - spawn_pos).normalized()
			else:
				fire_dir = flat_dir
		else:
			fire_dir = flat_dir

	var merged: Dictionary = params.duplicate()
	merged["direction"] = fire_dir
	merged["owner_team_id"] = team_id
	merged["owner_player_id"] = player_id
	merged["owner_node_id"] = get_instance_id()
	merged["owner_node"] = self
	if not merged.has("structure_damage_multiplier"):
		merged["structure_damage_multiplier"] = structure_damage_multiplier

	var parent_node: Node = get_parent() if get_parent() != null else self
	parent_node.add_child(proj)
	proj.global_position = spawn_pos
	proj.configure(merged)
	_spawn_muzzle_flash(Vector3(base_pos.x, spawn_pos.y, base_pos.z), StringName(str(merged.get("weapon_class", "default"))))
	return proj


func _find_aligned_elevation_target(origin: Vector3, flat_dir: Vector3) -> Variant:
	if not is_inside_tree() or get_tree() == null or get_tree().root == null:
		return null
	var best_pos: Variant = null
	var best_dist: float = 95.0
	for node: Node in get_tree().get_nodes_in_group("vehicles"):
		if not (node is Node3D) or node == self or bool(node.get("is_destroyed")):
			continue
		var t_val: Variant = node.get("team_id")
		if t_val is int and int(t_val) == team_id and team_id != DataTypes.TEAM_NEUTRAL:
			continue
		var n_pos: Vector3 = (node as Node3D).global_position
		if absf(n_pos.y - global_position.y) < 1.5:
			continue
		var delta_xz := Vector3(n_pos.x - origin.x, 0.0, n_pos.z - origin.z)
		var dist: float = delta_xz.length()
		if dist < 2.0 or dist > best_dist:
			continue
		if delta_xz.normalized().dot(flat_dir) >= 0.94:
			best_dist = dist
			best_pos = n_pos
	return best_pos


func _spawn_muzzle_flash(world_pos: Vector3, weapon_class: StringName) -> void:
	if not is_inside_tree():
		return
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var flash_host := AutoFreeVFX.new()
	flash_host.name = &"MuzzleFlashVFX"
	flash_host.lifetime_sec = 0.07
	flash_host.position = world_pos
	var flash := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	var rad: float = 0.72 if weapon_class in [&"tank_cannon", &"asv_mortar", &"micro_missile"] else 0.38
	sphere.radius = rad
	sphere.height = rad * 2.0
	flash.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.90, 0.45, 0.92)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.78, 0.25, 1.0)
	mat.emission_energy_multiplier = 4.0
	flash.material_override = mat
	flash_host.add_child(flash)
	parent_node.add_child(flash_host)


func _check_deep_water_sinking(delta: float) -> void:
	if is_destroyed or domain != DataTypes.DOMAIN_GROUND or water_speed_multiplier > 0.0:
		return
	if not is_inside_tree() or delta <= 0.0:
		return
	var probe: RayCast3D = get_node_or_null("DeepWaterSinkProbe") as RayCast3D
	if probe == null:
		return
	probe.force_raycast_update()
	if probe.is_colliding():
		# Check if a bridge or shallow_water ford floor (LAYER_TERRAIN_GROUND) is underneath first
		var ground_probe: RayCast3D = get_node_or_null("GroundSupportProbe") as RayCast3D
		if ground_probe != null:
			ground_probe.force_raycast_update()
			if ground_probe.is_colliding():
				return
		# Non-Jeep ground units (Tank, ASV) entering unsupported deep water sink instantly -> Skull & Laugh
		hp = 0.0
		velocity.y = -4.0
		_destroy(-1)


func _ensure_canonical_nodes() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var box := BoxShape3D.new()
		box.size = _get_collider_size()
		col.shape = box
		add_child(col)

	if get_node_or_null("DeepWaterSinkProbe") == null:
		var sink_probe := RayCast3D.new()
		sink_probe.name = "DeepWaterSinkProbe"
		sink_probe.position = Vector3(0.0, 0.8, 0.0)
		sink_probe.target_position = Vector3(0.0, -4.0, 0.0)
		sink_probe.collision_mask = 1 << (DataTypes.LAYER_WATER_SURFACE - 1)
		sink_probe.enabled = true
		add_child(sink_probe)

	if get_node_or_null("GroundSupportProbe") == null:
		var g_probe := RayCast3D.new()
		g_probe.name = "GroundSupportProbe"
		g_probe.position = Vector3(0.0, 0.8, 0.0)
		g_probe.target_position = Vector3(0.0, -2.2, 0.0)
		g_probe.collision_mask = 1 << (DataTypes.LAYER_TERRAIN_GROUND - 1)
		g_probe.enabled = true
		add_child(g_probe)

	var existing_hp: Node = get_node_or_null("WeaponHardpoint")
	if existing_hp is Marker3D:
		weapon_hardpoint = existing_hp as Marker3D
	else:
		weapon_hardpoint = Marker3D.new()
		weapon_hardpoint.name = "WeaponHardpoint"
		weapon_hardpoint.position = Vector3(0.0, 0.5, -2.1)
		add_child(weapon_hardpoint)

	var existing_area: Node = get_node_or_null("InteractionArea")
	if existing_area is Area3D:
		interaction_area = existing_area as Area3D
	else:
		interaction_area = Area3D.new()
		interaction_area.name = "InteractionArea"
		var area_col := CollisionShape3D.new()
		area_col.name = "InteractionShape"
		var area_box := BoxShape3D.new()
		area_box.size = _get_collider_size() * 1.15
		area_col.shape = area_box
		interaction_area.add_child(area_col)
		add_child(interaction_area)

	var existing_hl: Node = get_node_or_null("HeadlightSpot")
	if existing_hl is SpotLight3D:
		headlight_spot = existing_hl as SpotLight3D
	else:
		headlight_spot = SpotLight3D.new()
		headlight_spot.name = "HeadlightSpot"
		headlight_spot.position = Vector3(0.0, 0.85, -1.8)
		headlight_spot.rotation_degrees = Vector3(-12.0, 0.0, 0.0)
		headlight_spot.light_color = Color(1.0, 0.96, 0.84, 1.0)
		headlight_spot.light_energy = 3.2
		headlight_spot.spot_range = 32.0
		headlight_spot.spot_angle = 36.0
		headlight_spot.shadow_enabled = false
		headlight_spot.visible = headlights_enabled
		add_child(headlight_spot)

	if get_node_or_null("VisualRoot") == null:
		var vr := Node3D.new()
		vr.name = "VisualRoot"
		add_child(vr)


func _configure_collision_layers() -> void:
	collision_layer = 0
	collision_mask = 0

	match domain:
		DataTypes.DOMAIN_AIR:
			set_collision_layer_value(DataTypes.LAYER_AIR_VEHICLES, true)
			set_collision_mask_value(DataTypes.LAYER_WALLS_STRUCTURES, true)
			set_collision_mask_value(DataTypes.LAYER_AIR_VEHICLES, true)
		DataTypes.DOMAIN_WATER:
			set_collision_layer_value(DataTypes.LAYER_WATER_VEHICLES, true)
			set_collision_mask_value(DataTypes.LAYER_TERRAIN_GROUND, true)
			set_collision_mask_value(DataTypes.LAYER_WALLS_STRUCTURES, true)
			set_collision_mask_value(DataTypes.LAYER_WATER_VEHICLES, true)
		_:
			set_collision_layer_value(DataTypes.LAYER_GROUND_VEHICLES, true)
			set_collision_mask_value(DataTypes.LAYER_TERRAIN_GROUND, true)
			set_collision_mask_value(DataTypes.LAYER_WALLS_STRUCTURES, true)
			# No horizontal water barrier walls: deep water is detected by DeepWaterSinkProbe / WaterProbeRay
			set_collision_mask_value(DataTypes.LAYER_WATER_SURFACE, false)
			set_collision_mask_value(DataTypes.LAYER_GROUND_VEHICLES, true)
			set_collision_mask_value(DataTypes.LAYER_MINES, true)

	if interaction_area != null:
		interaction_area.collision_layer = collision_layer
		interaction_area.collision_mask = 0
		interaction_area.set_collision_mask_value(DataTypes.LAYER_TRIGGERS, true)
		if domain == DataTypes.DOMAIN_GROUND:
			interaction_area.set_collision_mask_value(DataTypes.LAYER_MINES, true)


var _visual_model: Node3D = null
var _barrel_recoil_offset: float = 0.0
var _dust_vfx_timer: float = 0.0
var _damage_vfx_timer: float = 0.0


func _rebuild_visual_root() -> void:
	var visual_root: Node3D = get_node_or_null("VisualRoot") as Node3D
	if visual_root == null:
		return

	for child: Node in visual_root.get_children():
		child.queue_free()
	_visual_model = null

	if stats != null and stats.visual_scene_path != "" and ResourceLoader.exists(stats.visual_scene_path):
		var packed: Resource = ResourceLoader.load(stats.visual_scene_path)
		if packed is PackedScene:
			var inst: Node = (packed as PackedScene).instantiate()
			visual_root.add_child(inst)
			if inst is Node3D:
				_visual_model = inst as Node3D
			return

	var manifest_vis: Node3D = VisualManifest.instantiate_visual(vehicle_id, team_id)
	if manifest_vis != null:
		visual_root.add_child(manifest_vis)
		_visual_model = manifest_vis
		return

	_populate_placeholder_visuals(visual_root)


func _tick_visual_animations_and_vfx(delta: float, move_input: Vector2) -> void:
	if _visual_model != null and is_instance_valid(_visual_model):
		var horiz_spd: float = Vector2(velocity.x, velocity.z).length()
		# Spin wheels on Jeep / ASV
		for w_name: String in ["WheelFL", "WheelFR", "WheelRL", "WheelRR", "WheelL1", "WheelL2", "WheelL3", "WheelR1", "WheelR2", "WheelR3"]:
			var w: Node3D = _visual_model.get_node_or_null(w_name) as Node3D
			if w != null:
				w.rotate_x(-horiz_spd * delta * 1.4)
				if w_name == "WheelFL" or w_name == "WheelFR":
					w.rotation.y = lerpf(w.rotation.y, clampf(-move_input.x * 0.42, -0.45, 0.45), clampf(delta * 10.0, 0.0, 1.0))

		# Spin Helicopter rotors
		var m_rotor: Node3D = _visual_model.get_node_or_null("MainRotor") as Node3D
		if m_rotor != null:
			m_rotor.rotate_y(delta * 26.0)
		var t_rotor: Node3D = _visual_model.get_node_or_null("TailRotor") as Node3D
		if t_rotor != null:
			t_rotor.rotate_x(delta * 38.0)

		# Sync Tank visual turret & recover barrel recoil
		var v_turret: Node3D = _visual_model.get_node_or_null("VisualTurret") as Node3D
		if v_turret != null:
			var tp: Node3D = get_node_or_null("TurretPivot") as Node3D
			if tp != null:
				v_turret.rotation.y = tp.rotation.y
			var barrel: Node3D = v_turret.get_node_or_null("BarrelMesh") as Node3D
			if barrel != null:
				_barrel_recoil_offset = move_toward(_barrel_recoil_offset, 0.0, delta * 2.4)
				barrel.position.z = -2.35 + _barrel_recoil_offset

	# Lightweight moving dust / heli downwash wake puffs
	if not is_inside_tree() or get_parent() == null:
		return
	var speed_sq: float = velocity.x * velocity.x + velocity.z * velocity.z
	if speed_sq > 9.0 or domain == DataTypes.DOMAIN_AIR:
		_dust_vfx_timer += delta
		if _dust_vfx_timer >= 0.24:
			_dust_vfx_timer = 0.0
			var puff_pos: Vector3 = global_position + global_transform.basis.z * 1.8
			puff_pos.y = 0.35 if domain == DataTypes.DOMAIN_GROUND else maxf(0.35, global_position.y - 4.8)
			_spawn_lightweight_puff(puff_pos, Color(0.72, 0.66, 0.56, 0.42), 0.55, 0.38)

	# Damage smoke (< 50% HP) & sparks (< 25% HP)
	var ratio: float = hp / maxf(1.0, hp_max)
	if ratio < 0.50:
		_damage_vfx_timer += delta
		if _damage_vfx_timer >= (0.24 if ratio < 0.25 else 0.42):
			_damage_vfx_timer = 0.0
			var smoke_col: Color = Color(0.95, 0.44, 0.14, 0.72) if ratio < 0.25 else Color(0.18, 0.18, 0.20, 0.55)
			_spawn_lightweight_puff(global_position + Vector3(0.0, 1.5, 0.0), smoke_col, 0.52, 0.55)


func _spawn_lightweight_puff(world_pos: Vector3, col: Color, radius: float, life_sec: float) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var host := AutoFreeVFX.new()
	host.lifetime_sec = life_sec
	host.position = world_pos
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	sph.radial_segments = 8
	sph.rings = 4
	mi.mesh = sph
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	host.add_child(mi)
	parent_node.add_child(host)


func _make_team_material(tid: int, shade: float = 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var base_color: Color = Color(0.55, 0.58, 0.62)
	if tid == DataTypes.TEAM_BLUE:
		base_color = Color(0.16, 0.45, 0.92)
	elif tid == DataTypes.TEAM_RED:
		base_color = Color(0.90, 0.22, 0.18)
	mat.albedo_color = Color(
		clampf(base_color.r * shade, 0.0, 1.0),
		clampf(base_color.g * shade, 0.0, 1.0),
		clampf(base_color.b * shade, 0.0, 1.0)
	)
	return mat


func _read_move_input() -> Vector2:
	if is_player_controlled:
		return VehicleInput.get_move_vector(player_id)
	return external_move_input


func _read_aim_direction(delta: float = 0.016) -> Vector3:
	if is_player_controlled:
		# 1. Gamepad right-stick 2D vector (when Y-axis is also active or strong 2D stick deflection)
		var stick: Vector2 = VehicleInput.get_aim_stick_vector(player_id)
		var rot_axis: float = VehicleInput.get_turret_rotate_axis(player_id)
		if absf(stick.y) > 0.15 and stick.length_squared() > 0.04:
			var s_dir := Vector3(stick.x, 0.0, stick.y).normalized()
			_manual_aim_yaw = atan2(-s_dir.x, -s_dir.z)
			_has_manual_aim = true
			return s_dir

		# 2. Keyboard turret/heading rotation (P1: Q/E, P2: Num7/Num9 or [/])
		if absf(rot_axis) > 0.05:
			if not _has_manual_aim:
				_manual_aim_yaw = global_rotation.y
				_has_manual_aim = true
			var rot_speed_deg: float = stats.turret_turn_rate if (stats != null and stats.turret_turn_rate > 0.0) else 180.0
			_manual_aim_yaw -= deg_to_rad(rot_speed_deg) * rot_axis * delta
			return Vector3(-sin(_manual_aim_yaw), 0.0, -cos(_manual_aim_yaw)).normalized()

		# 3. 1P KB/M Mouse Aim raycast onto horizontal plane
		if use_mouse_aim and aim_camera != null and is_instance_valid(aim_camera) and is_inside_tree():
			var vp: Viewport = aim_camera.get_viewport()
			if vp != null:
				var mouse_pos: Vector2 = vp.get_mouse_position()
				var mouse_dir: Vector3 = VehicleInput.compute_mouse_aim_direction(aim_camera, global_position, mouse_pos, global_position.y)
				if mouse_dir.length_squared() > 0.001:
					_manual_aim_yaw = atan2(-mouse_dir.x, -mouse_dir.z)
					_has_manual_aim = true
					return mouse_dir

		if _has_manual_aim:
			return Vector3(-sin(_manual_aim_yaw), 0.0, -cos(_manual_aim_yaw)).normalized()

	if external_aim_dir.length_squared() > 0.0001:
		return external_aim_dir.normalized()
	var fwd: Vector3 = -global_transform.basis.z
	fwd.y = 0.0
	return fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD


func _read_fire_primary() -> bool:
	if is_player_controlled:
		return VehicleInput.is_action_pressed_for_player(player_id, &"fire_primary")
	return external_fire_primary


func _read_fire_secondary() -> bool:
	if is_player_controlled:
		return VehicleInput.is_action_pressed_for_player(player_id, &"fire_secondary")
	return external_fire_secondary


func _get_sfx_key(action_name: StringName, fallback: StringName) -> StringName:
	if stats != null and stats.sfx_keys.has(String(action_name)):
		return StringName(str(stats.sfx_keys[String(action_name)]))
	return fallback


func _get_game_events() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameEvents")


func _emit_sfx(event_key: StringName, is_spatial: bool = true) -> void:
	var events: Node = _get_game_events()
	if events != null and events.has_signal("sfx_requested"):
		events.emit_signal("sfx_requested", event_key, global_position, is_spatial)


func _emit_unit_destroyed(killer_id: int = -1) -> void:
	var events: Node = _get_game_events()
	if events != null and events.has_signal("unit_destroyed"):
		events.emit_signal("unit_destroyed", get_instance_id(), team_id, vehicle_id, killer_id, global_position)
