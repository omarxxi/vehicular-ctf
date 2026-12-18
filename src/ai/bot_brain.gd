class_name BotBrain
extends Node
## PvCPU finite-state machine bot controller for Vehicular CTF.
## Respects strict role asymmetry (ASV breaches, Helicopter clears mines, Jeep carries flag, Tank defends/fights)
## and reacts to GameEvents signals (flag_state_changed, structure_destroyed, unit_destroyed).

enum State {
	SELECT_VEHICLE,
	BREACH_DEFENSES,
	CLEAR_MINES,
	CAPTURE_FLAG,
	RETURN_FLAG,
	DEFEND_BASE,
	RESUPPLY,
}

signal state_changed(previous_state: State, new_state: State)
signal vehicle_choice_requested(vehicle_id: StringName)

@export var team_id: int = DataTypes.TEAM_RED
@export var bot_player_id: int = 99
@export var attack_range_m: float = 32.0
@export var arrival_tolerance_m: float = 4.0

var current_state: State = State.SELECT_VEHICLE
var current_vehicle_type: StringName = &""
var enemy_vault_unlocked: bool = false

var home_base_pos: Vector3 = Vector3.ZERO
var home_capture_pad_pos: Vector3 = Vector3.ZERO
var enemy_vault_pos: Vector3 = Vector3(100.0, 0.0, 0.0)
var enemy_vault_door_pos: Vector3 = Vector3(90.0, 0.0, 0.0)

var own_flag_state: StringName = DataTypes.FLAG_VAULT
var own_flag_pos: Vector3 = Vector3.ZERO
var own_flag_carrier_id: int = -1

var enemy_flag_state: StringName = DataTypes.FLAG_VAULT
var enemy_flag_pos: Vector3 = Vector3(100.0, 0.0, 0.0)
var enemy_flag_carrier_id: int = -1

var known_mine_positions: Array[Vector3] = []
var destroyed_structures: Dictionary = {}
var neutral_objectives: Array[Vector3] = []
var ramp_positions: Array[Vector3] = []
var owned_neutral_count: int = 0
var needs_resupply: bool = false
var enemy_vehicle_pos: Vector3 = Vector3.ZERO
var has_enemy_vehicle: bool = false
var last_known_enemy_pos: Vector3 = Vector3.ZERO
var _last_known_enemy_timer: float = 0.0

## Stuck-state deadlock recovery state
var _last_progress_pos: Vector3 = Vector3.INF
var _stuck_timer: float = 0.0
var _unstuck_timer: float = 0.0
var _unstuck_turn_dir: float = 1.0


func _ready() -> void:
	_connect_game_events()
	evaluate_state()


func configure_map_objectives(
	p_home_base_pos: Vector3,
	p_home_capture_pad_pos: Vector3,
	p_enemy_vault_pos: Vector3,
	p_enemy_vault_door_pos: Vector3
) -> void:
	home_base_pos = p_home_base_pos
	home_capture_pad_pos = p_home_capture_pad_pos
	enemy_vault_pos = p_enemy_vault_pos
	enemy_vault_door_pos = p_enemy_vault_door_pos
	own_flag_pos = p_home_base_pos
	enemy_flag_pos = p_enemy_vault_pos
	evaluate_state()


func set_ramp_positions(ramps: Array) -> void:
	ramp_positions.clear()
	for r: Variant in ramps:
		if r is Vector3:
			ramp_positions.append(r as Vector3)


## Aggressive hysteresis resupply check: only retreats when critically low (<20% HP/fuel or empty ammo).
func update_resource_state(hp_ratio: float, fuel_ratio: float, ammo_ratio: float) -> void:
	if not needs_resupply:
		if hp_ratio < 0.20 or fuel_ratio < 0.20 or ammo_ratio <= 0.0:
			needs_resupply = true
	else:
		if hp_ratio >= 0.80 and fuel_ratio >= 0.85 and ammo_ratio >= 0.75:
			needs_resupply = false


