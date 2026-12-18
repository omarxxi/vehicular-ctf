class_name CaptureNode
extends Area3D
## 25-second neutral/contestable strategic objective (ADR-001).
## Supports:
## - node_type == &"radar": Central Sonar/Radar Station (48.0m Fog of War vision radius).
## - node_type == &"firing_tower": Mid-lane Firing Tower (30.0m vision + auto-fire on enemies).

signal captured(node_id: StringName, node_type: StringName, new_owner_team_id: int, previous_owner_team_id: int)
signal progress_updated(node_id: StringName, capturing_team_id: int, progress_ratio: float, is_contested: bool)

const NODE_TYPE_RADAR: StringName = &"radar"
const NODE_TYPE_TOWER: StringName = &"firing_tower"

const DEFAULT_CAPTURE_DURATION_SEC: float = 25.0
const DEFAULT_RADAR_VISION_M: float = 48.0
const DEFAULT_TOWER_VISION_M: float = 30.0
const DEFAULT_TOWER_FIRE_RANGE_M: float = 32.0

const COLOR_NEUTRAL: Color = Color(0.62, 0.68, 0.74, 1.0)
const COLOR_BLUE: Color = Color(0.20, 0.55, 0.96, 1.0)
const COLOR_RED: Color = Color(0.92, 0.24, 0.22, 1.0)
const COLOR_CONTESTED: Color = Color(0.96, 0.68, 0.14, 1.0)

@export var node_id: StringName = &"neutral_node"
@export var node_type: StringName = NODE_TYPE_RADAR
@export var display_name: String = "CENTRAL RADAR"
@export var capture_radius_m: float = 9.0
@export var capture_duration_sec: float = DEFAULT_CAPTURE_DURATION_SEC
@export var vision_radius_m: float = DEFAULT_RADAR_VISION_M
@export var fire_range_m: float = 0.0
@export var fire_cooldown_sec: float = 0.85
@export var damage_per_shot: float = 16.0

var owner_team_id: int = DataTypes.TEAM_NEUTRAL
var capturing_team_id: int = DataTypes.TEAM_NEUTRAL
var capture_progress_sec: float = 0.0
var is_contested: bool = false

var _occupants: Array[Node3D] = []
var _fire_timer: float = 0.0
var _beacon_pulse_time: float = 0.0
var _visual_root: Node3D = null
var _body_mesh: CSGBox3D = null
var _ring_mesh: CSGCylinder3D = null
var _progress_bar_mesh: CSGBox3D = null
var _beacon_mesh: CSGSphere3D = null
var beacon_light: OmniLight3D = null
var _body_material: StandardMaterial3D = null
var _ring_material: StandardMaterial3D = null
var _bar_material: StandardMaterial3D = null
var _beacon_material: StandardMaterial3D = null


func _ready() -> void:
	collision_layer = 0
	set_collision_layer_value(DataTypes.LAYER_TRIGGERS, true)
	collision_mask = 0
	set_collision_mask_value(DataTypes.LAYER_GROUND_VEHICLES, true)
	set_collision_mask_value(DataTypes.LAYER_AIR_VEHICLES, true)
	monitoring = true
	monitorable = true

	_ensure_collider()
	_ensure_visuals()

	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)

	_refresh_visuals()


func configure(params: Dictionary) -> void:
	node_id = StringName(str(params.get("id", params.get("node_id", "neutral_node"))))
	node_type = StringName(str(params.get("node_type", "radar")))
	display_name = str(params.get("display_name", "CENTRAL RADAR" if node_type == NODE_TYPE_RADAR else "FIRING TOWER"))
	capture_radius_m = maxf(2.0, float(params.get("capture_radius_m", 9.0)))
	capture_duration_sec = maxf(1.0, float(params.get("capture_duration_sec", DEFAULT_CAPTURE_DURATION_SEC)))
	if node_type == NODE_TYPE_RADAR:
		vision_radius_m = float(params.get("vision_radius_m", DEFAULT_RADAR_VISION_M))
		fire_range_m = float(params.get("fire_range_m", 0.0))
	else:
		vision_radius_m = float(params.get("vision_radius_m", DEFAULT_TOWER_VISION_M))
		fire_range_m = float(params.get("fire_range_m", DEFAULT_TOWER_FIRE_RANGE_M))
	owner_team_id = DataTypes.TEAM_NEUTRAL
	capturing_team_id = DataTypes.TEAM_NEUTRAL
	capture_progress_sec = 0.0
	is_contested = false
	_refresh_visuals()


