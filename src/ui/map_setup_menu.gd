class_name MapSetupMenu
extends Control
## Horizontal Map Selector (< > cards from DataRegistry) + right-side Match Rules panel
## (Capture Limit: 1/3/5, Match Timer, Base Annihilation Toggle).

signal setup_confirmed(map_id: StringName, score_limit: int, time_limit_sec: float, allow_base_annihilation: bool)
signal closed

const TACTICAL_THEME_PATH: String = "res://ui/themes/master_tactical_theme.tres"
const CAPTURE_LIMITS: Array[int] = [1, 3, 5]
const MATCH_TIMERS_SEC: Array[float] = [300.0, 600.0, 900.0, 1200.0, 1800.0, 0.0]
const MODE_SKIRMISH: StringName = &"skirmish"
const MODE_SPLIT_SCREEN: StringName = &"split_screen"
const MODE_HISTORY: StringName = &"history"

var selected_map_id: StringName = &"map_01_coastal_bastion"
var score_limit: int = 3
var time_limit_sec: float = 600.0
var allow_base_annihilation: bool = true
var selected_time_of_day: StringName = LightingManager.PRESET_DAY
var selected_weather: StringName = WeatherManager.WEATHER_CLEAR
var selected_mode: StringName = MODE_SKIRMISH
var custom_loadouts_enabled: bool = false

var _map_ids: Array[StringName] = []
var _map_index: int = 0
var _map_title_label: Label = null
var _map_meta_label: Label = null
var _capture_limit_btn: OptionButton = null
var _timer_btn: OptionButton = null
var _annihilation_chk: CheckButton = null
var _mode_btn: OptionButton = null
var _slide_tween: Tween = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(TACTICAL_THEME_PATH):
		theme = load(TACTICAL_THEME_PATH)
	_build_ui()
	refresh_maps()
	visible = false


func open_setup() -> void:
	refresh_maps()
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	if is_inside_tree():
		if _slide_tween != null and _slide_tween.is_valid():
			_slide_tween.kill()
		position.x = 240.0
		modulate.a = 0.0
		_slide_tween = create_tween()
		_slide_tween.set_parallel(true)
		_slide_tween.set_trans(Tween.TRANS_CUBIC)
		_slide_tween.set_ease(Tween.EASE_OUT)
		_slide_tween.tween_property(self, "position:x", 0.0, 0.22)
		_slide_tween.tween_property(self, "modulate:a", 1.0, 0.22)


func close_setup() -> void:
	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()
	position.x = 0.0
	modulate.a = 1.0
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	closed.emit()


