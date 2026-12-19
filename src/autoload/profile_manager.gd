extends Node
## Non-Gacha / Non-FOMO Local Profile & Progression Autoload (Milestone 4 — v0.4.0).
## Persists to user://profile.json with schema_version == 1 and safe migration/fallbacks.

signal profile_updated
signal rank_promoted(new_rank_index: int, new_rank_title: String)
signal achievement_unlocked(achievement_id: String, definition: Dictionary)
signal hud_skin_changed(skin_id: String)

const SCHEMA_VERSION: int = 1
const DEFAULT_PROFILE_PATH: String = "user://profile.json"
const PROGRESSION_DATA_PATH: String = "res://data/progression.json"
const TRIALS_DATA_PATH: String = "res://data/trials.json"
const CORE_VEHICLES: Array[String] = ["jeep", "tank", "asv", "helicopter"]

var profile_path: String = DEFAULT_PROFILE_PATH
var progression_config: Dictionary = {}
var trials_config: Dictionary = {}
var profile_data: Dictionary = {}
var achievement_service: AchievementService = null
var dev_unlock_all_hud_skins: bool = false


func _ready() -> void:
	achievement_service = AchievementService.new()
	achievement_service.achievement_unlocked.connect(_on_service_achievement_unlocked)
	load_static_configs()
	load_profile()


func load_static_configs() -> void:
	progression_config = _read_json_dict(PROGRESSION_DATA_PATH)
	trials_config = _read_json_dict(TRIALS_DATA_PATH)


func _read_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var fh: FileAccess = FileAccess.open(path, FileAccess.READ)
	if fh == null:
		return {}
	var parsed: Variant = JSON.parse_string(fh.get_as_text())
	fh.close()
	return parsed as Dictionary if parsed is Dictionary else {}


func build_default_profile() -> Dictionary:
	var mastery: Dictionary = {}
	var equipped_camos: Dictionary = {}
	var equipped_sidegrades: Dictionary = {}
	for vid: String in CORE_VEHICLES:
		mastery[vid] = {"xp": 0, "level": 1}
		equipped_camos[vid] = "default"
		var default_sg: String = "heli_standard" if vid == "helicopter" else ("%s_standard" % vid)
		equipped_sidegrades[vid] = default_sg

	return {
		"schema_version": SCHEMA_VERSION,
		"callsign": "COMMANDER",
		"total_xp": 0,
		"rank_index": 0,
		"rank_title": "Private",
		"vehicle_mastery": mastery,
		"unlocked_camos": ["default"],
		"unlocked_flairs": ["standard_command"],
		"unlocked_emblems": ["tactical_crimson"],
		"unlocked_hud_skins": ["tactical_mgs1"],
		"active_hud_skin": "tactical_mgs1",
		"won_maps": [],
		"equipped_camos": equipped_camos,
		"equipped_sidegrades": equipped_sidegrades,
		"equipped_flair": "standard_command",
		"equipped_emblem": "tactical_crimson",
		"trials": {},
		"achievements": [],
		"leaderboards": {},
		"lifetime_stats": {
			"captures": 0,
			"flag_building_breaches": 0,
			"vehicles_destroyed": 0,
			"structures_destroyed": 0,
			"objective_holds": 0,
			"wins": 0,
			"matches_played": 0,
			"deaths": 0,
		},
	}


func load_profile(custom_path: String = "") -> bool:
	if custom_path != "":
		profile_path = custom_path
	if progression_config.is_empty():
		load_static_configs()
	if achievement_service == null:
		achievement_service = AchievementService.new()

	var loaded: Dictionary = {}
	var loaded_from_disk: bool = false
	if FileAccess.file_exists(profile_path):
		var fh: FileAccess = FileAccess.open(profile_path, FileAccess.READ)
		if fh != null:
			var parsed: Variant = JSON.parse_string(fh.get_as_text())
			fh.close()
			if parsed is Dictionary:
				loaded = parsed as Dictionary
				loaded_from_disk = true

	profile_data = migrate_profile(loaded)
	_sync_rank_and_unlocks()
	if not loaded_from_disk:
		save_profile()
	profile_updated.emit()
	return true


