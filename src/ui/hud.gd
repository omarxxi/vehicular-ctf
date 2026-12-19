class_name MatchHUD
extends Control
## Modern Command & Conquer-inspired tactical dashboard HUD matching tactical_theme.tres.
## Features:
## - Optional top-center Score/Timer bar (disabled on per-viewport HUDs in 2P Split-Screen so ONE shared bar spans top).
## - Sleek right-side (or outer-edge) C&C tactical rail with integrated Minimap frame,
##   Active Unit Card (HP, Fuel + low-fuel pulse, Primary/Secondary ammo),
##   Objective Status Strip (Central Radar + North/South Firing Towers), and Quick Vehicle Bay Indicator.

signal low_fuel_warning_triggered(fuel_ratio: float)
signal hud_visibility_changed(is_visible: bool)

const TACTICAL_THEME_PATH: String = "res://ui/themes/master_tactical_theme.tres"
const LOW_FUEL_THRESHOLD: float = 0.25
const DEFAULT_SCORE_LIMIT: int = 3
const DEFAULT_MATCH_TIME_SEC: float = 600.0
const COLOR_BLUE_TEAM: Color = Color(0.24, 0.58, 0.98, 1.0)
const COLOR_RED_TEAM: Color = Color(0.94, 0.28, 0.26, 1.0)
const COLOR_NEUTRAL: Color = Color(0.68, 0.74, 0.80, 1.0)

@export var hud_toggle_action: StringName = &"hud_toggle"
@export var player_id: int = 0
@export var team_id: int = DataTypes.TEAM_BLUE
@export var show_top_scoreboard: bool = true
@export var show_minimap_slot: bool = true
@export var dock_left: bool = false

var _hp: int = 100
var _hp_max: int = 100
var _fuel: float = 180.0
var _fuel_max: float = 180.0
var _ammo_primary: int = 0
var _ammo_primary_max: int = 0
var _ammo_secondary: int = 0
var _ammo_secondary_max: int = 0
var _speed_mps: float = 0.0
var _speed_max_mps: float = 28.0
var _vehicle_name: String = "STANDBY"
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
var _objective_owners: Dictionary = {
	&"radar_center": DataTypes.TEAM_NEUTRAL,
	&"tower_north": DataTypes.TEAM_NEUTRAL,
	&"tower_south": DataTypes.TEAM_NEUTRAL,
}

var _hud_visible: bool = true
var _ui_built: bool = false
var _objective_dir_label: Label = null

var _content_root: Control = null
var _top_bar_panel: PanelContainer = null
var _score_label: Label = null
var _timer_label: Label = null
var _flag_status_label: Label = null
var _minimap_holder: Control = null
var _vehicle_label: Label = null
var _hp_bar: ProgressBar = null
var _hp_value_label: Label = null
var _fuel_bar: ProgressBar = null
var _fuel_value_label: Label = null
var _speed_bar: ProgressBar = null
var _speed_value_label: Label = null
var _low_fuel_label: Label = null
var _ammo_primary_label: Label = null
var _ammo_secondary_label: Label = null
var _objective_labels: Dictionary = {}
var _bay_hint_label: Label = null

var _perf_visible: bool = false
var _perf_panel: PanelContainer = null
var _perf_label: Label = null
var _perf_refresh_accum: float = 0.0
var _perf_map_id: String = "unknown"
var _perf_time_of_day: String = "day"
var _perf_weather: String = "clear"

var _active_hud_skin_id: String = "tactical_mgs1"
var _portrait_widget: VehiclePortraitWidget = null
var _armor_weapon_label: Label = null
var _notice_label: Label = null
var _notice_timer: float = 0.0
var _active_vehicle_id: StringName = &"tank"
var _armor_percent_int: int = 35
var _weapon_summary_text: String = "CANNON / COAX"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(TACTICAL_THEME_PATH):
		theme = load(TACTICAL_THEME_PATH)
	_ensure_ui_built()
	_connect_game_events()
	var pm: Node = get_node_or_null("/root/ProfileManager") if is_inside_tree() else null
	if pm != null and pm.has_method("get_active_hud_skin_id"):
		apply_hud_skin(str(pm.call("get_active_hud_skin_id")))
		if pm.has_signal(&"hud_skin_changed") and not pm.is_connected(&"hud_skin_changed", apply_hud_skin):
			pm.connect(&"hud_skin_changed", apply_hud_skin)
	else:
		apply_hud_skin("tactical_mgs1")
	_refresh_all_widgets()


