class_name InfantryUnit
extends CharacterBody3D
## Lightweight data-driven infantry unit (Milestone 3 — Living Battlefield).
## Supports 5 archetypes from res://data/infantry.json:
## rifleman, heavy, at_trooper, aa_trooper, defensive.
## Strictly decoupled: visual placeholders live under VisualRoot; audio routes through GameEvents.

signal destroyed(unit: InfantryUnit, killer_id: int)

const INFANTRY_DATA_PATH: String = "res://data/infantry.json"
const VALID_ARCHETYPES: Array[StringName] = [
	&"rifleman",
	&"heavy",
	&"at_trooper",
	&"aa_trooper",
	&"defensive",
]

@export var archetype_id: StringName = &"rifleman"
@export var team_id: int = DataTypes.TEAM_NEUTRAL
@export var patrol_radius_m: float = 8.0

var display_name: String = "Rifleman"
var hp_max: float = 45.0
var hp: float = 45.0
var speed: float = 6.8
var range_m: float = 34.0
var vision_radius: float = 26.0
var fire_rate_per_sec: float = 2.2
var damage_per_shot: float = 14.0
var projectile_speed: float = 66.0
var weapon_class: StringName = &"light_mg"
var target_domain: StringName = &"ground"
var homing: bool = false
var homing_turn_rate_deg: float = 170.0
var archetype_color: Color = Color(0.35, 0.72, 0.42, 1.0)

var armor_class: StringName = DataTypes.ARMOR_FRAGILE
var armor_percent: float = 0.0
var domain: StringName = DataTypes.DOMAIN_GROUND
var can_carry_flag: bool = false
var is_destroyed: bool = false
var guard_origin: Vector3 = Vector3.ZERO
var last_fired_projectile: Projectile = null

var _fire_cooldown: float = 0.0
var _scan_timer: float = 0.0
var _cached_target: Node3D = null
var _patrol_angle: float = 0.0
var _visual_root: Node3D = null

static var _spec_cache: Dictionary = {}


static func load_all_archetypes() -> Dictionary:
	if not _spec_cache.is_empty():
		return _spec_cache
	if FileAccess.file_exists(INFANTRY_DATA_PATH):
		var text: String = FileAccess.get_file_as_string(INFANTRY_DATA_PATH)
		var json := JSON.new()
		if json.parse(text) == OK and json.data is Dictionary:
			_spec_cache = json.data as Dictionary
	return _spec_cache


func _ready() -> void:
	collision_layer = 0
	set_collision_layer_value(DataTypes.LAYER_GROUND_VEHICLES, true)
	collision_mask = 0
	set_collision_mask_value(DataTypes.LAYER_TERRAIN_GROUND, true)
	set_collision_mask_value(DataTypes.LAYER_WALLS_STRUCTURES, true)
	add_to_group("infantry")
	add_to_group("infantry_units")
	_ensure_nodes()
	if guard_origin == Vector3.ZERO:
		guard_origin = global_position if is_inside_tree() else position
	_apply_archetype_spec(archetype_id)


func configure(p_archetype_id: StringName, p_team_id: int, p_spawn_pos: Vector3) -> void:
	archetype_id = p_archetype_id if VALID_ARCHETYPES.has(p_archetype_id) else &"rifleman"
	team_id = p_team_id
	guard_origin = p_spawn_pos
	if is_inside_tree():
		global_position = p_spawn_pos
	else:
		position = p_spawn_pos
	is_destroyed = false
	_apply_archetype_spec(archetype_id)


