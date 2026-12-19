class_name BarracksMenu
extends Control
## Barracks / Profile Menu (Milestone 4 — v0.4.0).
## 5 clean tabs: Profile & Flair, Vehicle Mastery (Camos & Sidegrades),
## Solo Challenge Trials, Achievements, and Local Map Leaderboards.

signal closed
signal trial_launch_requested(trial_id: String)

const TACTICAL_THEME_PATH: String = "res://ui/themes/master_tactical_theme.tres"

var _tabs: TabContainer = null
var _profile_summary_label: Label = null
var _profile_xp_bar: ProgressBar = null
var _flair_opt: OptionButton = null
var _emblem_opt: OptionButton = null
var _flair_preview_label: Label = null

var _mastery_container: VBoxContainer = null
var _trials_container: VBoxContainer = null
var _achievements_container: VBoxContainer = null
var _leaderboard_container: VBoxContainer = null
var _lb_map_opt: OptionButton = null
var _slide_tween: Tween = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(TACTICAL_THEME_PATH):
		theme = load(TACTICAL_THEME_PATH)
	_build_ui()
	visible = false


func open_barracks(tab_index: int = 0) -> void:
	refresh_all()
	if _tabs != null and tab_index >= 0 and tab_index < _tabs.get_tab_count():
		_tabs.current_tab = tab_index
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


func close_barracks() -> void:
	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()
	position.x = 0.0
	modulate.a = 1.0
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	closed.emit()


func refresh_all() -> void:
	_refresh_profile_tab()
	_refresh_mastery_tab()
	_refresh_trials_tab()
	_refresh_achievements_tab()
	_refresh_leaderboards_tab()


func _pm() -> Node:
	return get_node_or_null("/root/ProfileManager") if is_inside_tree() else null


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.03, 0.04, 0.07, 0.90)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(960.0, 580.0)
	center.add_child(panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	panel.add_child(root_vbox)

	var header := HBoxContainer.new()
	root_vbox.add_child(header)

	var title := Label.new()
	title.text = "BARRACKS // CAREER PROFILE, MASTERY & SOLO TRIALS"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 19)
	header.add_child(title)

	var back_btn := Button.new()
	back_btn.text = "CLOSE"
	back_btn.custom_minimum_size = Vector2(110.0, 34.0)
	back_btn.pressed.connect(close_barracks)
	header.add_child(back_btn)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(_tabs)

	# Tab 1: Profile & Flair
	var prof_tab := VBoxContainer.new()
	prof_tab.name = "PROFILE"
	prof_tab.add_theme_constant_override("separation", 10)
	_tabs.add_child(prof_tab)

	_profile_summary_label = Label.new()
	_profile_summary_label.add_theme_font_size_override("font_size", 14)
	prof_tab.add_child(_profile_summary_label)

	_profile_xp_bar = ProgressBar.new()
	_profile_xp_bar.min_value = 0.0
	_profile_xp_bar.max_value = 100.0
	_profile_xp_bar.show_percentage = false
	_profile_xp_bar.custom_minimum_size = Vector2(0.0, 14.0)
	prof_tab.add_child(_profile_xp_bar)

	prof_tab.add_child(HSeparator.new())

	var flair_row := HBoxContainer.new()
	flair_row.add_theme_constant_override("separation", 12)
	prof_tab.add_child(flair_row)
	var fl_lbl := Label.new()
	fl_lbl.text = "RADIO FLAIR PACK:"
	fl_lbl.custom_minimum_size = Vector2(190.0, 0.0)
	flair_row.add_child(fl_lbl)
	_flair_opt = OptionButton.new()
	_flair_opt.custom_minimum_size = Vector2(280.0, 32.0)
	_flair_opt.item_selected.connect(_on_flair_selected)
	flair_row.add_child(_flair_opt)

	var emb_row := HBoxContainer.new()
	emb_row.add_theme_constant_override("separation", 12)
	prof_tab.add_child(emb_row)
	var em_lbl := Label.new()
	em_lbl.text = "VEHICLE-LOSS EMBLEM:"
	em_lbl.custom_minimum_size = Vector2(190.0, 0.0)
	emb_row.add_child(em_lbl)
	_emblem_opt = OptionButton.new()
	_emblem_opt.custom_minimum_size = Vector2(280.0, 32.0)
	_emblem_opt.item_selected.connect(_on_emblem_selected)
	emb_row.add_child(_emblem_opt)

	_flair_preview_label = Label.new()
	_flair_preview_label.add_theme_color_override("font_color", Color(0.96, 0.78, 0.24, 1.0))
	prof_tab.add_child(_flair_preview_label)

	# Tab 2: Vehicle Mastery
	var mast_scroll := ScrollContainer.new()
	mast_scroll.name = "MASTERY & LOADOUTS"
	_tabs.add_child(mast_scroll)
	_mastery_container = VBoxContainer.new()
	_mastery_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mastery_container.add_theme_constant_override("separation", 10)
	mast_scroll.add_child(_mastery_container)

	# Tab 3: Solo Trials
	var trials_scroll := ScrollContainer.new()
	trials_scroll.name = "SOLO TRIALS"
	_tabs.add_child(trials_scroll)
	_trials_container = VBoxContainer.new()
	_trials_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trials_container.add_theme_constant_override("separation", 10)
	trials_scroll.add_child(_trials_container)

	# Tab 4: Achievements
	var ach_scroll := ScrollContainer.new()
	ach_scroll.name = "ACHIEVEMENTS"
	_tabs.add_child(ach_scroll)
	_achievements_container = VBoxContainer.new()
	_achievements_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_achievements_container.add_theme_constant_override("separation", 8)
	ach_scroll.add_child(_achievements_container)

	# Tab 5: Leaderboards
	var lb_tab := VBoxContainer.new()
	lb_tab.name = "LEADERBOARDS"
	lb_tab.add_theme_constant_override("separation", 10)
	_tabs.add_child(lb_tab)
	_lb_map_opt = OptionButton.new()
	_lb_map_opt.item_selected.connect(func(_idx: int) -> void: _refresh_leaderboard_rows())
	lb_tab.add_child(_lb_map_opt)
	_leaderboard_container = VBoxContainer.new()
	_leaderboard_container.add_theme_constant_override("separation", 6)
	lb_tab.add_child(_leaderboard_container)