func _process(delta: float) -> void:
	if _low_fuel_active and _low_fuel_label != null:
		_low_fuel_blink_timer += delta * 6.0
		var alpha: float = 0.40 + 0.60 * absf(sin(_low_fuel_blink_timer))
		_low_fuel_label.modulate = Color(1.0, 1.0, 1.0, alpha)
	if _notice_timer > 0.0 and _notice_label != null:
		_notice_timer = maxf(0.0, _notice_timer - delta)
		if _notice_timer <= 0.0:
			_notice_label.visible = false
	if _perf_visible and _perf_panel != null and _perf_panel.visible:
		_perf_refresh_accum += delta
		if _perf_refresh_accum >= 0.15:
			_perf_refresh_accum = 0.0
			_refresh_perf_overlay(delta)


func apply_hud_skin(skin_id: String) -> void:
	_active_hud_skin_id = skin_id if skin_id != "" else "tactical_mgs1"
	theme = HudSkinManager.build_theme_for_skin(_active_hud_skin_id)
	if _portrait_widget != null:
		_portrait_widget.set_accent_color(HudSkinManager.get_accent_color(_active_hud_skin_id))


func get_active_hud_skin_id() -> String:
	return _active_hud_skin_id


func set_portrait_mode(mode: String) -> void:
	if _portrait_widget != null:
		_portrait_widget.set_portrait_mode(mode)


func get_portrait_widget() -> VehiclePortraitWidget:
	return _portrait_widget


func show_hud_notice(text: String, duration_sec: float = 4.0) -> void:
	if _notice_label == null:
		return
	_notice_label.text = text
	_notice_label.visible = true
	_notice_timer = maxf(0.5, duration_sec)


func update_vehicle_portrait_meta(p_vehicle_id: StringName, armor_percent: float, weapon_summary: String) -> void:
	_active_vehicle_id = p_vehicle_id
	_armor_percent_int = int(roundf(clampf(armor_percent, 0.0, 1.0) * 100.0))
	_weapon_summary_text = weapon_summary.to_upper() if weapon_summary != "" else "STANDARD ARMAMENT"
	if _portrait_widget != null:
		_portrait_widget.set_vehicle_state(_active_vehicle_id, team_id, float(_hp) / float(maxi(1, _hp_max)))
	if _armor_weapon_label != null:
		_armor_weapon_label.text = "ARMOR: %d%%  |  %s" % [_armor_percent_int, _weapon_summary_text]


func _unhandled_input(event: InputEvent) -> void:
	if InputMap.has_action(hud_toggle_action) and event.is_action_pressed(hud_toggle_action):
		toggle_hud_visibility()
	if player_id == 0 and event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			var kc: int = k.physical_keycode if k.physical_keycode != 0 else k.keycode
			if kc == KEY_F3:
				toggle_perf_overlay()
				if get_viewport() != null:
					get_viewport().set_input_as_handled()


func attach_minimap(minimap_node: Control) -> void:
	_ensure_ui_built()
	if _minimap_holder == null or minimap_node == null:
		return
	if minimap_node.get_parent() != null:
		minimap_node.get_parent().remove_child(minimap_node)
	minimap_node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_minimap_holder.add_child(minimap_node)


func update_vehicle_stats(
	hp: int,
	hp_max: int,
	fuel: float,
	fuel_max: float,
	ammo_primary: int,
	ammo_secondary: int,
	vehicle_name: String = "",
	ammo_primary_max: int = -1,
	ammo_secondary_max: int = -1
) -> void:
	_hp_max = maxi(hp_max, 1)
	_hp = clampi(hp, 0, _hp_max)
	_fuel_max = maxf(fuel_max, 0.001)
	_fuel = clampf(fuel, 0.0, _fuel_max)
	_ammo_primary = maxi(ammo_primary, 0)
	_ammo_secondary = maxi(ammo_secondary, 0)
	if ammo_primary_max >= 0:
		_ammo_primary_max = maxi(ammo_primary_max, _ammo_primary)
	elif _ammo_primary > _ammo_primary_max:
		_ammo_primary_max = _ammo_primary
	if ammo_secondary_max >= 0:
		_ammo_secondary_max = maxi(ammo_secondary_max, _ammo_secondary)
	elif _ammo_secondary > _ammo_secondary_max:
		_ammo_secondary_max = _ammo_secondary
	if vehicle_name != "":
		_vehicle_name = vehicle_name.to_upper()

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


