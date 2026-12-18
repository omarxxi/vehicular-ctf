class_name BaseTurret
extends DestructibleStructure
## Automated base defense turret supporting anti_ground, anti_air, and dual targeting.

const TURRET_DATA_PATH: String = "res://data/turrets.json"
const TURRET_ANTI_GROUND: StringName = &"anti_ground"
const TURRET_ANTI_AIR: StringName = &"anti_air"
const TURRET_DUAL: StringName = &"dual"

signal target_acquired(target: Object)
signal fired(target: Object, damage: float)

@export var turret_type: StringName = TURRET_DUAL
@export var range_m: float = 42.0
@export var fire_rate_per_sec: float = 2.0
@export var damage_per_shot: float = 18.0
@export var projectile_speed: float = 68.0
@export var weapon_class: StringName = &"autocannon"
@export var turn_speed_deg: float = 135.0

var current_target: Object = null
var last_fired_projectile: Projectile = null
var _fire_cooldown: float = 0.0
var _tracked_bodies: Array[Node3D] = []
var _detection_area: Area3D = null

static var _turret_stats_cache: Dictionary = {}


func _ready() -> void:
	super._ready()
	structure_type = &"turret"
	_setup_detection_area()


func configure_turret(
	p_turret_id: StringName,
	p_team_id: int,
	p_turret_type: StringName,
	p_hp: int,
	p_range_m: float
) -> void:
	turret_type = p_turret_type
	var spec: Dictionary = _get_turret_spec(turret_type)
	var spec_hp: int = int(spec.get("hp", 1000))
	var eff_hp: int = maxi(spec_hp, p_hp)
	configure(p_turret_id, &"turret", p_team_id, eff_hp, false)
	var spec_range: float = float(spec.get("range_m", 70.0))
	range_m = maxf(spec_range, p_range_m)
	fire_rate_per_sec = maxf(0.2, float(spec.get("fire_rate_per_sec", 2.2)))
	damage_per_shot = maxf(1.0, float(spec.get("damage_per_shot", 48.0)))
	projectile_speed = maxf(20.0, float(spec.get("projectile_speed", 74.0)))
	weapon_class = StringName(str(spec.get("weapon_class", "autocannon")))
	turn_speed_deg = maxf(30.0, float(spec.get("turn_speed_deg", 150.0)))
	_update_detection_radius()


func can_target_domain(domain: StringName) -> bool:
	match turret_type:
		TURRET_ANTI_GROUND:
			return domain == DataTypes.DOMAIN_GROUND
		TURRET_ANTI_AIR:
			return domain == DataTypes.DOMAIN_AIR
		TURRET_DUAL:
			return domain == DataTypes.DOMAIN_GROUND or domain == DataTypes.DOMAIN_AIR
		_:
			return false


func can_target_unit(unit: Object) -> bool:
	if is_destroyed or unit == null or not is_instance_valid(unit):
		return false

	var unit_team: Variant = unit.get("team_id")
	if not (unit_team is int):
		return false
	var target_team: int = int(unit_team)
	if target_team == DataTypes.TEAM_NEUTRAL or target_team == team_id:
		return false

	var unit_hp: Variant = unit.get("hp")
	if (unit_hp is int or unit_hp is float) and float(unit_hp) <= 0.0:
		return false

	var raw_domain: Variant = unit.get("domain")
	var unit_domain: StringName = DataTypes.DOMAIN_GROUND
	if raw_domain != null and str(raw_domain) != "":
		unit_domain = StringName(str(raw_domain))
	if not can_target_domain(unit_domain):
		return false

	if unit is Node3D and is_inside_tree() and (unit as Node3D).is_inside_tree():
		var dist: float = global_position.distance_to((unit as Node3D).global_position)
		if dist > range_m:
			return false

	return true


func select_target(candidates: Array) -> Object:
	var best_target: Object = null
	var best_dist_sq: float = INF
	var use_distance: bool = is_inside_tree()

	for candidate: Variant in candidates:
		if not (candidate is Object):
			continue
		var obj: Object = candidate as Object
		if not can_target_unit(obj):
			continue
		if use_distance and obj is Node3D and (obj as Node3D).is_inside_tree():
			var d_sq: float = global_position.distance_squared_to((obj as Node3D).global_position)
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best_target = obj
		elif best_target == null:
			best_target = obj

	return best_target