func migrate_profile(raw: Dictionary) -> Dictionary:
	var base: Dictionary = build_default_profile()
	if raw.is_empty():
		return base

	base["schema_version"] = SCHEMA_VERSION
	base["callsign"] = str(raw.get("callsign", base["callsign"]))
	base["total_xp"] = maxi(0, int(raw.get("total_xp", 0)))

	# Merge per-vehicle mastery safely
	var raw_mastery: Variant = raw.get("vehicle_mastery", {})
	if raw_mastery is Dictionary:
		for vid: String in CORE_VEHICLES:
			var entry: Variant = (raw_mastery as Dictionary).get(vid, null)
			if entry is Dictionary:
				var vxp: int = maxi(0, int((entry as Dictionary).get("xp", 0)))
				base["vehicle_mastery"][vid] = {
					"xp": vxp,
					"level": compute_vehicle_level_for_xp(vxp),
				}

	for arr_key: String in ["unlocked_camos", "unlocked_flairs", "unlocked_emblems", "unlocked_hud_skins", "won_maps", "achievements"]:
		var raw_arr: Variant = raw.get(arr_key, [])
		if raw_arr is Array:
			var merged: Array = base[arr_key].duplicate()
			for item: Variant in raw_arr:
				var s: String = str(item)
				if s != "" and not merged.has(s):
					merged.append(s)
			base[arr_key] = merged

	base["active_hud_skin"] = str(raw.get("active_hud_skin", "tactical_mgs1"))

	for map_key: String in ["equipped_camos", "equipped_sidegrades"]:
		var raw_map: Variant = raw.get(map_key, {})
		if raw_map is Dictionary:
			for vid: String in CORE_VEHICLES:
				if (raw_map as Dictionary).has(vid):
					base[map_key][vid] = str((raw_map as Dictionary)[vid])

	base["equipped_flair"] = str(raw.get("equipped_flair", "standard_command"))
	base["equipped_emblem"] = str(raw.get("equipped_emblem", "tactical_crimson"))

	var raw_trials: Variant = raw.get("trials", {})
	if raw_trials is Dictionary:
		base["trials"] = (raw_trials as Dictionary).duplicate(true)

	var raw_lb: Variant = raw.get("leaderboards", {})
	if raw_lb is Dictionary:
		base["leaderboards"] = (raw_lb as Dictionary).duplicate(true)

	var raw_stats: Variant = raw.get("lifetime_stats", {})
	if raw_stats is Dictionary:
		for k: String in base["lifetime_stats"].keys():
			if (raw_stats as Dictionary).has(k):
				base["lifetime_stats"][k] = maxi(0, int((raw_stats as Dictionary)[k]))

	return base


func save_profile() -> bool:
	profile_data["schema_version"] = SCHEMA_VERSION
	var fh: FileAccess = FileAccess.open(profile_path, FileAccess.WRITE)
	if fh == null:
		return false
	fh.store_string(JSON.stringify(profile_data, "  "))
	fh.close()
	return true


func reset_profile_in_memory() -> void:
	profile_data = build_default_profile()
	_sync_rank_and_unlocks()


# ------------------------------------------------------------------------------
# Military Rank Ladder & Vehicle Mastery Helpers
# ------------------------------------------------------------------------------

func get_ranks() -> Array:
	var r: Variant = progression_config.get("ranks", [])
	return r as Array if r is Array else []


func get_rank_info_for_xp(xp: int) -> Dictionary:
	var ranks: Array = get_ranks()
	var current: Dictionary = {"index": 0, "id": "private", "title": "Private", "insignia": "PVT [^]", "xp_required": 0}
	for entry_v: Variant in ranks:
		if entry_v is Dictionary:
			var entry := entry_v as Dictionary
			if xp >= int(entry.get("xp_required", 0)):
				current = entry
	return current


func get_next_rank_info(current_idx: int) -> Dictionary:
	var ranks: Array = get_ranks()
	for entry_v: Variant in ranks:
		if entry_v is Dictionary and int((entry_v as Dictionary).get("index", -1)) == current_idx + 1:
			return entry_v as Dictionary
	return {}


