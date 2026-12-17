class_name VehicleBayUI
extends Control
## 4-unit Home Base Vehicle Bay selector (jeep, tank, asv, helicopter)
## driven by DataRegistry and emitting GameEvents.vehicle_bay_requested.

signal vehicle_selected(player_id: int, team_id: int, vehicle_id: StringName)
signal bay_opened(player_id: int, team_id: int)
signal bay_closed(player_id: int, team_id: int)

const MVP_ROSTER_ORDER: Array[StringName] = [&"jeep", &"tank", &"asv", &"helicopter"]

const FALLBACK_ROSTER: Dictionary = {
	&"jeep": {"display_name": "Recon Jeep", "hp": 1, "speed": 24.0, "can_carry_flag": true, "can_clear_mines": false},
	&"tank": {"display_name": "Main Battle Tank", "hp": 120, "speed": 13.0, "can_carry_flag": false, "can_clear_mines": false},
	&"asv": {"display_name": "Heavy Breacher ASV", "hp": 220, "speed": 9.0, "can_carry_flag": false, "can_clear_mines": false},
	&"helicopter": {"display_name": "Attack Helicopter", "hp": 55, "speed": 20.0, "can_carry_flag": false, "can_clear_mines": true},
}

@export var player_id: int = 0
@export var team_id: int = DataTypes.TEAM_BLUE
@export var next_action: StringName = &"vehicle_swap_next"
@export var prev_action: StringName = &"vehicle_swap_prev"
@export var interact_action: StringName = &"bay_interact"

var _roster_ids: Array[StringName] = []
var _roster_data: Dictionary = {}
var _selected_index: int = 0
var _is_open: bool = false
var _ui_built: bool = false

var _panel: PanelContainer = null
var _slot_buttons: Array[Button] = []
var _detail_label: Label = null
var _deploy_button: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_ui_built()
	refresh_from_registry()
	visible = _is_open


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if InputMap.has_action(next_action) and event.is_action_pressed(next_action):
		cycle_selection(1)
	elif InputMap.has_action(prev_action) and event.is_action_pressed(prev_action):
		cycle_selection(-1)
	elif InputMap.has_action(interact_action) and event.is_action_pressed(interact_action):
		confirm_deploy()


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
	_emit_bay_request(&"enter")
	_emit_sfx(&"ui_bay_open")
	bay_opened.emit(player_id, team_id)
	_refresh_selection_visuals()


func close_bay() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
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
		refresh_from_registry()
	if index < 0 or index >= _roster_ids.size():
		return false
	_selected_index = index
	var chosen: StringName = _roster_ids[_selected_index]
	_refresh_selection_visuals()
	_emit_sfx(&"ui_bay_select")
	_emit_bay_request(&"swap")
	vehicle_selected.emit(player_id, team_id, chosen)
	return true


func cycle_selection(step: int) -> StringName:
	if _roster_ids.is_empty():
		refresh_from_registry()
	if _roster_ids.is_empty():
		return &""
	var count: int = _roster_ids.size()
	var next_idx: int = posmod(_selected_index + step, count)
	select_vehicle_by_index(next_idx)
	return get_selected_vehicle_id()


func confirm_deploy() -> StringName:
	var chosen: StringName = get_selected_vehicle_id()
	if chosen == &"":
		return &""
	_is_open = false
	visible = false
	_emit_sfx(&"ui_bay_deploy")
	_emit_bay_request(&"exit")
	vehicle_selected.emit(player_id, team_id, chosen)
	bay_closed.emit(player_id, team_id)
	return chosen


func get_selected_vehicle_id() -> StringName:
	if _roster_ids.is_empty():
		refresh_from_registry()
	if _selected_index < 0 or _selected_index >= _roster_ids.size():
		return &""
	return _roster_ids[_selected_index]


func get_available_vehicle_ids() -> Array[StringName]:
	if _roster_ids.is_empty():
		refresh_from_registry()
	return _roster_ids.duplicate()