func _physics_process(delta: float) -> void:
	if is_destroyed:
		current_target = null
		return

	_prune_tracked_bodies()
	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)

	if not can_target_unit(current_target):
		current_target = select_target(_tracked_bodies)
		if current_target == null:
			current_target = select_target(_scan_scene_vehicles())
		if current_target != null:
			target_acquired.emit(current_target)

	if current_target == null:
		return

	_aim_toward_target(delta)
	if _fire_cooldown <= 0.0 and _has_clear_line_of_sight(current_target):
		_fire_at_target(current_target)


func _has_clear_line_of_sight(target: Object) -> bool:
	if not (target is Node3D) or not is_inside_tree() or get_world_3d() == null:
		return true
	var dss: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if dss == null:
		return true
	var pivot: Node3D = get_node_or_null("TurretPivot") as Node3D
	var origin: Vector3 = pivot.global_position if pivot != null else (global_position + Vector3(0.0, 2.4, 0.0))
	var target_pt: Vector3 = (target as Node3D).global_position + Vector3(0.0, 0.8, 0.0)
	if origin.distance_squared_to(target_pt) < 4.0:
		return true
	var query := PhysicsRayQueryParameters3D.create(origin, target_pt, 1 << (DataTypes.LAYER_WALLS_STRUCTURES - 1))
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.exclude = [get_rid()]
	var hit: Dictionary = dss.intersect_ray(query)
	if hit.is_empty():
		return true
	var collider: Variant = hit.get("collider", null)
	if collider is Node:
		var col_node := collider as Node
		if col_node == target or col_node.is_in_group("elevation_ramps"):
			return true
		# Blocked by a solid wall or allied building (e.g. own Flag Building)
		return false
	return true


func _aim_toward_target(delta: float) -> void:
	var pivot: Node = get_node_or_null("TurretPivot")
	if not (pivot is Node3D) or not (current_target is Node3D):
		return
	var pivot_3d: Node3D = pivot as Node3D
	var target_pos: Vector3 = (current_target as Node3D).global_position
	var to_target: Vector3 = target_pos - pivot_3d.global_position
	to_target.y = 0.0
	if to_target.length_squared() < 0.001:
		return
	var desired_yaw: float = atan2(-to_target.x, -to_target.z)
	var diff: float = angle_difference(pivot_3d.rotation.y, desired_yaw)
	var max_step: float = deg_to_rad(turn_speed_deg) * delta
	pivot_3d.rotation.y = wrapf(pivot_3d.rotation.y + move_toward(0.0, diff, max_step), -PI, PI)

	var vr: Node3D = get_node_or_null("VisualRoot") as Node3D
	if vr != null:
		var head: Node3D = vr.get_node_or_null("TurretHeadVisual") as Node3D
		if head != null:
			head.rotation.y = pivot_3d.rotation.y


