class_name MatchHUD
extends Control
## 1080p+ scalable match HUD displaying HP, fuel (with <= 25% low-fuel warning hook),
## primary/secondary ammo, team scores, match timer, flag state indicators, and
## toggleable HUD visibility.

signal low_fuel_warning_triggered(fuel_ratio: float)
signal hud_visibility_changed(is_visible: bool)

const LOW_FUEL_THRESHOLD: float = 0.25
const DEFAULT_SCORE_LIMIT: int = 3
const DEFAULT_MATCH_TIME_SEC: float = 600.0
const COLOR_BLUE_TEAM: Color = Color(0.24, 0.56, 0.96, 1.0)
const COLOR_RED_TEAM: Color = Color(0.92, 0.28, 0.28, 1.0)
const COLOR_FUEL_NORMAL: Color = Color(0.95, 0.72, 0.18, 1.0)
const COLOR_FUEL_LOW: Color = Color(0.96, 0.22, 0.18, 1.0)

@export var hud_toggle_action: StringName = &"hud_toggle"
@export var player_id: int = 0
@export var team_id: int = DataTypes.TEAM_BLUE

var _hp: int = 100
var _hp_max: int = 100
var _fuel: float = 100.0
var _fuel_max: float = 100.0
var _ammo_primary: int = 0
var _ammo_secondary: int = 0
var _vehicle_name: String = ""
var _low_fuel_active: bool = false
var _low_fuel_blink_timer: float = 0.0

var _blue_score: int = 0
var _red_score: int = 0
var _score_limit: int = DEFAULT_SCORE_LIMIT
var _remaining_time_sec: float = DEFAULT_MATCH_TIME_SEC
var _is_overtime: bool = false

var _flag_states: Dictionary = {
	DataTypes.TEAM_BLUE: DataTypes.FLAG_VAULT,
	DataTypes.TEAM_RED: DataTypes.FLAG_VAULT,
}

var _hud_visible: bool = true
var _ui_built: bool = false

var _content_root: Control = null
var _score_label: Label = null
var _timer_label: Label = null
var _flag_status_label: Label = null
var _vehicle_label: Label = null
var _hp_bar: ProgressBar = null
var _hp_value_label: Label = null
var _fuel_bar: ProgressBar = null
var _fuel_value_label: Label = null
var _low_fuel_label: Label = null
var _ammo_primary_label: Label = null
var _ammo_secondary_label: Label = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_ui_built()
	_connect_game_events()
	_refresh_all_widgets()


func _process(delta: float) -> void:
	if _low_fuel_active and _low_fuel_label != null:
		_low_fuel_blink_timer += delta * 6.0
		var alpha: float = 0.45 + 0.55 * absf(sin(_low_fuel_blink_timer))
		_low_fuel_label.modulate = Color(1.0, 1.0, 1.0, alpha)


func _unhandled_input(event: InputEvent) -> void:
	if InputMap.has_action(hud_toggle_action) and event.is_action_pressed(hud_toggle_action):
		toggle_hud_visibility()


func update_vehicle_stats(
	hp: int,
	hp_max: int,
	fuel: float,
	fuel_max: float,
	ammo_primary: int,
	ammo_secondary: int,
	vehicle_name: String = ""
) -> void:
	_hp_max = maxi(hp_max, 1)
	_hp = clampi(hp, 0, _hp_max)
	_fuel_max = maxf(fuel_max, 0.001)
	_fuel = clampf(fuel, 0.0, _fuel_max)
	_ammo_primary = maxi(ammo_primary, 0)
	_ammo_secondary = maxi(ammo_secondary, 0)
	if vehicle_name != "":
		_vehicle_name = vehicle_name

	var fuel_ratio: float = _fuel / _fuel_max
	var should_warn: bool = fuel_ratio <= LOW_FUEL_THRESHOLD
	if should_warn and not _low_fuel_active:
		_low_fuel_active = true
		_low_fuel_blink_timer = 0.0
		low_fuel_warning_triggered.emit(fuel_ratio)
		_emit_sfx(&"ui_low_fuel_warning")
	elif not should_warn and _low_fuel_active:
		_low_fuel_active = false

	_refresh_vehicle_widgets()


func update_scores(blue_score: int, red_score: int, score_limit: int = DEFAULT_SCORE_LIMIT) -> void:
	_blue_score = maxi(blue_score, 0)
	_red_score = maxi(red_score, 0)
	_score_limit = maxi(score_limit, 1)
	_refresh_scoreboard()


func update_timer(remaining_sec: float, is_overtime: bool = false) -> void:
	_remaining_time_sec = maxf(remaining_sec, 0.0)
	_is_overtime = is_overtime
	_refresh_timer()


func update_flag_state(flag_team_id: int, new_state: StringName) -> void:
	_flag_states[flag_team_id] = new_state
	_refresh_flag_status()


func set_hud_visible(enabled: bool) -> void:
	_hud_visible = enabled
	if is_instance_valid(_content_root):
		_content_root.visible = _hud_visible
	hud_visibility_changed.emit(_hud_visible)