## Detects zero-velocity / wall-wedged deadlocks and decays fair FoW last-known-contact sweep timer.
func update_navigation_tick(bot_pos: Vector3, delta: float) -> void:
	if delta <= 0.0:
		return
	if not has_enemy_vehicle and _last_known_enemy_timer > 0.0:
		_last_known_enemy_timer = maxf(0.0, _last_known_enemy_timer - delta)
		if bot_pos.distance_to(last_known_enemy_pos) < 8.0:
			_last_known_enemy_timer = 0.0
	if _unstuck_timer > 0.0:
		_unstuck_timer = maxf(0.0, _unstuck_timer - delta)
		return
	if not _last_progress_pos.is_finite():
		_last_progress_pos = bot_pos
		_stuck_timer = 0.0
		return
	var moved_sq: float = Vector2(bot_pos.x - _last_progress_pos.x, bot_pos.z - _last_progress_pos.z).length_squared()
	if moved_sq >= 0.64:
		_last_progress_pos = bot_pos
		_stuck_timer = 0.0
	else:
		_stuck_timer += delta
		if _stuck_timer >= 0.85:
			_stuck_timer = 0.0
			_unstuck_timer = 0.65
			_unstuck_turn_dir = -_unstuck_turn_dir
			_last_progress_pos = bot_pos


func set_tactical_context(
	p_enemy_pos: Vector3,
	p_has_enemy: bool,
	p_uncaptured_nodes: Array,
	p_owned_neutral_count: int = 0,
	p_needs_resupply: Variant = null
) -> void:
	enemy_vehicle_pos = p_enemy_pos
	has_enemy_vehicle = p_has_enemy
	if p_has_enemy:
		last_known_enemy_pos = p_enemy_pos
		_last_known_enemy_timer = 5.0
	owned_neutral_count = maxi(0, p_owned_neutral_count)
	if p_needs_resupply is bool:
		needs_resupply = bool(p_needs_resupply)
	neutral_objectives.clear()
	for pos_v: Variant in p_uncaptured_nodes:
		if pos_v is Vector3:
			neutral_objectives.append(pos_v as Vector3)
	evaluate_state()


func set_active_vehicle(vehicle_type: StringName) -> void:
	current_vehicle_type = vehicle_type
	_last_progress_pos = Vector3.INF
	_stuck_timer = 0.0
	_unstuck_timer = 0.0
	evaluate_state()


func report_detected_mine(world_pos: Vector3) -> void:
	for existing: Vector3 in known_mine_positions:
		if existing.distance_squared_to(world_pos) < 4.0:
			return
	known_mine_positions.append(world_pos)
	evaluate_state()


func clear_detected_mine(world_pos: Vector3, tolerance_m: float = 3.0) -> void:
	var tol_sq: float = tolerance_m * tolerance_m
	for idx: int in range(known_mine_positions.size() - 1, -1, -1):
		if known_mine_positions[idx].distance_squared_to(world_pos) <= tol_sq:
			known_mine_positions.remove_at(idx)
	evaluate_state()


func get_state() -> State:
	return current_state


func get_state_name(state: State = current_state) -> StringName:
	match state:
		State.SELECT_VEHICLE:
			return &"SELECT_VEHICLE"
		State.BREACH_DEFENSES:
			return &"BREACH_DEFENSES"
		State.CLEAR_MINES:
			return &"CLEAR_MINES"
		State.CAPTURE_FLAG:
			return &"CAPTURE_FLAG"
		State.RETURN_FLAG:
			return &"RETURN_FLAG"
		State.DEFEND_BASE:
			return &"DEFEND_BASE"
		State.RESUPPLY:
			return &"RESUPPLY"
	return &"SELECT_VEHICLE"


const ASSAULT_ROTATION: Array[StringName] = [&"tank", &"asv", &"helicopter", &"jeep"]
var _spawn_rotation_index: int = 0


func choose_recommended_vehicle() -> StringName:
	# Priority 1: Defend home base if own flag is taken
	if own_flag_state == DataTypes.FLAG_CARRIED:
		return &"tank"
	# Priority 2: Only Helicopter can detect and clear mines
	if not known_mine_positions.is_empty():
		return &"helicopter"
	# Priority 3: Once enemy vault is unlocked, ONLY Jeep can carry the flag
	if enemy_vault_unlocked or enemy_flag_state == DataTypes.FLAG_DROPPED:
		return &"jeep"
	# Priority 4: Rotate deployments across all 4 vehicles (Tank, ASV, Helicopter, Jeep)
	var pick: StringName = ASSAULT_ROTATION[_spawn_rotation_index % ASSAULT_ROTATION.size()]
	_spawn_rotation_index += 1
	return pick


func evaluate_state() -> State:
	var next_state: State = _determine_next_state()
	if next_state != current_state:
		var prev_state: State = current_state
		current_state = next_state
		state_changed.emit(prev_state, current_state)

	if current_state == State.SELECT_VEHICLE:
		var choice: StringName = choose_recommended_vehicle()
		vehicle_choice_requested.emit(choice)
		_emit_bay_request(&"swap")

	return current_state