static func mps_to_kmh(speed_mps: float) -> int:
	return int(roundf(maxf(0.0, speed_mps) * 3.6))


func update_speed(speed_mps: float, max_speed_mps: float = 28.0) -> void:
	_speed_mps = maxf(0.0, speed_mps)
	_speed_max_mps = maxf(1.0, max_speed_mps)
	var kmh: int = mps_to_kmh(_speed_mps)
	if _speed_bar != null:
		_speed_bar.max_value = _speed_max_mps * 3.6
		_speed_bar.value = clampf(float(kmh), 0.0, _speed_bar.max_value)
	if _speed_value_label != null:
		_speed_value_label.text = "SPD: %d km/h" % kmh


## Updates the subtle edge-of-screen directional indicator pointing toward the enemy Flag Building or exposed flag.
func update_objective_direction(from_pos: Vector3, target_pos: Vector3, objective_label: String = "ENEMY FLAG") -> void:
	if _objective_dir_label == null:
		return
	var delta := Vector3(target_pos.x - from_pos.x, 0.0, target_pos.z - from_pos.z)
	var dist: float = delta.length()
	if dist < 14.0:
		_objective_dir_label.visible = false
		return
	_objective_dir_label.visible = true
	var angle: float = atan2(delta.z, delta.x)
	var arrow: String = ">"
	if angle >= -PI * 0.125 and angle < PI * 0.125:
		arrow = ">> E"
	elif angle >= PI * 0.125 and angle < PI * 0.375:
		arrow = "SE"
	elif angle >= PI * 0.375 and angle < PI * 0.625:
		arrow = "v S"
	elif angle >= PI * 0.625 and angle < PI * 0.875:
		arrow = "SW"
	elif angle >= -PI * 0.375 and angle < -PI * 0.125:
		arrow = "NE"
	elif angle >= -PI * 0.625 and angle < -PI * 0.375:
		arrow = "^ N"
	elif angle >= -PI * 0.875 and angle < -PI * 0.625:
		arrow = "NW"
	else:
		arrow = "<< W"
	_objective_dir_label.text = "[%s  %s  %dm]" % [objective_label, arrow, int(roundf(dist))]


func update_scores(blue_score: int, red_score: int, score_limit: int = DEFAULT_SCORE_LIMIT) -> void:
	_blue_score = maxi(blue_score, 0)
	_red_score = maxi(red_score, 0)
	_score_limit = maxi(score_limit, 1)
	_refresh_scoreboard()


func update_timer(remaining_sec: float, is_overtime: bool = false) -> void:
	_remaining_time_sec = remaining_sec
	_is_overtime = is_overtime
	_refresh_scoreboard()


func update_flag_state(flag_team_id: int, new_state: StringName) -> void:
	_flag_states[flag_team_id] = new_state
	_refresh_scoreboard()


func update_objective_owner(node_id: StringName, owner_team_id: int) -> void:
	_objective_owners[node_id] = owner_team_id
	_refresh_objectives()


func set_hud_visible(enabled: bool) -> void:
	_hud_visible = enabled
	if _content_root != null:
		_content_root.visible = _hud_visible
	hud_visibility_changed.emit(_hud_visible)


func toggle_hud_visibility() -> bool:
	set_hud_visible(not _hud_visible)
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
	return _blue_score if score_team_id == DataTypes.TEAM_BLUE else _red_score


func format_timer_text(seconds: float, overtime: bool = false) -> String:
	if seconds < 0.0:
		return "∞ UNLIMITED"
	var total: int = maxi(0, int(ceilf(seconds)))
	var mins: int = total / 60
	var secs: int = total % 60
	return ("OT %02d:%02d" % [mins, secs]) if overtime else ("%02d:%02d" % [mins, secs])


