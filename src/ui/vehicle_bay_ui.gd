class_name VehicleBayUI
extends Control
## Tactical Two-Column Dossier Dashboard for the Home Base Vehicle Bay (v0.4.1).
## Military-industrial dark gunmetal layout with amber hazard framing, stylized
## camo-tinted vehicle silhouette preview, 2x2 unit card grid, weapon/trait dossier,
## live Camo/Sidegrade selectors, and +/- stat delta comparison.

signal vehicle_selected(player_id: int, team_id: int, vehicle_id: StringName)
signal bay_opened(player_id: int, team_id: int)
signal bay_closed(player_id: int, team_id: int)

const TACTICAL_THEME_PATH: String = "res://ui/themes/master_tactical_theme.tres"
const MVP_ROSTER_ORDER: Array[StringName] = [&"jeep", &"tank", &"asv", &"helicopter"]

const SPECIAL_TRAITS: Dictionary = {
	&"jeep": "ONLY unit allowed to pick up & extract enemy flag  •  Auto-floats over Deep Water (0.30x speed)  •  Widest scout FoW (34m)",
	&"tank": "360° independent turret with mouse/stick aim  •  High AP damage vs heavy armor  •  Balanced armor & speed",
	&"asv": "2.5x Siege Mortar damage vs 1200 HP Flag Building  •  Deploys anti-vehicle Landmines  •  Heaviest 1000 HP / 50% armor",
	&"helicopter": "ONLY unit allowed to detect & clear Landmines  •  Ignores terrain/water obstacles  •  Fast air strafer",
}

const FALLBACK_ROSTER: Dictionary = {
	&"jeep": {
		"display_name": "Recon Jeep",
		"role_tag": "FLAG CARRIER",
		"weapon_summary": "Light MG / Pintle Mount",
		"hp": 180,
		"speed": 24.0,
		"armor_class": "fragile",
		"armor_percent": 0.05,
		"vision_radius": 34.0,
		"fuel_max": 180.0,
		"fuel_drain_move_per_sec": 1.0,
		"ammo_primary": 120,
		"ammo_secondary": 0,
		"can_carry_flag": true,
		"can_clear_mines": false,
	},
	&"tank": {
		"display_name": "Main Battle Tank",
		"role_tag": "ALL-ROUNDER",
		"weapon_summary": "120mm Cannon / Coax MG",
		"hp": 750,
		"speed": 13.0,
		"armor_class": "medium",
		"armor_percent": 0.35,
		"vision_radius": 24.0,
		"fuel_max": 200.0,
		"fuel_drain_move_per_sec": 1.0,
		"ammo_primary": 40,
		"ammo_secondary": 80,
		"can_carry_flag": false,
		"can_clear_mines": false,
	},
	&"asv": {
		"display_name": "Heavy Breacher ASV",
		"role_tag": "BREACHER",
		"weapon_summary": "2.5x Siege Mortar / Landmines",
		"hp": 1000,
		"speed": 9.0,
		"armor_class": "heavy",
		"armor_percent": 0.50,
		"vision_radius": 18.0,
		"fuel_max": 240.0,
		"fuel_drain_move_per_sec": 1.0,
		"ammo_primary": 24,
		"ammo_secondary": 8,
		"can_carry_flag": false,
		"can_clear_mines": false,
	},
	&"helicopter": {
		"display_name": "Attack Helicopter",
		"role_tag": "MINE CLEARER",
		"weapon_summary": "Mine-Clear Autocannon / Rockets",
		"hp": 220,
		"speed": 20.0,
		"armor_class": "light",
		"armor_percent": 0.10,
		"vision_radius": 30.0,
		"fuel_max": 150.0,
		"fuel_drain_move_per_sec": 1.0,
		"ammo_primary": 180,
		"ammo_secondary": 12,
		"can_carry_flag": false,
		"can_clear_mines": true,
	},
}

@export var player_id: int = 0
@export var team_id: int = DataTypes.TEAM_BLUE

var forbidden_vehicle_id: StringName = &""
var custom_loadouts_enabled: bool = false

var _roster_ids: Array[StringName] = []
var _roster_data: Dictionary = {}
var _selected_index: int = 0
var _baseline_vehicle_id: StringName = &"tank"
var _is_open: bool = false
var _ui_built: bool = false

var _panel: PanelContainer = null
var _preview_canvas: Control = null
var _slot_buttons: Array[Button] = []
var _role_badge_label: Label = null
var _mastery_badge_label: Label = null
var _weapon_slots_label: Label = null
var _traits_label: Label = null
var _comparison_label: Label = null
var _camo_opt: OptionButton = null
var _sidegrade_opt: OptionButton = null
var _stat_bars: Dictionary = {}
var _stat_val_labels: Dictionary = {}
var _stat_delta_labels: Dictionary = {}
var _deploy_button: Button = null