func _refresh_profile_tab() -> void:
	var pm: Node = _pm()
	if pm == null:
		return
	var stats: Dictionary = pm.call("get_lifetime_stats")
	var ins: String = str(pm.call("get_rank_insignia"))
	var title: String = str(pm.call("get_rank_title")).to_upper()
	var xp: int = int(pm.call("get_total_xp"))
	_profile_summary_label.text = (
		"%s  %s  //  TOTAL XP: %d\n" % [ins, title, xp]
		+ "MATCHES: %d  |  WINS: %d  |  FLAG CAPTURES: %d  |  VAULT BREACHES: %d\n" % [
			int(stats.get("matches_played", 0)),
			int(stats.get("wins", 0)),
			int(stats.get("captures", 0)),
			int(stats.get("flag_building_breaches", 0)),
		]
		+ "UNITS DESTROYED: %d  |  OBJECTIVE HOLDS: %d  |  DEATHS: %d" % [
			int(stats.get("vehicles_destroyed", 0)),
			int(stats.get("objective_holds", 0)),
			int(stats.get("deaths", 0)),
		]
	)
	_profile_xp_bar.value = float(pm.call("get_rank_progress_ratio")) * 100.0

	var cfg: Dictionary = pm.get("progression_config")
	var unlocked_f: Array = pm.get("profile_data").get("unlocked_flairs", [])
	var eq_f: String = str(pm.get("profile_data").get("equipped_flair", "standard_command"))
	_flair_opt.clear()
	var f_sel: int = 0
	var f_list: Array = cfg.get("radio_flairs", [])
	for i: int in range(f_list.size()):
		var f: Dictionary = f_list[i]
		var fid: String = str(f.get("id", ""))
		var ok: bool = unlocked_f.has(fid)
		_flair_opt.add_item(str(f.get("name", fid)).to_upper() + ("" if ok else " [RANK %d]" % int(f.get("unlock_rank", 0))))
		_flair_opt.set_item_metadata(i, fid)
		_flair_opt.set_item_disabled(i, not ok)
		if fid == eq_f:
			f_sel = i
	if _flair_opt.item_count > 0:
		_flair_opt.select(f_sel)

	var unlocked_e: Array = pm.get("profile_data").get("unlocked_emblems", [])
	var eq_e: String = str(pm.get("profile_data").get("equipped_emblem", "tactical_crimson"))
	_emblem_opt.clear()
	var e_sel: int = 0
	var e_list: Array = cfg.get("skull_emblems", [])
	for i: int in range(e_list.size()):
		var e: Dictionary = e_list[i]
		var eid: String = str(e.get("id", ""))
		var ok: bool = unlocked_e.has(eid)
		_emblem_opt.add_item(str(e.get("name", eid)).to_upper() + ("" if ok else " [RANK %d]" % int(e.get("unlock_rank", 0))))
		_emblem_opt.set_item_metadata(i, eid)
		_emblem_opt.set_item_disabled(i, not ok)
		if eid == eq_e:
			e_sel = i
	if _emblem_opt.item_count > 0:
		_emblem_opt.select(e_sel)

	var cur_f: Dictionary = pm.call("get_equipped_flair_definition")
	var cur_e: Dictionary = pm.call("get_equipped_emblem_definition")
	_flair_preview_label.text = "RADIO PREVIEW: %s CENTRAL RADAR SECURED%s   |   EMBLEM: %s (%s)" % [
		str(cur_f.get("prefix", "[COMMAND]")),
		str(cur_f.get("signoff", "")),
		str(cur_e.get("name", "Crimson")).to_upper(),
		str(cur_e.get("style", "reticle")).to_upper(),
	]


