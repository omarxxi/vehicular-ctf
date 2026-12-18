class_name VehicleInput
extends RefCounted
## Runtime InputMap registration, mouse-plane aim helper, human-readable label formatter,
## and remapping manager for Keyboard/Mouse + Gamepad (Milestone 2.6).
## - Player 1: KB/M (WASD + Mouse Aim + LMB/RMB or Q/E + F/G) + Gamepad Device 0 strictly.
## - Player 2: Shared KB (Arrows + Num7/Num9 or [/] + Enter/R-Shift) + Gamepad Device 1 strictly.

const SETTINGS_PATH: String = "user://settings_input.cfg"
const SECTION_BINDINGS: String = "input_bindings"
const DEFAULT_DEADZONE: float = 0.2

const PLAYER_ACTIONS: Array[StringName] = [
	&"move_forward",
	&"move_backward",
	&"move_left",
	&"move_right",
	&"turret_aim_left",
	&"turret_aim_right",
	&"turret_aim_up",
	&"turret_aim_down",
	&"fire_primary",
	&"fire_secondary",
	&"bay_interact",
	&"vehicle_swap_next",
	&"vehicle_swap_prev",
	&"camera_zoom_in",
	&"camera_zoom_out",
	&"bailout",
	&"toggle_headlights",
]

const SHARED_ACTIONS: Array[StringName] = [
	&"pause",
	&"hud_toggle",
]

static var _initialized: bool = false


static func get_player_action_name(player_id: int, base_action: StringName) -> StringName:
	var prefix: String = "p2_" if player_id == 1 else "p1_"
	return StringName(prefix + String(base_action))


static func get_all_managed_actions() -> Array[StringName]:
	var actions: Array[StringName] = []
	for pid: int in [0, 1]:
		for base_action: StringName in PLAYER_ACTIONS:
			actions.append(get_player_action_name(pid, base_action))
	for shared_action: StringName in SHARED_ACTIONS:
		actions.append(shared_action)
	return actions


static func ensure_actions_registered(load_saved: bool = true) -> void:
	if _initialized:
		return
	register_default_bindings()
	if load_saved and FileAccess.file_exists(SETTINGS_PATH):
		load_bindings(SETTINGS_PATH)
	_initialized = true


static func register_default_bindings() -> void:
	var defaults: Dictionary = _build_default_binding_map()
	for action_name: StringName in defaults.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name, DEFAULT_DEADZONE)
		else:
			InputMap.action_erase_events(action_name)
			InputMap.action_set_deadzone(action_name, DEFAULT_DEADZONE)
		var events: Array = defaults[action_name]
		for ev: InputEvent in events:
			InputMap.action_add_event(action_name, ev)


static func reset_to_defaults(save_after: bool = true) -> void:
	register_default_bindings()
	_initialized = true
	if save_after:
		save_bindings(SETTINGS_PATH)


static func remap_action(
	action_name: StringName,
	new_event: InputEvent,
	replace_same_device_category: bool = true,
	save_after: bool = true
) -> bool:
	if new_event == null:
		return false
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, DEFAULT_DEADZONE)
	if replace_same_device_category:
		var is_pad: bool = (new_event is InputEventJoypadButton or new_event is InputEventJoypadMotion)
		for existing: InputEvent in InputMap.action_get_events(action_name).duplicate():
			var existing_is_pad: bool = (existing is InputEventJoypadButton or existing is InputEventJoypadMotion)
			if existing_is_pad == is_pad:
				InputMap.action_erase_event(action_name, existing)
	else:
		InputMap.action_erase_events(action_name)
	InputMap.action_add_event(action_name, new_event)
	if save_after:
		save_bindings(SETTINGS_PATH)
	return true


static func save_bindings(path: String = SETTINGS_PATH) -> Error:
	var cfg := ConfigFile.new()
	for action_name: StringName in get_all_managed_actions():
		if not InputMap.has_action(action_name):
			continue
		var serialized: Array[Dictionary] = []
		for ev: InputEvent in InputMap.action_get_events(action_name):
			var entry: Dictionary = _serialize_event(ev)
			if not entry.is_empty():
				serialized.append(entry)
		cfg.set_value(SECTION_BINDINGS, String(action_name), serialized)
	return cfg.save(path)


const MOUSE_AIM_DEADZONE_M: float = 1.5