class HazardStrip extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.11, 0.13, 0.16, 1.0), true)
		var stripe_w: float = 14.0
		var x: float = -size.y
		while x < size.x + size.y:
			var poly := PackedVector2Array([
				Vector2(x, size.y),
				Vector2(x + stripe_w * 0.5, size.y),
				Vector2(x + stripe_w * 0.5 + size.y, 0.0),
				Vector2(x + size.y, 0.0),
			])
			draw_colored_polygon(poly, Color(0.88, 0.62, 0.14, 0.72))
			x += stripe_w * 1.45


class VehiclePreviewCanvas extends Control:
	var vehicle_id: StringName = &"tank"
	var base_color: Color = Color(0.22, 0.54, 0.94, 1.0)
	var accent_color: Color = Color(0.95, 0.72, 0.22, 1.0)

	func set_preview(vid: StringName, primary: Color, accent: Color) -> void:
		vehicle_id = vid
		base_color = primary
		accent_color = accent
		queue_redraw()

	func _draw() -> void:
		# Dark blueprint backing with crisp hairline tactical grid
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.10, 0.95), true)
		var grid_col := Color(0.24, 0.34, 0.44, 0.22)
		var gx: float = 20.0
		while gx < size.x:
			draw_line(Vector2(gx, 0.0), Vector2(gx, size.y), grid_col, 1.0)
			gx += 20.0
		var gy: float = 20.0
		while gy < size.y:
			draw_line(Vector2(0.0, gy), Vector2(size.x, gy), grid_col, 1.0)
			gy += 20.0
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.32, 0.42, 0.52, 0.55), false, 1.0)

		var c := size * 0.5
		var s: float = minf(size.x / 240.0, size.y / 110.0)
		var dark := base_color.darkened(0.45)
		var hi := base_color.lightened(0.20)

		match vehicle_id:
			&"jeep":
				# Compact fast recon jeep silhouette + pontoons hint
				draw_rect(Rect2(c + Vector2(-46 * s, -16 * s), Vector2(92 * s, 32 * s)), base_color, true)
				draw_rect(Rect2(c + Vector2(-18 * s, -12 * s), Vector2(36 * s, 24 * s)), hi, true)
				draw_rect(Rect2(c + Vector2(18 * s, -4 * s), Vector2(28 * s, 8 * s)), accent_color, true)
				for wx: float in [-34.0, 26.0]:
					draw_rect(Rect2(c + Vector2(wx * s, -22 * s), Vector2(16 * s, 6 * s)), dark, true)
					draw_rect(Rect2(c + Vector2(wx * s, 16 * s), Vector2(16 * s, 6 * s)), dark, true)
			&"tank":
				# Wide armored MBT tracks + hull + 360 turret + long cannon barrel
				draw_rect(Rect2(c + Vector2(-56 * s, -28 * s), Vector2(112 * s, 12 * s)), dark, true)
				draw_rect(Rect2(c + Vector2(-56 * s, 16 * s), Vector2(112 * s, 12 * s)), dark, true)
				draw_rect(Rect2(c + Vector2(-48 * s, -18 * s), Vector2(96 * s, 36 * s)), base_color, true)
				draw_circle(c + Vector2(-6 * s, 0.0), 17.0 * s, hi)
				draw_rect(Rect2(c + Vector2(4 * s, -4 * s), Vector2(62 * s, 8 * s)), accent_color, true)
			&"asv":
				# Heavy brick-like siege breacher with wide frontal plow & dual mortar tubes
				draw_rect(Rect2(c + Vector2(-60 * s, -26 * s), Vector2(116 * s, 52 * s)), dark, true)
				draw_rect(Rect2(c + Vector2(-52 * s, -20 * s), Vector2(102 * s, 40 * s)), base_color, true)
				draw_rect(Rect2(c + Vector2(48 * s, -24 * s), Vector2(12 * s, 48 * s)), accent_color, true)
				draw_rect(Rect2(c + Vector2(-24 * s, -10 * s), Vector2(40 * s, 20 * s)), hi, true)
			&"helicopter":
				# Sleek attack helicopter fuselage + tail boom + crossed main rotor blades
				draw_rect(Rect2(c + Vector2(-66 * s, -5 * s), Vector2(52 * s, 10 * s)), dark, true)
				draw_rect(Rect2(c + Vector2(-24 * s, -14 * s), Vector2(68 * s, 28 * s)), base_color, true)
				draw_circle(c + Vector2(40 * s, 0.0), 13.0 * s, hi)
				draw_line(c + Vector2(-26 * s, -36 * s), c + Vector2(46 * s, 36 * s), accent_color, 3.0 * s)
				draw_line(c + Vector2(46 * s, -36 * s), c + Vector2(-26 * s, 36 * s), accent_color, 3.0 * s)
				draw_circle(c + Vector2(10 * s, 0.0), 5.0 * s, accent_color)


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

	# Never swallow Escape so Pause Menu ALWAYS opens cleanly above Vehicle Bay
	if event is InputEventKey:
		var k_esc := event as InputEventKey
		var esc_kc: int = k_esc.physical_keycode if k_esc.physical_keycode != 0 else k_esc.keycode
		if esc_kc == KEY_ESCAPE:
			return

	# Direct [1]-[4] selection for Player 1
	if player_id == 0 and event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var key_ev := event as InputEventKey
		var kc: int = key_ev.physical_keycode if key_ev.physical_keycode != 0 else key_ev.keycode
		match kc:
			KEY_1:
				select_vehicle_by_index(0)
				get_viewport().set_input_as_handled()
				return
			KEY_2:
				select_vehicle_by_index(1)
				get_viewport().set_input_as_handled()
				return
			KEY_3:
				select_vehicle_by_index(2)
				get_viewport().set_input_as_handled()
				return
			KEY_4:
				select_vehicle_by_index(3)
				get_viewport().set_input_as_handled()
				return
			KEY_ENTER, KEY_KP_ENTER, KEY_E:
				confirm_selection()
				get_viewport().set_input_as_handled()
				return
			KEY_LEFT, KEY_A:
				cycle_selection(-1)
				get_viewport().set_input_as_handled()
				return
			KEY_RIGHT, KEY_D:
				cycle_selection(1)
				get_viewport().set_input_as_handled()
				return

	var swap_action: StringName = VehicleInput.get_player_action_name(player_id, &"vehicle_swap")
	var bay_action: StringName = VehicleInput.get_player_action_name(player_id, &"bay_interact")
	if InputMap.has_action(swap_action) and event.is_action_pressed(swap_action):
		cycle_selection(1)
		get_viewport().set_input_as_handled()
	elif InputMap.has_action(bay_action) and event.is_action_pressed(bay_action):
		confirm_selection()
		get_viewport().set_input_as_handled()


