class_name MainMenuUI
extends Control
## MGS1-Inspired Clean-Room Left-Vertical Tactical Main Menu (v0.4.2).
## Features procedural obsidian/amber/crimson radar + CRT scanline + telemetry backdrop,
## crisp left vertical accent bar, 8 stacked uppercase menu entries, smooth Tween-gliding
## horizontal highlight strip, contextual bottom-right description, and Profile Rank badge.

signal action_requested(action_id: StringName)

const TACTICAL_THEME_PATH: String = "res://ui/themes/master_tactical_theme.tres"

const MENU_ITEMS: Array[Dictionary] = [
	{"id": &"play_1p", "label": "1P VS CPU", "desc": "DEPLOY SOLO AGAINST TACTICAL CPU COMMANDER — EARN XP, RANKS & MASTERY."},
	{"id": &"play_2p", "label": "2P SPLIT-SCREEN", "desc": "LOCAL 2-PLAYER HEAD-TO-HEAD CTF — SYMMETRIC LOADOUTS BY DEFAULT."},
	{"id": &"match_setup", "label": "MAPS / MATCH SETUP", "desc": "SELECT THEATER, CAPTURE LIMIT, MATCH TIMER (UP TO UNLIMITED), WEATHER & LOADOUTS."},
	{"id": &"barracks", "label": "BARRACKS / PROFILE", "desc": "INSPECT MILITARY RANK, VEHICLE MASTERY CAMOS, SIDEGRADES, ACHIEVEMENTS & LEADERBOARDS."},
	{"id": &"solo_trials", "label": "SOLO TRIALS", "desc": "BITE-SIZED TACTICAL CHALLENGES WITH BRONZE, SILVER & GOLD MEDAL TARGETS."},
	{"id": &"settings", "label": "SETTINGS", "desc": "CONFIGURE KEYBOARD/GAMEPAD CONTROLS, VIDEO QUALITY, AUDIO BUSES & MUSIC MODE."},
	{"id": &"how_to_play", "label": "HOW TO PLAY", "desc": "REVIEW UNIT ROLES, 1200 HP FLAG BUILDING RULES, FOG OF WAR & 15S RADAR CAPTURE."},
	{"id": &"quit", "label": "QUIT", "desc": "TERMINATE TACTICAL SESSION AND EXIT TO DESKTOP."},
]

var _focused_index: int = 0
var _buttons: Array[Button] = []
var _highlight_bar: ColorRect = null
var _highlight_tween: Tween = null
var _subtitle_label: Label = null
var _profile_badge_label: Label = null
var _desc_label: Label = null
var _version_label: Label = null
var _backdrop: Control = null