func _on_flair_selected(idx: int) -> void:
	var pm: Node = _pm()
	if pm != null and idx >= 0:
		pm.call("set_equipped_flair", str(_flair_opt.get_item_metadata(idx)))
		_refresh_profile_tab()


func _on_emblem_selected(idx: int) -> void:
	var pm: Node = _pm()
	if pm != null and idx >= 0:
		pm.call("set_equipped_emblem", str(_emblem_opt.get_item_metadata(idx)))
		_refresh_profile_tab()


func _refresh_mastery_tab() -> void:
	for c: Node in _mastery_container.get_children():
		c.queue_free()
	var pm: Node = _pm()
	if pm == null:
		return
	var camos: Array = pm.get("progression_config").get("camos", [])
	for vid: String in ["jeep", "tank", "asv", "helicopter"]:
		var m: Dictionary = pm.call("get_vehicle_mastery", vid)
		var lvl: int = int(m.get("level", 1))
		var vxp: int = int(m.get("xp", 0))
		var card := PanelContainer.new()
		_mastery_container.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var lbl := Label.new()
		lbl.text = "%-11s  LV.%2d / 10  (%d XP)" % [vid.to_upper(), lvl, vxp]
		lbl.custom_minimum_size = Vector2(250.0, 0.0)
		row.add_child(lbl)

		var camo_opt := OptionButton.new()
		camo_opt.custom_minimum_size = Vector2(210.0, 30.0)
		var eq_c: String = str(pm.call("get_equipped_camo_id", vid))
		var c_sel: int = 0
		for i: int in range(camos.size()):
			var cdef: Dictionary = camos[i]
			var cid: String = str(cdef.get("id", "default"))
			var ok: bool = bool(pm.call("is_camo_unlocked_for_vehicle", vid, cid))
			camo_opt.add_item(str(cdef.get("name", cid)).to_upper() + ("" if ok else " [LV.%d]" % int(cdef.get("unlock_level", 1))))
			camo_opt.set_item_metadata(i, cid)
			camo_opt.set_item_disabled(i, not ok)
			if cid == eq_c:
				c_sel = i
		if camo_opt.item_count > 0:
			camo_opt.select(c_sel)
		camo_opt.item_selected.connect(func(idx: int) -> void:
			pm.call("set_equipped_camo", vid, str(camo_opt.get_item_metadata(idx)))
		)
		row.add_child(camo_opt)

		var sg_opt := OptionButton.new()
		sg_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sgs: Array = pm.call("get_sidegrades_for_vehicle", vid)
		var eq_sg: String = str(pm.call("get_equipped_sidegrade_id", vid))
		var sg_sel: int = 0
		for i: int in range(sgs.size()):
			var sgdef: Dictionary = sgs[i]
			var sgid: String = str(sgdef.get("id", ""))
			var ok: bool = bool(pm.call("is_sidegrade_unlocked", vid, sgid))
			sg_opt.add_item("%s — %s%s" % [
				str(sgdef.get("name", sgid)).to_upper(),
				str(sgdef.get("summary", "")),
				"" if ok else " [LV.%d]" % int(sgdef.get("unlock_level", 1)),
			])
			sg_opt.set_item_metadata(i, sgid)
			sg_opt.set_item_disabled(i, not ok)
			if sgid == eq_sg:
				sg_sel = i
		if sg_opt.item_count > 0:
			sg_opt.select(sg_sel)
		sg_opt.item_selected.connect(func(idx: int) -> void:
			pm.call("set_equipped_sidegrade", vid, str(sg_opt.get_item_metadata(idx)))
		)
		row.add_child(sg_opt)


