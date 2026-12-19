class_name VehicleBayUI
extends Control
## Interactive 4-unit Home Base Vehicle Bay selector (jeep, tank, asv, helicopter).
## Shrink-wrapped dark tactical modal with live DataRegistry stat cards, bar gauges,
## role tags, and mouse click / [1]-[4] / Q-Tab / D-pad / Enter-E support.

signal vehicle_selected(player_id: int, team_id: int, vehicle_id: StringName)
signal bay_opened(player_id: int, team_id: int)
signal bay_closed(player_id: int, team_id: int)

const TACTICAL_THEME_PATH: String = "res://src/ui/tactical_theme.tres"
const MVP_ROSTER_ORDER: Array[StringName] = [&"jeep", &"tank", &"asv", &"helicopter"]

const FALLBACK_ROSTER: Dictionary = {
	&"jeep": {
		"display_name": "Recon Jeep",
		"role_tag": "FLAG CARRIER",
		"weapon_summary": "Light MG / Turbo Boost",
		"hp": 1,
		"speed": 24.0,
		"armor_class": "fragile",
		"vision_radius": 34.0,
		"fuel_max": 180.0,
		"can_carry_flag": true,
		"can_clear_mines": false,
	},
	&"tank": {
		"display_name": "Main Battle Tank",
		"role_tag": "ALL-ROUNDER",
		"weapon_summary": "360° Cannon / AA Shell",
		"hp": 120,
		"speed": 13.0,
		"armor_class": "medium",
		"vision_radius": 24.0,
		"fuel_max": 200.0,
		"can_carry_flag": false,
		"can_clear_mines": false,
	},
	&"asv": {
		"display_name": "Heavy Breacher ASV",
		"role_tag": "BREACHER",
		"weapon_summary": "2.5x Siege Mortar / Landmines",
		"hp": 220,
		"speed": 9.0,
		"armor_class": "heavy",
		"vision_radius": 18.0,
		"fuel_max": 240.0,
		"can_carry_flag": false,
		"can_clear_mines": false,
	},
	&"helicopter": {
		"display_name": "Attack Helicopter",
		"role_tag": "MINE CLEARER",
		"weapon_summary": "Mine-Clear Autocannon / Missiles",
		"hp": 55,
		"speed": 20.0,
		"armor_class": "light",
		"vision_radius": 30.0,
		"fuel_max": 150.0,
		"can_carry_flag": false,
		"can_clear_mines": true,
	},
}

@export var player_id: int = 0
@export var team_id: int = DataTypes.TEAM_BLUE

var _roster_ids: Array[StringName] = []
var _roster_data: Dictionary = {}
var _selected_index: int = 0
var _is_open: bool = false
var _ui_built: bool = false

var _panel: PanelContainer = null
var _slot_buttons: Array[Button] = []
var _role_badge_label: Label = null
var _weapon_label: Label = null
var _stat_bars: Dictionary = {}
var _stat_val_labels: Dictionary = {}
var _deploy_button: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(TACTICAL_THEME_PATH):
		theme = load(TACTICAL_THEME_PATH)
	_ensure_ui_built()
	refresh_from_registry()
	visible = _is_open