class MGSBackdropCanvas extends Control:
	var _time: float = 0.0

	func _process(delta: float) -> void:
		if not visible:
			return
		_time += delta
		queue_redraw()

	func _draw() -> void:
		# Deep obsidian base
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.04, 0.055, 1.0), true)

		# Warm dark-amber / rust-crimson tactical glow accent on right-center
		var radar_c := Vector2(size.x * 0.68, size.y * 0.50)
		var max_r: float = minf(size.x, size.y) * 0.44
		for ring_i: int in range(5, 0, -1):
			var frac: float = float(ring_i) / 5.0
			var glow_col := Color(0.36, 0.14, 0.06, 0.055 * (1.2 - frac))
			draw_circle(radar_c, max_r * frac, glow_col)

		# Faint tactical grid lines
		var grid_col := Color(0.55, 0.36, 0.18, 0.06)
		var step: float = 48.0
		var gx: float = 0.0
		while gx < size.x:
			draw_line(Vector2(gx, 0.0), Vector2(gx, size.y), grid_col, 1.0)
			gx += step
		var gy: float = 0.0
		while gy < size.y:
			draw_line(Vector2(0.0, gy), Vector2(size.x, gy), grid_col, 1.0)
			gy += step

		# Concentric rotating radar rings & sweep line
		var ring_col := Color(0.88, 0.56, 0.20, 0.18)
		for rf: float in [0.35, 0.65, 0.95]:
			draw_arc(radar_c, max_r * rf, 0.0, TAU, 48, ring_col, 1.2)
		var sweep_ang: float = _time * 0.42
		var sweep_end := radar_c + Vector2(cos(sweep_ang), sin(sweep_ang)) * (max_r * 0.95)
		draw_line(radar_c, sweep_end, Color(0.96, 0.66, 0.22, 0.40), 1.8)
		draw_arc(radar_c, max_r * 0.95, sweep_ang - 0.35, sweep_ang, 14, Color(0.96, 0.66, 0.22, 0.25), 2.5)
		draw_line(radar_c - Vector2(max_r, 0.0), radar_c + Vector2(max_r, 0.0), Color(0.85, 0.45, 0.18, 0.10), 1.0)
		draw_line(radar_c - Vector2(0.0, max_r), radar_c + Vector2(0.0, max_r), Color(0.85, 0.45, 0.18, 0.10), 1.0)

		# Subtle scrolling ambient telemetry ticks along far-right margin
		var telem_x: float = size.x - 28.0
		var offset_y: float = fmod(_time * 18.0, 24.0)
		var ty: float = 70.0 + offset_y
		var tick_idx: int = 0
		while ty < size.y - 80.0:
			var w: float = 12.0 if (tick_idx % 4 == 0) else 6.0
			draw_line(Vector2(telem_x - w, ty), Vector2(telem_x, ty), Color(0.85, 0.58, 0.24, 0.22), 1.0)
			ty += 24.0
			tick_idx += 1

		# Crisp hairline framing brackets
		var brk := Color(0.88, 0.64, 0.22, 0.45)
		var m: float = 18.0
		var bl: float = 28.0
		# Top-left bracket
		draw_line(Vector2(m, m), Vector2(m + bl, m), brk, 1.5)
		draw_line(Vector2(m, m), Vector2(m, m + bl), brk, 1.5)
		# Top-right bracket
		draw_line(Vector2(size.x - m - bl, m), Vector2(size.x - m, m), brk, 1.5)
		draw_line(Vector2(size.x - m, m), Vector2(size.x - m, m + bl), brk, 1.5)
		# Bottom-left bracket
		draw_line(Vector2(m, size.y - m), Vector2(m + bl, size.y - m), brk, 1.5)
		draw_line(Vector2(m, size.y - m - bl), Vector2(m, size.y - m), brk, 1.5)
		# Bottom-right bracket
		draw_line(Vector2(size.x - m - bl, size.y - m), Vector2(size.x - m, size.y - m), brk, 1.5)
		draw_line(Vector2(size.x - m, size.y - m - bl), Vector2(size.x - m, size.y - m), brk, 1.5)

		# Subtle CRT scanlines
		var scan_col := Color(0.0, 0.0, 0.0, 0.14)
		var sy: float = 0.0
		while sy < size.y:
			draw_line(Vector2(0.0, sy), Vector2(size.x, sy), scan_col, 1.0)
			sy += 4.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if ResourceLoader.exists(TACTICAL_THEME_PATH):
		theme = load(TACTICAL_THEME_PATH)
	_build_ui()
	call_deferred("focus_item", 0, false)


func _input(event: InputEvent) -> void:
	if not visible or mouse_filter == Control.MOUSE_FILTER_IGNORE:
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		var kc: int = k.physical_keycode if k.physical_keycode != 0 else k.keycode
		if kc == KEY_DOWN or kc == KEY_S:
			focus_item(posmod(_focused_index + 1, _buttons.size()), true)
			get_viewport().set_input_as_handled()
		elif kc == KEY_UP or kc == KEY_W:
			focus_item(posmod(_focused_index - 1, _buttons.size()), true)
			get_viewport().set_input_as_handled()
		elif kc == KEY_ENTER or kc == KEY_KP_ENTER or kc == KEY_SPACE:
			activate_focused()
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		var jb := event as InputEventJoypadButton
		if jb.button_index == JOY_BUTTON_DPAD_DOWN:
			focus_item(posmod(_focused_index + 1, _buttons.size()), true)
			get_viewport().set_input_as_handled()
		elif jb.button_index == JOY_BUTTON_DPAD_UP:
			focus_item(posmod(_focused_index - 1, _buttons.size()), true)
			get_viewport().set_input_as_handled()
		elif jb.button_index == JOY_BUTTON_A:
			activate_focused()
			get_viewport().set_input_as_handled()


func set_subtitle(text: String) -> void:
	if _subtitle_label != null:
		_subtitle_label.text = text


func set_profile_badge(text: String) -> void:
	if _profile_badge_label != null:
		_profile_badge_label.text = text


func set_version_tag(tag: String) -> void:
	if _version_label != null:
		_version_label.text = tag


