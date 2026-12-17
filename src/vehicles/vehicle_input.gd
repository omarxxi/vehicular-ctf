class_name VehicleInput
extends RefCounted
## Runtime InputMap registration and remapping manager for Keyboard/Mouse + Gamepad.
## Supports Player 1 (p1_*) and Player 2 (p2_*) actions per SPEC.md Section 4,
## persisting custom bindings to user://settings_input.cfg.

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
	replace_existing: bool = true,
	save_after: bool = true
) -> bool:
	if new_event == null or action_name == &"":
		return false
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, DEFAULT_DEADZONE)
	if replace_existing:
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
		var serialized: Array = []
		for ev: InputEvent in InputMap.action_get_events(action_name):
			var entry: Dictionary = _serialize_event(ev)
			if not entry.is_empty():
				serialized.append(entry)
		cfg.set_value(SECTION_BINDINGS, String(action_name), serialized)
	return cfg.save(path)


static func load_bindings(path: String = SETTINGS_PATH) -> Error:
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(path)
	if err != OK:
		return err
	if not cfg.has_section(SECTION_BINDINGS):
		return OK
	for key: String in cfg.get_section_keys(SECTION_BINDINGS):
		var action_name := StringName(key)
		var raw_list: Variant = cfg.get_value(SECTION_BINDINGS, key, [])
		if not (raw_list is Array):
			continue
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name, DEFAULT_DEADZONE)
		else:
			InputMap.action_erase_events(action_name)
		for item: Variant in raw_list:
			if item is Dictionary:
				var ev: InputEvent = _deserialize_event(item)
				if ev != null:
					InputMap.action_add_event(action_name, ev)
	return OK


static func get_move_vector(player_id: int) -> Vector2:
	ensure_actions_registered()
	var left := get_player_action_name(player_id, &"move_left")
	var right := get_player_action_name(player_id, &"move_right")
	var fwd := get_player_action_name(player_id, &"move_forward")
	var back := get_player_action_name(player_id, &"move_backward")
	var steer: float = Input.get_axis(left, right)
	var throttle: float = Input.get_axis(back, fwd)
	var v := Vector2(steer, throttle)
	if v.length() > 1.0:
		v = v.normalized()
	return v


static func get_aim_stick_vector(player_id: int) -> Vector2:
	ensure_actions_registered()
	var left := get_player_action_name(player_id, &"turret_aim_left")
	var right := get_player_action_name(player_id, &"turret_aim_right")
	var up := get_player_action_name(player_id, &"turret_aim_up")
	var down := get_player_action_name(player_id, &"turret_aim_down")
	return Vector2(Input.get_axis(left, right), Input.get_axis(up, down))


static func is_action_pressed_for_player(player_id: int, base_action: StringName) -> bool:
	ensure_actions_registered()
	var action_name := get_player_action_name(player_id, base_action)
	if not InputMap.has_action(action_name):
		return false
	return Input.is_action_pressed(action_name)


static func is_action_just_pressed_for_player(player_id: int, base_action: StringName) -> bool:
	ensure_actions_registered()
	var action_name := get_player_action_name(player_id, base_action)
	if not InputMap.has_action(action_name):
		return false
	return Input.is_action_just_pressed(action_name)


