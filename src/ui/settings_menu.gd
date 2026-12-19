class_name SettingsMenu
extends Control
## Wide Tactical Settings overlay (980x580, zero horizontal scroll, zero truncated labels)
## with 4 sub-menus (CONTROLS [Keyboard | Gamepad], VIDEO [Quality + SSR], SOUND [Music Mode], HELP).

signal closed

const TACTICAL_THEME_PATH: String = "res://ui/themes/master_tactical_theme.tres"

var _active_tab: StringName = &"CONTROLS"
var _controls_subtab: StringName = &"KEYBOARD"
var _content_container: VBoxContainer = null
var _tab_buttons: Dictionary = {}
var _listening_action: StringName = &""
var _listening_gamepad: bool = false
var _slide_tween: Tween = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(TACTICAL_THEME_PATH):
		theme = load(TACTICAL_THEME_PATH)
	_build_ui()
	_show_tab(&"CONTROLS")
	visible = false


func open_settings(initial_tab: StringName = &"CONTROLS") -> void:
	_listening_action = &""
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_show_tab(initial_tab)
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


func close_settings() -> void:
	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()
	position.x = 0.0
	modulate.a = 1.0
	_listening_action = &""
	SettingsManager.save_settings()
	VehicleInput.save_bindings()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	closed.emit()


func is_listening_for_rebind() -> bool:
	return visible and _listening_action != &""


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _listening_action != &"":
		if not _listening_gamepad and event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
			var key_ev := event as InputEventKey
			var kc: int = key_ev.physical_keycode if key_ev.physical_keycode != 0 else key_ev.keycode
			if kc != KEY_ESCAPE:
				VehicleInput.remap_action(_listening_action, key_ev, true, true)
			_listening_action = &""
			_show_tab(&"CONTROLS")
			get_viewport().set_input_as_handled()
		elif not _listening_gamepad and event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			VehicleInput.remap_action(_listening_action, event, true, true)
			_listening_action = &""
			_show_tab(&"CONTROLS")
			get_viewport().set_input_as_handled()
		elif _listening_gamepad and event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
			VehicleInput.remap_action(_listening_action, event, true, true)
			_listening_action = &""
			_show_tab(&"CONTROLS")
			get_viewport().set_input_as_handled()
		elif _listening_gamepad and event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.65:
			VehicleInput.remap_action(_listening_action, event, true, true)
			_listening_action = &""
			_show_tab(&"CONTROLS")
			get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var k := event as InputEventKey
		var kc: int = k.physical_keycode if k.physical_keycode != 0 else k.keycode
		if kc == KEY_ESCAPE:
			close_settings()
			get_viewport().set_input_as_handled()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.03, 0.04, 0.07, 0.90)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	# Widened modal (980x580) so side-by-side P1/P2 bindings never truncate or scroll horizontally
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(980.0, 580.0)
	center.add_child(panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 12)
	panel.add_child(root_vbox)

	var header := HBoxContainer.new()
	root_vbox.add_child(header)

	var title := Label.new()
	title.text = "SYSTEM CONFIGURATION // SETTINGS"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 1.0))
	header.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "BACK [ESC]"
	close_btn.custom_minimum_size = Vector2(128.0, 34.0)
	close_btn.pressed.connect(close_settings)
	header.add_child(close_btn)

	var body_hbox := HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_theme_constant_override("separation", 16)
	root_vbox.add_child(body_hbox)

	# Left vertical stack of 4 sub-menus
	var nav_vbox := VBoxContainer.new()
	nav_vbox.custom_minimum_size = Vector2(170.0, 0.0)
	nav_vbox.add_theme_constant_override("separation", 8)
	body_hbox.add_child(nav_vbox)

	for tab_id: StringName in [&"CONTROLS", &"VIDEO", &"SOUND", &"HELP"]:
		var btn := Button.new()
		btn.text = str(tab_id)
		btn.custom_minimum_size = Vector2(166.0, 42.0)
		btn.pressed.connect(func() -> void: _show_tab(tab_id))
		nav_vbox.add_child(btn)
		_tab_buttons[tab_id] = btn

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_child(scroll)

	_content_container = VBoxContainer.new()
	_content_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_container.add_theme_constant_override("separation", 10)
	scroll.add_child(_content_container)