func _input(event: InputEvent) -> void:
	if not _is_open or not visible:
		return

	# Never swallow Escape so Pause / Submenu close always works
	if event is InputEventKey:
		var k_esc := event as InputEventKey
		var esc_kc: int = k_esc.physical_keycode if k_esc.physical_keycode != 0 else k_esc.keycode
		if esc_kc == KEY_ESCAPE:
			return

	# Direct [1]-[4] selection for Player 1 (or single player)
	if player_id == 0 and event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var k := event as InputEventKey
		var kc: int = k.physical_keycode if k.physical_keycode != 0 else k.keycode
		if kc == KEY_1:
			select_vehicle_by_index(0)
			get_viewport().set_input_as_handled()
			return
		if kc == KEY_2:
			select_vehicle_by_index(1)
			get_viewport().set_input_as_handled()
			return
		if kc == KEY_3:
			select_vehicle_by_index(2)
			get_viewport().set_input_as_handled()
			return
		if kc == KEY_4:
			select_vehicle_by_index(3)
			get_viewport().set_input_as_handled()
			return
		if kc == KEY_ENTER or kc == KEY_KP_ENTER or kc == KEY_SPACE:
			confirm_deploy()
			get_viewport().set_input_as_handled()
			return

	var next_act: StringName = VehicleInput.get_player_action_name(player_id, &"vehicle_swap_next")
	var prev_act: StringName = VehicleInput.get_player_action_name(player_id, &"vehicle_swap_prev")
	var interact_act: StringName = VehicleInput.get_player_action_name(player_id, &"bay_interact")
	if InputMap.has_action(next_act) and event.is_action_pressed(next_act):
		cycle_selection(1)
		get_viewport().set_input_as_handled()
	elif InputMap.has_action(prev_act) and event.is_action_pressed(prev_act):
		cycle_selection(-1)
		get_viewport().set_input_as_handled()
	elif InputMap.has_action(interact_act) and event.is_action_pressed(interact_act):
		confirm_deploy()
		get_viewport().set_input_as_handled()


func refresh_from_registry() -> void:
	_roster_ids.clear()
	_roster_data.clear()

	var registry := get_node_or_null("/root/DataRegistry")
	for v_id: StringName in MVP_ROSTER_ORDER:
		var data: DataTypes.VehicleData = null
		if registry != null and registry.has_method(&"get_vehicle_data"):
			data = registry.call(&"get_vehicle_data", v_id)
		if data == null:
			var fallback: Dictionary = FALLBACK_ROSTER.get(v_id, {})
			var dict := fallback.duplicate()
			dict["id"] = str(v_id)
			data = DataTypes.VehicleData.from_dict(dict)
		_roster_ids.append(v_id)
		_roster_data[v_id] = data

	_selected_index = clampi(_selected_index, 0, maxi(_roster_ids.size() - 1, 0))
	_rebuild_slot_buttons()
	_refresh_selection_visuals()


func open_bay(p_player_id: int = -1, p_team_id: int = -1) -> void:
	if p_player_id >= 0:
		player_id = p_player_id
	if p_team_id >= 0:
		team_id = p_team_id
	if _roster_ids.is_empty():
		refresh_from_registry()
	_is_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_emit_bay_request(&"enter")
	_emit_sfx(&"ui_bay_open")
	bay_opened.emit(player_id, team_id)
	_refresh_selection_visuals()
	if _deploy_button != null and is_inside_tree():
		_deploy_button.grab_focus()


func close_bay() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_emit_bay_request(&"exit")
	bay_closed.emit(player_id, team_id)


func is_bay_open() -> bool:
	return _is_open


func select_vehicle_by_id(vehicle_id: StringName) -> bool:
	if _roster_ids.is_empty():
		refresh_from_registry()
	var idx: int = _roster_ids.find(vehicle_id)
	if idx < 0:
		return false
	return select_vehicle_by_index(idx)


func select_vehicle_by_index(index: int) -> bool:
	if _roster_ids.is_empty():
		return false
	var clamped: int = clampi(index, 0, _roster_ids.size() - 1)
	_selected_index = clamped
	_refresh_selection_visuals()
	_emit_sfx(&"ui_bay_select")
	return true


func cycle_selection(step: int) -> StringName:
	if _roster_ids.is_empty():
		refresh_from_registry()
	if _roster_ids.is_empty():
		return &""
	_selected_index = posmod(_selected_index + step, _roster_ids.size())
	_refresh_selection_visuals()
	_emit_sfx(&"ui_bay_select")
	return get_selected_vehicle_id()


func confirm_deploy() -> StringName:
	var chosen: StringName = get_selected_vehicle_id()
	if chosen == &"":
		return &""
	_emit_sfx(&"ui_bay_confirm")
	_emit_bay_request(&"swap")
	vehicle_selected.emit(player_id, team_id, chosen)
	close_bay()
	return chosen


func get_selected_vehicle_id() -> StringName:
	if _roster_ids.is_empty():
		return &""
	return _roster_ids[clampi(_selected_index, 0, _roster_ids.size() - 1)]