func update_perf_context(map_id: StringName, time_of_day: StringName, weather_preset: StringName) -> void:
	_perf_map_id = str(map_id) if map_id != &"" else "unknown"
	_perf_time_of_day = str(time_of_day) if time_of_day != &"" else "day"
	_perf_weather = str(weather_preset) if weather_preset != &"" else "clear"
	if _perf_visible:
		_refresh_perf_overlay(0.0167)


func set_perf_overlay_visible(enabled: bool) -> void:
	_ensure_ui_built()
	_perf_visible = enabled
	if _perf_panel != null:
		_perf_panel.visible = _perf_visible
	if _perf_visible:
		_refresh_perf_overlay(0.0167)


func toggle_perf_overlay() -> bool:
	set_perf_overlay_visible(not _perf_visible)
	return _perf_visible


func is_perf_overlay_visible() -> bool:
	return _perf_visible


func get_perf_overlay_text() -> String:
	return _perf_label.text if _perf_label != null else ""


func _refresh_perf_overlay(delta: float) -> void:
	if _perf_label == null:
		return
	var fps: int = Engine.get_frames_per_second()
	var frame_ms: float = (1000.0 / float(fps)) if fps > 0 else (delta * 1000.0)
	var veh_count: int = 0
	var inf_count: int = 0
	var proj_count: int = 0
	if is_inside_tree() and get_tree() != null:
		veh_count = get_tree().get_nodes_in_group("vehicles").size()
		inf_count = get_tree().get_nodes_in_group("infantry").size()
		proj_count = get_tree().get_nodes_in_group("projectiles").size()
	_perf_label.text = (
		"PERF [F3]\n"
		+ "FPS: %d  (%.1f ms)\n" % [fps, frame_ms]
		+ "VEH: %d  INF: %d  PROJ: %d\n" % [veh_count, inf_count, proj_count]
		+ "MAP: %s\n" % _perf_map_id
		+ "TOD: %s  |  WTH: %s" % [_perf_time_of_day.to_upper(), _perf_weather.to_upper()]
	)


