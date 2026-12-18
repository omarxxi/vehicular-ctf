class_name FlagController
extends Area3D
## Strict CTF Flag state machine: VAULT -> CARRIED -> DROPPED -> RETURNED -> SCORED.
## Pickup is strictly restricted to enemy units with can_carry_flag == true (Jeep only)
## and is blocked while the flag's vault door is intact.

signal state_changed(team_id: int, new_state: StringName, carrier_id: int, world_pos: Vector3)
signal flag_scored(scoring_team_id: int, flag_team_id: int)

@export var team_id: int = DataTypes.TEAM_BLUE
@export var drop_return_timeout_sec: float = 15.0
@export var score_reset_delay_sec: float = 2.0
@export var pickup_radius_m: float = 3.0

var state: StringName = DataTypes.FLAG_VAULT
var carrier: Object = null
var carrier_id: int = -1
var vault_position: Vector3 = Vector3.ZERO
var vault_door: DestructibleStructure = null
var vault_door_intact: bool = true
var drop_timer: float = 0.0
var score_reset_timer: float = 0.0


func _ready() -> void:
	collision_layer = 0
	set_collision_layer_value(DataTypes.LAYER_TRIGGERS, true)
	collision_mask = 0
	set_collision_mask_value(DataTypes.LAYER_GROUND_VEHICLES, true)
	monitoring = true
	monitorable = true

	if vault_position == Vector3.ZERO:
		vault_position = _safe_world_pos()

	if get_node_or_null("FlagTriggerShape") == null:
		var shape_node := CollisionShape3D.new()
		shape_node.name = "FlagTriggerShape"
		var cylinder := CylinderShape3D.new()
		cylinder.radius = pickup_radius_m
		cylinder.height = 3.0
		shape_node.shape = cylinder
		shape_node.position = Vector3(0.0, 1.5, 0.0)
		add_child(shape_node)

	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func configure(
	p_team_id: int,
	p_vault_position: Vector3,
	p_vault_door: DestructibleStructure = null
) -> void:
	team_id = p_team_id
	vault_position = p_vault_position
	_set_safe_world_pos(p_vault_position)
	state = DataTypes.FLAG_VAULT
	carrier = null
	carrier_id = -1
	drop_timer = 0.0
	score_reset_timer = 0.0
	if p_vault_door != null:
		set_vault_door(p_vault_door)


func set_vault_door(door: DestructibleStructure) -> void:
	if vault_door != null and vault_door.destroyed.is_connected(_on_vault_door_destroyed):
		vault_door.destroyed.disconnect(_on_vault_door_destroyed)
	vault_door = door
	if vault_door != null:
		vault_door_intact = not vault_door.is_destroyed
		if not vault_door.destroyed.is_connected(_on_vault_door_destroyed):
			vault_door.destroyed.connect(_on_vault_door_destroyed)
	else:
		vault_door_intact = false


var _banner_anim_time: float = 0.0


func _process(delta: float) -> void:
	var vr: Node3D = get_node_or_null("VisualRoot") as Node3D
	if vr == null:
		return
	var unlocked: bool = is_vault_unlocked() or state != DataTypes.FLAG_VAULT
	vr.visible = unlocked
	if unlocked:
		_banner_anim_time += delta * 4.5
		var banner: Node3D = vr.get_node_or_null("FlagBanner") as Node3D
		if banner != null:
			banner.rotation.y = sin(_banner_anim_time) * 0.28
			banner.position.y = 4.9 + sin(_banner_anim_time * 1.4) * 0.18


func is_vault_unlocked() -> bool:
	if vault_door != null and is_instance_valid(vault_door):
		return vault_door.is_destroyed
	return not vault_door_intact


func can_pickup(carrier_candidate: Object) -> bool:
	if state != DataTypes.FLAG_VAULT and state != DataTypes.FLAG_DROPPED:
		return false
	if state == DataTypes.FLAG_VAULT and not is_vault_unlocked():
		return false
	if carrier_candidate == null or not is_instance_valid(carrier_candidate):
		return false

	var can_carry_val: Variant = carrier_candidate.get("can_carry_flag")
	if not (can_carry_val is bool) or bool(can_carry_val) != true:
		return false

	var unit_team_val: Variant = carrier_candidate.get("team_id")
	if not (unit_team_val is int):
		return false
	var unit_team: int = int(unit_team_val)
	if unit_team == DataTypes.TEAM_NEUTRAL or unit_team == team_id:
		return false

	var hp_val: Variant = carrier_candidate.get("hp")
	if (hp_val is int or hp_val is float) and float(hp_val) <= 0.0:
		return false

	return true


func try_pickup(carrier_candidate: Object) -> bool:
	if not can_pickup(carrier_candidate):
		return false

	carrier = carrier_candidate
	carrier_id = _extract_unit_id(carrier_candidate)
	drop_timer = 0.0
	_transition_to(DataTypes.FLAG_CARRIED, carrier_id, &"flag_taken_voice", false)
	return true