func get_rank_index() -> int:
	return int(profile_data.get("rank_index", 0))


func get_rank_title() -> String:
	return str(profile_data.get("rank_title", "Private"))


func get_rank_insignia() -> String:
	var info: Dictionary = get_rank_info_for_xp(int(profile_data.get("total_xp", 0)))
	return str(info.get("insignia", "PVT [^]"))


func get_total_xp() -> int:
	return int(profile_data.get("total_xp", 0))


func get_rank_progress_ratio() -> float:
	var xp: int = get_total_xp()
	var cur: Dictionary = get_rank_info_for_xp(xp)
	var nxt: Dictionary = get_next_rank_info(int(cur.get("index", 0)))
	if nxt.is_empty():
		return 1.0
	var cur_req: int = int(cur.get("xp_required", 0))
	var nxt_req: int = int(nxt.get("xp_required", cur_req + 1))
	return clampf(float(xp - cur_req) / float(maxi(1, nxt_req - cur_req)), 0.0, 1.0)


func compute_vehicle_level_for_xp(vxp: int) -> int:
	var vm: Dictionary = progression_config.get("vehicle_mastery", {})
	var thresholds: Array = vm.get("xp_thresholds", [0, 200, 450, 750, 1100, 1550, 2100, 2750, 3500, 4400])
	var max_lvl: int = int(vm.get("max_level", 10))
	var lvl: int = 1
	for i: int in range(thresholds.size()):
		if vxp >= int(thresholds[i]):
			lvl = mini(max_lvl, i + 1)
	return lvl


func get_vehicle_mastery(vehicle_id: String) -> Dictionary:
	var mastery: Dictionary = profile_data.get("vehicle_mastery", {})
	var entry: Variant = mastery.get(vehicle_id, {"xp": 0, "level": 1})
	return entry as Dictionary if entry is Dictionary else {"xp": 0, "level": 1}


func get_vehicle_level(vehicle_id: String) -> int:
	return int(get_vehicle_mastery(vehicle_id).get("level", 1))


func get_highest_vehicle_level() -> int:
	var best: int = 1
	for vid: String in CORE_VEHICLES:
		best = maxi(best, get_vehicle_level(vid))
	return best


# ------------------------------------------------------------------------------
# Post-Match XP Calculation, Promotion, Trials & Leaderboards
# ------------------------------------------------------------------------------

func calculate_xp_breakdown(match_summary: Dictionary) -> Dictionary:
	var rw: Dictionary = progression_config.get("xp_rewards", {})
	var captures: int = maxi(0, int(match_summary.get("captures", 0)))
	var breaches: int = maxi(0, int(match_summary.get("flag_building_breaches", 0)))
	var holds: int = maxi(0, int(match_summary.get("objective_holds", 0)))
	var kills: int = maxi(0, int(match_summary.get("vehicles_destroyed", 0)))
	var won: bool = bool(match_summary.get("won", false))
	var trial_medal: String = str(match_summary.get("trial_medal", ""))

	var xp_captures: int = captures * int(rw.get("flag_capture", 250))
	var xp_breaches: int = breaches * int(rw.get("flag_building_breach", 150))
	var xp_holds: int = holds * int(rw.get("objective_hold", 100))
	var xp_kills: int = kills * int(rw.get("unit_destroyed", 60))
	var xp_victory: int = int(rw.get("victory_bonus", 300)) if won else 0
	var xp_completion: int = int(rw.get("match_completion", 75))
	var xp_trial: int = 0
	match trial_medal:
		"bronze":
			xp_trial = int(rw.get("trial_bronze", 150))
		"silver":
			xp_trial = int(rw.get("trial_silver", 300))
		"gold":
			xp_trial = int(rw.get("trial_gold", 500))

	var total: int = xp_captures + xp_breaches + xp_holds + xp_kills + xp_victory + xp_completion + xp_trial
	return {
		"captures_xp": xp_captures,
		"breaches_xp": xp_breaches,
		"holds_xp": xp_holds,
		"kills_xp": xp_kills,
		"victory_xp": xp_victory,
		"completion_xp": xp_completion,
		"trial_xp": xp_trial,
		"total_xp": total,
	}


