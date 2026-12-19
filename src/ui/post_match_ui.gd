class_name PostMatchUI
extends Control
## Post-Match Screen with transparent XP breakdown, Military Rank progress bar,
## newly unlocked camos/flairs/emblems/achievements, and Rematch / Main Menu actions.

signal rematch_requested
signal main_menu_requested

const TACTICAL_THEME_PATH: String = "res://ui/themes/master_tactical_theme.tres"

var _title_label: Label = null
var _score_label: Label = null
var _reason_label: Label = null
var _rank_label: Label = null
var _xp_bar: ProgressBar = null
var _breakdown_label: Label = null
var _unlocks_label: Label = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(TACTICAL_THEME_PATH):
		theme = load(TACTICAL_THEME_PATH)
	_build_ui()
	visible = false


func show_results(
	title_text: String,
	score_text: String,
	reason_text: String,
	progression_report: Dictionary = {}
) -> void:
	if _title_label != null:
		_title_label.text = title_text
	if _score_label != null:
		_score_label.text = score_text
	if _reason_label != null:
		_reason_label.text = reason_text

	if not progression_report.is_empty():
		var insignia: String = str(progression_report.get("rank_insignia", "PVT [^]"))
		var r_title: String = str(progression_report.get("rank_title", "Private")).to_upper()
		var total_xp: int = int(progression_report.get("total_xp", 0))
		var gained_xp: int = int(progression_report.get("gained_xp", 0))
		var promoted_tag: String = "  //  PROMOTED!" if bool(progression_report.get("promoted", false)) else ""
		if _rank_label != null:
			_rank_label.text = "%s %s  |  +%d XP (TOTAL: %d XP)%s" % [insignia, r_title, gained_xp, total_xp, promoted_tag]

		var pm: Node = get_node_or_null("/root/ProfileManager") if is_inside_tree() else null
		if _xp_bar != null:
			_xp_bar.value = float(pm.call("get_rank_progress_ratio")) * 100.0 if (pm != null and pm.has_method("get_rank_progress_ratio")) else 0.0

		var bd: Dictionary = progression_report.get("breakdown", {})
		var lines: Array[String] = [
			"FLAG CAPTURES: +%d XP   |   VAULT BREACHES: +%d XP" % [int(bd.get("captures_xp", 0)), int(bd.get("breaches_xp", 0))],
			"OBJECTIVE HOLDS: +%d XP   |   UNITS DESTROYED: +%d XP" % [int(bd.get("holds_xp", 0)), int(bd.get("kills_xp", 0))],
			"VICTORY BONUS: +%d XP   |   MATCH BASE: +%d XP   |   TRIAL: +%d XP" % [int(bd.get("victory_xp", 0)), int(bd.get("completion_xp", 0)), int(bd.get("trial_xp", 0))],
		]
		var medal: String = str(progression_report.get("trial_medal", ""))
		if medal != "":
			lines.append("SOLO TRIAL MEDAL EARNED: %s" % medal.to_upper())
		if _breakdown_label != null:
			_breakdown_label.text = "\n".join(lines)

		var unlocks: Array = progression_report.get("new_unlocks", [])
		if _unlocks_label != null:
			if unlocks.is_empty():
				_unlocks_label.text = "NEW UNLOCKS: NONE THIS MATCH — KEEP PROGRESSING"
			else:
				var u_strs: Array[String] = []
				for u: Variant in unlocks:
					u_strs.append(str(u))
				_unlocks_label.text = "NEW UNLOCKS: " + "  |  ".join(u_strs)
	else:
		if _rank_label != null:
			_rank_label.text = "2P LOCAL SPLIT-SCREEN MATCH COMPLETE"
		if _breakdown_label != null:
			_breakdown_label.text = ""
		if _unlocks_label != null:
			_unlocks_label.text = ""

	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP


func hide_results() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.03, 0.04, 0.06, 0.86)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(680.0, 420.0)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.text = "MATCH COMPLETE"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 28)
	vbox.add_child(_title_label)

	_score_label = Label.new()
	_score_label.text = "BLUE 0 - 0 RED"
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(_score_label)

	_reason_label = Label.new()
	_reason_label.text = ""
	_reason_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reason_label.add_theme_color_override("font_color", Color(0.68, 0.74, 0.80, 1.0))
	vbox.add_child(_reason_label)

	vbox.add_child(HSeparator.new())

	_rank_label = Label.new()
	_rank_label.text = "PVT [^] PRIVATE"
	_rank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rank_label.add_theme_color_override("font_color", Color(0.96, 0.78, 0.24, 1.0))
	_rank_label.add_theme_font_size_override("font_size", 15)
	vbox.add_child(_rank_label)

	_xp_bar = ProgressBar.new()
	_xp_bar.min_value = 0.0
	_xp_bar.max_value = 100.0
	_xp_bar.value = 0.0
	_xp_bar.show_percentage = false
	_xp_bar.custom_minimum_size = Vector2(560.0, 14.0)
	vbox.add_child(_xp_bar)

	_breakdown_label = Label.new()
	_breakdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_breakdown_label.add_theme_font_size_override("font_size", 12)
	_breakdown_label.add_theme_color_override("font_color", Color(0.84, 0.90, 0.96, 1.0))
	vbox.add_child(_breakdown_label)

	_unlocks_label = Label.new()
	_unlocks_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_unlocks_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_unlocks_label.add_theme_font_size_override("font_size", 12)
	_unlocks_label.add_theme_color_override("font_color", Color(0.42, 0.92, 0.62, 1.0))
	vbox.add_child(_unlocks_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	vbox.add_child(btn_row)

	var rematch_btn := Button.new()
	rematch_btn.text = "REMATCH"
	rematch_btn.custom_minimum_size = Vector2(180.0, 42.0)
	rematch_btn.pressed.connect(func() -> void: rematch_requested.emit())
	btn_row.add_child(rematch_btn)

	var menu_btn := Button.new()
	menu_btn.text = "MAIN MENU"
	menu_btn.custom_minimum_size = Vector2(180.0, 42.0)
	menu_btn.pressed.connect(func() -> void: main_menu_requested.emit())
	btn_row.add_child(menu_btn)