func get_available_vehicle_ids() -> Array[StringName]:
	return _roster_ids.duplicate()


func get_vehicle_entry(vehicle_id: StringName) -> DataTypes.VehicleData:
	return _roster_data.get(vehicle_id, null)


func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	# Shrink-wrapped modal height (no fixed tall minimum height creating empty space)
	_panel = PanelContainer.new()
	_panel.name = &"VehicleBayPanel"
	_panel.custom_minimum_size = Vector2(620.0, 0.0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(vbox)

	var title := Label.new()
	title.text = "HOME BASE // VEHICLE BAY DEPLOYMENT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 1.0))
	vbox.add_child(title)

	var slots_row := HBoxContainer.new()
	slots_row.name = &"SlotsRow"
	slots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	slots_row.add_theme_constant_override("separation", 8)
	vbox.add_child(slots_row)

	# Stat card panel with bar gauges
	var card := PanelContainer.new()
	vbox.add_child(card)

	var card_vbox := VBoxContainer.new()
	card_vbox.add_theme_constant_override("separation", 6)
	card.add_child(card_vbox)

	var card_hdr := HBoxContainer.new()
	card_vbox.add_child(card_hdr)

	_role_badge_label = Label.new()
	_role_badge_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_role_badge_label.add_theme_font_size_override("font_size", 15)
	_role_badge_label.add_theme_color_override("font_color", Color(0.96, 0.72, 0.20, 1.0))
	card_hdr.add_child(_role_badge_label)

	_weapon_label = Label.new()
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weapon_label.add_theme_font_size_override("font_size", 13)
	_weapon_label.add_theme_color_override("font_color", Color(0.75, 0.84, 0.92, 1.0))
	card_hdr.add_child(_weapon_label)

	var stat_specs: Array = [
		{"key": "hp", "label": "HP / ARMOR", "max": 1000.0},
		{"key": "speed", "label": "SPEED", "max": 26.0},
		{"key": "vision", "label": "VISION RADIUS", "max": 36.0},
		{"key": "fuel", "label": "FUEL ENDURANCE", "max": 240.0},
	]
	for spec_v: Variant in stat_specs:
		var spec: Dictionary = spec_v as Dictionary
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card_vbox.add_child(row)

		var lbl := Label.new()
		lbl.text = str(spec["label"])
		lbl.custom_minimum_size = Vector2(125.0, 0.0)
		lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(lbl)

		var bar := ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = float(spec["max"])
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0.0, 14.0)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(bar)

		var val_lbl := Label.new()
		val_lbl.custom_minimum_size = Vector2(110.0, 0.0)
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(val_lbl)

		_stat_bars[spec["key"]] = bar
		_stat_val_labels[spec["key"]] = val_lbl

	_deploy_button = Button.new()
	_deploy_button.text = "DEPLOY VEHICLE [E / ENTER]"
	_deploy_button.custom_minimum_size = Vector2(0.0, 40.0)
	_deploy_button.pressed.connect(confirm_deploy)
	vbox.add_child(_deploy_button)


func _rebuild_slot_buttons() -> void:
	if _panel == null:
		return
	var slots_row: HBoxContainer = _panel.find_child("SlotsRow", true, false) as HBoxContainer
	if slots_row == null:
		return
	for child: Node in slots_row.get_children():
		child.queue_free()
	_slot_buttons.clear()

	for idx: int in range(_roster_ids.size()):
		var v_id: StringName = _roster_ids[idx]
		var data: DataTypes.VehicleData = _roster_data.get(v_id, null)
		var label_text: String = data.display_name.to_upper() if data != null else str(v_id).to_upper()
		var btn := Button.new()
		btn.text = "[%d] %s" % [idx + 1, label_text]
		btn.custom_minimum_size = Vector2(140.0, 40.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void:
			select_vehicle_by_index(idx)
		)
		slots_row.add_child(btn)
		_slot_buttons.append(btn)


var forbidden_vehicle_id: StringName = &""
var custom_loadouts_enabled: bool = false