func record_match_result(match_summary: Dictionary) -> Dictionary:
	var old_rank_idx: int = get_rank_index()
	var old_camos: Array = (profile_data.get("unlocked_camos", []) as Array).duplicate()
	var old_flairs: Array = (profile_data.get("unlocked_flairs", []) as Array).duplicate()
	var old_emblems: Array = (profile_data.get("unlocked_emblems", []) as Array).duplicate()

	# Evaluate trial medal first if a trial was active
	var trial_id: String = str(match_summary.get("trial_id", ""))
	var trial_medal: String = ""
	if trial_id != "" and bool(match_summary.get("won", false)):
		trial_medal = evaluate_and_record_trial(
			trial_id,
			float(match_summary.get("elapsed_sec", 9999.0)),
			int(match_summary.get("deaths", 0)),
			match_summary.get("vehicles_used", [])
		)
	var summary_with_trial: Dictionary = match_summary.duplicate(true)
	summary_with_trial["trial_medal"] = trial_medal

	var breakdown: Dictionary = calculate_xp_breakdown(summary_with_trial)
	var gained_xp: int = int(breakdown["total_xp"])
	profile_data["total_xp"] = get_total_xp() + gained_xp

	# Distribute vehicle mastery XP across vehicles used (or primary_vehicle fallback)
	var veh_xp_map: Variant = match_summary.get("vehicle_xp", {})
	var vehicle_promotions: Array[String] = []
	if veh_xp_map is Dictionary and not (veh_xp_map as Dictionary).is_empty():
		for vid_v: Variant in (veh_xp_map as Dictionary).keys():
			var vid: String = str(vid_v)
			if not CORE_VEHICLES.has(vid):
				continue
			var add_vxp: int = maxi(0, int((veh_xp_map as Dictionary)[vid_v]))
			if _add_vehicle_xp(vid, add_vxp):
				vehicle_promotions.append("%s Lv.%d" % [vid.to_upper(), get_vehicle_level(vid)])
	else:
		var primary_vid: String = str(match_summary.get("primary_vehicle", "tank"))
		if CORE_VEHICLES.has(primary_vid):
			if _add_vehicle_xp(primary_vid, gained_xp):
				vehicle_promotions.append("%s Lv.%d" % [primary_vid.to_upper(), get_vehicle_level(primary_vid)])

	# Update aggregate lifetime stats
	var stats: Dictionary = profile_data["lifetime_stats"]
	stats["captures"] = int(stats.get("captures", 0)) + maxi(0, int(match_summary.get("captures", 0)))
	stats["flag_building_breaches"] = int(stats.get("flag_building_breaches", 0)) + maxi(0, int(match_summary.get("flag_building_breaches", 0)))
	stats["vehicles_destroyed"] = int(stats.get("vehicles_destroyed", 0)) + maxi(0, int(match_summary.get("vehicles_destroyed", 0)))
	stats["structures_destroyed"] = int(stats.get("structures_destroyed", 0)) + maxi(0, int(match_summary.get("structures_destroyed", 0)))
	stats["objective_holds"] = int(stats.get("objective_holds", 0)) + maxi(0, int(match_summary.get("objective_holds", 0)))
	stats["deaths"] = int(stats.get("deaths", 0)) + maxi(0, int(match_summary.get("deaths", 0)))
	stats["matches_played"] = int(stats.get("matches_played", 0)) + 1
	var map_id: String = str(match_summary.get("map_id", ""))
	if bool(match_summary.get("won", false)):
		stats["wins"] = int(stats.get("wins", 0)) + 1
		if map_id != "":
			var won_arr: Array = profile_data.get("won_maps", [])
			if not won_arr.has(map_id):
				won_arr.append(map_id)
				profile_data["won_maps"] = won_arr

	var old_skins: Array = (profile_data.get("unlocked_hud_skins", []) as Array).duplicate()
	_sync_rank_and_unlocks()

	# Record local leaderboard entry per map
	if map_id != "":
		record_leaderboard_entry(map_id, {
			"score": int(match_summary.get("score", gained_xp)),
			"captures": int(match_summary.get("captures", 0)),
			"kills": int(match_summary.get("vehicles_destroyed", 0)),
			"deaths": int(match_summary.get("deaths", 0)),
			"elapsed_sec": float(match_summary.get("elapsed_sec", 0.0)),
			"won": bool(match_summary.get("won", false)),
			"mode": str(match_summary.get("mode", "skirmish")),
		})

	# Evaluate platform-ready achievements
	var new_achievements: Array[String] = []
	if achievement_service != null:
		new_achievements = achievement_service.evaluate_match_achievements(self, summary_with_trial)

	var new_unlocks: Array[String] = []
	for c: Variant in profile_data.get("unlocked_camos", []):
		if not old_camos.has(c):
			new_unlocks.append("CAMO: %s" % str(c).replace("_", " ").to_upper())
	for f: Variant in profile_data.get("unlocked_flairs", []):
		if not old_flairs.has(f):
			new_unlocks.append("RADIO FLAIR: %s" % str(f).replace("_", " ").to_upper())
	for e: Variant in profile_data.get("unlocked_emblems", []):
		if not old_emblems.has(e):
			new_unlocks.append("SKULL EMBLEM: %s" % str(e).replace("_", " ").to_upper())
	for sk: Variant in profile_data.get("unlocked_hud_skins", []):
		if not old_skins.has(sk):
			new_unlocks.append("HUD SKIN: %s" % str(sk).replace("_", " ").to_upper())
	for vp: String in vehicle_promotions:
		new_unlocks.append("MASTERY: %s" % vp)
	for ach_id: String in new_achievements:
		var def: Dictionary = get_achievement_definition(ach_id)
		new_unlocks.append("ACHIEVEMENT: %s" % str(def.get("name", ach_id)).to_upper())

	var new_rank_idx: int = get_rank_index()
	if new_rank_idx > old_rank_idx:
		rank_promoted.emit(new_rank_idx, get_rank_title())

	save_profile()
	profile_updated.emit()

	return {
		"breakdown": breakdown,
		"gained_xp": gained_xp,
		"total_xp": get_total_xp(),
		"old_rank_index": old_rank_idx,
		"new_rank_index": new_rank_idx,
		"rank_title": get_rank_title(),
		"rank_insignia": get_rank_insignia(),
		"promoted": new_rank_idx > old_rank_idx,
		"trial_medal": trial_medal,
		"new_unlocks": new_unlocks,
		"new_achievements": new_achievements,
	}