func get_progress_ratio() -> float:
	if capture_duration_sec <= 0.0:
		return 0.0
	return clampf(capture_progress_sec / capture_duration_sec, 0.0, 1.0)


func get_effective_vision_radius() -> float:
	if owner_team_id == DataTypes.TEAM_NEUTRAL:
		return 0.0
	return vision_radius_m


func _physics_process(delta: float) -> void:
	var present_teams: Array[int] = _collect_present_teams()
	step_capture(delta, present_teams)

	if node_type == NODE_TYPE_TOWER and owner_team_id != DataTypes.TEAM_NEUTRAL and fire_range_m > 0.0:
		_tick_tower_fire(delta)


## Deterministic capture tick usable by both runtime _physics_process and headless unit tests.
func step_capture(delta: float, present_teams: Array) -> void:
	if delta <= 0.0:
		return

	var has_blue: bool = present_teams.has(DataTypes.TEAM_BLUE)
	var has_red: bool = present_teams.has(DataTypes.TEAM_RED)

	if has_blue and has_red:
		is_contested = true
		progress_updated.emit(node_id, capturing_team_id, get_progress_ratio(), true)
		_refresh_visuals()
		return

	is_contested = false
	var sole_team: int = DataTypes.TEAM_NEUTRAL
	if has_blue:
		sole_team = DataTypes.TEAM_BLUE
	elif has_red:
		sole_team = DataTypes.TEAM_RED

	if sole_team == DataTypes.TEAM_NEUTRAL or sole_team == owner_team_id:
		# Slowly decay uncompleted progress when nobody is capturing
		if capture_progress_sec > 0.0 and sole_team == DataTypes.TEAM_NEUTRAL:
			capture_progress_sec = maxf(0.0, capture_progress_sec - delta * 0.5)
			if capture_progress_sec <= 0.0:
				capturing_team_id = DataTypes.TEAM_NEUTRAL
			progress_updated.emit(node_id, capturing_team_id, get_progress_ratio(), false)
			_refresh_visuals()
		return

	# A different team is uncontested inside the ring
	if capturing_team_id != sole_team:
		capturing_team_id = sole_team
		capture_progress_sec = 0.0

	capture_progress_sec = minf(capture_duration_sec, capture_progress_sec + delta)
	progress_updated.emit(node_id, capturing_team_id, get_progress_ratio(), false)

	if capture_progress_sec >= capture_duration_sec:
		var prev_owner: int = owner_team_id
		owner_team_id = sole_team
		capturing_team_id = DataTypes.TEAM_NEUTRAL
		capture_progress_sec = 0.0
		captured.emit(node_id, node_type, owner_team_id, prev_owner)
		_emit_capture_event()

	_refresh_visuals()


func _collect_present_teams() -> Array[int]:
	var teams: Array[int] = []
	for i: int in range(_occupants.size() - 1, -1, -1):
		var body: Node3D = _occupants[i]
		if not is_instance_valid(body):
			_occupants.remove_at(i)
			continue
		if bool(body.get("is_destroyed")):
			continue
		var t_val: Variant = body.get("team_id")
		if t_val is int:
			var tid: int = int(t_val)
			if (tid == DataTypes.TEAM_BLUE or tid == DataTypes.TEAM_RED) and not teams.has(tid):
				teams.append(tid)
	return teams