func toggle_hud_visibility() -> bool:
	set_hud_visible(not _hud_visible)
	_emit_sfx(&"ui_hud_toggle")
	return _hud_visible


func is_hud_visible() -> bool:
	return _hud_visible


func is_low_fuel_active() -> bool:
	return _low_fuel_active


func get_fuel_ratio() -> float:
	return _fuel / maxf(_fuel_max, 0.001)


func get_flag_state(flag_team_id: int) -> StringName:
	return _flag_states.get(flag_team_id, DataTypes.FLAG_VAULT)


func get_team_score(score_team_id: int) -> int:
	if score_team_id == DataTypes.TEAM_BLUE:
		return _blue_score
	if score_team_id == DataTypes.TEAM_RED:
		return _red_score
	return 0


func format_timer_text(seconds: float, overtime: bool = false) -> String:
	var total_sec: int = maxi(int(ceil(seconds)), 0)
	var mins: int = total_sec / 60
	var secs: int = total_sec % 60
	var prefix: String = "OT " if overtime else ""
	return "%s%02d:%02d" % [prefix, mins, secs]


func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true

	_content_root = Control.new()
	_content_root.name = &"HUDContent"
	_content_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_root.visible = _hud_visible
	add_child(_content_root)

	# Top-center scoreboard, match timer, and flag status banner
	var top_panel := PanelContainer.new()
	top_panel.name = &"TopBanner"
	top_panel.anchor_left = 0.5
	top_panel.anchor_right = 0.5
	top_panel.anchor_top = 0.0
	top_panel.anchor_bottom = 0.0
	top_panel.offset_left = -260.0
	top_panel.offset_right = 260.0
	top_panel.offset_top = 16.0
	top_panel.offset_bottom = 110.0
	top_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_root.add_child(top_panel)

	var top_vbox := VBoxContainer.new()
	top_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	top_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_panel.add_child(top_vbox)

	var score_row := HBoxContainer.new()
	score_row.alignment = BoxContainer.ALIGNMENT_CENTER
	score_row.add_theme_constant_override("separation", 24)
	top_vbox.add_child(score_row)

	_score_label = Label.new()
	_score_label.name = &"ScoreLabel"
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_row.add_child(_score_label)

	_timer_label = Label.new()
	_timer_label.name = &"TimerLabel"
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_row.add_child(_timer_label)

	_flag_status_label = Label.new()
	_flag_status_label.name = &"FlagStatusLabel"
	_flag_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top_vbox.add_child(_flag_status_label)

	# Bottom-left vehicle telemetry (HP, Fuel, Low Fuel Warning, Ammo)
	var bottom_panel := PanelContainer.new()
	bottom_panel.name = &"VehicleTelemetryPanel"
	bottom_panel.anchor_left = 0.0
	bottom_panel.anchor_right = 0.0
	bottom_panel.anchor_top = 1.0
	bottom_panel.anchor_bottom = 1.0
	bottom_panel.offset_left = 24.0
	bottom_panel.offset_right = 384.0
	bottom_panel.offset_top = -188.0
	bottom_panel.offset_bottom = -24.0
	bottom_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_root.add_child(bottom_panel)

	var telemetry_vbox := VBoxContainer.new()
	telemetry_vbox.add_theme_constant_override("separation", 6)
	telemetry_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_panel.add_child(telemetry_vbox)

	_vehicle_label = Label.new()
	_vehicle_label.name = &"VehicleNameLabel"
	telemetry_vbox.add_child(_vehicle_label)

	var hp_row := HBoxContainer.new()
	telemetry_vbox.add_child(hp_row)
	var hp_caption := Label.new()
	hp_caption.text = "HP"
	hp_caption.custom_minimum_size = Vector2(48.0, 0.0)
	hp_row.add_child(hp_caption)
	_hp_bar = ProgressBar.new()
	_hp_bar.name = &"HPBar"
	_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hp_bar.show_percentage = false
	hp_row.add_child(_hp_bar)
	_hp_value_label = Label.new()
	_hp_value_label.name = &"HPValueLabel"
	_hp_value_label.custom_minimum_size = Vector2(72.0, 0.0)
	_hp_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hp_row.add_child(_hp_value_label)

	var fuel_row := HBoxContainer.new()
	telemetry_vbox.add_child(fuel_row)
	var fuel_caption := Label.new()
	fuel_caption.text = "FUEL"
	fuel_caption.custom_minimum_size = Vector2(48.0, 0.0)
	fuel_row.add_child(fuel_caption)
	_fuel_bar = ProgressBar.new()
	_fuel_bar.name = &"FuelBar"
	_fuel_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fuel_bar.show_percentage = false
	fuel_row.add_child(_fuel_bar)
	_fuel_value_label = Label.new()
	_fuel_value_label.name = &"FuelValueLabel"
	_fuel_value_label.custom_minimum_size = Vector2(72.0, 0.0)
	_fuel_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fuel_row.add_child(_fuel_value_label)

	_low_fuel_label = Label.new()
	_low_fuel_label.name = &"LowFuelWarningLabel"
	_low_fuel_label.text = "LOW FUEL — RETURN TO BAY"
	_low_fuel_label.add_theme_color_override("font_color", COLOR_FUEL_LOW)
	_low_fuel_label.visible = false
	telemetry_vbox.add_child(_low_fuel_label)

	var ammo_row := HBoxContainer.new()
	ammo_row.add_theme_constant_override("separation", 16)
	telemetry_vbox.add_child(ammo_row)
	_ammo_primary_label = Label.new()
	_ammo_primary_label.name = &"AmmoPrimaryLabel"
	ammo_row.add_child(_ammo_primary_label)
	_ammo_secondary_label = Label.new()
	_ammo_secondary_label.name = &"AmmoSecondaryLabel"
	ammo_row.add_child(_ammo_secondary_label)