func _apply_archetype_spec(p_arch: StringName) -> void:
	var all_specs: Dictionary = load_all_archetypes()
	var spec: Dictionary = all_specs.get(String(p_arch), {}) as Dictionary
	display_name = str(spec.get("display_name", "Rifleman"))
	hp_max = maxf(1.0, float(spec.get("hp", 45.0)))
	hp = hp_max
	speed = maxf(1.0, float(spec.get("speed", 6.8)))
	range_m = maxf(10.0, float(spec.get("range_m", 34.0)))
	vision_radius = maxf(10.0, float(spec.get("vision_radius", 26.0)))
	fire_rate_per_sec = maxf(0.2, float(spec.get("fire_rate_per_sec", 2.2)))
	damage_per_shot = maxf(1.0, float(spec.get("damage_per_shot", 14.0)))
	projectile_speed = maxf(20.0, float(spec.get("projectile_speed", 66.0)))
	weapon_class = StringName(str(spec.get("weapon_class", "light_mg")))
	target_domain = StringName(str(spec.get("target_domain", "ground")))
	homing = bool(spec.get("homing", false))
	homing_turn_rate_deg = float(spec.get("homing_turn_rate_deg", 170.0))
	var col_arr: Variant = spec.get("color", [0.35, 0.72, 0.42])
	if col_arr is Array and (col_arr as Array).size() >= 3:
		var arr: Array = col_arr as Array
		archetype_color = Color(float(arr[0]), float(arr[1]), float(arr[2]), 1.0)
	_rebuild_visuals()


func _physics_process(delta: float) -> void:
	if is_destroyed:
		return

	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	_scan_timer = maxf(0.0, _scan_timer - delta)
	if _scan_timer <= 0.0 or not can_target_unit(_cached_target):
		_scan_timer = 0.20
		_cached_target = _find_nearest_enemy()
	var target: Node3D = _cached_target
	if target != null:
		velocity.x = 0.0
		velocity.z = 0.0
		var look_vec: Vector3 = target.global_position - global_position
		look_vec.y = 0.0
		if look_vec.length_squared() > 0.01:
			rotation.y = atan2(-look_vec.x, -look_vec.z)
		if _fire_cooldown <= 0.0:
			fire_at_target(target)
	else:
		# Lightweight guard patrol orbit around guard_origin
		_patrol_angle += delta * 0.45
		var patrol_pt: Vector3 = guard_origin + Vector3(cos(_patrol_angle) * patrol_radius_m, 0.0, sin(_patrol_angle) * patrol_radius_m)
		var to_pt: Vector3 = patrol_pt - global_position
		to_pt.y = 0.0
		if to_pt.length() > 1.2:
			var dir: Vector3 = to_pt.normalized()
			velocity.x = dir.x * speed * 0.55
			velocity.z = dir.z * speed * 0.55
			rotation.y = atan2(-dir.x, -dir.z)
		else:
			velocity.x = 0.0
			velocity.z = 0.0

	if not is_on_floor():
		velocity.y -= 18.0 * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	move_and_slide()


func can_target_unit(unit: Object) -> bool:
	if is_destroyed or unit == null or not is_instance_valid(unit):
		return false
	if bool(unit.get("is_destroyed")):
		return false
	var t_val: Variant = unit.get("team_id")
	if not (t_val is int):
		return false
	var target_team: int = int(t_val)
	if target_team == DataTypes.TEAM_NEUTRAL or target_team == team_id:
		return false
	var raw_dom: Variant = unit.get("domain")
	var dom: StringName = StringName(str(raw_dom)) if raw_dom != null and str(raw_dom) != "" else DataTypes.DOMAIN_GROUND
	if target_domain == &"ground" and dom != DataTypes.DOMAIN_GROUND:
		return false
	if target_domain == &"air" and dom != DataTypes.DOMAIN_AIR:
		return false
	if unit is Node3D and is_inside_tree() and (unit as Node3D).is_inside_tree():
		if global_position.distance_to((unit as Node3D).global_position) > range_m:
			return false
	return true