func _show_tab(tab_id: StringName) -> void:
	_active_tab = tab_id
	for child: Node in _content_container.get_children():
		child.queue_free()

	for k: Variant in _tab_buttons.keys():
		var btn: Button = _tab_buttons[k]
		if btn != null:
			btn.modulate = Color(1.0, 0.85, 0.40, 1.0) if k == tab_id else Color(0.75, 0.82, 0.90, 1.0)

	match tab_id:
		&"CONTROLS":
			_build_controls_tab()
		&"VIDEO":
			_build_video_tab()
		&"SOUND":
			_build_sound_tab()
		&"HELP":
			_build_help_tab()


func _build_controls_tab() -> void:
	VehicleInput.ensure_actions_registered()

	# Clean KEYBOARD | GAMEPAD sub-tab toggle bar + Reset button
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	_content_container.add_child(top_bar)

	var kb_btn := Button.new()
	kb_btn.text = "KEYBOARD / MOUSE"
	kb_btn.custom_minimum_size = Vector2(180.0, 34.0)
	kb_btn.modulate = Color(1.0, 0.85, 0.40, 1.0) if _controls_subtab == &"KEYBOARD" else Color(0.75, 0.82, 0.90, 1.0)
	kb_btn.pressed.connect(func() -> void:
		_controls_subtab = &"KEYBOARD"
		_show_tab(&"CONTROLS")
	)
	top_bar.add_child(kb_btn)

	var pad_btn := Button.new()
	pad_btn.text = "GAMEPAD (P1: DEV 0 / P2: DEV 1)"
	pad_btn.custom_minimum_size = Vector2(260.0, 34.0)
	pad_btn.modulate = Color(1.0, 0.85, 0.40, 1.0) if _controls_subtab == &"GAMEPAD" else Color(0.75, 0.82, 0.90, 1.0)
	pad_btn.pressed.connect(func() -> void:
		_controls_subtab = &"GAMEPAD"
		_show_tab(&"CONTROLS")
	)
	top_bar.add_child(pad_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)

	var reset_btn := Button.new()
	reset_btn.text = "RESET DEFAULTS"
	reset_btn.custom_minimum_size = Vector2(150.0, 34.0)
	reset_btn.pressed.connect(func() -> void:
		VehicleInput.reset_to_defaults(true)
		_show_tab(&"CONTROLS")
	)
	top_bar.add_child(reset_btn)

	var is_pad_tab: bool = (_controls_subtab == &"GAMEPAD")
	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.66, 0.75, 0.84, 1.0))
	if is_pad_tab:
		hint.text = "PLAYER 1 LOCKED TO GAMEPAD DEVICE 0  |  PLAYER 2 LOCKED TO GAMEPAD DEVICE 1  |  CLICK ANY SLOT TO REBIND"
	else:
		hint.text = "1P KB/M: MOUSE CURSOR AIMS TANK TURRET & HELICOPTER  |  2P SHARED KB: P1 (WASD+Q/E+F/G) vs P2 (ARROWS+NUM7/9+ENTER/R-SHIFT)"
	_content_container.add_child(hint)

	# Side-by-side column header: ACTION | PLAYER 1 | PLAYER 2
	var col_hdr := HBoxContainer.new()
	col_hdr.add_theme_constant_override("separation", 12)
	_content_container.add_child(col_hdr)
	for hspec: Array in [
		["ACTION", 210.0, Color(0.95, 0.72, 0.22, 1.0)],
		["PLAYER 1" + (" (DEV 0)" if is_pad_tab else " (KB/M)"), 240.0, Color(0.32, 0.66, 0.98, 1.0)],
		["PLAYER 2" + (" (DEV 1)" if is_pad_tab else " (SHARED KB)"), 240.0, Color(0.95, 0.36, 0.34, 1.0)],
	]:
		var hl := Label.new()
		hl.text = str(hspec[0])
		hl.custom_minimum_size = Vector2(float(hspec[1]), 0.0)
		hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hl.add_theme_font_size_override("font_size", 13)
		hl.add_theme_color_override("font_color", hspec[2])
		col_hdr.add_child(hl)

	var action_rows: Array = [
		[&"move_forward", "MOVE FORWARD"],
		[&"move_backward", "MOVE BACKWARD"],
		[&"move_left", "STEER / STRAFE LEFT"],
		[&"move_right", "STEER / STRAFE RIGHT"],
		[&"turret_aim_left", "AIM / ROTATE LEFT"],
		[&"turret_aim_right", "AIM / ROTATE RIGHT"],
		[&"fire_primary", "FIRE PRIMARY"],
		[&"fire_secondary", "FIRE SECONDARY"],
		[&"bay_interact", "VEHICLE BAY"],
		[&"vehicle_swap_next", "NEXT VEHICLE"],
		[&"camera_zoom_in", "CAMERA ZOOM IN"],
		[&"camera_zoom_out", "CAMERA ZOOM OUT"],
	]
	for spec_v: Variant in action_rows:
		var spec: Array = spec_v as Array
		var base_action: StringName = spec[0]
		var label_text: String = str(spec[1])

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_content_container.add_child(row)

		var lbl := Label.new()
		lbl.text = label_text
		lbl.custom_minimum_size = Vector2(210.0, 0.0)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		for pid: int in [0, 1]:
			var full_action: StringName = VehicleInput.get_player_action_name(pid, base_action)
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(240.0, 32.0)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if _listening_action == full_action and _listening_gamepad == is_pad_tab:
				btn.text = "[ PRESS INPUT... ]"
			else:
				btn.text = VehicleInput.format_action_category(full_action, is_pad_tab)
			btn.pressed.connect(func() -> void:
				_listening_action = full_action
				_listening_gamepad = is_pad_tab
				_show_tab(&"CONTROLS")
			)
			row.add_child(btn)