static func load_bindings(path: String = SETTINGS_PATH) -> Error:
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(path)
	if err != OK:
		return err
	var defaults: Dictionary = _build_default_binding_map()
	for action_name: StringName in get_all_managed_actions():
		var key: String = String(action_name)
		if not cfg.has_section_key(SECTION_BINDINGS, key):
			continue
		var raw_events: Variant = cfg.get_value(SECTION_BINDINGS, key, [])
		if not (raw_events is Array):
			continue
		var parsed: Array[InputEvent] = []
		for entry_v: Variant in (raw_events as Array):
			if entry_v is Dictionary:
				var ev: InputEvent = _deserialize_event(entry_v as Dictionary)
				if ev != null:
					parsed.append(ev)
		# Never wipe default bindings if the saved entry is empty or corrupted
		if parsed.is_empty():
			continue
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name, DEFAULT_DEADZONE)
		InputMap.action_erase_events(action_name)
		for ev: InputEvent in parsed:
			InputMap.action_add_event(action_name, ev)

	# Guarantee no critical action is ever left unbound
	for action_name: StringName in defaults.keys():
		if not InputMap.has_action(action_name) or InputMap.action_get_events(action_name).is_empty():
			if not InputMap.has_action(action_name):
				InputMap.add_action(action_name, DEFAULT_DEADZONE)
			for ev: InputEvent in (defaults[action_name] as Array):
				InputMap.action_add_event(action_name, ev)
	return OK


static func get_move_vector(player_id: int) -> Vector2:
	var fwd: StringName = get_player_action_name(player_id, &"move_forward")
	var back: StringName = get_player_action_name(player_id, &"move_backward")
	var left: StringName = get_player_action_name(player_id, &"move_left")
	var right: StringName = get_player_action_name(player_id, &"move_right")
	if not InputMap.has_action(fwd):
		return Vector2.ZERO
	var x: float = Input.get_action_strength(right) - Input.get_action_strength(left)
	var y: float = Input.get_action_strength(fwd) - Input.get_action_strength(back)
	var vec := Vector2(x, y)
	return vec.normalized() if vec.length() > 1.0 else vec


static func get_aim_stick_vector(player_id: int) -> Vector2:
	var left: StringName = get_player_action_name(player_id, &"turret_aim_left")
	var right: StringName = get_player_action_name(player_id, &"turret_aim_right")
	var up: StringName = get_player_action_name(player_id, &"turret_aim_up")
	var down: StringName = get_player_action_name(player_id, &"turret_aim_down")
	if not InputMap.has_action(left):
		return Vector2.ZERO
	return Vector2(
		Input.get_action_strength(right) - Input.get_action_strength(left),
		Input.get_action_strength(down) - Input.get_action_strength(up)
	)


## Returns -1.0 (left), +1.0 (right), or 0.0 when keyboard turret rotation keys are held.
static func get_turret_rotate_axis(player_id: int) -> float:
	var left: StringName = get_player_action_name(player_id, &"turret_aim_left")
	var right: StringName = get_player_action_name(player_id, &"turret_aim_right")
	if not InputMap.has_action(left):
		return 0.0
	return Input.get_action_strength(right) - Input.get_action_strength(left)


## Intersects screen mouse_pos ray with horizontal Plane(Vector3.UP, plane_y) (no physics collider snagging)
## and applies a 1.5m deadzone around origin so the turret/helicopter never flips wildly over the unit.
static func compute_mouse_aim_direction(
	camera: Camera3D,
	origin: Vector3,
	mouse_pos: Vector2,
	plane_y: float = 0.0,
	deadzone_m: float = MOUSE_AIM_DEADZONE_M
) -> Vector3:
	if camera == null or not is_instance_valid(camera) or not camera.is_inside_tree():
		return Vector3.ZERO
	var ray_origin: Vector3 = camera.project_ray_origin(mouse_pos)
	var ray_dir: Vector3 = camera.project_ray_normal(mouse_pos)
	return compute_plane_aim_direction(ray_origin, ray_dir, origin, plane_y, deadzone_m)


## Pure math helper for horizontal-plane cursor aiming (directly unit-testable in headless mode).
static func compute_plane_aim_direction(
	ray_origin: Vector3,
	ray_dir: Vector3,
	origin: Vector3,
	plane_y: float = 0.0,
	deadzone_m: float = MOUSE_AIM_DEADZONE_M
) -> Vector3:
	var aim_plane := Plane(Vector3.UP, plane_y)
	var hit: Variant = aim_plane.intersects_ray(ray_origin, ray_dir)
	if hit == null or not (hit is Vector3):
		return Vector3.ZERO
	var hit_pos: Vector3 = hit as Vector3
	var delta := Vector3(hit_pos.x - origin.x, 0.0, hit_pos.z - origin.z)
	var min_dist: float = maxf(0.1, deadzone_m)
	if delta.length_squared() < min_dist * min_dist:
		return Vector3.ZERO
	return delta.normalized()


