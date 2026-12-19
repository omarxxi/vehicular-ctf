class_name ScoreboardOverlay
extends Control
## In-match Tab / View-button tactical scoreboard overlay showing live Blue vs Red
## Captures, Kills, Structures Destroyed, Objective Holds, Deaths, and Score.

const TACTICAL_THEME_PATH: String = "res://ui/themes/master_tactical_theme.tres"

var _blue_row_label: Label = null
var _red_row_label: Label = null
var _meta_label: Label = null
var _is_shown: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(TACTICAL_THEME_PATH):
		theme = load(TACTICAL_THEME_PATH)
	_build_ui()
	visible = false


func set_scoreboard_visible(enabled: bool) -> void:
	_is_shown = enabled
	visible = _is_shown


func is_scoreboard_visible() -> bool:
	return _is_shown


func update_stats(map_label: String, blue_stats: Dictionary, red_stats: Dictionary) -> void:
	if _meta_label != null:
		_meta_label.text = "TACTICAL SCOREBOARD [TAB]  //  %s" % map_label.to_upper()
	if _blue_row_label != null:
		_blue_row_label.text = _format_row("BLUE TEAM (P1)", blue_stats)
	if _red_row_label != null:
		_red_row_label.text = _format_row("RED TEAM (OPFOR)", red_stats)


func _format_row(team_name: String, s: Dictionary) -> String:
	return "%-18s  |  CAP: %2d  |  KILLS: %2d  |  STRUCT: %2d  |  HOLDS: %2d  |  DEATHS: %2d  |  SCORE: %5d" % [
		team_name,
		int(s.get("captures", 0)),
		int(s.get("kills", 0)),
		int(s.get("structures", 0)),
		int(s.get("holds", 0)),
		int(s.get("deaths", 0)),
		int(s.get("score", 0)),
	]


func _build_ui() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(780.0, 175.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	_meta_label = Label.new()
	_meta_label.text = "TACTICAL SCOREBOARD [TAB]"
	_meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_meta_label.add_theme_font_size_override("font_size", 15)
	_meta_label.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 1.0))
	vbox.add_child(_meta_label)

	vbox.add_child(HSeparator.new())

	_blue_row_label = Label.new()
	_blue_row_label.add_theme_font_size_override("font_size", 13)
	_blue_row_label.add_theme_color_override("font_color", Color(0.36, 0.72, 1.0, 1.0))
	vbox.add_child(_blue_row_label)

	_red_row_label = Label.new()
	_red_row_label.add_theme_font_size_override("font_size", 13)
	_red_row_label.add_theme_color_override("font_color", Color(0.96, 0.42, 0.38, 1.0))
	vbox.add_child(_red_row_label)
