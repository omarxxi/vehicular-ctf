class_name DriverUnit
extends CharacterBody3D
## 1-HP Ejected Driver / Pilot unit (Milestone 3 — Locked ADR-001 Contract).
## Rules:
## - Always spawns with hp = 1 (any hit or deep water kills immediately -> Skull & Laugh -> Bay).
## - can_capture_nodes = true (can hike into neutral Radar/Tower rings to capture them).
## - can_enter_bay = true (can enter friendly Home Base Vehicle Bay to deploy a new vehicle).
## - can_carry_flag = false (strictly rejected by FlagController — ONLY Jeep can carry the flag).
## - Carries a weak vehicle-specific sidearm firing flat-plane (y = 1.2m) projectiles.

signal driver_killed(player_id: int, team_id: int, killer_id: int)
signal bay_entered(player_id: int, team_id: int)

const FOOT_SPEED: float = 9.5
const DEFAULT_GRAVITY: float = 18.0
const SIDEARM_COOLDOWN_SEC: float = 0.42
const SIDEARM_DAMAGE: float = 12.0

@export var player_id: int = 0
@export var team_id: int = DataTypes.TEAM_BLUE
@export var source_vehicle_id: StringName = &"jeep"
@export var is_player_controlled: bool = true

# Locked ADR-001 Driver capabilities
var hp_max: float = 1.0
var hp: float = 1.0
var vision_radius: float = 20.0
var armor_class: StringName = DataTypes.ARMOR_FRAGILE
var armor_percent: float = 0.0
var domain: StringName = DataTypes.DOMAIN_GROUND
var can_carry_flag: bool = false
var can_capture_nodes: bool = true
var can_enter_bay: bool = true
var is_destroyed: bool = false
var sidearm_name: String = "Tactical Sidearm"

var last_fired_projectile: Projectile = null
var _fire_timer: float = 0.0
var _visual_root: Node3D = null


func _ready() -> void:
	hp_max = 1.0
	hp = 1.0
	can_carry_flag = false
	can_capture_nodes = true
	can_enter_bay = true

	collision_layer = 0
	set_collision_layer_value(DataTypes.LAYER_GROUND_VEHICLES, true)
	collision_mask = 0
	set_collision_mask_value(DataTypes.LAYER_TERRAIN_GROUND, true)
	set_collision_mask_value(DataTypes.LAYER_WALLS_STRUCTURES, true)
	add_to_group("drivers")

	_configure_sidearm()
	_ensure_nodes()


func configure(p_player_id: int, p_team_id: int, p_source_vehicle_id: StringName, p_spawn_pos: Vector3) -> void:
	player_id = p_player_id
	team_id = p_team_id
	source_vehicle_id = p_source_vehicle_id
	hp_max = 1.0
	hp = 1.0
	can_carry_flag = false
	can_capture_nodes = true
	can_enter_bay = true
	is_destroyed = false
	if is_inside_tree():
		global_position = p_spawn_pos
	else:
		position = p_spawn_pos
	_configure_sidearm()
	_rebuild_visuals()


func _configure_sidearm() -> void:
	match source_vehicle_id:
		&"helicopter":
			sidearm_name = "Pilot Flare Pistol"
		&"tank":
			sidearm_name = "Tanker PDW"
		&"asv":
			sidearm_name = "Breacher Carbine"
		_:
			sidearm_name = "Scout Sidearm"


func _physics_process(delta: float) -> void:
	if is_destroyed:
		return

	_fire_timer = maxf(0.0, _fire_timer - delta)

	var move_vec: Vector2 = Vector2.ZERO
	var wants_fire: bool = false
	if is_player_controlled:
		var fwd_act: StringName = VehicleInput.get_player_action_name(player_id, &"move_forward")
		var back_act: StringName = VehicleInput.get_player_action_name(player_id, &"move_backward")
		var left_act: StringName = VehicleInput.get_player_action_name(player_id, &"move_left")
		var right_act: StringName = VehicleInput.get_player_action_name(player_id, &"move_right")
		var fire_act: StringName = VehicleInput.get_player_action_name(player_id, &"fire_primary")
		if InputMap.has_action(right_act) and InputMap.has_action(left_act):
			move_vec.x = Input.get_axis(left_act, right_act)
		if InputMap.has_action(fwd_act) and InputMap.has_action(back_act):
			move_vec.y = Input.get_axis(back_act, fwd_act)
		if InputMap.has_action(fire_act):
			wants_fire = Input.is_action_pressed(fire_act)

	var move_dir := Vector3(move_vec.x, 0.0, -move_vec.y)
	if move_dir.length_squared() > 0.01:
		move_dir = move_dir.normalized()
		velocity.x = move_dir.x * FOOT_SPEED
		velocity.z = move_dir.z * FOOT_SPEED
		rotation.y = atan2(-move_dir.x, -move_dir.z)
	else:
		velocity.x = 0.0
		velocity.z = 0.0

	if not is_on_floor():
		velocity.y -= DEFAULT_GRAVITY * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	move_and_slide()
	_check_deep_water_death()

	if wants_fire and _fire_timer <= 0.0:
		fire_sidearm()