func _fire_at_target(target: Object) -> void:
	if fire_rate_per_sec > 0.0:
		_fire_cooldown = 1.0 / fire_rate_per_sec
	else:
		_fire_cooldown = 0.5

	var raw_domain: Variant = target.get("domain")
	var is_air_target: bool = raw_domain != null and StringName(str(raw_domain)) == DataTypes.DOMAIN_AIR
	var use_homing_aa: bool = is_air_target and (turret_type == TURRET_ANTI_AIR or turret_type == TURRET_DUAL)
	var shot_weapon_class: StringName = &"turret_aa_missile" if use_homing_aa else weapon_class
	var shot_damage: float = 68.0 if (use_homing_aa and turret_type == TURRET_DUAL) else damage_per_shot
	var shot_speed: float = maxf(projectile_speed, 90.0) if use_homing_aa else projectile_speed

	# Spawn a real Projectile clear of the turret's own collider, auto-solving 3D pitch across elevation tiers
	if target is Node3D and is_inside_tree() and (target as Node3D).is_inside_tree():
		var pivot: Node3D = get_node_or_null("TurretPivot") as Node3D
		var muzzle_origin: Vector3 = pivot.global_position if pivot != null else (global_position + Vector3(0.0, 2.4, 0.0))
		var target_pos: Vector3 = (target as Node3D).global_position + Vector3(0.0, 0.8, 0.0)
		var aim_dir: Vector3 = (target_pos - muzzle_origin)
		if aim_dir.length_squared() < 0.001:
			aim_dir = Vector3.FORWARD
		aim_dir = aim_dir.normalized()

		var proj := Projectile.new()
		var parent_node: Node = get_parent() if get_parent() != null else self
		parent_node.add_child(proj)
		proj.global_position = muzzle_origin + aim_dir * 2.4
		var params: Dictionary = {
			"direction": aim_dir,
			"speed": shot_speed,
			"damage": shot_damage,
			"weapon_class": shot_weapon_class,
			"structure_damage_multiplier": 0.5,
			"owner_team_id": team_id,
			"owner_player_id": -1,
			"owner_node_id": get_instance_id(),
			"owner_node": self,
			"can_clear_mines": false,
			"max_lifetime": 2.6 if use_homing_aa else 2.2,
			"impact_sfx_key": &"impact_medium" if use_homing_aa else &"impact_light",
		}
		if use_homing_aa:
			params["homing_target"] = target as Node3D
			params["homing_turn_rate_deg"] = 185.0
		proj.configure(params)
		last_fired_projectile = proj
	else:
		# Detached unit-test fallback (no scene tree)
		if target.has_method("take_damage"):
			target.call("take_damage", shot_damage, shot_weapon_class, -1)
		elif target.has_method("apply_damage"):
			target.call("apply_damage", shot_damage, 1.0, self)

	fired.emit(target, shot_damage)

	var events: Node = _get_game_events()
	if events != null:
		events.sfx_requested.emit(&"turret_fire", global_position, true)


func _scan_scene_vehicles() -> Array:
	var out: Array = []
	if not is_inside_tree():
		return out
	var root_node: Node = get_tree().root if get_tree() != null else null
	if root_node == null:
		return out
	_collect_vehicles_recursive(root_node, out)
	return out


func _collect_vehicles_recursive(node: Node, out: Array) -> void:
	for child: Node in node.get_children():
		if child is VehicleBase:
			out.append(child)
		elif child.get_child_count() > 0:
			_collect_vehicles_recursive(child, out)


func _setup_detection_area() -> void:
	if _detection_area != null:
		return
	_detection_area = Area3D.new()
	_detection_area.name = "DetectionArea"
	_detection_area.collision_layer = 0
	_detection_area.collision_mask = 0
	_detection_area.set_collision_mask_value(DataTypes.LAYER_GROUND_VEHICLES, true)
	_detection_area.set_collision_mask_value(DataTypes.LAYER_AIR_VEHICLES, true)
	_detection_area.monitoring = true
	_detection_area.monitorable = false

	var shape_node := CollisionShape3D.new()
	shape_node.name = "RangeShape"
	var sphere := SphereShape3D.new()
	sphere.radius = range_m
	shape_node.shape = sphere
	_detection_area.add_child(shape_node)
	add_child(_detection_area)

	_detection_area.body_entered.connect(_on_body_entered)
	_detection_area.body_exited.connect(_on_body_exited)


func _update_detection_radius() -> void:
	if _detection_area == null:
		return
	var shape_node: Node = _detection_area.get_node_or_null("RangeShape")
	if shape_node is CollisionShape3D and (shape_node as CollisionShape3D).shape is SphereShape3D:
		((shape_node as CollisionShape3D).shape as SphereShape3D).radius = range_m


func _on_body_entered(body: Node3D) -> void:
	if body != null and not _tracked_bodies.has(body):
		_tracked_bodies.append(body)


func _on_body_exited(body: Node3D) -> void:
	_tracked_bodies.erase(body)
	if current_target == body:
		current_target = null


func _prune_tracked_bodies() -> void:
	for i: int in range(_tracked_bodies.size() - 1, -1, -1):
		if not is_instance_valid(_tracked_bodies[i]):
			_tracked_bodies.remove_at(i)


static func _get_turret_spec(t_type: StringName) -> Dictionary:
	if _turret_stats_cache.is_empty() and FileAccess.file_exists(TURRET_DATA_PATH):
		var raw: String = FileAccess.get_file_as_string(TURRET_DATA_PATH)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			_turret_stats_cache = parsed as Dictionary
	var key: String = String(t_type)
	if _turret_stats_cache.has(key) and _turret_stats_cache[key] is Dictionary:
		return _turret_stats_cache[key] as Dictionary
	return {}