func fire_at_target(target: Node3D) -> Projectile:
	if is_destroyed or target == null or not is_instance_valid(target):
		return null
	_fire_cooldown = 1.0 / maxf(0.2, fire_rate_per_sec)

	var raw_dom: Variant = target.get("domain")
	var is_air_target: bool = raw_dom != null and StringName(str(raw_dom)) == DataTypes.DOMAIN_AIR
	var use_homing: bool = homing and is_air_target

	var muzzle_pos: Vector3 = Vector3(global_position.x, 1.2, global_position.z)
	var target_pos: Vector3 = target.global_position
	if not use_homing:
		target_pos.y = 1.2
	var aim_dir: Vector3 = target_pos - muzzle_pos
	if aim_dir.length_squared() < 0.0001:
		aim_dir = -global_transform.basis.z
		aim_dir.y = 0.0
	aim_dir = aim_dir.normalized()

	var proj := Projectile.new()
	var parent_node: Node = get_parent() if get_parent() != null else self
	parent_node.add_child(proj)
	proj.global_position = muzzle_pos + aim_dir * 1.4
	var params: Dictionary = {
		"direction": aim_dir,
		"speed": projectile_speed,
		"damage": damage_per_shot,
		"weapon_class": weapon_class,
		"structure_damage_multiplier": 0.35,
		"owner_team_id": team_id,
		"owner_player_id": -1,
		"owner_node_id": get_instance_id(),
		"owner_node": self,
		"can_clear_mines": false,
		"max_lifetime": 2.0,
		"impact_sfx_key": &"impact_light",
	}
	if use_homing:
		params["homing_target"] = target
		params["homing_turn_rate_deg"] = homing_turn_rate_deg
	proj.configure(params)
	last_fired_projectile = proj

	var events: Node = _get_game_events()
	if events != null and events.has_signal(&"sfx_requested"):
		events.emit_signal(&"sfx_requested", &"jeep_mg_fire", global_position, true)
	return proj


func take_damage(amount: float, p_weapon_class: StringName = &"default", killer_id: int = -1) -> float:
	if is_destroyed or amount <= 0.0:
		return 0.0
	var eff: float = VehicleBase.compute_effective_damage(amount, p_weapon_class, armor_class, armor_percent)
	hp = maxf(0.0, hp - eff)
	if hp <= 0.0:
		_destroy(killer_id)
	return eff


func _destroy(killer_id: int) -> void:
	if is_destroyed:
		return
	is_destroyed = true
	hp = 0.0
	collision_layer = 0
	collision_mask = 0
	if _visual_root != null:
		_visual_root.visible = false
	destroyed.emit(self, killer_id)
	var events: Node = _get_game_events()
	if events != null and events.has_signal(&"sfx_requested"):
		events.emit_signal(&"sfx_requested", &"impact_light", global_position, true)
	queue_free()


## Cached O(N_units) group lookup instead of recursive get_children() tree traversal.
func _find_nearest_enemy() -> Node3D:
	if not is_inside_tree() or get_tree() == null:
		return null
	var best: Node3D = null
	var best_dist_sq: float = range_m * range_m
	for group_name: String in ["vehicles", "drivers"]:
		for node: Node in get_tree().get_nodes_in_group(group_name):
			if node is Node3D and can_target_unit(node):
				var d_sq: float = global_position.distance_squared_to((node as Node3D).global_position)
				if d_sq <= best_dist_sq:
					best_dist_sq = d_sq
					best = node as Node3D
	return best


func _ensure_nodes() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.55
		cap.height = 1.9
		col.shape = cap
		col.position = Vector3(0.0, 0.95, 0.0)
		add_child(col)
	if get_node_or_null("VisualRoot") == null:
		_visual_root = Node3D.new()
		_visual_root.name = "VisualRoot"
		add_child(_visual_root)
	else:
		_visual_root = get_node("VisualRoot") as Node3D


func _rebuild_visuals() -> void:
	if _visual_root == null:
		return
	for child: Node in _visual_root.get_children():
		child.queue_free()

	var body := MeshInstance3D.new()
	body.name = "InfantryBody"
	var cap_mesh := CapsuleMesh.new()
	cap_mesh.radius = 0.42
	cap_mesh.height = 1.65
	body.mesh = cap_mesh
	body.position = Vector3(0.0, 0.9, 0.0)
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = _get_team_tinted_color()
	body.material_override = body_mat
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(body)

	var weapon := MeshInstance3D.new()
	weapon.name = "InfantryWeapon"
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(0.18, 0.18, 1.15)
	weapon.mesh = box_mesh
	weapon.position = Vector3(0.32, 1.15, -0.45)
	var w_mat := StandardMaterial3D.new()
	w_mat.albedo_color = archetype_color
	weapon.material_override = w_mat
	weapon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(weapon)


func _get_team_tinted_color() -> Color:
	if team_id == DataTypes.TEAM_BLUE:
		return Color(0.22, 0.52, 0.94, 1.0).lerp(archetype_color, 0.30)
	if team_id == DataTypes.TEAM_RED:
		return Color(0.90, 0.25, 0.22, 1.0).lerp(archetype_color, 0.30)
	return archetype_color


func _get_game_events() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameEvents")