func open_bay(p_player_id: int = -1, p_team_id: int = -1) -> void:
	if p_player_id >= 0:
		player_id = p_player_id
	if p_team_id >= 0:
		team_id = p_team_id
	_ensure_ui_built()
	refresh_from_registry()
	_is_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_refresh_selection_visuals()
	bay_opened.emit(player_id, team_id)
	_emit_bay_request(&"enter")
	_emit_sfx(&"ui_bay_open")


func close_bay() -> void:
	var was_open: bool = _is_open
	_is_open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if was_open:
		bay_closed.emit(player_id, team_id)
		_emit_bay_request(&"exit")


func is_bay_open() -> bool:
	return _is_open


func refresh_from_registry() -> void:
	_roster_ids.clear()
	_roster_data.clear()

	var registry := get_node_or_null("/root/DataRegistry")
	for v_id: StringName in MVP_ROSTER_ORDER:
		var data: DataTypes.VehicleData = null
		if registry != null and registry.has_method("get_vehicle_data"):
			data = registry.call("get_vehicle_data", v_id)
		if data == null and FALLBACK_ROSTER.has(v_id):
			var fb: Dictionary = FALLBACK_ROSTER[v_id]
			data = DataTypes.VehicleData.new()
			data.id = v_id
			data.display_name = str(fb["display_name"])
			data.role_tag = str(fb["role_tag"])
			data.weapon_summary = str(fb["weapon_summary"])
			data.hp = int(fb["hp"])
			data.speed = float(fb["speed"])
			data.armor_class = StringName(str(fb["armor_class"]))
			data.armor_percent = float(fb.get("armor_percent", 0.10))
			data.vision_radius = float(fb["vision_radius"])
			data.fuel_max = float(fb["fuel_max"])
			data.fuel_drain_move_per_sec = float(fb.get("fuel_drain_move_per_sec", 1.0))
			data.ammo_primary = int(fb.get("ammo_primary", 60))
			data.ammo_secondary = int(fb.get("ammo_secondary", 0))
			data.can_carry_flag = bool(fb["can_carry_flag"])
			data.can_clear_mines = bool(fb["can_clear_mines"])
		if data != null:
			_roster_ids.append(v_id)
			_roster_data[v_id] = data

	_selected_index = clampi(_selected_index, 0, maxi(0, _roster_ids.size() - 1))
	_rebuild_slot_buttons()
	_refresh_selection_visuals()