func drop(world_pos: Vector3 = Vector3.INF) -> bool:
	if state != DataTypes.FLAG_CARRIED:
		return false

	var drop_pos: Vector3 = _safe_world_pos()
	if world_pos.is_finite():
		drop_pos = world_pos
	elif carrier is Node3D and is_instance_valid(carrier) and (carrier as Node3D).is_inside_tree():
		drop_pos = (carrier as Node3D).global_position

	_set_safe_world_pos(drop_pos)
	carrier = null
	carrier_id = -1
	drop_timer = drop_return_timeout_sec
	_transition_to(DataTypes.FLAG_DROPPED, -1, &"flag_dropped", true)
	return true


func try_return(unit: Object = null) -> bool:
	if state != DataTypes.FLAG_DROPPED:
		return false

	if unit != null:
		if not is_instance_valid(unit):
			return false
		var unit_team_val: Variant = unit.get("team_id")
		if not (unit_team_val is int) or int(unit_team_val) != team_id:
			return false

	carrier = null
	carrier_id = -1
	drop_timer = 0.0
	_transition_to(DataTypes.FLAG_RETURNED, -1, &"flag_returned", false)
	reset_to_vault()
	return true


func try_score(scoring_unit: Object) -> bool:
	if state != DataTypes.FLAG_CARRIED:
		return false
	if scoring_unit == null or scoring_unit != carrier or not is_instance_valid(scoring_unit):
		return false

	var can_carry_val: Variant = scoring_unit.get("can_carry_flag")
	if not (can_carry_val is bool) or bool(can_carry_val) != true:
		return false

	var scoring_team_val: Variant = scoring_unit.get("team_id")
	if not (scoring_team_val is int):
		return false
	var scoring_team: int = int(scoring_team_val)
	if scoring_team == DataTypes.TEAM_NEUTRAL or scoring_team == team_id:
		return false

	var scorer_id: int = carrier_id
	carrier = null
	carrier_id = -1
	score_reset_timer = score_reset_delay_sec
	_transition_to(DataTypes.FLAG_SCORED, scorer_id, &"flag_scored", false)
	flag_scored.emit(scoring_team, team_id)
	return true


func reset_to_vault() -> void:
	carrier = null
	carrier_id = -1
	drop_timer = 0.0
	score_reset_timer = 0.0
	_set_safe_world_pos(vault_position)
	_transition_to(DataTypes.FLAG_VAULT, -1, &"", false)


func step_timers(delta: float) -> void:
	if delta <= 0.0:
		return

	if state == DataTypes.FLAG_CARRIED:
		if carrier == null or not is_instance_valid(carrier):
			drop()
			return
		var hp_val: Variant = carrier.get("hp")
		if (hp_val is int or hp_val is float) and float(hp_val) <= 0.0:
			drop()
			return
		if carrier is Node3D and is_inside_tree() and (carrier as Node3D).is_inside_tree():
			global_position = (carrier as Node3D).global_position + Vector3(0.0, 2.0, 0.0)
	elif state == DataTypes.FLAG_DROPPED:
		drop_timer -= delta
		if drop_timer <= 0.0:
			try_return(null)
	elif state == DataTypes.FLAG_SCORED:
		score_reset_timer -= delta
		if score_reset_timer <= 0.0:
			reset_to_vault()


func _physics_process(delta: float) -> void:
	step_timers(delta)


func _on_body_entered(body: Node3D) -> void:
	if state == DataTypes.FLAG_VAULT or state == DataTypes.FLAG_DROPPED:
		if try_pickup(body):
			return
		if state == DataTypes.FLAG_DROPPED:
			try_return(body)


func _on_vault_door_destroyed(_door: DestructibleStructure) -> void:
	vault_door_intact = false


func _transition_to(
	new_state: StringName,
	new_carrier_id: int,
	sfx_key: StringName,
	sfx_spatial: bool
) -> void:
	state = new_state
	var pos: Vector3 = _safe_world_pos()
	state_changed.emit(team_id, state, new_carrier_id, pos)

	var events: Node = _get_game_events()
	if events != null:
		events.flag_state_changed.emit(team_id, state, new_carrier_id, pos)
		if sfx_key != &"":
			events.sfx_requested.emit(sfx_key, pos, sfx_spatial)


func _extract_unit_id(unit: Object) -> int:
	var pid: Variant = unit.get("player_id")
	if pid is int:
		return int(pid)
	var uid: Variant = unit.get("unit_id")
	if uid is int:
		return int(uid)
	return int(unit.get_instance_id())


func _safe_world_pos() -> Vector3:
	return global_position if is_inside_tree() else position


func _set_safe_world_pos(pos: Vector3) -> void:
	if is_inside_tree():
		global_position = pos
	else:
		position = pos


func _get_game_events() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameEvents")