func _connect_game_events() -> void:
	var events := get_node_or_null("/root/GameEvents")
	if events == null:
		return
	if events.has_signal(&"score_updated") and not events.is_connected(&"score_updated", _on_score_updated):
		events.connect(&"score_updated", _on_score_updated)
	if events.has_signal(&"flag_state_changed") and not events.is_connected(&"flag_state_changed", _on_flag_state_changed):
		events.connect(&"flag_state_changed", _on_flag_state_changed)
	if events.has_signal(&"unit_destroyed") and not events.is_connected(&"unit_destroyed", _on_unit_destroyed):
		events.connect(&"unit_destroyed", _on_unit_destroyed)


func _on_score_updated(scoring_team_id: int, new_score: int, score_limit: int) -> void:
	if scoring_team_id == DataTypes.TEAM_BLUE:
		_blue_score = maxi(new_score, 0)
	elif scoring_team_id == DataTypes.TEAM_RED:
		_red_score = maxi(new_score, 0)
	_score_limit = maxi(score_limit, 1)
	_refresh_scoreboard()


func _on_flag_state_changed(
	flag_team_id: int,
	new_state: StringName,
	_carrier_id: int,
	_world_pos: Vector3
) -> void:
	update_flag_state(flag_team_id, new_state)


func _on_unit_destroyed(
	unit_id: int,
	_destroyed_team_id: int,
	_vehicle_type: StringName,
	_killer_id: int,
	_world_pos: Vector3
) -> void:
	if unit_id == player_id:
		_hp = 0
		_refresh_vehicle_widgets()


func _refresh_all_widgets() -> void:
	_refresh_scoreboard()
	_refresh_timer()
	_refresh_flag_status()
	_refresh_vehicle_widgets()


func _refresh_scoreboard() -> void:
	if _score_label != null:
		_score_label.text = "BLUE %d  -  %d RED  (First to %d)" % [_blue_score, _red_score, _score_limit]


func _refresh_timer() -> void:
	if _timer_label != null:
		_timer_label.text = format_timer_text(_remaining_time_sec, _is_overtime)


func _refresh_flag_status() -> void:
	if _flag_status_label != null:
		var blue_state: String = str(_flag_states.get(DataTypes.TEAM_BLUE, DataTypes.FLAG_VAULT))
		var red_state: String = str(_flag_states.get(DataTypes.TEAM_RED, DataTypes.FLAG_VAULT))
		_flag_status_label.text = "BLUE FLAG: %s   |   RED FLAG: %s" % [blue_state, red_state]


func _refresh_vehicle_widgets() -> void:
	if _vehicle_label != null:
		_vehicle_label.text = _vehicle_name if _vehicle_name != "" else "NO VEHICLE DEPLOYED"
	if _hp_bar != null:
		_hp_bar.max_value = float(_hp_max)
		_hp_bar.value = float(_hp)
	if _hp_value_label != null:
		_hp_value_label.text = "%d / %d" % [_hp, _hp_max]
	if _fuel_bar != null:
		_fuel_bar.max_value = _fuel_max
		_fuel_bar.value = _fuel
		_fuel_bar.modulate = COLOR_FUEL_LOW if _low_fuel_active else COLOR_FUEL_NORMAL
	if _fuel_value_label != null:
		var pct: int = int(round(get_fuel_ratio() * 100.0))
		_fuel_value_label.text = "%d%%" % pct
	if _low_fuel_label != null:
		_low_fuel_label.visible = _low_fuel_active
	if _ammo_primary_label != null:
		_ammo_primary_label.text = "PRI: %d" % _ammo_primary
	if _ammo_secondary_label != null:
		_ammo_secondary_label.text = "SEC: %d" % _ammo_secondary


func _emit_sfx(event_key: StringName) -> void:
	var events := get_node_or_null("/root/GameEvents")
	if events != null and events.has_signal(&"sfx_requested"):
		events.emit_signal(&"sfx_requested", event_key, Vector3.ZERO, false)