func get_roster_ids() -> Array[StringName]:
	return _roster_ids.duplicate()


func get_selected_vehicle_id() -> StringName:
	if _roster_ids.is_empty():
		return &"jeep"
	return _roster_ids[clampi(_selected_index, 0, _roster_ids.size() - 1)]


func select_vehicle_by_index(index: int) -> StringName:
	if _roster_ids.is_empty():
		return &"jeep"
	_selected_index = clampi(index, 0, _roster_ids.size() - 1)
	_refresh_selection_visuals()
	_emit_sfx(&"ui_button_click")
	return get_selected_vehicle_id()


func select_vehicle_by_id(vehicle_id: StringName) -> bool:
	var idx: int = _roster_ids.find(vehicle_id)
	if idx < 0:
		return false
	_selected_index = idx
	_refresh_selection_visuals()
	return true


func cycle_selection(step: int = 1) -> StringName:
	if _roster_ids.is_empty():
		return &"jeep"
	_selected_index = posmod(_selected_index + step, _roster_ids.size())
	_refresh_selection_visuals()
	_emit_sfx(&"ui_button_click")
	return get_selected_vehicle_id()


func confirm_selection() -> StringName:
	var chosen: StringName = get_selected_vehicle_id()
	if forbidden_vehicle_id != &"" and chosen == forbidden_vehicle_id:
		return chosen
	_baseline_vehicle_id = chosen
	_is_open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	vehicle_selected.emit(player_id, team_id, chosen)
	bay_closed.emit(player_id, team_id)
	_emit_bay_request(&"deploy")
	_emit_sfx(&"ui_vehicle_deploy")
	return chosen


func confirm_deploy() -> StringName:
	return confirm_selection()


func get_available_vehicle_ids() -> Array[StringName]:
	return get_roster_ids()


func get_vehicle_entry(vehicle_id: StringName) -> DataTypes.VehicleData:
	return _roster_data.get(vehicle_id, null)