func _refresh_trials_tab() -> void:
	for c: Node in _trials_container.get_children():
		c.queue_free()
	var pm: Node = _pm()
	if pm == null:
		return
	var saved_trials: Dictionary = pm.get("profile_data").get("trials", {})
	for t_v: Variant in pm.call("get_all_trials"):
		if not (t_v is Dictionary):
			continue
		var t: Dictionary = t_v as Dictionary
		var tid: String = str(t.get("id", ""))
		var rec: Dictionary = saved_trials.get(tid, {})
		var medal: String = str(rec.get("medal", "NONE")).to_upper()
		var best_str: String = ("%.1fs" % float(rec.get("best_time_sec", 0.0))) if rec.has("best_time_sec") else "--"

		var card := PanelContainer.new()
		_trials_container.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var info := Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.text = "%s  //  MEDAL: %s  |  BEST: %s\n%s\nTARGETS — BRONZE: <=%.0fs | SILVER: <=%.0fs | GOLD: <=%.0fs" % [
			str(t.get("name", tid)).to_upper(),
			medal,
			best_str,
			str(t.get("description", "")),
			float(t.get("bronze_sec", 180.0)),
			float(t.get("silver_sec", 135.0)),
			float(t.get("gold_sec", 95.0)),
		]
		row.add_child(info)

		var launch_btn := Button.new()
		launch_btn.text = "LAUNCH TRIAL"
		launch_btn.custom_minimum_size = Vector2(150.0, 40.0)
		launch_btn.pressed.connect(func() -> void:
			close_barracks()
			trial_launch_requested.emit(tid)
		)
		row.add_child(launch_btn)


func _refresh_achievements_tab() -> void:
	for c: Node in _achievements_container.get_children():
		c.queue_free()
	var pm: Node = _pm()
	if pm == null:
		return
	var achs: Array = pm.get("progression_config").get("achievements", [])
	for a_v: Variant in achs:
		if not (a_v is Dictionary):
			continue
		var a: Dictionary = a_v as Dictionary
		var aid: String = str(a.get("id", ""))
		var unlocked: bool = bool(pm.call("has_achievement", aid))
		var lbl := Label.new()
		lbl.text = "[%s]  %s — %s" % [
			"UNLOCKED" if unlocked else "LOCKED",
			str(a.get("name", aid)).to_upper(),
			str(a.get("description", "")),
		]
		lbl.add_theme_color_override("font_color", Color(0.42, 0.94, 0.62, 1.0) if unlocked else Color(0.62, 0.68, 0.74, 1.0))
		_achievements_container.add_child(lbl)


func _refresh_leaderboards_tab() -> void:
	_lb_map_opt.clear()
	var reg := get_node_or_null("/root/DataRegistry")
	var ids: Array = reg.call("get_all_map_ids") if (reg != null and reg.has_method("get_all_map_ids")) else ["map_01_coastal_bastion"]
	for i: int in range(ids.size()):
		var mid: String = str(ids[i])
		_lb_map_opt.add_item(mid.replace("_", " ").to_upper())
		_lb_map_opt.set_item_metadata(i, mid)
	if _lb_map_opt.item_count > 0:
		_lb_map_opt.select(0)
	_refresh_leaderboard_rows()


func _refresh_leaderboard_rows() -> void:
	for c: Node in _leaderboard_container.get_children():
		c.queue_free()
	var pm: Node = _pm()
	if pm == null or _lb_map_opt.selected < 0:
		return
	var map_id: String = str(_lb_map_opt.get_item_metadata(_lb_map_opt.selected))
	var rows: Array = pm.call("get_leaderboard_for_map", map_id)
	if rows.is_empty():
		var empty := Label.new()
		empty.text = "NO LOCAL RECORDS YET FOR THIS THEATER."
		_leaderboard_container.add_child(empty)
		return
	for i: int in range(rows.size()):
		var r: Dictionary = rows[i]
		var lbl := Label.new()
		lbl.text = "#%d  |  SCORE: %5d  |  CAP: %d  |  KILLS: %d  |  DEATHS: %d  |  TIME: %.1fs  |  %s" % [
			i + 1,
			int(r.get("score", 0)),
			int(r.get("captures", 0)),
			int(r.get("kills", 0)),
			int(r.get("deaths", 0)),
			float(r.get("elapsed_sec", 0.0)),
			"WIN" if bool(r.get("won", false)) else "LOSS",
		]
		_leaderboard_container.add_child(lbl)
