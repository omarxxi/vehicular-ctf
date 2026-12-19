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

const DEFAULT_CAPTURE_DURATION_SEC: float = 15.0
const DEFAULT_RADAR_VISION_M: float = 48.0
const DEFAULT_TOWER_VISION_M: float = 30.0
const DEFAULT_TOWER_FIRE_RANGE_M: float = 60.0
const DEFAULT_TOWER_HP_MAX: int = 800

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
@export var fire_cooldown_sec: float = 0.55
@export var damage_per_shot: float = 32.0
@export var hp_max: int = DEFAULT_TOWER_HP_MAX

var hp: int = DEFAULT_TOWER_HP_MAX
var is_destroyed: bool = false
var owner_team_id: int = DataTypes.TEAM_NEUTRAL
var capturing_team_id: int = DataTypes.TEAM_NEUTRAL
var capture_progress_sec: float = 0.0
var is_contested: bool = false
var last_fired_projectile: Projectile = null

var _occupants: Array[Node3D] = []
var _fire_timer: float = 0.0
var _beacon_pulse_time: float = 0.0
var _visual_root: Node3D = null
var _body_mesh: CSGBox3D = null
var _ring_mesh: CSGCylinder3D = null
var _progress_bar_mesh: CSGBox3D = null
var _hp_bar_bg: CSGBox3D = null
var _hp_bar_fill: CSGBox3D = null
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
	hp_max = maxi(DEFAULT_TOWER_HP_MAX, int(params.get("hp", DEFAULT_TOWER_HP_MAX)))
	hp = hp_max
	is_destroyed = false
	if node_type == NODE_TYPE_RADAR:
		vision_radius_m = float(params.get("vision_radius_m", DEFAULT_RADAR_VISION_M))
		fire_range_m = float(params.get("fire_range_m", 0.0))
	else:
		vision_radius_m = float(params.get("vision_radius_m", DEFAULT_TOWER_VISION_M))
		fire_range_m = maxf(55.0, float(params.get("fire_range_m", DEFAULT_TOWER_FIRE_RANGE_M)))
	owner_team_id = DataTypes.TEAM_NEUTRAL
	capturing_team_id = DataTypes.TEAM_NEUTRAL
	capture_progress_sec = 0.0
	is_contested = false
	_ensure_collider()
	_refresh_visuals()


func take_damage(amount: float, _weapon_or_attacker: Variant = null, _killer_id: int = -1) -> float:
	if is_destroyed or amount <= 0.0:
		return 0.0
	hp = maxi(0, hp - int(ceilf(amount)))
	if hp <= 0:
		is_destroyed = true
		owner_team_id = DataTypes.TEAM_NEUTRAL
		capturing_team_id = DataTypes.TEAM_NEUTRAL
		capture_progress_sec = 0.0
	_refresh_visuals()
	return amount


func get_progress_ratio() -> float:
	if capture_duration_sec <= 0.0:
		return 0.0
	return clampf(capture_progress_sec / capture_duration_sec, 0.0, 1.0)


func get_effective_vision_radius() -> float:
	if is_destroyed or owner_team_id == DataTypes.TEAM_NEUTRAL:
		return 0.0
	return vision_radius_m


func _physics_process(delta: float) -> void:
	var present_teams: Array[int] = _collect_present_teams()
	step_capture(delta, present_teams)

	if not is_destroyed and node_type == NODE_TYPE_TOWER and owner_team_id != DataTypes.TEAM_NEUTRAL and fire_range_m > 0.0:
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
		# Capturing restores/rebuilds the Tier 1 tower to full 800 HP
		hp = hp_max
		is_destroyed = false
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
	if target == null or not _has_clear_line_of_sight(target):
		return
	_fire_timer = fire_cooldown_sec

	# Fire a real visible Projectile targeting both ground vehicles and airborne Helicopters
	var muzzle_origin: Vector3 = global_position + Vector3(0.0, 6.2, 0.0)
	var target_pos: Vector3 = target.global_position + Vector3(0.0, 0.8, 0.0)
	var aim_dir: Vector3 = target_pos - muzzle_origin
	if aim_dir.length_squared() < 0.001:
		aim_dir = Vector3.FORWARD
	aim_dir = aim_dir.normalized()

	var proj := Projectile.new()
	var parent_node: Node = get_parent() if get_parent() != null else self
	parent_node.add_child(proj)
	proj.global_position = muzzle_origin + aim_dir * 2.4
	proj.configure({
		"direction": aim_dir,
		"speed": 68.0,
		"damage": damage_per_shot,
		"weapon_class": &"autocannon",
		"structure_damage_multiplier": 0.5,
		"owner_team_id": owner_team_id,
		"owner_player_id": -1,
		"owner_node_id": get_instance_id(),
		"owner_node": self,
		"can_clear_mines": false,
		"max_lifetime": 2.0,
		"impact_sfx_key": &"impact_light",
	})
	last_fired_projectile = proj

	var events: Node = _get_game_events()
	if events != null and events.has_signal(&"sfx_requested"):
		events.emit_signal(&"sfx_requested", &"turret_fire", global_position, true)