func refresh_maps() -> void:
	_map_ids.clear()
	var registry := get_node_or_null("/root/DataRegistry")
	if registry != null and registry.has_method("get_all_map_ids"):
		var raw_ids: Array = registry.call("get_all_map_ids")
		for id_v: Variant in raw_ids:
			_map_ids.append(StringName(str(id_v)))
	if _map_ids.is_empty():
		_map_ids.append(&"map_01_coastal_bastion")
	_map_ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	_map_index = clampi(_map_index, 0, _map_ids.size() - 1)
	selected_map_id = _map_ids[_map_index]
	_refresh_map_card()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.03, 0.04, 0.07, 0.88)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(840.0, 440.0)
	center.add_child(panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 14)
	panel.add_child(root_vbox)

	var header := HBoxContainer.new()
	root_vbox.add_child(header)

	var title := Label.new()
	title.text = "THEATER SELECT // MAPS & MATCH RULES"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	header.add_child(title)

	var back_btn := Button.new()
	back_btn.text = "BACK"
	back_btn.custom_minimum_size = Vector2(100.0, 34.0)
	back_btn.pressed.connect(close_setup)
	header.add_child(back_btn)

	var split_hbox := HBoxContainer.new()
	split_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split_hbox.add_theme_constant_override("separation", 18)
	root_vbox.add_child(split_hbox)

	# Left: Horizontal Map Card Selector with < > arrows
	var map_panel := PanelContainer.new()
	map_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split_hbox.add_child(map_panel)

	var map_vbox := VBoxContainer.new()
	map_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	map_vbox.add_theme_constant_override("separation", 12)
	map_panel.add_child(map_vbox)

	var nav_row := HBoxContainer.new()
	nav_row.alignment = BoxContainer.ALIGNMENT_CENTER
	nav_row.add_theme_constant_override("separation", 12)
	map_vbox.add_child(nav_row)

	var prev_btn := Button.new()
	prev_btn.text = "<"
	prev_btn.custom_minimum_size = Vector2(44.0, 44.0)
	prev_btn.pressed.connect(func() -> void: _cycle_map(-1))
	nav_row.add_child(prev_btn)

	_map_title_label = Label.new()
	_map_title_label.custom_minimum_size = Vector2(260.0, 0.0)
	_map_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_map_title_label.add_theme_font_size_override("font_size", 20)
	_map_title_label.add_theme_color_override("font_color", Color(0.95, 0.72, 0.22, 1.0))
	nav_row.add_child(_map_title_label)

	var next_btn := Button.new()
	next_btn.text = ">"
	next_btn.custom_minimum_size = Vector2(44.0, 44.0)
	next_btn.pressed.connect(func() -> void: _cycle_map(1))
	nav_row.add_child(next_btn)

	_map_meta_label = Label.new()
	_map_meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_map_meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_map_meta_label.add_theme_color_override("font_color", Color(0.74, 0.80, 0.86, 1.0))
	map_vbox.add_child(_map_meta_label)

	# Right: Rules Panel
	var rules_panel := PanelContainer.new()
	rules_panel.custom_minimum_size = Vector2(310.0, 0.0)
	split_hbox.add_child(rules_panel)

	var rules_vbox := VBoxContainer.new()
	rules_vbox.add_theme_constant_override("separation", 12)
	rules_panel.add_child(rules_vbox)

	var rules_hdr := Label.new()
	rules_hdr.text = "MATCH RULES"
	rules_hdr.add_theme_font_size_override("font_size", 16)
	rules_hdr.add_theme_color_override("font_color", Color(0.95, 0.72, 0.22, 1.0))
	rules_vbox.add_child(rules_hdr)

	var mode_lbl := Label.new()
	mode_lbl.text = "MATCH MODE"
	rules_vbox.add_child(mode_lbl)
	_mode_btn = OptionButton.new()
	_mode_btn.add_item("SKIRMISH / CTF")
	_mode_btn.add_item("2P SPLIT-SCREEN")
	_mode_btn.add_item("HISTORY (COMING SOON)")
	_mode_btn.set_item_disabled(2, true)
	_mode_btn.selected = 0
	var mode_keys: Array[StringName] = [MODE_SKIRMISH, MODE_SPLIT_SCREEN, MODE_HISTORY]
	_mode_btn.item_selected.connect(func(idx: int) -> void:
		if idx < 2:
			selected_mode = mode_keys[idx]
	)
	rules_vbox.add_child(_mode_btn)

	var cap_lbl := Label.new()
	cap_lbl.text = "CAPTURE LIMIT"
	rules_vbox.add_child(cap_lbl)
	_capture_limit_btn = OptionButton.new()
	for lim: int in CAPTURE_LIMITS:
		_capture_limit_btn.add_item("%d CAPTURES" % lim)
	_capture_limit_btn.selected = 1
	_capture_limit_btn.item_selected.connect(func(idx: int) -> void:
		score_limit = CAPTURE_LIMITS[clampi(idx, 0, CAPTURE_LIMITS.size() - 1)]
	)
	rules_vbox.add_child(_capture_limit_btn)

	var timer_lbl := Label.new()
	timer_lbl.text = "MATCH TIMER"
	rules_vbox.add_child(timer_lbl)
	_timer_btn = OptionButton.new()
	for t: float in MATCH_TIMERS_SEC:
		_timer_btn.add_item("UNLIMITED" if t <= 0.0 else ("%d MIN" % int(t / 60.0)))
	_timer_btn.selected = 1
	_timer_btn.item_selected.connect(func(idx: int) -> void:
		time_limit_sec = MATCH_TIMERS_SEC[clampi(idx, 0, MATCH_TIMERS_SEC.size() - 1)]
	)
	rules_vbox.add_child(_timer_btn)

	_annihilation_chk = CheckButton.new()
	_annihilation_chk.text = "BASE ANNIHILATION: ON"
	_annihilation_chk.button_pressed = allow_base_annihilation
	_annihilation_chk.toggled.connect(func(on: bool) -> void:
		allow_base_annihilation = on
		_annihilation_chk.text = "BASE ANNIHILATION: ON" if on else "BASE ANNIHILATION: OFF"
	)
	rules_vbox.add_child(_annihilation_chk)

	var tod_lbl := Label.new()
	tod_lbl.text = "TIME OF DAY"
	rules_vbox.add_child(tod_lbl)
	var tod_btn := OptionButton.new()
	var tod_presets: Array[StringName] = [LightingManager.PRESET_DAY, LightingManager.PRESET_DUSK, LightingManager.PRESET_NIGHT]
	for p: StringName in tod_presets:
		tod_btn.add_item(String(p).to_upper())
	tod_btn.selected = 0
	tod_btn.item_selected.connect(func(idx: int) -> void:
		selected_time_of_day = tod_presets[clampi(idx, 0, tod_presets.size() - 1)]
	)
	rules_vbox.add_child(tod_btn)

	var weather_lbl := Label.new()
	weather_lbl.text = "WEATHER"
	rules_vbox.add_child(weather_lbl)
	var weather_btn := OptionButton.new()
	var weather_presets: Array[StringName] = [WeatherManager.WEATHER_CLEAR, WeatherManager.WEATHER_RAIN, WeatherManager.WEATHER_WINDY]
	for w: StringName in weather_presets:
		weather_btn.add_item(String(w).to_upper())
	weather_btn.selected = 0
	weather_btn.item_selected.connect(func(idx: int) -> void:
		selected_weather = weather_presets[clampi(idx, 0, weather_presets.size() - 1)]
	)
	rules_vbox.add_child(weather_btn)

	var loadout_lbl := Label.new()
	loadout_lbl.text = "LOADOUTS"
	rules_vbox.add_child(loadout_lbl)
	var loadout_btn := OptionButton.new()
	loadout_btn.add_item("STANDARD (SYMMETRIC)")
	loadout_btn.add_item("CUSTOM (SIDEGRADES)")
	loadout_btn.selected = 1 if custom_loadouts_enabled else 0
	loadout_btn.item_selected.connect(func(idx: int) -> void:
		custom_loadouts_enabled = (idx == 1)
	)
	rules_vbox.add_child(loadout_btn)

	var apply_btn := Button.new()
	apply_btn.text = "CONFIRM SETUP"
	apply_btn.custom_minimum_size = Vector2(0.0, 40.0)
	apply_btn.pressed.connect(func() -> void:
		visible = false
		setup_confirmed.emit(selected_map_id, score_limit, time_limit_sec, allow_base_annihilation)
	)
	rules_vbox.add_child(apply_btn)


func _cycle_map(step: int) -> void:
	if _map_ids.is_empty():
		return
	_map_index = posmod(_map_index + step, _map_ids.size())
	selected_map_id = _map_ids[_map_index]
	_refresh_map_card()


func _refresh_map_card() -> void:
	if _map_title_label == null:
		return
	var registry := get_node_or_null("/root/DataRegistry")
	var data: DataTypes.MapData = null
	if registry != null and registry.has_method("get_map_data"):
		data = registry.call("get_map_data", selected_map_id)
	if data != null:
		_map_title_label.text = data.display_name.to_upper()
		_map_meta_label.text = "ID: %s\nGRID: %dx%d (%dm TILES)\nBRIDGES: %d  |  TURRETS: %d  |  NEUTRAL NODES: %d" % [
			str(data.map_id),
			data.grid_width,
			data.grid_height,
			int(data.tile_size_m),
			data.destructible_bridges.size(),
			data.turrets.size(),
			data.neutral_nodes.size(),
		]
	else:
		_map_title_label.text = str(selected_map_id).to_upper()
		_map_meta_label.text = "STANDARD SYMMETRIC CTF ARENA"