func _refresh_selection_visuals() -> void:
	var selected_id: StringName = get_selected_vehicle_id()
	for idx: int in range(_slot_buttons.size()):
		var btn: Button = _slot_buttons[idx]
		if is_instance_valid(btn):
			var slot_vid: StringName = _roster_ids[idx] if idx < _roster_ids.size() else &""
			var is_forbidden: bool = (forbidden_vehicle_id != &"" and slot_vid == forbidden_vehicle_id)
			btn.disabled = is_forbidden
			btn.modulate = Color(1.0, 0.85, 0.35, 1.0) if idx == _selected_index else Color(0.72, 0.78, 0.86, 0.92)

	var data: DataTypes.VehicleData = _roster_data.get(selected_id, null)
	if data == null:
		return

	var role: String = data.role_tag
	if role == "":
		if data.can_carry_flag:
			role = "FLAG CARRIER"
		elif data.can_clear_mines:
			role = "MINE CLEARER"
		elif data.structure_damage_multiplier > 1.5:
			role = "BREACHER"
		else:
			role = "ALL-ROUNDER"

	var mastery_suffix: String = ""
	var loadout_suffix: String = ""
	var pm: Node = get_node_or_null("/root/ProfileManager") if is_inside_tree() else null
	if pm != null and pm.has_method("get_vehicle_level"):
		var vid_str: String = String(selected_id)
		var lvl: int = int(pm.call("get_vehicle_level", vid_str))
		var camo_id: String = str(pm.call("get_equipped_camo_id", vid_str))
		var camo_def: Dictionary = pm.call("get_camo_definition", camo_id)
		mastery_suffix = "  |  LV.%d  |  %s" % [lvl, str(camo_def.get("name", "Standard")).to_upper()]
		if custom_loadouts_enabled:
			var sg_id: String = str(pm.call("get_equipped_sidegrade_id", vid_str))
			var sg_def: Dictionary = pm.call("get_sidegrade_definition", vid_str, sg_id)
			loadout_suffix = "  |  MOD: %s" % str(sg_def.get("name", "Standard")).to_upper()
		else:
			loadout_suffix = "  |  LOADOUT: STANDARD"

	if _role_badge_label != null:
		_role_badge_label.text = "%s  //  [%s]%s" % [data.display_name.to_upper(), role, mastery_suffix]
	if _weapon_label != null:
		var base_w: String = data.weapon_summary.to_upper() if data.weapon_summary != "" else "PRIMARY: %d | SEC: %d" % [data.ammo_primary, data.ammo_secondary]
		_weapon_label.text = base_w + loadout_suffix

	if _deploy_button != null:
		_deploy_button.disabled = (forbidden_vehicle_id != &"" and selected_id == forbidden_vehicle_id)

	_set_stat_bar("hp", float(data.hp), "%d HP (%d%% ARMOR)" % [data.hp, int(roundf(data.armor_percent * 100.0))])
	_set_stat_bar("speed", data.speed, "%.0f M/S" % data.speed)
	_set_stat_bar("vision", data.vision_radius, "%.0fM FOV" % data.vision_radius)
	var endurance_s: float = data.fuel_max / maxf(data.fuel_drain_move_per_sec, 0.01)
	_set_stat_bar("fuel", endurance_s, "%.0fS ACTIVE" % endurance_s)


func _set_stat_bar(key: String, value: float, text: String) -> void:
	var bar: ProgressBar = _stat_bars.get(key, null)
	if bar != null:
		bar.value = clampf(value, bar.min_value, bar.max_value)
	var lbl: Label = _stat_val_labels.get(key, null)
	if lbl != null:
		lbl.text = text


func _emit_bay_request(action: StringName) -> void:
	var events := get_node_or_null("/root/GameEvents")
	if events != null and events.has_signal(&"vehicle_bay_requested"):
		events.emit_signal(&"vehicle_bay_requested", player_id, team_id, action)


func _emit_sfx(event_key: StringName) -> void:
	var events := get_node_or_null("/root/GameEvents")
	if events != null and events.has_signal(&"sfx_requested"):
		events.emit_signal(&"sfx_requested", event_key, Vector3.ZERO, false)