func get_menu_item_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for item: Dictionary in MENU_ITEMS:
		ids.append(item["id"])
	return ids


func get_focused_index() -> int:
	return _focused_index


func get_description_text() -> String:
	return _desc_label.text if _desc_label != null else ""


func focus_item(index: int, play_sfx: bool = true) -> void:
	if _buttons.is_empty():
		return
	var clamped: int = clampi(index, 0, _buttons.size() - 1)
	var changed: bool = (clamped != _focused_index)
	_focused_index = clamped

	for i: int in range(_buttons.size()):
		var btn: Button = _buttons[i]
		if i == _focused_index:
			btn.add_theme_color_override("font_color", Color(1.0, 0.96, 0.86, 1.0))
			btn.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.86, 1.0))
		else:
			btn.add_theme_color_override("font_color", Color(0.68, 0.74, 0.82, 0.90))
			btn.add_theme_color_override("font_hover_color", Color(0.96, 0.98, 1.0, 1.0))

	if _desc_label != null and _focused_index < MENU_ITEMS.size():
		_desc_label.text = "// " + str(MENU_ITEMS[_focused_index]["desc"])

	# Smoothly glide the horizontal highlight strip vertically to the focused button
	if _highlight_bar != null and _focused_index < _buttons.size():
		var target_btn: Button = _buttons[_focused_index]
		var target_y: float = target_btn.position.y
		var target_h: float = maxf(36.0, target_btn.size.y)
		_highlight_bar.size.y = target_h
		if is_inside_tree():
			if _highlight_tween != null and _highlight_tween.is_valid():
				_highlight_tween.kill()
			_highlight_tween = create_tween()
			_highlight_tween.set_trans(Tween.TRANS_CUBIC)
			_highlight_tween.set_ease(Tween.EASE_OUT)
			_highlight_tween.tween_property(_highlight_bar, "position:y", target_y, 0.16)
		else:
			_highlight_bar.position.y = target_y

	if play_sfx and changed:
		_emit_ui_sfx(&"ui_button_click")


func activate_focused() -> void:
	if _focused_index < 0 or _focused_index >= MENU_ITEMS.size():
		return
	_emit_ui_sfx(&"ui_button_click")
	action_requested.emit(MENU_ITEMS[_focused_index]["id"])