func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true

	var backdrop := ColorRect.new()
	backdrop.name = &"BayBackdrop"
	backdrop.color = Color(0.03, 0.04, 0.06, 0.78)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.name = &"BayCenter"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.name = &"BayPanel"
	var compact_split: bool = (anchor_right - anchor_left) <= 0.55
	_panel.custom_minimum_size = Vector2(580.0 if compact_split else 920.0, 0.0)
	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.08, 0.10, 0.13, 0.96)
	panel_sb.border_color = Color(0.92, 0.68, 0.18, 0.72)
	panel_sb.set_border_width_all(1)
	panel_sb.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", panel_sb)
	center.add_child(_panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(root_vbox)

	# Top Hazard Stripe Frame
	var top_hazard := HazardStrip.new()
	top_hazard.custom_minimum_size = Vector2(0.0, 8.0)
	root_vbox.add_child(top_hazard)

	# Title Row
	var header_row := HBoxContainer.new()
	root_vbox.add_child(header_row)

	var title := Label.new()
	title.name = &"BayTitle"
	title.text = "HOME BASE MOTOR POOL  //  TACTICAL DEPLOYMENT DOSSIER"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 1.0))
	header_row.add_child(title)

	_mastery_badge_label = Label.new()
	_mastery_badge_label.text = "MASTERY LV.1"
	_mastery_badge_label.add_theme_font_size_override("font_size", 13)
	_mastery_badge_label.add_theme_color_override("font_color", Color(0.96, 0.78, 0.22, 1.0))
	header_row.add_child(_mastery_badge_label)

	# Main Two-Column Body
	var columns := HBoxContainer.new()
	columns.name = &"DossierColumns"
	columns.add_theme_constant_override("separation", 14)
	root_vbox.add_child(columns)

	# ---- LEFT COLUMN: Selected Unit Dossier ----
	var left_col := VBoxContainer.new()
	left_col.name = &"LeftDossierColumn"
	left_col.custom_minimum_size = Vector2(270.0 if compact_split else 390.0, 0.0)
	left_col.add_theme_constant_override("separation", 8)
	columns.add_child(left_col)

	_preview_canvas = VehiclePreviewCanvas.new()
	_preview_canvas.name = &"VehiclePreviewCanvas"
	_preview_canvas.custom_minimum_size = Vector2(0.0, 124.0)
	left_col.add_child(_preview_canvas)

	_role_badge_label = Label.new()
	_role_badge_label.name = &"RoleBadgeLabel"
	_role_badge_label.text = "RECON JEEP  //  [FLAG CARRIER]"
	_role_badge_label.add_theme_font_size_override("font_size", 14)
	_role_badge_label.add_theme_color_override("font_color", Color(0.95, 0.72, 0.22, 1.0))
	left_col.add_child(_role_badge_label)

	var stats_panel := PanelContainer.new()
	var sp_sb := StyleBoxFlat.new()
	sp_sb.bg_color = Color(0.05, 0.07, 0.10, 0.90)
	sp_sb.border_color = Color(0.26, 0.34, 0.44, 0.60)
	sp_sb.set_border_width_all(1)
	sp_sb.set_content_margin_all(8)
	stats_panel.add_theme_stylebox_override("panel", sp_sb)
	left_col.add_child(stats_panel)

	var stats_grid := VBoxContainer.new()
	stats_grid.add_theme_constant_override("separation", 5)
	stats_panel.add_child(stats_grid)
	_add_stat_bar_row(stats_grid, "hp", "HULL HP", 1150.0, Color(0.32, 0.88, 0.46, 1.0))
	_add_stat_bar_row(stats_grid, "armor", "ARMOR", 60.0, Color(0.42, 0.72, 0.98, 1.0))
	_add_stat_bar_row(stats_grid, "speed", "TOP SPD", 100.0, Color(0.96, 0.78, 0.24, 1.0))
	_add_stat_bar_row(stats_grid, "vision", "VISION", 40.0, Color(0.46, 0.90, 0.92, 1.0))
	_add_stat_bar_row(stats_grid, "fuel", "ENDUR.", 300.0, Color(0.94, 0.56, 0.22, 1.0))

	_weapon_slots_label = Label.new()
	_weapon_slots_label.name = &"WeaponSlotsLabel"
	_weapon_slots_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_weapon_slots_label.add_theme_font_size_override("font_size", 11)
	_weapon_slots_label.add_theme_color_override("font_color", Color(0.84, 0.90, 0.96, 1.0))
	left_col.add_child(_weapon_slots_label)

	# ---- RIGHT COLUMN: 2x2 Unit Grid & Detail/Comparison Panel ----
	var right_col := VBoxContainer.new()
	right_col.name = &"RightGridColumn"
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 8)
	columns.add_child(right_col)

	var grid_hdr := Label.new()
	grid_hdr.text = "SELECT CHASSIS  [1 - 4]"
	grid_hdr.add_theme_font_size_override("font_size", 12)
	grid_hdr.add_theme_color_override("font_color", Color(0.66, 0.74, 0.82, 1.0))
	right_col.add_child(grid_hdr)

	var slots_grid := GridContainer.new()
	slots_grid.name = &"SlotsGrid"
	slots_grid.columns = 2
	slots_grid.add_theme_constant_override("h_separation", 8)
	slots_grid.add_theme_constant_override("v_separation", 8)
	right_col.add_child(slots_grid)

	var detail_panel := PanelContainer.new()
	detail_panel.name = &"DetailComparisonPanel"
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.add_theme_stylebox_override("panel", sp_sb)
	right_col.add_child(detail_panel)

	var detail_vbox := VBoxContainer.new()
	detail_vbox.add_theme_constant_override("separation", 6)
	detail_panel.add_child(detail_vbox)

	var traits_hdr := Label.new()
	traits_hdr.text = "TACTICAL TRAITS & ROLE DOSSIER"
	traits_hdr.add_theme_font_size_override("font_size", 11)
	traits_hdr.add_theme_color_override("font_color", Color(0.95, 0.72, 0.22, 1.0))
	detail_vbox.add_child(traits_hdr)

	_traits_label = Label.new()
	_traits_label.name = &"TraitsLabel"
	_traits_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_traits_label.add_theme_font_size_override("font_size", 11)
	_traits_label.add_theme_color_override("font_color", Color(0.84, 0.90, 0.96, 1.0))
	detail_vbox.add_child(_traits_label)

	detail_vbox.add_child(HSeparator.new())

	# Inline Camo & Sidegrade selectors (only active for P1 when ProfileManager is present)
	var loadout_row := HBoxContainer.new()
	loadout_row.add_theme_constant_override("separation", 8)
	detail_vbox.add_child(loadout_row)

	var camo_col := VBoxContainer.new()
	camo_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	loadout_row.add_child(camo_col)
	var c_lbl := Label.new()
	c_lbl.text = "CAMO LIVERY"
	c_lbl.add_theme_font_size_override("font_size", 10)
	camo_col.add_child(c_lbl)
	_camo_opt = OptionButton.new()
	_camo_opt.item_selected.connect(_on_camo_option_selected)
	camo_col.add_child(_camo_opt)

	var sg_col := VBoxContainer.new()
	sg_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	loadout_row.add_child(sg_col)
	var s_lbl := Label.new()
	s_lbl.text = "TACTICAL SIDEGRADE"
	s_lbl.add_theme_font_size_override("font_size", 10)
	sg_col.add_child(s_lbl)
	_sidegrade_opt = OptionButton.new()
	_sidegrade_opt.item_selected.connect(_on_sidegrade_option_selected)
	sg_col.add_child(_sidegrade_opt)

	_comparison_label = Label.new()
	_comparison_label.name = &"ComparisonLabel"
	_comparison_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_comparison_label.add_theme_font_size_override("font_size", 11)
	_comparison_label.add_theme_color_override("font_color", Color(0.70, 0.80, 0.88, 1.0))
	detail_vbox.add_child(_comparison_label)

	# Footer Bar
	var footer_row := HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 12)
	root_vbox.add_child(footer_row)

	var hint_lbl := Label.new()
	hint_lbl.text = "[1-4] SELECT  |  [ESC] PAUSE / MENU"
	hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_lbl.add_theme_font_size_override("font_size", 11)
	hint_lbl.add_theme_color_override("font_color", Color(0.64, 0.72, 0.80, 1.0))
	footer_row.add_child(hint_lbl)

	_deploy_button = Button.new()
	_deploy_button.name = &"DeployButton"
	_deploy_button.text = "DEPLOY VEHICLE  [E / ENTER]"
	_deploy_button.custom_minimum_size = Vector2(260.0, 40.0)
	_deploy_button.pressed.connect(confirm_selection)
	footer_row.add_child(_deploy_button)

	var bottom_hazard := HazardStrip.new()
	bottom_hazard.custom_minimum_size = Vector2(0.0, 6.0)
	root_vbox.add_child(bottom_hazard)