static func _build_default_binding_map() -> Dictionary:
	return {
		# Player 1: Keyboard/Mouse + Gamepad 0
		&"p1_move_forward": [
			_key(KEY_W),
			_joy_axis(0, JOY_AXIS_LEFT_Y, -1.0),
			_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT, 1.0),
		],
		&"p1_move_backward": [
			_key(KEY_S),
			_joy_axis(0, JOY_AXIS_LEFT_Y, 1.0),
			_joy_axis(0, JOY_AXIS_TRIGGER_LEFT, 1.0),
		],
		&"p1_move_left": [
			_key(KEY_A),
			_joy_axis(0, JOY_AXIS_LEFT_X, -1.0),
		],
		&"p1_move_right": [
			_key(KEY_D),
			_joy_axis(0, JOY_AXIS_LEFT_X, 1.0),
		],
		&"p1_turret_aim_left": [_joy_axis(0, JOY_AXIS_RIGHT_X, -1.0)],
		&"p1_turret_aim_right": [_joy_axis(0, JOY_AXIS_RIGHT_X, 1.0)],
		&"p1_turret_aim_up": [_joy_axis(0, JOY_AXIS_RIGHT_Y, -1.0)],
		&"p1_turret_aim_down": [_joy_axis(0, JOY_AXIS_RIGHT_Y, 1.0)],
		&"p1_fire_primary": [
			_mouse_btn(MOUSE_BUTTON_LEFT),
			_joy_btn(0, JOY_BUTTON_RIGHT_SHOULDER),
		],
		&"p1_fire_secondary": [
			_mouse_btn(MOUSE_BUTTON_RIGHT),
			_key(KEY_SPACE),
			_joy_btn(0, JOY_BUTTON_LEFT_SHOULDER),
			_joy_btn(0, JOY_BUTTON_B),
		],
		&"p1_bay_interact": [
			_key(KEY_E),
			_joy_btn(0, JOY_BUTTON_X),
		],
		&"p1_vehicle_swap_next": [
			_key(KEY_Q),
			_joy_btn(0, JOY_BUTTON_DPAD_RIGHT),
		],
		&"p1_vehicle_swap_prev": [
			_key(KEY_TAB),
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
		# Player 2: Gamepad 1 + shared keyboard fallback for local testing
		&"p2_move_forward": [
			_key(KEY_UP),
			_joy_axis(1, JOY_AXIS_LEFT_Y, -1.0),
			_joy_axis(1, JOY_AXIS_TRIGGER_RIGHT, 1.0),
		],
		&"p2_move_backward": [
			_key(KEY_DOWN),
			_joy_axis(1, JOY_AXIS_LEFT_Y, 1.0),
			_joy_axis(1, JOY_AXIS_TRIGGER_LEFT, 1.0),
		],
		&"p2_move_left": [
			_key(KEY_LEFT),
			_joy_axis(1, JOY_AXIS_LEFT_X, -1.0),
		],
		&"p2_move_right": [
			_key(KEY_RIGHT),
			_joy_axis(1, JOY_AXIS_LEFT_X, 1.0),
		],
		&"p2_turret_aim_left": [_joy_axis(1, JOY_AXIS_RIGHT_X, -1.0)],
		&"p2_turret_aim_right": [_joy_axis(1, JOY_AXIS_RIGHT_X, 1.0)],
		&"p2_turret_aim_up": [_joy_axis(1, JOY_AXIS_RIGHT_Y, -1.0)],
		&"p2_turret_aim_down": [_joy_axis(1, JOY_AXIS_RIGHT_Y, 1.0)],
		&"p2_fire_primary": [
			_key(KEY_ENTER),
			_joy_btn(1, JOY_BUTTON_RIGHT_SHOULDER),
		],
		&"p2_fire_secondary": [
			_key(KEY_SHIFT),
			_joy_btn(1, JOY_BUTTON_LEFT_SHOULDER),
			_joy_btn(1, JOY_BUTTON_B),
		],
		&"p2_bay_interact": [
			_key(KEY_BACKSPACE),
			_joy_btn(1, JOY_BUTTON_X),
		],
		&"p2_vehicle_swap_next": [
			_key(KEY_BRACKETRIGHT),
			_joy_btn(1, JOY_BUTTON_DPAD_RIGHT),
		],
		&"p2_vehicle_swap_prev": [
			_key(KEY_BRACKETLEFT),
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
	ev.physical_keycode = keycode as Key
	return ev


static func _mouse_btn(button_index: int) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = button_index as MouseButton
	return ev


static func _joy_btn(device_id: int, button_index: int) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.device = device_id
	ev.button_index = button_index as JoyButton
	return ev


static func _joy_axis(device_id: int, axis: int, axis_value: float) -> InputEventJoypadMotion:
	var ev := InputEventJoypadMotion.new()
	ev.device = device_id
	ev.axis = axis as JoyAxis
	ev.axis_value = axis_value
	return ev


static func _serialize_event(ev: InputEvent) -> Dictionary:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		var code: int = k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		return {"type": "key", "code": code}
	if ev is InputEventMouseButton:
		var m := ev as InputEventMouseButton
		return {"type": "mouse_button", "button": int(m.button_index)}
	if ev is InputEventJoypadButton:
		var jb := ev as InputEventJoypadButton
		return {"type": "joy_button", "device": jb.device, "button": int(jb.button_index)}
	if ev is InputEventJoypadMotion:
		var jm := ev as InputEventJoypadMotion
		return {"type": "joy_axis", "device": jm.device, "axis": int(jm.axis), "value": jm.axis_value}
	return {}


static func _deserialize_event(d: Dictionary) -> InputEvent:
	var t: String = str(d.get("type", ""))
	match t:
		"key":
			return _key(int(d.get("code", KEY_NONE)))
		"mouse_button":
			return _mouse_btn(int(d.get("button", MOUSE_BUTTON_LEFT)))
		"joy_button":
			return _joy_btn(int(d.get("device", 0)), int(d.get("button", 0)))
		"joy_axis":
			return _joy_axis(
				int(d.get("device", 0)),
				int(d.get("axis", 0)),
				float(d.get("value", 1.0))
			)
	return null
