class_name BaseTurret
extends DestructibleStructure
## Automated base defense turret supporting anti_ground, anti_air, and dual targeting.

const TURRET_ANTI_GROUND: StringName = &"anti_ground"
const TURRET_ANTI_AIR: StringName = &"anti_air"
const TURRET_DUAL: StringName = &"dual"

signal target_acquired(target: Object)
signal fired(target: Object, damage: float)

@export var turret_type: StringName = TURRET_DUAL
@export var range_m: float = 42.0
@export var fire_rate_per_sec: float = 2.0
@export var damage_per_shot: float = 15.0
@export var turn_speed_deg: float = 120.0

var current_target: Object = null
var _fire_cooldown: float = 0.0
var _tracked_bodies: Array[Node3D] = []
var _detection_area: Area3D = null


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
	configure(p_turret_id, &"turret", p_team_id, p_hp, false)
	turret_type = p_turret_type
	range_m = maxf(1.0, p_range_m)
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
		if current_target != null:
			target_acquired.emit(current_target)

	if current_target == null:
		return

	_aim_toward_target(delta)
	if _fire_cooldown <= 0.0:
		_fire_at_target(current_target)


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
	var max_step: float = deg_to_rad(turn_speed_deg) * delta
	pivot_3d.rotation.y = move_toward(pivot_3d.rotation.y, desired_yaw, max_step)


func _fire_at_target(target: Object) -> void:
	if fire_rate_per_sec > 0.0:
		_fire_cooldown = 1.0 / fire_rate_per_sec
	else:
		_fire_cooldown = 0.5

	if target.has_method("take_damage"):
		target.call("take_damage", damage_per_shot, self)
	elif target.has_method("apply_damage"):
		target.call("apply_damage", damage_per_shot, self)

	fired.emit(target, damage_per_shot)

	var events: Node = _get_game_events()
	if events != null:
		events.sfx_requested.emit(&"turret_fire", global_position, true)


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