func _build_video_tab() -> void:
	var res_row := HBoxContainer.new()
	_content_container.add_child(res_row)
	var res_lbl := Label.new()
	res_lbl.text = "RESOLUTION"
	res_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	res_row.add_child(res_lbl)
	var res_opt := OptionButton.new()
	res_opt.custom_minimum_size = Vector2(240.0, 34.0)
	for r: Vector2i in SettingsManager.RESOLUTIONS:
		res_opt.add_item("%dx%d" % [r.x, r.y])
	res_opt.selected = SettingsManager.resolution_index
	res_opt.item_selected.connect(func(idx: int) -> void:
		SettingsManager.resolution_index = idx
		SettingsManager.apply_video()
		SettingsManager.save_settings()
	)
	res_row.add_child(res_opt)

	var mode_row := HBoxContainer.new()
	_content_container.add_child(mode_row)
	var mode_lbl := Label.new()
	mode_lbl.text = "DISPLAY MODE"
	mode_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_row.add_child(mode_lbl)
	var mode_opt := OptionButton.new()
	mode_opt.custom_minimum_size = Vector2(240.0, 34.0)
	for m: String in SettingsManager.DISPLAY_MODES:
		mode_opt.add_item(m.to_upper())
	mode_opt.selected = SettingsManager.display_mode_index
	mode_opt.item_selected.connect(func(idx: int) -> void:
		SettingsManager.display_mode_index = idx
		SettingsManager.apply_video()
		SettingsManager.save_settings()
	)
	mode_row.add_child(mode_opt)

	var vsync_row := HBoxContainer.new()
	_content_container.add_child(vsync_row)
	var vsync_lbl := Label.new()
	vsync_lbl.text = "VSYNC"
	vsync_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vsync_row.add_child(vsync_lbl)
	var vsync_chk := CheckButton.new()
	vsync_chk.button_pressed = SettingsManager.vsync_enabled
	vsync_chk.text = "ENABLED" if SettingsManager.vsync_enabled else "DISABLED"
	vsync_chk.toggled.connect(func(on: bool) -> void:
		SettingsManager.vsync_enabled = on
		vsync_chk.text = "ENABLED" if on else "DISABLED"
		SettingsManager.apply_video()
		SettingsManager.save_settings()
	)
	vsync_row.add_child(vsync_chk)

	var qual_row := HBoxContainer.new()
	_content_container.add_child(qual_row)
	var qual_lbl := Label.new()
	qual_lbl.text = "GRAPHICS QUALITY (SHADOWS / SSAO / BEACONS / WATER)"
	qual_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qual_row.add_child(qual_lbl)
	var qual_opt := OptionButton.new()
	qual_opt.custom_minimum_size = Vector2(240.0, 34.0)
	for q: String in SettingsManager.QUALITY_PRESETS:
		qual_opt.add_item(q.to_upper())
	qual_opt.selected = SettingsManager.quality_index
	qual_opt.item_selected.connect(func(idx: int) -> void:
		SettingsManager.quality_index = idx
		SettingsManager.notify_quality_changed()
		SettingsManager.save_settings()
	)
	qual_row.add_child(qual_opt)

	var ssr_row := HBoxContainer.new()
	_content_container.add_child(ssr_row)
	var ssr_lbl := Label.new()
	ssr_lbl.text = "SCREEN-SPACE REFLECTIONS (SSR — HIGH TIER OPTIONAL)"
	ssr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ssr_row.add_child(ssr_lbl)
	var ssr_chk := CheckButton.new()
	ssr_chk.button_pressed = SettingsManager.ssr_enabled
	ssr_chk.text = "ENABLED" if SettingsManager.ssr_enabled else "DISABLED"
	ssr_chk.toggled.connect(func(on: bool) -> void:
		SettingsManager.ssr_enabled = on
		ssr_chk.text = "ENABLED" if on else "DISABLED"
		SettingsManager.notify_quality_changed()
		SettingsManager.save_settings()
	)
	ssr_row.add_child(ssr_chk)

	# HUD Portrait Mode selector (AUTO / 3D LIVE / 2D PAPERDOLL)
	var port_row := HBoxContainer.new()
	_content_container.add_child(port_row)
	var port_lbl := Label.new()
	port_lbl.text = "HUD VEHICLE PORTRAIT MODE (AUTO FALLBACK <55 FPS)"
	port_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	port_row.add_child(port_lbl)
	var port_opt := OptionButton.new()
	port_opt.name = &"PortraitModeOption"
	port_opt.custom_minimum_size = Vector2(240.0, 34.0)
	for pm_str: String in SettingsManager.PORTRAIT_MODES:
		port_opt.add_item(pm_str)
	port_opt.selected = SettingsManager.portrait_mode_index
	port_opt.item_selected.connect(func(idx: int) -> void:
		SettingsManager.portrait_mode_index = idx
		SettingsManager.notify_portrait_mode_changed()
		SettingsManager.save_settings()
	)
	port_row.add_child(port_opt)

	# Swappable HUD Skin selector with live preview swatch & unlock badges
	var skin_row := HBoxContainer.new()
	_content_container.add_child(skin_row)
	var skin_lbl := Label.new()
	skin_lbl.text = "HUD SKIN (SWAPPABLE 9-SLICE THEME)"
	skin_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skin_row.add_child(skin_lbl)

	var preview_swatch := ColorRect.new()
	preview_swatch.name = &"HudSkinPreviewSwatch"
	preview_swatch.custom_minimum_size = Vector2(32.0, 32.0)
	skin_row.add_child(preview_swatch)

	var skin_opt := OptionButton.new()
	skin_opt.name = &"HudSkinOption"
	skin_opt.custom_minimum_size = Vector2(280.0, 34.0)
	var pm: Node = get_node_or_null("/root/ProfileManager") if is_inside_tree() else null
	var all_skins: Array = HudSkinManager.get_all_skins()
	var active_skin: String = str(pm.call("get_active_hud_skin_id")) if (pm != null and pm.has_method("get_active_hud_skin_id")) else "tactical_mgs1"
	var sel_idx: int = 0
	for i: int in range(all_skins.size()):
		var sk: Dictionary = all_skins[i]
		var sid: String = str(sk.get("id", "tactical_mgs1"))
		var unlocked: bool = bool(pm.call("is_hud_skin_unlocked", sid)) if (pm != null and pm.has_method("is_hud_skin_unlocked")) else (sid == "tactical_mgs1")
		var lock_txt: String = "" if unlocked else (" [LOCKED: %s]" % str(sk.get("unlock_label", "LOCKED")))
		skin_opt.add_item(str(sk.get("display_name", sid)).to_upper() + lock_txt)
		skin_opt.set_item_metadata(i, sid)
		skin_opt.set_item_disabled(i, not unlocked)
		if sid == active_skin:
			sel_idx = i
	if skin_opt.item_count > 0:
		skin_opt.select(sel_idx)
	preview_swatch.color = HudSkinManager.get_accent_color(active_skin)
	skin_opt.item_selected.connect(func(idx: int) -> void:
		var chosen_id: String = str(skin_opt.get_item_metadata(idx))
		preview_swatch.color = HudSkinManager.get_accent_color(chosen_id)
		if pm != null and pm.has_method("set_active_hud_skin"):
			pm.call("set_active_hud_skin", chosen_id)
	)
	skin_row.add_child(skin_opt)