func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true

	_content_root = Control.new()
	_content_root.name = &"HUDContentRoot"
	_content_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Compact top-left F3 performance debug overlay (independent of HUD hide toggle)
	_perf_panel = PanelContainer.new()
	_perf_panel.name = &"PerfDebugOverlay"
	_perf_panel.anchor_left = 0.0
	_perf_panel.anchor_top = 0.0
	_perf_panel.anchor_right = 0.0
	_perf_panel.anchor_bottom = 0.0
	_perf_panel.offset_left = 12.0
	_perf_panel.offset_top = 12.0
	_perf_panel.offset_right = 278.0
	_perf_panel.offset_bottom = 112.0
	_perf_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perf_panel.visible = _perf_visible
	var perf_sb := StyleBoxFlat.new()
	perf_sb.bg_color = Color(0.05, 0.07, 0.10, 0.84)
	perf_sb.border_color = Color(0.28, 0.72, 0.92, 0.75)
	perf_sb.set_border_width_all(1)
	perf_sb.set_content_margin_all(8)
	_perf_panel.add_theme_stylebox_override("panel", perf_sb)
	add_child(_perf_panel)

	_perf_label = Label.new()
	_perf_label.name = &"PerfDebugLabel"
	_perf_label.add_theme_font_size_override("font_size", 11)
	_perf_label.add_theme_color_override("font_color", Color(0.76, 0.94, 1.0, 1.0))
	_perf_panel.add_child(_perf_label)
	_content_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content_root)

	# 1. Optional Top-Center Score/Timer Bar (suppressed on individual viewports in 2P Split-Screen)
	if show_top_scoreboard:
		var top_center := CenterContainer.new()
		top_center.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		top_center.offset_top = 8.0
		top_center.offset_bottom = 52.0
		top_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_content_root.add_child(top_center)

		_top_bar_panel = PanelContainer.new()
		_top_bar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_center.add_child(_top_bar_panel)

		var top_hbox := HBoxContainer.new()
		top_hbox.add_theme_constant_override("separation", 20)
		_top_bar_panel.add_child(top_hbox)

		_score_label = Label.new()
		_score_label.add_theme_font_size_override("font_size", 15)
		top_hbox.add_child(_score_label)

		_timer_label = Label.new()
		_timer_label.add_theme_font_size_override("font_size", 15)
		_timer_label.add_theme_color_override("font_color", Color(0.96, 0.78, 0.28, 1.0))
		top_hbox.add_child(_timer_label)

		_flag_status_label = Label.new()
		_flag_status_label.add_theme_font_size_override("font_size", 13)
		top_hbox.add_child(_flag_status_label)

	# 2. Modern C&C-Style Tactical Sidebar / Dashboard Rail
	var rail := PanelContainer.new()
	rail.name = &"TacticalDashboardRail"
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if dock_left:
		rail.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		rail.offset_left = 12.0
		rail.offset_right = 266.0
		rail.offset_bottom = -12.0
		rail.offset_top = -390.0 if show_minimap_slot else -220.0
	else:
		rail.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		rail.offset_right = -12.0
		rail.offset_left = -266.0
		rail.offset_bottom = -12.0
		rail.offset_top = -410.0 if show_minimap_slot else -220.0
	_content_root.add_child(rail)

	var rail_vbox := VBoxContainer.new()
	rail_vbox.add_theme_constant_override("separation", 8)
	rail.add_child(rail_vbox)

	# Integrated Minimap Frame at Top of Rail
	if show_minimap_slot:
		var radar_hdr := Label.new()
		radar_hdr.text = "TACTICAL RADAR // FOW"
		radar_hdr.add_theme_font_size_override("font_size", 11)
		radar_hdr.add_theme_color_override("font_color", Color(0.62, 0.72, 0.82, 1.0))
		rail_vbox.add_child(radar_hdr)

		_minimap_holder = Control.new()
		_minimap_holder.name = &"MinimapSlot"
		_minimap_holder.custom_minimum_size = Vector2(226.0, 150.0)
		_minimap_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rail_vbox.add_child(_minimap_holder)

	# Active Unit Card (Dota 2-style Portrait + Stats Cluster)
	_vehicle_label = Label.new()
	_vehicle_label.add_theme_font_size_override("font_size", 14)
	_vehicle_label.add_theme_color_override("font_color", COLOR_BLUE_TEAM if team_id == DataTypes.TEAM_BLUE else COLOR_RED_TEAM)
	rail_vbox.add_child(_vehicle_label)

	_portrait_widget = VehiclePortraitWidget.new()
	_portrait_widget.name = &"VehiclePortraitWidget"
	_portrait_widget.team_id = team_id
	_portrait_widget.auto_fallback_triggered.connect(func(msg: String) -> void:
		show_hud_notice(msg, 4.5)
	)
	rail_vbox.add_child(_portrait_widget)

	_armor_weapon_label = Label.new()
	_armor_weapon_label.name = &"ArmorWeaponLabel"
	_armor_weapon_label.text = "ARMOR: 35%  |  CANNON / COAX"
	_armor_weapon_label.add_theme_font_size_override("font_size", 10)
	_armor_weapon_label.add_theme_color_override("font_color", Color(0.76, 0.84, 0.90, 1.0))
	rail_vbox.add_child(_armor_weapon_label)

	_notice_label = Label.new()
	_notice_label.name = &"HudPerformanceNotice"
	_notice_label.visible = false
	_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice_label.add_theme_font_size_override("font_size", 10)
	_notice_label.add_theme_color_override("font_color", Color(0.96, 0.78, 0.24, 1.0))
	rail_vbox.add_child(_notice_label)

	var hp_row := HBoxContainer.new()
	rail_vbox.add_child(hp_row)
	var hp_tag := Label.new()
	hp_tag.text = "HP"
	hp_tag.custom_minimum_size = Vector2(36.0, 0.0)
	hp_row.add_child(hp_tag)
	_hp_bar = ProgressBar.new()
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(0.0, 14.0)
	_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_row.add_child(_hp_bar)
	_hp_value_label = Label.new()
	_hp_value_label.custom_minimum_size = Vector2(64.0, 0.0)
	_hp_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hp_row.add_child(_hp_value_label)

	var fuel_row := HBoxContainer.new()
	rail_vbox.add_child(fuel_row)
	var fuel_tag := Label.new()
	fuel_tag.text = "FUEL"
	fuel_tag.custom_minimum_size = Vector2(36.0, 0.0)
	fuel_row.add_child(fuel_tag)
	_fuel_bar = ProgressBar.new()
	_fuel_bar.show_percentage = false
	_fuel_bar.custom_minimum_size = Vector2(0.0, 14.0)
	_fuel_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fuel_row.add_child(_fuel_bar)
	_fuel_value_label = Label.new()
	_fuel_value_label.custom_minimum_size = Vector2(64.0, 0.0)
	_fuel_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fuel_row.add_child(_fuel_value_label)

	var speed_row := HBoxContainer.new()
	rail_vbox.add_child(speed_row)
	var spd_tag := Label.new()
	spd_tag.text = "SPD"
	spd_tag.custom_minimum_size = Vector2(36.0, 0.0)
	speed_row.add_child(spd_tag)
	_speed_bar = ProgressBar.new()
	_speed_bar.show_percentage = false
	_speed_bar.custom_minimum_size = Vector2(0.0, 14.0)
	_speed_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speed_row.add_child(_speed_bar)
	_speed_value_label = Label.new()
	_speed_value_label.custom_minimum_size = Vector2(76.0, 0.0)
	_speed_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_value_label.text = "SPD: 0 km/h"
	speed_row.add_child(_speed_value_label)

	_low_fuel_label = Label.new()
	_low_fuel_label.text = "! LOW FUEL — RETURN TO BAY !"
	_low_fuel_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_low_fuel_label.add_theme_font_size_override("font_size", 11)
	_low_fuel_label.add_theme_color_override("font_color", Color(0.98, 0.30, 0.22, 1.0))
	_low_fuel_label.visible = false
	rail_vbox.add_child(_low_fuel_label)

	var ammo_row := HBoxContainer.new()
	rail_vbox.add_child(ammo_row)
	_ammo_primary_label = Label.new()
	_ammo_primary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ammo_primary_label.add_theme_font_size_override("font_size", 12)
	ammo_row.add_child(_ammo_primary_label)
	_ammo_secondary_label = Label.new()
	_ammo_secondary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo_secondary_label.add_theme_font_size_override("font_size", 12)
	ammo_row.add_child(_ammo_secondary_label)

	# Objective Status Strip (Central Radar + North/South Firing Towers)
	var obj_strip := HBoxContainer.new()
	obj_strip.add_theme_constant_override("separation", 6)
	rail_vbox.add_child(obj_strip)
	for obj_spec: Variant in [
		{"id": &"radar_center", "tag": "RADAR"},
		{"id": &"tower_north", "tag": "N-TWR"},
		{"id": &"tower_south", "tag": "S-TWR"},
	]:
		var d: Dictionary = obj_spec as Dictionary
		var lbl := Label.new()
		lbl.text = "[%s]" % str(d["tag"])
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 11)
		obj_strip.add_child(lbl)
		_objective_labels[d["id"]] = lbl

	# Quick Vehicle Bay Indicator
	_bay_hint_label = Label.new()
	_bay_hint_label.text = "P1 BAY: [B] QUICK BAY" if player_id == 0 else "P2 BAY: [BKSP] QUICK BAY"
	_bay_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bay_hint_label.add_theme_font_size_override("font_size", 11)
	_bay_hint_label.add_theme_color_override("font_color", Color(0.64, 0.72, 0.80, 1.0))
	rail_vbox.add_child(_bay_hint_label)

	# Subtle top-edge directional objective indicator pointing toward enemy Flag Building / Flag
	_objective_dir_label = Label.new()
	_objective_dir_label.name = &"ObjectiveDirectionIndicator"
	_objective_dir_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_objective_dir_label.offset_top = 56.0
	_objective_dir_label.offset_bottom = 78.0
	_objective_dir_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objective_dir_label.add_theme_font_size_override("font_size", 12)
	_objective_dir_label.add_theme_color_override("font_color", Color(0.98, 0.80, 0.28, 0.92))
	_objective_dir_label.visible = false
	_content_root.add_child(_objective_dir_label)