func _has_clear_line_of_sight(target: Node3D) -> bool:
	if target == null or not is_inside_tree() or get_world_3d() == null:
		return true
	var dss: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if dss == null:
		return true
	var origin: Vector3 = global_position + Vector3(0.0, 6.2, 0.0)
	var target_pt: Vector3 = target.global_position + Vector3(0.0, 0.8, 0.0)
	if origin.distance_squared_to(target_pt) < 4.0:
		return true
	var query := PhysicsRayQueryParameters3D.create(origin, target_pt, 1 << (DataTypes.LAYER_WALLS_STRUCTURES - 1))
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var exclude: Array[RID] = []
	var hitbox: CollisionObject3D = get_node_or_null("TowerHitbox") as CollisionObject3D
	if hitbox != null:
		exclude.append(hitbox.get_rid())
	query.exclude = exclude
	var hit: Dictionary = dss.intersect_ray(query)
	if hit.is_empty():
		return true
	var col: Variant = hit.get("collider", null)
	if col is Node and ((col as Node) == target or (col as Node).is_in_group("elevation_ramps")):
		return true
	return false


func _find_nearest_enemy_vehicle() -> Node3D:
	if not is_inside_tree() or get_tree() == null:
		return null
	var best: Node3D = null
	var best_dist_sq: float = fire_range_m * fire_range_m
	for node: Node in get_tree().get_nodes_in_group("vehicles"):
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


func _ensure_collider() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var cyl := CylinderShape3D.new()
		cyl.radius = capture_radius_m
		cyl.height = 10.0
		col.shape = cyl
		col.position = Vector3(0.0, 5.0, 0.0)
		add_child(col)

	if node_type == NODE_TYPE_TOWER and get_node_or_null("TowerHitbox") == null:
		var hitbox := StaticBody3D.new()
		hitbox.name = "TowerHitbox"
		hitbox.collision_layer = 0
		hitbox.set_collision_layer_value(DataTypes.LAYER_WALLS_STRUCTURES, true)
		hitbox.collision_mask = 0
		hitbox.set_meta("damage_target", self)
		hitbox.add_to_group("destructible_structures")
		var hcol := CollisionShape3D.new()
		hcol.name = "HitboxShape"
		var hbox := BoxShape3D.new()
		hbox.size = Vector3(3.2, 8.0, 3.2)
		hcol.shape = hbox
		hcol.position = Vector3(0.0, 4.0, 0.0)
		hitbox.add_child(hcol)
		add_child(hitbox)