func _build_ui() -> void:
	_backdrop = MGSBackdropCanvas.new()
	_backdrop.name = &"MGSBackdropCanvas"
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)

	# Top-right Profile Rank / XP Badge
	var badge_panel := PanelContainer.new()
	badge_panel.name = &"ProfileBadgePanel"
	badge_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	badge_panel.offset_left = -380.0
	badge_panel.offset_top = 26.0
	badge_panel.offset_right = -32.0
	badge_panel.offset_bottom = 62.0
	var bp_sb := StyleBoxFlat.new()
	bp_sb.bg_color = Color(0.06, 0.08, 0.11, 0.86)
	bp_sb.border_color = Color(0.92, 0.68, 0.18, 0.65)
	bp_sb.set_border_width_all(1)
	bp_sb.set_content_margin_all(6)
	badge_panel.add_theme_stylebox_override("panel", bp_sb)
	add_child(badge_panel)

	_profile_badge_label = Label.new()
	_profile_badge_label.text = "PVT [^]  PRIVATE  |  0 XP"
	_profile_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_profile_badge_label.add_theme_font_size_override("font_size", 13)
	_profile_badge_label.add_theme_color_override("font_color", Color(0.96, 0.78, 0.24, 1.0))
	badge_panel.add_child(_profile_badge_label)

	# Left Vertical Column Container (full-height responsive)
	var left_margin := MarginContainer.new()
	left_margin.name = &"LeftMenuColumn"
	left_margin.anchor_left = 0.0
	left_margin.anchor_right = 0.44
	left_margin.anchor_top = 0.0
	left_margin.anchor_bottom = 1.0
	left_margin.offset_left = 48.0
	left_margin.offset_top = 44.0
	left_margin.offset_right = 0.0
	left_margin.offset_bottom = -44.0
	add_child(left_margin)

	var left_vbox := VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 18)
	left_margin.add_child(left_vbox)

	# Title Block
	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 4)
	left_vbox.add_child(title_box)

	var tag_lbl := Label.new()
	tag_lbl.text = "TACTICAL VEHICULAR ESPIONAGE OPERATIONS"
	tag_lbl.add_theme_font_size_override("font_size", 11)
	tag_lbl.add_theme_color_override("font_color", Color(0.90, 0.54, 0.22, 0.90))
	title_box.add_child(tag_lbl)

	var title := Label.new()
	title.name = &"MainTitleLabel"
	title.text = "VEHICULAR CTF"
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 1.0))
	title_box.add_child(title)

	_subtitle_label = Label.new()
	_subtitle_label.name = &"TheaterSubtitleLabel"
	_subtitle_label.text = "THEATER: MAP_01_COASTAL_BASTION  //  FIRST TO 3  //  10 MIN"
	_subtitle_label.add_theme_font_size_override("font_size", 12)
	_subtitle_label.add_theme_color_override("font_color", Color(0.96, 0.76, 0.24, 0.92))
	title_box.add_child(_subtitle_label)

	# Menu Stack with Vertical Accent Bar + Sliding Highlight Bar
	var stack_row := HBoxContainer.new()
	stack_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack_row.add_theme_constant_override("separation", 12)
	left_vbox.add_child(stack_row)

	var accent_bar := ColorRect.new()
	accent_bar.name = &"LeftVerticalAccentBar"
	accent_bar.custom_minimum_size = Vector2(3.0, 0.0)
	accent_bar.color = Color(0.94, 0.64, 0.18, 0.85)
	stack_row.add_child(accent_bar)

	var list_host := Control.new()
	list_host.name = &"MenuListHost"
	list_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack_row.add_child(list_host)

	_highlight_bar = ColorRect.new()
	_highlight_bar.name = &"SlidingHighlightBar"
	_highlight_bar.color = Color(0.96, 0.74, 0.28, 0.24)
	_highlight_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_highlight_bar.size = Vector2(360.0, 40.0)
	_highlight_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list_host.add_child(_highlight_bar)

	var btn_vbox := VBoxContainer.new()
	btn_vbox.name = &"MenuButtonsVBox"
	btn_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	btn_vbox.add_theme_constant_override("separation", 6)
	list_host.add_child(btn_vbox)

	var empty_sb := StyleBoxEmpty.new()
	_buttons.clear()
	for idx: int in range(MENU_ITEMS.size()):
		var item: Dictionary = MENU_ITEMS[idx]
		var btn := Button.new()
		btn.name = StringName("MenuBtn_%s" % str(item["id"]))
		btn.text = "  " + str(item["label"])
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(320.0, 40.0)
		btn.add_theme_font_size_override("font_size", 17)
		btn.add_theme_stylebox_override("normal", empty_sb)
		btn.add_theme_stylebox_override("hover", empty_sb)
		btn.add_theme_stylebox_override("pressed", empty_sb)
		btn.add_theme_stylebox_override("focus", empty_sb)
		btn.mouse_entered.connect(func() -> void: focus_item(idx, true))
		btn.focus_entered.connect(func() -> void: focus_item(idx, false))
		btn.pressed.connect(func() -> void:
			focus_item(idx, false)
			activate_focused()
		)
		btn_vbox.add_child(btn)
		_buttons.append(btn)

	# Bottom-right contextual description + version stamp
	var bottom_right := VBoxContainer.new()
	bottom_right.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	bottom_right.offset_left = -620.0
	bottom_right.offset_top = -84.0
	bottom_right.offset_right = -34.0
	bottom_right.offset_bottom = -26.0
	bottom_right.alignment = BoxContainer.ALIGNMENT_END
	bottom_right.add_theme_constant_override("separation", 4)
	add_child(bottom_right)

	_desc_label = Label.new()
	_desc_label.name = &"ContextDescriptionLabel"
	_desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.add_theme_font_size_override("font_size", 12)
	_desc_label.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94, 0.92))
	bottom_right.add_child(_desc_label)

	_version_label = Label.new()
	_version_label.name = &"VersionStampLabel"
	_version_label.text = "v0.4.2"
	_version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_version_label.add_theme_font_size_override("font_size", 11)
	_version_label.add_theme_color_override("font_color", Color(0.58, 0.64, 0.72, 0.85))
	bottom_right.add_child(_version_label)


func _emit_ui_sfx(key: StringName) -> void:
	var events: Node = get_node_or_null("/root/GameEvents") if is_inside_tree() else null
	if events != null and events.has_signal(&"sfx_requested"):
		events.emit_signal(&"sfx_requested", key, Vector3.ZERO, false)
