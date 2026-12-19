class_name MatchController
extends Node
## Match rules & win-condition arbiter.
## Tracks flag capture score (first to 3), 10-min timer, optional base annihilation,
## and Sudden Death overtime tiebreaker.

const REASON_FLAG_CAPTURE: StringName = &"flag_capture"
const REASON_BASE_ANNIHILATION: StringName = &"base_annihilation"
const REASON_TIMER_EXPIRED: StringName = &"timer_expired"
const REASON_OVERTIME_CAPTURE: StringName = &"overtime_capture"
const REASON_OVERTIME_TIEBREAKER: StringName = &"overtime_tiebreaker"

signal score_changed(team_id: int, new_score: int, score_limit: int)
signal overtime_started(overtime_limit_sec: float)
signal match_ended(winner_team_id: int, reason: StringName)

@export var score_limit: int = 3
@export var match_time_limit_sec: float = 600.0
@export var overtime_limit_sec: float = 180.0
@export var allow_base_annihilation: bool = true

const UNLIMITED_TIME_SENTINEL: float = 0.0

var scores: Dictionary = {
	DataTypes.TEAM_BLUE: 0,
	DataTypes.TEAM_RED: 0,
}
var destruction_counts: Dictionary = {
	DataTypes.TEAM_BLUE: 0,
	DataTypes.TEAM_RED: 0,
}
var time_remaining_sec: float = 600.0
var elapsed_time_sec: float = 0.0
var is_unlimited_time: bool = false
var is_overtime: bool = false
var is_match_over: bool = false
var winner_team_id: int = DataTypes.TEAM_NEUTRAL
var win_reason: StringName = &""


func _ready() -> void:
	time_remaining_sec = match_time_limit_sec
	_connect_game_events()


func start_match(
	p_score_limit: int = 3,
	p_match_time_limit_sec: float = 600.0,
	p_allow_base_annihilation: bool = true
) -> void:
	score_limit = maxi(1, p_score_limit)
	is_unlimited_time = p_match_time_limit_sec <= 0.0
	match_time_limit_sec = 0.0 if is_unlimited_time else maxf(1.0, p_match_time_limit_sec)
	allow_base_annihilation = p_allow_base_annihilation
	scores[DataTypes.TEAM_BLUE] = 0
	scores[DataTypes.TEAM_RED] = 0
	destruction_counts[DataTypes.TEAM_BLUE] = 0
	destruction_counts[DataTypes.TEAM_RED] = 0
	time_remaining_sec = -1.0 if is_unlimited_time else match_time_limit_sec
	elapsed_time_sec = 0.0
	is_overtime = false
	is_match_over = false
	winner_team_id = DataTypes.TEAM_NEUTRAL
	win_reason = &""


func get_score(team_id: int) -> int:
	return int(scores.get(team_id, 0))


func record_flag_capture(scoring_team_id: int) -> void:
	if is_match_over:
		return
	if scoring_team_id != DataTypes.TEAM_BLUE and scoring_team_id != DataTypes.TEAM_RED:
		return

	var new_score: int = int(scores.get(scoring_team_id, 0)) + 1
	scores[scoring_team_id] = new_score
	score_changed.emit(scoring_team_id, new_score, score_limit)

	var events: Node = _get_game_events()
	if events != null:
		events.score_updated.emit(scoring_team_id, new_score, score_limit)

	if is_overtime:
		_end_match(scoring_team_id, REASON_OVERTIME_CAPTURE)
	elif new_score >= score_limit:
		_end_match(scoring_team_id, REASON_FLAG_CAPTURE)


func record_command_core_destroyed(destroyed_team_id: int) -> void:
	if is_match_over or not allow_base_annihilation:
		return
	var winning_team: int = _opposing_team(destroyed_team_id)
	if winning_team == DataTypes.TEAM_NEUTRAL:
		return
	_end_match(winning_team, REASON_BASE_ANNIHILATION)