func _process(delta: float) -> void:
	_beacon_pulse_time += delta * (5.5 if is_contested else 2.6)
	var pulse: float = 0.55 + 0.45 * sin(_beacon_pulse_time)
	if _beacon_material != null:
		_beacon_material.emission_energy_multiplier = 1.4 + pulse * 2.2
	if beacon_light != null:
		beacon_light.light_energy = 0.8 + pulse * 1.1
	if _visual_root != null and not is_destroyed:
		var dish: Node3D = _visual_root.get_node_or_null("StylizedModel/RadarDish") as Node3D
		if dish != null:
			var spin_rate: float = 2.6 if owner_team_id != DataTypes.TEAM_NEUTRAL else 0.7
			dish.rotation.y += spin_rate * delta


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

	# World-space HP bar for destructible Tier 1 Firing Towers (800 HP)
	_hp_bar_bg = CSGBox3D.new()
	_hp_bar_bg.name = "TowerHPBarBG"
	_hp_bar_bg.size = Vector3(5.6, 0.42, 0.25)
	_hp_bar_bg.position = Vector3(0.0, 8.6, 0.0)
	_hp_bar_bg.use_collision = false
	var bg_mat := StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.06, 0.08, 0.10, 0.92)
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_bar_bg.material = bg_mat
	_hp_bar_bg.visible = (node_type == NODE_TYPE_TOWER)
	_visual_root.add_child(_hp_bar_bg)

	_hp_bar_fill = CSGBox3D.new()
	_hp_bar_fill.name = "TowerHPBarFill"
	_hp_bar_fill.size = Vector3(5.4, 0.34, 0.30)
	_hp_bar_fill.position = Vector3(0.0, 8.6, 0.0)
	_hp_bar_fill.use_collision = false
	var fill_mat := StandardMaterial3D.new()
	fill_mat.albedo_color = Color(0.24, 0.88, 0.42, 1.0)
	fill_mat.emission_enabled = true
	fill_mat.emission = Color(0.24, 0.88, 0.42, 1.0)
	fill_mat.emission_energy_multiplier = 1.6
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_bar_fill.material = fill_mat
	_hp_bar_fill.visible = (node_type == NODE_TYPE_TOWER)
	_visual_root.add_child(_hp_bar_fill)


func _refresh_visuals() -> void:
	var owner_color: Color = _team_color(owner_team_id)
	if _visual_root != null:
		var stylized: Node = _visual_root.get_node_or_null("StylizedModel")
		if stylized != null:
			VisualManifest.apply_team_colors(stylized, owner_team_id)
			if stylized is Node3D:
				(stylized as Node3D).visible = not is_destroyed
	if _body_material != null:
		_body_material.albedo_color = Color(0.18, 0.18, 0.20, 1.0) if is_destroyed else owner_color
	if _ring_material != null:
		var ring_col: Color = COLOR_CONTESTED if is_contested else (_team_color(capturing_team_id) if capturing_team_id != DataTypes.TEAM_NEUTRAL else owner_color)
		_ring_material.albedo_color = Color(ring_col.r, ring_col.g, ring_col.b, 0.48)
	var beacon_col: Color = COLOR_CONTESTED if (is_contested or owner_team_id == DataTypes.TEAM_NEUTRAL) else owner_color
	if _beacon_material != null:
		_beacon_material.albedo_color = beacon_col
		_beacon_material.emission = beacon_col
	if _beacon_mesh != null:
		_beacon_mesh.visible = not is_destroyed
	if beacon_light != null:
		beacon_light.light_color = beacon_col
		beacon_light.visible = not is_destroyed
	if _progress_bar_mesh != null:
		var ratio: float = get_progress_ratio()
		_progress_bar_mesh.visible = (not is_destroyed) and (ratio > 0.01 or is_contested)
		_progress_bar_mesh.scale = Vector3(maxf(0.05, ratio), 1.0, 1.0)
		if _bar_material != null:
			var bar_col: Color = COLOR_CONTESTED if is_contested else _team_color(capturing_team_id)
			_bar_material.albedo_color = bar_col
			_bar_material.emission = bar_col
	if _hp_bar_bg != null and _hp_bar_fill != null:
		var show_hp: bool = (node_type == NODE_TYPE_TOWER) and not is_destroyed
		_hp_bar_bg.visible = show_hp
		_hp_bar_fill.visible = show_hp
		if show_hp:
			var hp_ratio: float = clampf(float(hp) / float(maxi(1, hp_max)), 0.0, 1.0)
			_hp_bar_fill.scale = Vector3(maxf(0.02, hp_ratio), 1.0, 1.0)
			var bar_color: Color = Color(0.24, 0.88, 0.42, 1.0)
			if hp_ratio < 0.35:
				bar_color = Color(0.95, 0.22, 0.20, 1.0)
			elif hp_ratio < 0.65:
				bar_color = Color(0.95, 0.72, 0.16, 1.0)
			var fmat := _hp_bar_fill.material as StandardMaterial3D
			if fmat != null:
				fmat.albedo_color = bar_color
				fmat.emission = bar_color
	var hitbox: Node = get_node_or_null("TowerHitbox")
	if hitbox != null:
		var hcol := hitbox.get_node_or_null("HitboxShape") as CollisionShape3D
		if hcol != null:
			hcol.disabled = is_destroyed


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