func _add_vehicle_xp(vehicle_id: String, add_xp: int) -> bool:
	if add_xp <= 0 or not CORE_VEHICLES.has(vehicle_id):
		return false
	var entry: Dictionary = get_vehicle_mastery(vehicle_id)
	var old_lvl: int = int(entry.get("level", 1))
	var new_xp: int = int(entry.get("xp", 0)) + add_xp
	var new_lvl: int = compute_vehicle_level_for_xp(new_xp)
	profile_data["vehicle_mastery"][vehicle_id] = {"xp": new_xp, "level": new_lvl}
	return new_lvl > old_lvl


func _sync_rank_and_unlocks() -> void:
	var rank_info: Dictionary = get_rank_info_for_xp(get_total_xp())
	profile_data["rank_index"] = int(rank_info.get("index", 0))
	profile_data["rank_title"] = str(rank_info.get("title", "Private"))

	var max_v_lvl: int = get_highest_vehicle_level()
	for camo_v: Variant in progression_config.get("camos", []):
		if camo_v is Dictionary:
			var cid: String = str((camo_v as Dictionary).get("id", ""))
			if max_v_lvl >= int((camo_v as Dictionary).get("unlock_level", 1)) and not profile_data["unlocked_camos"].has(cid):
				profile_data["unlocked_camos"].append(cid)

	var r_idx: int = get_rank_index()
	for flair_v: Variant in progression_config.get("radio_flairs", []):
		if flair_v is Dictionary:
			var fid: String = str((flair_v as Dictionary).get("id", ""))
			if r_idx >= int((flair_v as Dictionary).get("unlock_rank", 0)) and not profile_data["unlocked_flairs"].has(fid):
				profile_data["unlocked_flairs"].append(fid)

	for emb_v: Variant in progression_config.get("skull_emblems", []):
		if emb_v is Dictionary:
			var eid: String = str((emb_v as Dictionary).get("id", ""))
			if r_idx >= int((emb_v as Dictionary).get("unlock_rank", 0)) and not profile_data["unlocked_emblems"].has(eid):
				profile_data["unlocked_emblems"].append(eid)

	# HUD Skin unlock checks (non-gacha, rank & biome-mastery driven)
	var unlocked_skins: Array = profile_data.get("unlocked_hud_skins", ["tactical_mgs1"])
	if not unlocked_skins.has("tactical_mgs1"):
		unlocked_skins.append("tactical_mgs1")
	if r_idx >= 2 and not unlocked_skins.has("olive_field"):
		unlocked_skins.append("olive_field")
	if has_won_all_desert_maps():
		if not unlocked_skins.has("desert_steel"):
			unlocked_skins.append("desert_steel")
		if achievement_service != null:
			achievement_service.unlock(self, "ach_desert_veteran")
	profile_data["unlocked_hud_skins"] = unlocked_skins