func _refresh_all_widgets() -> void:
	_refresh_scoreboard()
	_refresh_vehicle_widgets()
	_refresh_objectives()


func _refresh_scoreboard() -> void:
	if _score_label != null:
		_score_label.text = "BLUE %d  -  %d RED  (FIRST TO %d)" % [_blue_score, _red_score, _score_limit]
	if _timer_label != null:
		_timer_label.text = format_timer_text(_remaining_time_sec, _is_overtime)
	if _flag_status_label != null:
		_flag_status_label.text = "FLAGS: B[%s] R[%s]" % [
			str(_flag_states.get(DataTypes.TEAM_BLUE, DataTypes.FLAG_VAULT)),
			str(_flag_states.get(DataTypes.TEAM_RED, DataTypes.FLAG_VAULT)),
		]


func _refresh_vehicle_widgets() -> void:
	if _vehicle_label != null:
		_vehicle_label.text = "P%d // %s" % [player_id + 1, _vehicle_name]
	if _hp_bar != null:
		_hp_bar.max_value = float(_hp_max)
		_hp_bar.value = float(_hp)
	if _hp_value_label != null:
		_hp_value_label.text = "%d/%d" % [_hp, _hp_max]
	if _fuel_bar != null:
		_fuel_bar.max_value = _fuel_max
		_fuel_bar.value = _fuel
	if _fuel_value_label != null:
		_fuel_value_label.text = "%d%%" % int(roundf(get_fuel_ratio() * 100.0))
	if _low_fuel_label != null:
		_low_fuel_label.visible = _low_fuel_active
	if _ammo_primary_label != null:
		_ammo_primary_label.text = "PRI: %d/%d" % [_ammo_primary, maxi(_ammo_primary_max, _ammo_primary)]
	if _ammo_secondary_label != null:
		_ammo_secondary_label.text = "SEC: %d/%d" % [_ammo_secondary, maxi(_ammo_secondary_max, _ammo_secondary)]
	if _portrait_widget != null:
		_portrait_widget.set_vehicle_state(_active_vehicle_id, team_id, float(_hp) / float(maxi(1, _hp_max)))