func _add_stat_bar_row(parent: VBoxContainer, key: String, label_text: String, max_val: float, fill_col: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(62.0, 0.0)
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.72, 0.78, 0.85, 1.0))
	row.add_child(lbl)

	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = max_val
	bar.show_percentage = false
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.custom_minimum_size = Vector2(0.0, 12.0)
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = fill_col
	bar.add_theme_stylebox_override("fill", fill_sb)
	row.add_child(bar)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(72.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", 11)
	row.add_child(val_lbl)

	var delta_lbl := Label.new()
	delta_lbl.custom_minimum_size = Vector2(46.0, 0.0)
	delta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	delta_lbl.add_theme_font_size_override("font_size", 10)
	row.add_child(delta_lbl)

	_stat_bars[key] = bar
	_stat_val_labels[key] = val_lbl
	_stat_delta_labels[key] = delta_lbl


func _rebuild_slot_buttons() -> void:
	if _panel == null:
		return
	var slots_grid: GridContainer = _panel.find_child("SlotsGrid", true, false) as GridContainer
	if slots_grid == null:
		return
	for child: Node in slots_grid.get_children():
		child.queue_free()
	_slot_buttons.clear()

	var pm: Node = get_node_or_null("/root/ProfileManager") if is_inside_tree() else null
	for idx: int in range(_roster_ids.size()):
		var v_id: StringName = _roster_ids[idx]
		var data: DataTypes.VehicleData = _roster_data.get(v_id, null)
		var label_text: String = data.display_name.to_upper() if data != null else str(v_id).to_upper()
		var lvl: int = int(pm.call("get_vehicle_level", String(v_id))) if (pm != null and pm.has_method("get_vehicle_level")) else 1
		var btn := Button.new()
		btn.name = StringName("UnitCard_%s" % str(v_id))
		btn.text = "[%d] %s\nLV.%d  •  %s" % [idx + 1, label_text, lvl, data.role_tag if (data != null and data.role_tag != "") else "UNIT"]
		btn.custom_minimum_size = Vector2(140.0, 56.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void:
			select_vehicle_by_index(idx)
		)
		slots_grid.add_child(btn)
		_slot_buttons.append(btn)


func _on_camo_option_selected(idx: int) -> void:
	var pm: Node = get_node_or_null("/root/ProfileManager") if is_inside_tree() else null
	if pm != null and idx >= 0 and _camo_opt != null:
		pm.call("set_equipped_camo", String(get_selected_vehicle_id()), str(_camo_opt.get_item_metadata(idx)))
		_refresh_selection_visuals()


func _on_sidegrade_option_selected(idx: int) -> void:
	var pm: Node = get_node_or_null("/root/ProfileManager") if is_inside_tree() else null
	if pm != null and idx >= 0 and _sidegrade_opt != null:
		pm.call("set_equipped_sidegrade", String(get_selected_vehicle_id()), str(_sidegrade_opt.get_item_metadata(idx)))
		_refresh_selection_visuals()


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

	var base_data: DataTypes.VehicleData = _roster_data.get(_baseline_vehicle_id, data)
	var pm: Node = get_node_or_null("/root/ProfileManager") if is_inside_tree() else null
	var vid_str: String = String(selected_id)

	var mods: Dictionary = {}
	var camo_def: Dictionary = {"id": "default", "name": "Standard Issue", "tint": [1.0, 1.0, 1.0], "blend": 0.0}
	var lvl: int = 1
	var sg_name: String = "STANDARD SPEC"
	if pm != null and pm.has_method("get_vehicle_level"):
		lvl = int(pm.call("get_vehicle_level", vid_str))
		var cid: String = str(pm.call("get_equipped_camo_id", vid_str))
		camo_def = pm.call("get_camo_definition", cid)
		mods = pm.call("get_active_sidegrade_modifiers", vid_str, custom_loadouts_enabled)
		if custom_loadouts_enabled:
			var sg_id: String = str(pm.call("get_equipped_sidegrade_id", vid_str))
			var sg_def: Dictionary = pm.call("get_sidegrade_definition", vid_str, sg_id)
			sg_name = str(sg_def.get("name", "Standard Spec")).to_upper()
		_populate_loadout_dropdowns(pm, vid_str)

	# Compute effective stats with active sidegrade modifiers
	var eff_hp: float = float(data.hp) * float(mods.get("hp_max_mult", 1.0))
	var eff_armor: float = data.armor_percent * 100.0
	var eff_spd_kmh: float = data.speed * float(mods.get("speed_mult", 1.0)) * 3.6
	var eff_vis: float = data.vision_radius
	var eff_fuel_s: float = (data.fuel_max * float(mods.get("fuel_max_mult", 1.0))) / maxf(data.fuel_drain_move_per_sec, 0.01)

	var base_hp: float = float(base_data.hp)
	var base_armor: float = base_data.armor_percent * 100.0
	var base_spd_kmh: float = base_data.speed * 3.6
	var base_vis: float = base_data.vision_radius
	var base_fuel_s: float = base_data.fuel_max / maxf(base_data.fuel_drain_move_per_sec, 0.01)

	# Update silhouette preview tinted by team + equipped camo
	if _preview_canvas is VehiclePreviewCanvas:
		var team_col: Color = Color(0.20, 0.52, 0.96, 1.0) if team_id == DataTypes.TEAM_BLUE else Color(0.92, 0.24, 0.22, 1.0)
		var tint_arr: Variant = camo_def.get("tint", [1.0, 1.0, 1.0])
		var blend: float = clampf(float(camo_def.get("blend", 0.0)), 0.0, 0.85)
		if tint_arr is Array and (tint_arr as Array).size() >= 3 and blend > 0.01:
			var tint_c := Color(float(tint_arr[0]), float(tint_arr[1]), float(tint_arr[2]), 1.0)
			team_col = team_col.lerp(tint_c, blend)
		(_preview_canvas as VehiclePreviewCanvas).set_preview(selected_id, team_col, Color(0.96, 0.76, 0.22, 1.0))

	var role: String = data.role_tag if data.role_tag != "" else ("FLAG CARRIER" if data.can_carry_flag else ("MINE CLEARER" if data.can_clear_mines else "ALL-ROUNDER"))
	if _role_badge_label != null:
		_role_badge_label.text = "%s  //  [%s]" % [data.display_name.to_upper(), role]
	if _mastery_badge_label != null:
		_mastery_badge_label.text = "MASTERY LV.%d  |  %s" % [lvl, str(camo_def.get("name", "Standard")).to_upper()]
	if _weapon_slots_label != null:
		var w_sum: String = data.weapon_summary.to_upper() if data.weapon_summary != "" else "PRIMARY / SECONDARY"
		_weapon_slots_label.text = "ARMAMENT: %s\nAMMO: PRI %d  |  SEC %d  |  LOADOUT: %s" % [
			w_sum,
			int(roundf(float(data.ammo_primary) * float(mods.get("ammo_primary_mult", 1.0)))),
			int(roundf(float(data.ammo_secondary) * float(mods.get("ammo_secondary_mult", 1.0)))),
			sg_name if custom_loadouts_enabled else "STANDARD (SYMMETRIC)",
		]
	if _traits_label != null:
		_traits_label.text = str(SPECIAL_TRAITS.get(selected_id, "Standard armored combat chassis."))
	if _comparison_label != null:
		var cmp_target: String = base_data.display_name.to_upper() if base_data != null else "TANK"
		_comparison_label.text = "DELTA VS %s:  HP %+d  |  SPD %+d km/h  |  FOV %+dm" % [
			cmp_target,
			int(roundf(eff_hp - base_hp)),
			int(roundf(eff_spd_kmh - base_spd_kmh)),
			int(roundf(eff_vis - base_vis)),
		]

	if _deploy_button != null:
		_deploy_button.disabled = (forbidden_vehicle_id != &"" and selected_id == forbidden_vehicle_id)

	_set_stat_bar("hp", eff_hp, "%d HP" % int(roundf(eff_hp)), eff_hp - base_hp)
	_set_stat_bar("armor", eff_armor, "%d%%" % int(roundf(eff_armor)), eff_armor - base_armor)
	_set_stat_bar("speed", eff_spd_kmh, "%d km/h" % int(roundf(eff_spd_kmh)), eff_spd_kmh - base_spd_kmh)
	_set_stat_bar("vision", eff_vis, "%dm" % int(roundf(eff_vis)), eff_vis - base_vis)
	_set_stat_bar("fuel", eff_fuel_s, "%ds" % int(roundf(eff_fuel_s)), eff_fuel_s - base_fuel_s)


func _populate_loadout_dropdowns(pm: Node, vid_str: String) -> void:
	if _camo_opt != null:
		_camo_opt.clear()
		var camos: Array = pm.get("progression_config").get("camos", [])
		var eq_c: String = str(pm.call("get_equipped_camo_id", vid_str))
		var c_sel: int = 0
		for i: int in range(camos.size()):
			var cdef: Dictionary = camos[i]
			var cid: String = str(cdef.get("id", "default"))
			var ok: bool = bool(pm.call("is_camo_unlocked_for_vehicle", vid_str, cid))
			_camo_opt.add_item(str(cdef.get("name", cid)).to_upper() + ("" if ok else " [LV.%d]" % int(cdef.get("unlock_level", 1))))
			_camo_opt.set_item_metadata(i, cid)
			_camo_opt.set_item_disabled(i, not ok)
			if cid == eq_c:
				c_sel = i
		if _camo_opt.item_count > 0:
			_camo_opt.select(c_sel)
		_camo_opt.disabled = (player_id != 0)

	if _sidegrade_opt != null:
		_sidegrade_opt.clear()
		var sgs: Array = pm.call("get_sidegrades_for_vehicle", vid_str)
		var eq_sg: String = str(pm.call("get_equipped_sidegrade_id", vid_str))
		var s_sel: int = 0
		for i: int in range(sgs.size()):
			var sgdef: Dictionary = sgs[i]
			var sgid: String = str(sgdef.get("id", ""))
			var ok: bool = bool(pm.call("is_sidegrade_unlocked", vid_str, sgid))
			_sidegrade_opt.add_item(str(sgdef.get("name", sgid)).to_upper() + ("" if ok else " [LV.%d]" % int(sgdef.get("unlock_level", 1))))
			_sidegrade_opt.set_item_metadata(i, sgid)
			_sidegrade_opt.set_item_disabled(i, not ok)
			if sgid == eq_sg:
				s_sel = i
		if _sidegrade_opt.item_count > 0:
			_sidegrade_opt.select(s_sel)
		_sidegrade_opt.disabled = (player_id != 0 or not custom_loadouts_enabled)


func _set_stat_bar(key: String, value: float, text: String, delta_val: float = 0.0) -> void:
	var bar: ProgressBar = _stat_bars.get(key, null)
	if bar != null:
		bar.value = clampf(value, bar.min_value, bar.max_value)
	var lbl: Label = _stat_val_labels.get(key, null)
	if lbl != null:
		lbl.text = text
	var dlbl: Label = _stat_delta_labels.get(key, null)
	if dlbl != null:
		var rounded: int = int(roundf(delta_val))
		if rounded > 0:
			dlbl.text = "+%d" % rounded
			dlbl.add_theme_color_override("font_color", Color(0.36, 0.94, 0.54, 1.0))
		elif rounded < 0:
			dlbl.text = "%d" % rounded
			dlbl.add_theme_color_override("font_color", Color(0.96, 0.36, 0.34, 1.0))
		else:
			dlbl.text = "--"
			dlbl.add_theme_color_override("font_color", Color(0.50, 0.56, 0.64, 0.75))


func _emit_bay_request(action: StringName) -> void:
	var events := get_node_or_null("/root/GameEvents")
	if events != null and events.has_signal(&"vehicle_bay_requested"):
		events.emit_signal(&"vehicle_bay_requested", player_id, team_id, action)


func _emit_sfx(event_key: StringName) -> void:
	var events := get_node_or_null("/root/GameEvents")
	if events != null and events.has_signal(&"sfx_requested"):
		events.emit_signal(&"sfx_requested", event_key, Vector3.ZERO, false)