func get_desert_biome_map_ids() -> Array[String]:
	var result: Array[String] = []
	var dir: DirAccess = DirAccess.open("res://data/maps")
	if dir != null:
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while fname != "":
			if not dir.current_is_dir() and fname.ends_with(".json"):
				var d: Dictionary = _read_json_dict("res://data/maps/" + fname)
				if str(d.get("biome", "")).to_lower() == "desert":
					var mid: String = str(d.get("map_id", fname.get_basename()))
					if mid != "" and not result.has(mid):
						result.append(mid)
			fname = dir.get_next()
		dir.list_dir_end()
	result.sort()
	return result


func has_won_all_desert_maps() -> bool:
	var desert_maps: Array[String] = get_desert_biome_map_ids()
	if desert_maps.is_empty():
		return false
	var won: Array = profile_data.get("won_maps", [])
	for mid: String in desert_maps:
		if not won.has(mid):
			return false
	return true


func record_map_win(map_id: String) -> void:
	if map_id.is_empty():
		return
	var won: Array = profile_data.get("won_maps", [])
	if not won.has(map_id):
		won.append(map_id)
		profile_data["won_maps"] = won
	_sync_rank_and_unlocks()


func get_all_hud_skins() -> Array:
	return HudSkinManager.get_all_skins()


func is_hud_skin_unlocked(skin_id: String) -> bool:
	if dev_unlock_all_hud_skins:
		return true
	if skin_id == "tactical_mgs1":
		return true
	return (profile_data.get("unlocked_hud_skins", []) as Array).has(skin_id)


func get_active_hud_skin_id() -> String:
	var active_id: String = str(profile_data.get("active_hud_skin", "tactical_mgs1"))
	if not is_hud_skin_unlocked(active_id):
		return "tactical_mgs1"
	return active_id


func set_active_hud_skin(skin_id: String) -> bool:
	if not is_hud_skin_unlocked(skin_id):
		return false
	profile_data["active_hud_skin"] = skin_id
	save_profile()
	hud_skin_changed.emit(skin_id)
	profile_updated.emit()
	return true


# ------------------------------------------------------------------------------
# Camos, Sidegrades, Flair & Skull Emblem Queries / Equipment
# ------------------------------------------------------------------------------

func get_camo_definition(camo_id: String) -> Dictionary:
	for c_v: Variant in progression_config.get("camos", []):
		if c_v is Dictionary and str((c_v as Dictionary).get("id", "")) == camo_id:
			return c_v as Dictionary
	return {"id": "default", "name": "Standard Issue", "unlock_level": 1, "tint": [1.0, 1.0, 1.0], "blend": 0.0, "roughness": 0.65, "metallic": 0.15}


func get_equipped_camo_id(vehicle_id: String) -> String:
	var eq: Dictionary = profile_data.get("equipped_camos", {})
	return str(eq.get(vehicle_id, "default"))