func _tick_tower_fire(delta: float) -> void:
	_fire_timer = maxf(0.0, _fire_timer - delta)
	if _fire_timer > 0.0:
		return
	var target: Node3D = _find_nearest_enemy_vehicle()
	if target == null:
		return
	_fire_timer = fire_cooldown_sec
	if target.has_method("take_damage"):
		target.call("take_damage", damage_per_shot, &"autocannon", -1)
	var events: Node = _get_game_events()
	if events != null and events.has_signal(&"sfx_requested"):
		events.emit_signal(&"sfx_requested", &"turret_fire", global_position, true)


func _find_nearest_enemy_vehicle() -> Node3D:
	if not is_inside_tree():
		return null
	var root_parent: Node = get_tree().current_scene
	if root_parent == null:
		return null
	var best: Node3D = null
	var best_dist_sq: float = fire_range_m * fire_range_m
	for node: Node in _find_vehicles_recursive(root_parent):
		if node is Node3D and is_instance_valid(node):
			if bool(node.get("is_destroyed")):
				continue
			var t_val: Variant = node.get("team_id")
			if not (t_val is int):
				continue
			var tid: int = int(t_val)
			if tid == DataTypes.TEAM_NEUTRAL or tid == owner_team_id:
				continue
			var d_sq: float = global_position.distance_squared_to((node as Node3D).global_position)
			if d_sq <= best_dist_sq:
				best_dist_sq = d_sq
				best = node as Node3D
	return best


func _find_vehicles_recursive(root: Node) -> Array[Node]:
	var found: Array[Node] = []
	for child: Node in root.get_children():
		if child is VehicleBase:
			found.append(child)
		elif child.get_child_count() > 0:
			found.append_array(_find_vehicles_recursive(child))
	return found


func _ensure_collider() -> void:
	if get_node_or_null("CollisionShape3D") != null:
		return
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var cyl := CylinderShape3D.new()
	cyl.radius = capture_radius_m
	cyl.height = 10.0
	col.shape = cyl
	col.position = Vector3(0.0, 5.0, 0.0)
	add_child(col)


func _process(delta: float) -> void:
	_beacon_pulse_time += delta * (5.5 if is_contested else 2.6)
	var pulse: float = 0.55 + 0.45 * sin(_beacon_pulse_time)
	if _beacon_material != null:
		_beacon_material.emission_energy_multiplier = 1.4 + pulse * 2.2
	if beacon_light != null:
		beacon_light.light_energy = 0.8 + pulse * 1.1