func _build_sound_tab() -> void:
	var mode_row := HBoxContainer.new()
	_content_container.add_child(mode_row)
	var mode_lbl := Label.new()
	mode_lbl.text = "MUSIC MODE"
	mode_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_row.add_child(mode_lbl)
	var mode_opt := OptionButton.new()
	mode_opt.custom_minimum_size = Vector2(240.0, 34.0)
	for m: String in SettingsManager.MUSIC_MODES:
		mode_opt.add_item(m)
	mode_opt.selected = SettingsManager.music_mode_index
	mode_opt.item_selected.connect(func(idx: int) -> void:
		SettingsManager.music_mode_index = idx
		SettingsManager.apply_audio()
		SettingsManager.save_settings()
	)
	mode_row.add_child(mode_opt)

	for bus_name: String in SettingsManager.AUDIO_BUSES:
		var row := HBoxContainer.new()
		_content_container.add_child(row)

		var lbl := Label.new()
		lbl.text = "%s VOLUME" % bus_name.to_upper()
		lbl.custom_minimum_size = Vector2(180.0, 0.0)
		row.add_child(lbl)

		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 100.0
		slider.step = 1.0
		slider.value = roundf(float(SettingsManager.bus_volumes_linear.get(bus_name, 1.0)) * 100.0)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(slider)

		var val_lbl := Label.new()
		val_lbl.custom_minimum_size = Vector2(56.0, 0.0)
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_lbl.text = "%d%%" % int(slider.value)
		row.add_child(val_lbl)

		slider.value_changed.connect(func(val: float) -> void:
			val_lbl.text = "%d%%" % int(val)
			SettingsManager.set_bus_volume_linear(bus_name, val / 100.0)
			SettingsManager.save_settings()
		)