func set_equipped_camo(vehicle_id: String, camo_id: String) -> bool:
	if not CORE_VEHICLES.has(vehicle_id):
		return false
	if not is_camo_unlocked_for_vehicle(vehicle_id, camo_id):
		return false
	profile_data["equipped_camos"][vehicle_id] = camo_id
	save_profile()
	profile_updated.emit()
	return true


func is_camo_unlocked_for_vehicle(vehicle_id: String, camo_id: String) -> bool:
	var def: Dictionary = get_camo_definition(camo_id)
	return get_vehicle_level(vehicle_id) >= int(def.get("unlock_level", 1))


func get_sidegrades_for_vehicle(vehicle_id: String) -> Array:
	var all_sg: Dictionary = progression_config.get("sidegrades", {})
	var arr: Variant = all_sg.get(vehicle_id, [])
	return arr as Array if arr is Array else []


func get_sidegrade_definition(vehicle_id: String, sidegrade_id: String) -> Dictionary:
	for sg_v: Variant in get_sidegrades_for_vehicle(vehicle_id):
		if sg_v is Dictionary and str((sg_v as Dictionary).get("id", "")) == sidegrade_id:
			return sg_v as Dictionary
	return {"id": "%s_standard" % vehicle_id, "name": "Standard Spec", "unlock_level": 1, "summary": "Balanced factory configuration.", "modifiers": {}}


func is_sidegrade_unlocked(vehicle_id: String, sidegrade_id: String) -> bool:
	var def: Dictionary = get_sidegrade_definition(vehicle_id, sidegrade_id)
	return get_vehicle_level(vehicle_id) >= int(def.get("unlock_level", 1))


func get_equipped_sidegrade_id(vehicle_id: String) -> String:
	var eq: Dictionary = profile_data.get("equipped_sidegrades", {})
	var fallback: String = "heli_standard" if vehicle_id == "helicopter" else ("%s_standard" % vehicle_id)
	return str(eq.get(vehicle_id, fallback))


func set_equipped_sidegrade(vehicle_id: String, sidegrade_id: String) -> bool:
	if not CORE_VEHICLES.has(vehicle_id):
		return false
	if not is_sidegrade_unlocked(vehicle_id, sidegrade_id):
		return false
	profile_data["equipped_sidegrades"][vehicle_id] = sidegrade_id
	save_profile()
	profile_updated.emit()
	return true


func get_active_sidegrade_modifiers(vehicle_id: String, custom_loadouts_enabled: bool) -> Dictionary:
	if not custom_loadouts_enabled:
		return {}
	var sg_id: String = get_equipped_sidegrade_id(vehicle_id)
	var def: Dictionary = get_sidegrade_definition(vehicle_id, sg_id)
	var mods: Variant = def.get("modifiers", {})
	return mods as Dictionary if mods is Dictionary else {}


func get_equipped_flair_definition() -> Dictionary:
	var fid: String = str(profile_data.get("equipped_flair", "standard_command"))
	for f_v: Variant in progression_config.get("radio_flairs", []):
		if f_v is Dictionary and str((f_v as Dictionary).get("id", "")) == fid:
			return f_v as Dictionary
	return {"id": "standard_command", "name": "Command Actual", "unlock_rank": 0, "prefix": "[COMMAND]", "signoff": ""}


func set_equipped_flair(flair_id: String) -> bool:
	if not (profile_data.get("unlocked_flairs", []) as Array).has(flair_id):
		return false
	profile_data["equipped_flair"] = flair_id
	save_profile()
	profile_updated.emit()
	return true


func get_equipped_emblem_definition() -> Dictionary:
	var eid: String = str(profile_data.get("equipped_emblem", "tactical_crimson"))
	for e_v: Variant in progression_config.get("skull_emblems", []):
		if e_v is Dictionary and str((e_v as Dictionary).get("id", "")) == eid:
			return e_v as Dictionary
	return {"id": "tactical_crimson", "name": "Crimson Reticle", "unlock_rank": 0, "primary": [0.92, 0.94, 0.96], "accent": [0.94, 0.20, 0.20], "style": "reticle"}