func get_current_objective_position() -> Vector3:
	match current_state:
		State.SELECT_VEHICLE, State.RESUPPLY:
			return home_base_pos
		State.RETURN_FLAG:
			return home_capture_pad_pos
		State.DEFEND_BASE:
			return own_flag_pos
		State.CLEAR_MINES:
			if not known_mine_positions.is_empty():
				return known_mine_positions[0]
			return enemy_vault_door_pos
		State.BREACH_DEFENSES:
			# Fair FoW sweep toward last known enemy contact if sight just broke
			if not has_enemy_vehicle and _last_known_enemy_timer > 0.0:
				return last_known_enemy_pos
			# Contest 1 opening neutral beacon, then push aggressively onto the enemy Flag Building
			if owned_neutral_count == 0 and not neutral_objectives.is_empty():
				return neutral_objectives[0]
			return enemy_vault_door_pos
		State.CAPTURE_FLAG:
			if enemy_flag_state == DataTypes.FLAG_DROPPED:
				return enemy_flag_pos
			return enemy_vault_pos
	return home_base_pos


## Routes ground bots via the nearest RP ramp tile when target is on a different elevation tier (> 1.5m Y delta).
func resolve_navigation_waypoint(bot_pos: Vector3, target_pos: Vector3) -> Vector3:
	if current_vehicle_type == &"helicopter" or ramp_positions.is_empty():
		return target_pos
	if absf(target_pos.y - bot_pos.y) <= 1.5:
		return target_pos
	var best_ramp: Vector3 = target_pos
	var best_dist_sq: float = INF
	for ramp_pt: Vector3 in ramp_positions:
		var d_sq: float = Vector2(ramp_pt.x - bot_pos.x, ramp_pt.z - bot_pos.z).length_squared()
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_ramp = ramp_pt
	if best_dist_sq > 36.0:
		return best_ramp
	return target_pos


func compute_action(bot_pos: Vector3, bot_forward: Vector3) -> Dictionary:
	var objective_pos: Vector3 = get_current_objective_position()
	var target_pos: Vector3 = resolve_navigation_waypoint(bot_pos, objective_pos)
	var to_target: Vector3 = target_pos - bot_pos
	to_target.y = 0.0
	var dist: float = to_target.length()

	var move_input := Vector2.ZERO
	if _unstuck_timer > 0.0 and dist > arrival_tolerance_m:
		# Active deadlock escape: reverse/turn away from obstacle
		move_input = Vector2(_unstuck_turn_dir, -0.65)
	elif dist > arrival_tolerance_m:
		var dir: Vector3 = to_target / dist
		var fwd := Vector3(bot_forward.x, 0.0, bot_forward.z)
		if fwd.length_squared() < 0.0001:
			fwd = Vector3.FORWARD
		else:
			fwd = fwd.normalized()
		var right: Vector3 = fwd.cross(Vector3.UP).normalized()
		var forward_dot: float = clampf(fwd.dot(dir), -1.0, 1.0)
		var right_dot: float = clampf(right.dot(dir), -1.0, 1.0)
		# Always maintain forward throttle while steering so ground vehicles never stall or back into base walls
		var steer: float = right_dot
		var throttle: float = maxf(0.55, forward_dot)
		if forward_dot < 0.15:
			steer = 1.0 if right_dot >= 0.0 else -1.0
			throttle = 0.60
		move_input = Vector2(clampf(steer, -1.0, 1.0), clampf(throttle, 0.0, 1.0))

	# Engage enemy vehicle if within combat/vision range; otherwise aim at objective
	var aim_target: Vector3 = target_pos
	var enemy_in_range: bool = false
	if has_enemy_vehicle:
		var enemy_dist: float = Vector3(enemy_vehicle_pos.x - bot_pos.x, 0.0, enemy_vehicle_pos.z - bot_pos.z).length()
		if enemy_dist <= attack_range_m * 1.4:
			aim_target = enemy_vehicle_pos
			enemy_in_range = enemy_dist <= attack_range_m * 1.15

	var should_fire_primary: bool = enemy_in_range
	var should_fire_secondary: bool = false
	match current_state:
		State.BREACH_DEFENSES:
			should_fire_primary = should_fire_primary or (dist <= attack_range_m)
		State.CLEAR_MINES:
			should_fire_primary = should_fire_primary or (current_vehicle_type == &"helicopter" and dist <= attack_range_m)
		State.DEFEND_BASE:
			should_fire_primary = should_fire_primary or (dist <= attack_range_m)
		State.RETURN_FLAG:
			should_fire_secondary = current_vehicle_type == &"jeep" and dist > arrival_tolerance_m * 3.0

	return {
		"state": current_state,
		"target_pos": target_pos,
		"move_input": move_input,
		"aim_target": aim_target,
		"fire_primary": should_fire_primary,
		"fire_secondary": should_fire_secondary,
	}