func _ensure_visuals() -> void:
	if get_node_or_null("VisualRoot") != null:
		_visual_root = get_node("VisualRoot") as Node3D
		return

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_body_material = StandardMaterial3D.new()
	_body_material.albedo_color = COLOR_NEUTRAL

	_ring_material = StandardMaterial3D.new()
	_ring_material.albedo_color = Color(COLOR_NEUTRAL.r, COLOR_NEUTRAL.g, COLOR_NEUTRAL.b, 0.45)
	_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_bar_material = StandardMaterial3D.new()
	_bar_material.albedo_color = COLOR_CONTESTED
	_bar_material.emission_enabled = true
	_bar_material.emission = COLOR_CONTESTED

	_beacon_material = StandardMaterial3D.new()
	_beacon_material.albedo_color = COLOR_CONTESTED
	_beacon_material.emission_enabled = true
	_beacon_material.emission = COLOR_CONTESTED
	_beacon_material.emission_energy_multiplier = 2.4

	_ring_mesh = CSGCylinder3D.new()
	_ring_mesh.name = "CaptureRing"
	_ring_mesh.radius = capture_radius_m
	_ring_mesh.height = 0.14
	_ring_mesh.sides = 24
	_ring_mesh.use_collision = false
	_ring_mesh.position = Vector3(0.0, 0.08, 0.0)
	_ring_mesh.material = _ring_material
	_visual_root.add_child(_ring_mesh)

	_body_mesh = CSGBox3D.new()
	_body_mesh.name = "NodeStructure"
	_body_mesh.size = Vector3(3.2, 5.5, 3.2) if node_type == NODE_TYPE_RADAR else Vector3(2.8, 6.5, 2.8)
	_body_mesh.position = Vector3(0.0, _body_mesh.size.y * 0.5, 0.0)
	_body_mesh.use_collision = false
	_body_mesh.material = _body_material
	_visual_root.add_child(_body_mesh)

	# Pulsing emissive LED beacon on top of the Radar Station / Firing Tower
	var beacon_y: float = _body_mesh.size.y + 0.55
	_beacon_mesh = CSGSphere3D.new()
	_beacon_mesh.name = "LEDBeacon"
	_beacon_mesh.radius = 0.52
	_beacon_mesh.radial_segments = 12
	_beacon_mesh.rings = 8
	_beacon_mesh.use_collision = false
	_beacon_mesh.position = Vector3(0.0, beacon_y, 0.0)
	_beacon_mesh.material = _beacon_material
	_visual_root.add_child(_beacon_mesh)

	beacon_light = OmniLight3D.new()
	beacon_light.name = "BeaconOmniLight"
	beacon_light.position = Vector3(0.0, beacon_y + 0.4, 0.0)
	beacon_light.omni_range = 5.5
	beacon_light.omni_attenuation = 1.6
	beacon_light.light_color = COLOR_CONTESTED
	beacon_light.light_energy = 1.4
	beacon_light.shadow_enabled = false
	_visual_root.add_child(beacon_light)

	_progress_bar_mesh = CSGBox3D.new()
	_progress_bar_mesh.name = "ProgressBar3D"
	_progress_bar_mesh.size = Vector3(6.0, 0.45, 0.6)
	_progress_bar_mesh.position = Vector3(0.0, 7.8, 0.0)
	_progress_bar_mesh.use_collision = false
	_progress_bar_mesh.material = _bar_material
	_progress_bar_mesh.visible = false
	_visual_root.add_child(_progress_bar_mesh)


func _refresh_visuals() -> void:
	var owner_color: Color = _team_color(owner_team_id)
	if _body_material != null:
		_body_material.albedo_color = owner_color
	if _ring_material != null:
		var ring_col: Color = COLOR_CONTESTED if is_contested else (_team_color(capturing_team_id) if capturing_team_id != DataTypes.TEAM_NEUTRAL else owner_color)
		_ring_material.albedo_color = Color(ring_col.r, ring_col.g, ring_col.b, 0.48)
	var beacon_col: Color = COLOR_CONTESTED if (is_contested or owner_team_id == DataTypes.TEAM_NEUTRAL) else owner_color
	if _beacon_material != null:
		_beacon_material.albedo_color = beacon_col
		_beacon_material.emission = beacon_col
	if beacon_light != null:
		beacon_light.light_color = beacon_col
	if _progress_bar_mesh != null:
		var ratio: float = get_progress_ratio()
		_progress_bar_mesh.visible = ratio > 0.01 or is_contested
		_progress_bar_mesh.scale = Vector3(maxf(0.05, ratio), 1.0, 1.0)
		if _bar_material != null:
			var bar_col: Color = COLOR_CONTESTED if is_contested else _team_color(capturing_team_id)
			_bar_material.albedo_color = bar_col
			_bar_material.emission = bar_col


func _team_color(tid: int) -> Color:
	if tid == DataTypes.TEAM_BLUE:
		return COLOR_BLUE
	if tid == DataTypes.TEAM_RED:
		return COLOR_RED
	return COLOR_NEUTRAL


func _on_body_entered(body: Node3D) -> void:
	if not _occupants.has(body):
		_occupants.append(body)


func _on_body_exited(body: Node3D) -> void:
	_occupants.erase(body)


func _emit_capture_event() -> void:
	var events: Node = _get_game_events()
	if events == null:
		return
	var pos: Vector3 = global_position if is_inside_tree() else position
	if events.has_signal(&"capture_node_changed"):
		events.emit_signal(&"capture_node_changed", node_id, node_type, owner_team_id, pos)
	if events.has_signal(&"sfx_requested"):
		events.emit_signal(&"sfx_requested", &"flag_scored", pos, true)


func _get_game_events() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameEvents")