func set_equipped_emblem(emblem_id: String) -> bool:
	if not (profile_data.get("unlocked_emblems", []) as Array).has(emblem_id):
		return false
	profile_data["equipped_emblem"] = emblem_id
	save_profile()
	profile_updated.emit()
	return true


# ------------------------------------------------------------------------------
# Achievements, Trials & Local Leaderboards
# ------------------------------------------------------------------------------

func has_achievement(achievement_id: String) -> bool:
	return (profile_data.get("achievements", []) as Array).has(achievement_id)


func grant_achievement(achievement_id: String) -> bool:
	if achievement_id.is_empty() or has_achievement(achievement_id):
		return false
	(profile_data["achievements"] as Array).append(achievement_id)
	save_profile()
	return true


func get_achievement_definition(achievement_id: String) -> Dictionary:
	for a_v: Variant in progression_config.get("achievements", []):
		if a_v is Dictionary and str((a_v as Dictionary).get("id", "")) == achievement_id:
			return a_v as Dictionary
	return {"id": achievement_id, "name": achievement_id, "description": ""}


func get_lifetime_stats() -> Dictionary:
	return (profile_data.get("lifetime_stats", {}) as Dictionary).duplicate()


func get_all_trials() -> Array:
	var arr: Variant = trials_config.get("trials", [])
	return arr as Array if arr is Array else []


func get_trial_definition(trial_id: String) -> Dictionary:
	for t_v: Variant in get_all_trials():
		if t_v is Dictionary and str((t_v as Dictionary).get("id", "")) == trial_id:
			return t_v as Dictionary
	return {}


func evaluate_and_record_trial(trial_id: String, elapsed_sec: float, deaths: int, vehicles_used: Array) -> String:
	var def: Dictionary = get_trial_definition(trial_id)
	if def.is_empty():
		return ""
	var max_deaths: int = int(def.get("max_deaths", -1))
	if max_deaths >= 0 and deaths > max_deaths:
		return ""
	var forbid: String = str(def.get("forbid_vehicle", ""))
	if forbid != "":
		for v: Variant in vehicles_used:
			if str(v) == forbid:
				return ""

	var medal: String = ""
	if elapsed_sec <= float(def.get("gold_sec", 90.0)):
		medal = "gold"
	elif elapsed_sec <= float(def.get("silver_sec", 140.0)):
		medal = "silver"
	elif elapsed_sec <= float(def.get("bronze_sec", 200.0)):
		medal = "bronze"
	if medal == "":
		return ""

	var trials_map: Dictionary = profile_data["trials"]
	var existing: Dictionary = trials_map.get(trial_id, {})
	var best_time: float = float(existing.get("best_time_sec", 999999.0))
	var old_medal: String = str(existing.get("medal", ""))
	var medal_rank: Dictionary = {"": 0, "bronze": 1, "silver": 2, "gold": 3}
	var best_medal: String = medal if int(medal_rank.get(medal, 0)) >= int(medal_rank.get(old_medal, 0)) else old_medal
	trials_map[trial_id] = {
		"best_time_sec": minf(best_time, elapsed_sec),
		"medal": best_medal,
	}
	return medal


func record_leaderboard_entry(map_id: String, entry: Dictionary) -> void:
	var lb: Dictionary = profile_data["leaderboards"]
	var list: Array = lb.get(map_id, [])
	list.append(entry)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = int(a.get("score", 0))
		var sb: int = int(b.get("score", 0))
		if sa != sb:
			return sa > sb
		return float(a.get("elapsed_sec", 9999.0)) < float(b.get("elapsed_sec", 9999.0))
	)
	if list.size() > 5:
		list.resize(5)
	lb[map_id] = list


func get_leaderboard_for_map(map_id: String) -> Array:
	var lb: Dictionary = profile_data.get("leaderboards", {})
	var arr: Variant = lb.get(map_id, [])
	return arr as Array if arr is Array else []


func _on_service_achievement_unlocked(achievement_id: String, definition: Dictionary) -> void:
	achievement_unlocked.emit(achievement_id, definition)