static func is_action_pressed_for_player(player_id: int, base_action: StringName) -> bool:
	var action: StringName = get_player_action_name(player_id, base_action)
	if not InputMap.has_action(action):
		return false
	return Input.is_action_pressed(action)


static func is_action_just_pressed_for_player(player_id: int, base_action: StringName) -> bool:
	var action: StringName = get_player_action_name(player_id, base_action)
	if not InputMap.has_action(action):
		return false
	return Input.is_action_just_pressed(action)


## Formats an InputEvent into a concise, readable tactical label (no raw Godot strings).
static func format_event_short(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		var kc: int = k.physical_keycode if k.physical_keycode != 0 else k.keycode
		match kc:
			KEY_SPACE: return "Space"
			KEY_ENTER, KEY_KP_ENTER: return "Enter"
			KEY_SHIFT: return "R-Shift"
			KEY_BACKSPACE: return "Backspace"
			KEY_TAB: return "Tab"
			KEY_ESCAPE: return "Esc"
			KEY_UP: return "Up"
			KEY_DOWN: return "Down"
			KEY_LEFT: return "Left"
			KEY_RIGHT: return "Right"
			KEY_BRACKETLEFT: return "["
			KEY_BRACKETRIGHT: return "]"
			KEY_KP_7: return "Num 7"
			KEY_KP_9: return "Num 9"
			KEY_KP_ADD: return "Num +"
			KEY_KP_SUBTRACT: return "Num -"
			KEY_PAGEUP: return "PgUp"
			KEY_PAGEDOWN: return "PgDn"
			KEY_EQUAL: return "+"
			KEY_MINUS: return "-"
			_: return OS.get_keycode_string(kc)
	if ev is InputEventMouseButton:
		match (ev as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT: return "Mouse L"
			MOUSE_BUTTON_RIGHT: return "Mouse R"
			MOUSE_BUTTON_MIDDLE: return "Mouse M"
			MOUSE_BUTTON_WHEEL_UP: return "Wheel Up"
			MOUSE_BUTTON_WHEEL_DOWN: return "Wheel Dn"
			_: return "Mouse %d" % (ev as InputEventMouseButton).button_index
	if ev is InputEventJoypadButton:
		var jb := ev as InputEventJoypadButton
		match jb.button_index:
			JOY_BUTTON_A: return "A"
			JOY_BUTTON_B: return "B"
			JOY_BUTTON_X: return "X"
			JOY_BUTTON_Y: return "Y"
			JOY_BUTTON_LEFT_SHOULDER: return "LB"
			JOY_BUTTON_RIGHT_SHOULDER: return "RB"
			JOY_BUTTON_START: return "Start"
			JOY_BUTTON_BACK: return "Back"
			JOY_BUTTON_DPAD_UP: return "D-Pad Up"
			JOY_BUTTON_DPAD_DOWN: return "D-Pad Dn"
			JOY_BUTTON_DPAD_LEFT: return "D-Pad Left"
			JOY_BUTTON_DPAD_RIGHT: return "D-Pad Right"
			_: return "Btn %d" % jb.button_index
	if ev is InputEventJoypadMotion:
		var jm := ev as InputEventJoypadMotion
		match jm.axis:
			JOY_AXIS_LEFT_X: return "L-Stick Right" if jm.axis_value > 0.0 else "L-Stick Left"
			JOY_AXIS_LEFT_Y: return "L-Stick Down" if jm.axis_value > 0.0 else "L-Stick Up"
			JOY_AXIS_RIGHT_X: return "R-Stick Right" if jm.axis_value > 0.0 else "R-Stick Left"
			JOY_AXIS_RIGHT_Y: return "R-Stick Down" if jm.axis_value > 0.0 else "R-Stick Up"
			JOY_AXIS_TRIGGER_LEFT: return "LT"
			JOY_AXIS_TRIGGER_RIGHT: return "RT"
			_: return "Axis %d" % jm.axis
	return ev.as_text()


static func format_action_category(action_name: StringName, gamepad_only: bool) -> String:
	if not InputMap.has_action(action_name):
		return "UNBOUND"
	var parts: Array[String] = []
	for ev: InputEvent in InputMap.action_get_events(action_name):
		var is_pad: bool = (ev is InputEventJoypadButton or ev is InputEventJoypadMotion)
		if is_pad != gamepad_only:
			continue
		var lbl: String = format_event_short(ev)
		if not parts.has(lbl):
			parts.append(lbl)
		if parts.size() >= 2:
			break
	return " / ".join(parts) if not parts.is_empty() else "—"


static func _build_default_binding_map() -> Dictionary:
	return {
		# Player 1: KB/M (WASD + Mouse Aim / Q-E rotate + LMB/F + RMB/G) + Gamepad Device 0 STRICTLY
		&"p1_move_forward": [
			_key(KEY_W),
			_joy_axis(0, JOY_AXIS_LEFT_Y, -1.0),
		],
		&"p1_move_backward": [
			_key(KEY_S),
			_joy_axis(0, JOY_AXIS_LEFT_Y, 1.0),
		],
		&"p1_move_left": [
			_key(KEY_A),
			_joy_axis(0, JOY_AXIS_LEFT_X, -1.0),
		],
		&"p1_move_right": [
			_key(KEY_D),
			_joy_axis(0, JOY_AXIS_LEFT_X, 1.0),
		],
		&"p1_turret_aim_left": [
			_key(KEY_Q),
			_joy_axis(0, JOY_AXIS_RIGHT_X, -1.0),
		],
		&"p1_turret_aim_right": [
			_key(KEY_E),
			_joy_axis(0, JOY_AXIS_RIGHT_X, 1.0),
		],
		&"p1_turret_aim_up": [
			_joy_axis(0, JOY_AXIS_RIGHT_Y, -1.0),
		],
		&"p1_turret_aim_down": [
			_joy_axis(0, JOY_AXIS_RIGHT_Y, 1.0),
		],
		&"p1_fire_primary": [
			_mouse_btn(MOUSE_BUTTON_LEFT),
			_key(KEY_F),
			_joy_btn(0, JOY_BUTTON_RIGHT_SHOULDER),
			_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT, 1.0),
		],
		&"p1_fire_secondary": [
			_mouse_btn(MOUSE_BUTTON_RIGHT),
			_key(KEY_G),
			_joy_btn(0, JOY_BUTTON_LEFT_SHOULDER),
			_joy_axis(0, JOY_AXIS_TRIGGER_LEFT, 1.0),
		],
		&"p1_bay_interact": [
			_key(KEY_B),
			_joy_btn(0, JOY_BUTTON_X),
		],
		&"p1_vehicle_swap_next": [
			_key(KEY_TAB),
			_joy_btn(0, JOY_BUTTON_DPAD_RIGHT),
		],
		&"p1_vehicle_swap_prev": [
			_key(KEY_C),
			_joy_btn(0, JOY_BUTTON_DPAD_LEFT),
		],
		&"p1_camera_zoom_in": [
			_mouse_btn(MOUSE_BUTTON_WHEEL_UP),
			_key(KEY_EQUAL),
			_joy_btn(0, JOY_BUTTON_DPAD_UP),
		],
		&"p1_camera_zoom_out": [
			_mouse_btn(MOUSE_BUTTON_WHEEL_DOWN),
			_key(KEY_MINUS),
			_joy_btn(0, JOY_BUTTON_DPAD_DOWN),
		],
		&"p1_bailout": [
			_key(KEY_X),
			_joy_btn(0, JOY_BUTTON_Y),
		],
		&"p1_toggle_headlights": [
			_key(KEY_L),
			_joy_btn(0, JOY_BUTTON_LEFT_STICK),
		],
		# Player 2: Shared KB (Arrows + Num7/9 or [/] + Enter/R-Shift) + Gamepad Device 1 STRICTLY (NEVER Device 0)
		&"p2_move_forward": [
			_key(KEY_UP),
			_joy_axis(1, JOY_AXIS_LEFT_Y, -1.0),
		],
		&"p2_move_backward": [
			_key(KEY_DOWN),
			_joy_axis(1, JOY_AXIS_LEFT_Y, 1.0),
		],
		&"p2_move_left": [
			_key(KEY_LEFT),
			_joy_axis(1, JOY_AXIS_LEFT_X, -1.0),
		],
		&"p2_move_right": [
			_key(KEY_RIGHT),
			_joy_axis(1, JOY_AXIS_LEFT_X, 1.0),
		],
		&"p2_turret_aim_left": [
			_key(KEY_KP_7),
			_key(KEY_BRACKETLEFT),
			_joy_axis(1, JOY_AXIS_RIGHT_X, -1.0),
		],
		&"p2_turret_aim_right": [
			_key(KEY_KP_9),
			_key(KEY_BRACKETRIGHT),
			_joy_axis(1, JOY_AXIS_RIGHT_X, 1.0),
		],
		&"p2_turret_aim_up": [
			_joy_axis(1, JOY_AXIS_RIGHT_Y, -1.0),
		],
		&"p2_turret_aim_down": [
			_joy_axis(1, JOY_AXIS_RIGHT_Y, 1.0),
		],
		&"p2_fire_primary": [
			_key(KEY_ENTER),
			_joy_btn(1, JOY_BUTTON_RIGHT_SHOULDER),
			_joy_axis(1, JOY_AXIS_TRIGGER_RIGHT, 1.0),
		],
		&"p2_fire_secondary": [
			_key(KEY_SHIFT),
			_joy_btn(1, JOY_BUTTON_LEFT_SHOULDER),
			_joy_axis(1, JOY_AXIS_TRIGGER_LEFT, 1.0),
		],
		&"p2_bay_interact": [
			_key(KEY_BACKSPACE),
			_joy_btn(1, JOY_BUTTON_X),
		],
		&"p2_vehicle_swap_next": [
			_key(KEY_KP_ADD),
			_joy_btn(1, JOY_BUTTON_DPAD_RIGHT),
		],
		&"p2_vehicle_swap_prev": [
			_key(KEY_KP_SUBTRACT),
			_joy_btn(1, JOY_BUTTON_DPAD_LEFT),
		],
		&"p2_camera_zoom_in": [
			_key(KEY_PAGEUP),
			_joy_btn(1, JOY_BUTTON_DPAD_UP),
		],
		&"p2_camera_zoom_out": [
			_key(KEY_PAGEDOWN),
			_joy_btn(1, JOY_BUTTON_DPAD_DOWN),
		],
		&"p2_bailout": [
			_key(KEY_DELETE),
			_joy_btn(1, JOY_BUTTON_Y),
		],
		&"p2_toggle_headlights": [
			_key(KEY_K),
			_joy_btn(1, JOY_BUTTON_LEFT_STICK),
		],
		# Shared match/UI actions
		&"pause": [
			_key(KEY_ESCAPE),
			_joy_btn(0, JOY_BUTTON_START),
			_joy_btn(1, JOY_BUTTON_START),
		],
		&"hud_toggle": [
			_key(KEY_H),
			_joy_btn(0, JOY_BUTTON_BACK),
			_joy_btn(1, JOY_BUTTON_BACK),
		],
	}


static func _key(keycode: int) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	return ev


static func _mouse_btn(button_index: int) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = button_index
	return ev


static func _joy_btn(device_id: int, button_index: int) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.device = device_id
	ev.button_index = button_index
	return ev


static func _joy_axis(device_id: int, axis: int, axis_value: float) -> InputEventJoypadMotion:
	var ev := InputEventJoypadMotion.new()
	ev.device = device_id
	ev.axis = axis
	ev.axis_value = axis_value
	return ev


static func _serialize_event(ev: InputEvent) -> Dictionary:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		return {"type": "key", "keycode": int(k.physical_keycode if k.physical_keycode != 0 else k.keycode)}
	if ev is InputEventMouseButton:
		return {"type": "mouse_button", "button_index": int((ev as InputEventMouseButton).button_index)}
	if ev is InputEventJoypadButton:
		var jb := ev as InputEventJoypadButton
		return {"type": "joy_button", "device": jb.device, "button_index": int(jb.button_index)}
	if ev is InputEventJoypadMotion:
		var jm := ev as InputEventJoypadMotion
		return {"type": "joy_axis", "device": jm.device, "axis": int(jm.axis), "axis_value": jm.axis_value}
	return {}


static func _deserialize_event(d: Dictionary) -> InputEvent:
	var t: String = str(d.get("type", ""))
	match t:
		"key":
			return _key(int(d.get("keycode", 0)))
		"mouse_button":
			return _mouse_btn(int(d.get("button_index", 1)))
		"joy_button":
			return _joy_btn(int(d.get("device", 0)), int(d.get("button_index", 0)))
		"joy_axis":
			return _joy_axis(int(d.get("device", 0)), int(d.get("axis", 0)), float(d.get("axis_value", 1.0)))
	return null