func _build_help_tab() -> void:
	var guide := Label.new()
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide.text = (
		"TACTICAL FIELD MANUAL // VEHICULAR CTF (1000 HP SCALE)\n\n"
		+ "1. UNIT ROLES (STRICT ASYMMETRY)\n"
		+ "  • [1] RECON JEEP (FLAG CARRIER): 180 HP / 5% armor, 34m vision, fastest scout. ONLY unit that can carry the flag. Floats across deep water at 30% speed.\n"
		+ "  • [2] MAIN BATTLE TANK (ALL-ROUNDER): 750 HP / 35% armor, 24m vision. Independent 360° turret cannon hitting ground & air.\n"
		+ "  • [3] HEAVY BREACHER ASV (BREACHER): 1000 HP / 50% armor, 18m vision. 2.5x structural mortar vs Flag Buildings/walls/bridges + deploys landmines.\n"
		+ "  • [4] ATTACK HELICOPTER (MINE CLEARER): 220 HP / 10% armor, 30m vision. ONLY unit that detects and clears landmines.\n\n"
		+ "2. CONTROLS\n"
		+ "  • 1P KB/M: WASD move, Mouse cursor aims Tank turret & Helicopter, LMB/RMB fire.\n"
		+ "  • 2P Shared KB: P1 (WASD + Q/E + F/G) vs P2 (Arrows + Num7/Num9 or [/] + Enter/R-Shift).\n"
		+ "  • Gamepads: P1 locked to Device 0, P2 locked to Device 1 (Right Stick aims, RB/LB or RT/LT fire).\n\n"
		+ "3. FLAG BUILDING, FOG OF WAR & 15s NEUTRAL NODES\n"
		+ "  • Destroy the enemy 1200 HP Flag Building first to expose their flag for your Jeep.\n"
		+ "  • Hold CENTRAL RADAR (15s) for 48m vision; hold NORTH/SOUTH TOWERS (15s) for 30m vision + auto-fire."
	)
	_content_container.add_child(guide)