func record_destruction(credit_team_id: int) -> void:
	if is_match_over:
		return
	if credit_team_id != DataTypes.TEAM_BLUE and credit_team_id != DataTypes.TEAM_RED:
		return
	destruction_counts[credit_team_id] = int(destruction_counts.get(credit_team_id, 0)) + 1


func tick(delta: float) -> void:
	if is_match_over or delta <= 0.0:
		return

	elapsed_time_sec += delta
	if is_unlimited_time:
		return

	time_remaining_sec = maxf(0.0, time_remaining_sec - delta)
	if time_remaining_sec > 0.0:
		return

	if not is_overtime:
		var blue_score: int = get_score(DataTypes.TEAM_BLUE)
		var red_score: int = get_score(DataTypes.TEAM_RED)
		if blue_score > red_score:
			_end_match(DataTypes.TEAM_BLUE, REASON_TIMER_EXPIRED)
		elif red_score > blue_score:
			_end_match(DataTypes.TEAM_RED, REASON_TIMER_EXPIRED)
		else:
			is_overtime = true
			time_remaining_sec = overtime_limit_sec
			overtime_started.emit(overtime_limit_sec)
	else:
		var blue_dest: int = int(destruction_counts.get(DataTypes.TEAM_BLUE, 0))
		var red_dest: int = int(destruction_counts.get(DataTypes.TEAM_RED, 0))
		if blue_dest > red_dest:
			_end_match(DataTypes.TEAM_BLUE, REASON_OVERTIME_TIEBREAKER)
		elif red_dest > blue_dest:
			_end_match(DataTypes.TEAM_RED, REASON_OVERTIME_TIEBREAKER)
		else:
			_end_match(DataTypes.TEAM_NEUTRAL, REASON_OVERTIME_TIEBREAKER)


func _end_match(p_winner_team_id: int, p_reason: StringName) -> void:
	if is_match_over:
		return
	is_match_over = true
	winner_team_id = p_winner_team_id
	win_reason = p_reason
	match_ended.emit(winner_team_id, win_reason)


func _connect_game_events() -> void:
	var events: Node = _get_game_events()
	if events == null:
		return
	if not events.flag_state_changed.is_connected(_on_flag_state_changed):
		events.flag_state_changed.connect(_on_flag_state_changed)
	if not events.structure_destroyed.is_connected(_on_structure_destroyed):
		events.structure_destroyed.connect(_on_structure_destroyed)
	if not events.unit_destroyed.is_connected(_on_unit_destroyed):
		events.unit_destroyed.connect(_on_unit_destroyed)


func _on_flag_state_changed(
	flag_team_id: int,
	new_state: StringName,
	_carrier_id: int,
	_world_pos: Vector3
) -> void:
	if new_state != DataTypes.FLAG_SCORED:
		return
	var scoring_team: int = _opposing_team(flag_team_id)
	if scoring_team != DataTypes.TEAM_NEUTRAL:
		record_flag_capture(scoring_team)


func _on_structure_destroyed(
	_structure_id: StringName,
	structure_type: StringName,
	structure_team_id: int,
	_world_pos: Vector3
) -> void:
	var credit_team: int = _opposing_team(structure_team_id)
	if credit_team != DataTypes.TEAM_NEUTRAL:
		record_destruction(credit_team)
	if structure_type == &"command_core":
		record_command_core_destroyed(structure_team_id)


func _on_unit_destroyed(
	_unit_id: int,
	unit_team_id: int,
	_vehicle_type: StringName,
	_killer_id: int,
	_world_pos: Vector3
) -> void:
	var credit_team: int = _opposing_team(unit_team_id)
	if credit_team != DataTypes.TEAM_NEUTRAL:
		record_destruction(credit_team)


func _opposing_team(team_id: int) -> int:
	if team_id == DataTypes.TEAM_BLUE:
		return DataTypes.TEAM_RED
	if team_id == DataTypes.TEAM_RED:
		return DataTypes.TEAM_BLUE
	return DataTypes.TEAM_NEUTRAL


func _get_game_events() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameEvents")
