class_name TacticalCamera
extends Camera3D
## Angled overhead follow camera with smooth tracking, clamped zoom [18.0, 34.0],
## and screen-shake feedback for Vehicular CTF.

const MIN_ZOOM_HEIGHT: float = 26.0
const MAX_ZOOM_HEIGHT: float = 56.0
const DEFAULT_ZOOM_HEIGHT: float = 38.0
const DEFAULT_PITCH_DEG: float = 56.0

@export_range(26.0, 56.0, 0.5) var zoom_height: float = DEFAULT_ZOOM_HEIGHT:
	set(value):
		zoom_height = clampf(value, MIN_ZOOM_HEIGHT, MAX_ZOOM_HEIGHT)

@export_range(35.0, 80.0, 1.0) var pitch_angle_deg: float = DEFAULT_PITCH_DEG
@export_range(1.0, 30.0, 0.5) var follow_smooth_speed: float = 8.0
@export var zoom_step: float = 3.0
@export var look_ahead_distance: float = 0.0
@export var zoom_in_action: StringName = &"camera_zoom_in"
@export var zoom_out_action: StringName = &"camera_zoom_out"
@export var enable_input_zoom: bool = true

var _target: Node3D = null
var _focus_position: Vector3 = Vector3.ZERO
var _shake_intensity: float = 0.0
var _shake_duration: float = 0.0
var _shake_time_remaining: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	zoom_height = clampf(zoom_height, MIN_ZOOM_HEIGHT, MAX_ZOOM_HEIGHT)
	if is_instance_valid(_target):
		snap_to_target()


func _process(delta: float) -> void:
	if enable_input_zoom:
		_poll_zoom_input()

	if is_instance_valid(_target):
		var target_pos: Vector3 = _target.global_position
		if look_ahead_distance > 0.0:
			var forward: Vector3 = -_target.global_transform.basis.z
			forward.y = 0.0
			if forward.length_squared() > 0.0001:
				target_pos += forward.normalized() * look_ahead_distance
		var weight: float = 1.0 - exp(-follow_smooth_speed * maxf(delta, 0.0))
		_focus_position = _focus_position.lerp(target_pos, weight)

	var desired_pos: Vector3 = compute_desired_position(_focus_position)
	var shake_offset: Vector3 = _compute_shake_offset(delta)
	global_position = desired_pos + shake_offset
	if global_position.distance_squared_to(_focus_position) > 0.001:
		look_at(_focus_position, Vector3.UP)


func set_target(node: Node3D, snap: bool = false) -> void:
	_target = node
	if is_instance_valid(_target) and snap:
		snap_to_target()


func clear_target() -> void:
	_target = null


func get_target() -> Node3D:
	return _target if is_instance_valid(_target) else null


func snap_to_target() -> void:
	if is_instance_valid(_target):
		_focus_position = _target.global_position
	global_position = compute_desired_position(_focus_position)
	if global_position.distance_squared_to(_focus_position) > 0.001:
		look_at(_focus_position, Vector3.UP)


func set_zoom_height(height: float) -> void:
	zoom_height = clampf(height, MIN_ZOOM_HEIGHT, MAX_ZOOM_HEIGHT)


func adjust_zoom(delta_height: float) -> void:
	set_zoom_height(zoom_height + delta_height)


func get_zoom_height() -> float:
	return zoom_height


func add_screen_shake(intensity: float, duration: float = 0.25) -> void:
	if intensity <= 0.0 or duration <= 0.0:
		return
	_shake_intensity = maxf(_shake_intensity, intensity)
	_shake_duration = maxf(_shake_duration, duration)
	_shake_time_remaining = maxf(_shake_time_remaining, duration)


func is_shaking() -> bool:
	return _shake_time_remaining > 0.0 and _shake_intensity > 0.0


func compute_desired_position(target_pos: Vector3) -> Vector3:
	var clamped_height: float = clampf(zoom_height, MIN_ZOOM_HEIGHT, MAX_ZOOM_HEIGHT)
	var pitch_rad: float = deg_to_rad(clampf(pitch_angle_deg, 30.0, 80.0))
	var horizontal_offset: float = clamped_height / maxf(tan(pitch_rad), 0.1)
	return target_pos + Vector3(0.0, clamped_height, horizontal_offset)


func _compute_shake_offset(delta: float) -> Vector3:
	if _shake_time_remaining <= 0.0 or _shake_duration <= 0.0:
		_shake_intensity = 0.0
		_shake_duration = 0.0
		_shake_time_remaining = 0.0
		return Vector3.ZERO
	_shake_time_remaining = maxf(0.0, _shake_time_remaining - maxf(delta, 0.0))
	var ratio: float = _shake_time_remaining / _shake_duration
	var current_strength: float = _shake_intensity * ratio
	return Vector3(
		_rng.randf_range(-current_strength, current_strength),
		_rng.randf_range(-current_strength * 0.5, current_strength * 0.5),
		_rng.randf_range(-current_strength, current_strength)
	)


func _poll_zoom_input() -> void:
	if InputMap.has_action(zoom_in_action) and Input.is_action_just_pressed(zoom_in_action):
		adjust_zoom(-zoom_step)
	if InputMap.has_action(zoom_out_action) and Input.is_action_just_pressed(zoom_out_action):
		adjust_zoom(zoom_step)