func fire_sidearm() -> Projectile:
	if is_destroyed or _fire_timer > 0.0:
		return null
	_fire_timer = SIDEARM_COOLDOWN_SEC

	var aim_dir: Vector3 = -global_transform.basis.z
	aim_dir.y = 0.0
	aim_dir = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector3.FORWARD

	var proj := Projectile.new()
	var parent_node: Node = get_parent() if get_parent() != null else self
	parent_node.add_child(proj)
	proj.global_position = Vector3(global_position.x, 1.2, global_position.z) + aim_dir * 1.2
	proj.configure({
		"direction": aim_dir,
		"speed": 62.0,
		"damage": SIDEARM_DAMAGE,
		"weapon_class": &"light_mg",
		"structure_damage_multiplier": 0.15,
		"owner_team_id": team_id,
		"owner_player_id": player_id,
		"owner_node_id": get_instance_id(),
		"owner_node": self,
		"can_clear_mines": false,
		"max_lifetime": 1.4,
		"impact_sfx_key": &"impact_light",
	})
	last_fired_projectile = proj
	return proj


func take_damage(amount: float, _weapon_class: StringName = &"default", killer_id: int = -1) -> float:
	if is_destroyed or amount <= 0.0:
		return 0.0
	# 1-HP contract: any positive damage kills the driver immediately
	hp = 0.0
	_kill(killer_id)
	return 1.0


func _check_deep_water_death() -> void:
	if is_destroyed or not is_inside_tree():
		return
	var sink_probe: RayCast3D = get_node_or_null("DeepWaterSinkProbe") as RayCast3D
	if sink_probe == null:
		return
	sink_probe.force_raycast_update()
	if sink_probe.is_colliding():
		var g_probe: RayCast3D = get_node_or_null("GroundSupportProbe") as RayCast3D
		if g_probe != null:
			g_probe.force_raycast_update()
			if g_probe.is_colliding():
				return
		hp = 0.0
		_kill(-1)


func _kill(killer_id: int) -> void:
	if is_destroyed:
		return
	is_destroyed = true
	hp = 0.0
	collision_layer = 0
	collision_mask = 0
	if _visual_root != null:
		_visual_root.visible = false
	driver_killed.emit(player_id, team_id, killer_id)
	var events: Node = get_node_or_null("/root/GameEvents") if is_inside_tree() else null
	if events != null:
		if events.has_signal(&"unit_destroyed"):
			events.emit_signal(&"unit_destroyed", player_id, team_id, &"driver", global_position, killer_id)
		if events.has_signal(&"sfx_requested"):
			events.emit_signal(&"sfx_requested", &"unit_lost_laugh", global_position, false)
	queue_free()


func _ensure_nodes() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.45
		cap.height = 1.7
		col.shape = cap
		col.position = Vector3(0.0, 0.85, 0.0)
		add_child(col)

	if get_node_or_null("DeepWaterSinkProbe") == null:
		var sink_probe := RayCast3D.new()
		sink_probe.name = "DeepWaterSinkProbe"
		sink_probe.position = Vector3(0.0, 0.8, 0.0)
		sink_probe.target_position = Vector3(0.0, -3.5, 0.0)
		sink_probe.collision_mask = 1 << (DataTypes.LAYER_WATER_SURFACE - 1)
		sink_probe.enabled = true
		add_child(sink_probe)

	if get_node_or_null("GroundSupportProbe") == null:
		var g_probe := RayCast3D.new()
		g_probe.name = "GroundSupportProbe"
		g_probe.position = Vector3(0.0, 0.8, 0.0)
		g_probe.target_position = Vector3(0.0, -2.0, 0.0)
		g_probe.collision_mask = 1 << (DataTypes.LAYER_TERRAIN_GROUND - 1)
		g_probe.enabled = true
		add_child(g_probe)

	if get_node_or_null("VisualRoot") == null:
		_visual_root = Node3D.new()
		_visual_root.name = "VisualRoot"
		add_child(_visual_root)
	else:
		_visual_root = get_node("VisualRoot") as Node3D
	_rebuild_visuals()


func _rebuild_visuals() -> void:
	if _visual_root == null:
		return
	for child: Node in _visual_root.get_children():
		child.queue_free()

	var body := MeshInstance3D.new()
	body.name = "DriverBody"
	var cap_mesh := CapsuleMesh.new()
	cap_mesh.radius = 0.36
	cap_mesh.height = 1.55
	body.mesh = cap_mesh
	body.position = Vector3(0.0, 0.8, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 0.68, 1.0, 1.0) if team_id == DataTypes.TEAM_BLUE else Color(1.0, 0.34, 0.28, 1.0)
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 0.45
	body.material_override = mat
	_visual_root.add_child(body)