func get_vehicle_entry(vehicle_id: StringName) -> DataTypes.VehicleData:
	if _roster_ids.is_empty():
		refresh_from_registry()
	return _roster_data.get(vehicle_id, null)


func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true

	_panel = PanelContainer.new()
	_panel.name = &"VehicleBayPanel"
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -360.0
	_panel.offset_right = 360.0
	_panel.offset_top = -170.0
	_panel.offset_bottom = 170.0
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.name = &"BayVBox"
	vbox.add_theme_constant_override("separation", 12)
	_panel.add_child(vbox)

	var title := Label.new()
	title.name = &"TitleLabel"
	title.text = "HOME BASE VEHICLE BAY — SELECT UNIT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var slots_row := HBoxContainer.new()
	slots_row.name = &"SlotsRow"
	slots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	slots_row.add_theme_constant_override("separation", 10)
	vbox.add_child(slots_row)

	_detail_label = Label.new()
	_detail_label.name = &"DetailLabel"
	_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_detail_label)

	_deploy_button = Button.new()
	_deploy_button.name = &"DeployButton"
	_deploy_button.text = "DEPLOY VEHICLE"
	_deploy_button.pressed.connect(confirm_deploy)
	vbox.add_child(_deploy_button)


func _rebuild_slot_buttons() -> void:
	if not _ui_built or _panel == null:
		return
	var slots_row := _panel.get_node_or_null("BayVBox/SlotsRow")
	if slots_row == null:
		return
	for btn: Button in _slot_buttons:
		if is_instance_valid(btn):
			btn.queue_free()
	_slot_buttons.clear()

	for idx: int in range(_roster_ids.size()):
		var v_id: StringName = _roster_ids[idx]
		var data: DataTypes.VehicleData = _roster_data[v_id]
		var btn := Button.new()
		btn.name = StringName("Slot_%s" % str(v_id))
		btn.custom_minimum_size = Vector2(155.0, 90.0)
		btn.text = "[%d] %s\nHP:%d  SPD:%.0f" % [idx + 1, data.display_name, data.hp, data.speed]
		btn.pressed.connect(select_vehicle_by_index.bind(idx))
		slots_row.add_child(btn)
		_slot_buttons.append(btn)


func _refresh_selection_visuals() -> void:
	if _roster_ids.is_empty():
		return
	for idx: int in range(_slot_buttons.size()):
		var btn: Button = _slot_buttons[idx]
		if is_instance_valid(btn):
			btn.disabled = false
			btn.modulate = Color(1.0, 0.92, 0.45, 1.0) if idx == _selected_index else Color.WHITE

	if _detail_label != null:
		var v_id: StringName = _roster_ids[_selected_index]
		var data: DataTypes.VehicleData = _roster_data[v_id]
		var traits: PackedStringArray = PackedStringArray()
		if data.can_carry_flag:
			traits.append("FLAG CARRIER")
		if data.can_clear_mines:
			traits.append("MINE CLEARER")
		if data.structure_damage_multiplier > 1.5:
			traits.append("SIEGE BREACHER")
		if traits.is_empty():
			traits.append("ALL-ROUNDER COMBAT")
		_detail_label.text = "%s — %s | HP: %d | Speed: %.1f m/s" % [
			data.display_name,
			", ".join(traits),
			data.hp,
			data.speed,
		]


func _emit_bay_request(action: StringName) -> void:
	var events := get_node_or_null("/root/GameEvents")
	if events != null and events.has_signal(&"vehicle_bay_requested"):
		events.emit_signal(&"vehicle_bay_requested", player_id, team_id, action)


func _emit_sfx(event_key: StringName) -> void:
	var events := get_node_or_null("/root/GameEvents")
	if events != null and events.has_signal(&"sfx_requested"):
		events.emit_signal(&"sfx_requested", event_key, Vector3.ZERO, false)