func _refresh_objectives() -> void:
	for nid: Variant in _objective_labels.keys():
		var lbl: Label = _objective_labels[nid]
		if lbl == null:
			continue
		var owner_id: int = int(_objective_owners.get(nid, DataTypes.TEAM_NEUTRAL))
		if owner_id == DataTypes.TEAM_BLUE:
			lbl.add_theme_color_override("font_color", COLOR_BLUE_TEAM)
		elif owner_id == DataTypes.TEAM_RED:
			lbl.add_theme_color_override("font_color", COLOR_RED_TEAM)
		else:
			lbl.add_theme_color_override("font_color", COLOR_NEUTRAL)


func _connect_game_events() -> void:
	var events := get_node_or_null("/root/GameEvents")
	if events == null:
		return
	if events.has_signal(&"flag_state_changed") and not events.is_connected(&"flag_state_changed", _on_flag_state_changed):
		events.connect(&"flag_state_changed", _on_flag_state_changed)
	if events.has_signal(&"score_updated") and not events.is_connected(&"score_updated", _on_score_updated):
		events.connect(&"score_updated", _on_score_updated)
	if events.has_signal(&"capture_node_changed") and not events.is_connected(&"capture_node_changed", _on_capture_node_changed):
		events.connect(&"capture_node_changed", _on_capture_node_changed)


func _on_flag_state_changed(flag_team_id: int, new_state: StringName, _carrier_id: int, _world_pos: Vector3) -> void:
	update_flag_state(flag_team_id, new_state)


func _on_score_updated(scoring_team_id: int, new_score: int, score_limit: int) -> void:
	if scoring_team_id == DataTypes.TEAM_BLUE:
		_blue_score = new_score
	elif scoring_team_id == DataTypes.TEAM_RED:
		_red_score = new_score
	_score_limit = maxi(score_limit, 1)
	_refresh_scoreboard()


func _on_capture_node_changed(node_id: StringName, _node_type: StringName, owner_team_id: int, _world_pos: Vector3) -> void:
	update_objective_owner(node_id, owner_team_id)


func _emit_sfx(event_key: StringName) -> void:
	var events := get_node_or_null("/root/GameEvents")
	if events != null and events.has_signal(&"sfx_requested"):
		events.emit_signal(&"sfx_requested", event_key, Vector3.ZERO, false)