func _determine_next_state() -> State:
	if current_vehicle_type == &"":
		return State.SELECT_VEHICLE

	# Priority 1: Return to base to resupply if HP, fuel, or primary ammo is critically low
	if needs_resupply and not (enemy_flag_state == DataTypes.FLAG_CARRIED and enemy_flag_carrier_id == bot_player_id):
		return State.RESUPPLY

	# Priority 2: If this bot is carrying the enemy flag, sprint straight to home capture pad
	if enemy_flag_state == DataTypes.FLAG_CARRIED and enemy_flag_carrier_id == bot_player_id:
		return State.RETURN_FLAG

	# Priority 3: Defend base / intercept enemy flag carrier if our own flag is taken or dropped
	if own_flag_state == DataTypes.FLAG_CARRIED or own_flag_state == DataTypes.FLAG_DROPPED:
		return State.DEFEND_BASE

	# Priority 4: Clear mines if any are detected (requires Helicopter; otherwise request swap)
	if not known_mine_positions.is_empty():
		if current_vehicle_type == &"helicopter":
			return State.CLEAR_MINES
		return State.SELECT_VEHICLE

	# Priority 5: Breach enemy Flag Building (after opening beacon capture) to expose the flag
	if not enemy_vault_unlocked:
		if current_vehicle_type == &"jeep":
			return State.SELECT_VEHICLE
		return State.BREACH_DEFENSES

	# Priority 6: Enemy Flag Building is destroyed: deploy Jeep to extract the exposed flag
	if current_vehicle_type != &"jeep":
		return State.SELECT_VEHICLE
	return State.CAPTURE_FLAG


func _connect_game_events() -> void:
	var events := get_node_or_null("/root/GameEvents")
	if events == null:
		return
	if events.has_signal(&"flag_state_changed") and not events.is_connected(&"flag_state_changed", _on_flag_state_changed):
		events.connect(&"flag_state_changed", _on_flag_state_changed)
	if events.has_signal(&"structure_destroyed") and not events.is_connected(&"structure_destroyed", _on_structure_destroyed):
		events.connect(&"structure_destroyed", _on_structure_destroyed)
	if events.has_signal(&"unit_destroyed") and not events.is_connected(&"unit_destroyed", _on_unit_destroyed):
		events.connect(&"unit_destroyed", _on_unit_destroyed)


func _on_flag_state_changed(
	flag_team_id: int,
	new_state: StringName,
	carrier_id: int,
	world_pos: Vector3
) -> void:
	if flag_team_id == team_id:
		own_flag_state = new_state
		own_flag_carrier_id = carrier_id
		own_flag_pos = world_pos
	else:
		enemy_flag_state = new_state
		enemy_flag_carrier_id = carrier_id
		enemy_flag_pos = world_pos
		if new_state == DataTypes.FLAG_CARRIED or new_state == DataTypes.FLAG_DROPPED:
			enemy_vault_unlocked = true
	evaluate_state()


func _on_structure_destroyed(
	structure_id: StringName,
	structure_type: StringName,
	structure_team_id: int,
	_world_pos: Vector3
) -> void:
	destroyed_structures[structure_id] = structure_type
	if structure_team_id != team_id and structure_type == &"vault_door":
		enemy_vault_unlocked = true
	evaluate_state()


func _on_unit_destroyed(
	unit_id: int,
	destroyed_team_id: int,
	_vehicle_type: StringName,
	_killer_id: int,
	_world_pos: Vector3
) -> void:
	if unit_id == bot_player_id and destroyed_team_id == team_id:
		current_vehicle_type = &""
		if enemy_flag_carrier_id == bot_player_id:
			enemy_flag_carrier_id = -1
		evaluate_state()


func _emit_bay_request(action: StringName) -> void:
	var events := get_node_or_null("/root/GameEvents")
	if events != null and events.has_signal(&"vehicle_bay_requested"):
		events.emit_signal(&"vehicle_bay_requested", bot_player_id, team_id, action)
