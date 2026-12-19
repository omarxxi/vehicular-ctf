extends RefCounted
## Headless Integration Test Suite for Milestone 4 (v0.4.0 — Non-Gacha / Non-FOMO Progression Suite):
## 1. ProfileManager creates, saves, reloads, and migrates user://profile.json with schema_version == 1
## 2. Post-match XP grants promote through military ranks and per-vehicle mastery levels (1-10)
## 3. Sidegrades enforce balanced trade-offs and LOADOUTS: STANDARD disables custom modifiers
## 4. AchievementService unlocks each string ID exactly once and persists across reloads
## 5. Zero gacha / loot-box / expiring-season / FOMO-timer logic exists in data/progression.json

const TEST_PROFILE_PATH: String = "user://test_m4_profile_temp.json"

var _passed: int = 0
var _failed: int = 0


func run() -> Dictionary:
	_passed = 0
	_failed = 0
	print("--- Suite: Milestone 4 Non-Gacha Progression Suite (v0.4.0) ---")

	_test_zero_gacha_and_fomo_policy()
	_test_profile_save_reload_and_migration()
	_test_xp_rank_and_vehicle_mastery_promotions()
	_test_sidegrades_tradeoffs_and_standard_mode()
	_test_achievement_idempotency_and_persistence()

	if FileAccess.file_exists(TEST_PROFILE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PROFILE_PATH))

	return {"passed": _passed, "failed": _failed, "skipped": 0}


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: %s" % msg)
	else:
		_failed += 1
		print("  FAIL: %s" % msg)


func _make_isolated_pm() -> Node:
	var pm_script: Script = load("res://src/autoload/profile_manager.gd")
	var pm: Node = pm_script.new()
	pm.load_static_configs()
	pm.achievement_service = AchievementService.new()
	pm.profile_path = TEST_PROFILE_PATH
	if FileAccess.file_exists(TEST_PROFILE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PROFILE_PATH))
	pm.load_profile(TEST_PROFILE_PATH)
	return pm


func _test_zero_gacha_and_fomo_policy() -> void:
	var fh: FileAccess = FileAccess.open("res://data/progression.json", FileAccess.READ)
	_assert_true(fh != null, "data/progression.json opens cleanly")
	if fh == null:
		return
	var raw_text: String = fh.get_as_text()
	fh.close()
	var parsed: Variant = JSON.parse_string(raw_text)
	_assert_true(parsed is Dictionary, "data/progression.json parses as valid JSON Dictionary")
	if not (parsed is Dictionary):
		return
	var cfg := parsed as Dictionary
	var policy: Dictionary = cfg.get("policy", {})
	_assert_true(
		not bool(policy.get("gacha", true))
		and not bool(policy.get("loot_boxes", true))
		and not bool(policy.get("expiring_seasons", true))
		and not bool(policy.get("fomo_timers", true)),
		"progression.json policy explicitly enforces zero gacha, loot boxes, expiring seasons, and FOMO timers"
	)
	var lower: String = raw_text.to_lower()
	_assert_true(
		not lower.contains("drop_rate") and not lower.contains("battle_pass") and not lower.contains("expires_at") and not lower.contains("premium_currency"),
		"progression.json contains zero gacha/drop-rate/battle-pass/expiration fields"
	)
	_assert_true((cfg.get("ranks", []) as Array).size() == 10, "Military rank ladder defines all 10 permanent ranks")


func _test_profile_save_reload_and_migration() -> void:
	var pm: Node = _make_isolated_pm()
	_assert_true(
		int(pm.profile_data.get("schema_version", 0)) == 1,
		"Fresh ProfileManager initializes with schema_version == 1"
	)
	_assert_true(FileAccess.file_exists(TEST_PROFILE_PATH), "ProfileManager persists user://profile.json to disk")

	# Write a partial legacy/incomplete JSON and verify safe migration
	var fh: FileAccess = FileAccess.open(TEST_PROFILE_PATH, FileAccess.WRITE)
	fh.store_string(JSON.stringify({"callsign": "ACE_TEST", "total_xp": 1250}))
	fh.close()

	pm.load_profile(TEST_PROFILE_PATH)
	_assert_true(int(pm.profile_data.get("schema_version", 0)) == 1, "Partial profile migrates cleanly to schema_version == 1")
	_assert_true(str(pm.profile_data.get("callsign", "")) == "ACE_TEST", "Migration preserves callsign")
	_assert_true(int(pm.call("get_total_xp")) == 1250 and int(pm.call("get_rank_index")) == 2, "Migration recomputes rank index (Sergeant at 1250 XP)")
	_assert_true(pm.profile_data.has("vehicle_mastery") and pm.profile_data.has("lifetime_stats"), "Migration fills missing vehicle_mastery and lifetime_stats defaults")
	pm.free()


func _test_xp_rank_and_vehicle_mastery_promotions() -> void:
	var pm: Node = _make_isolated_pm()
	_assert_true(int(pm.call("get_rank_index")) == 0 and str(pm.call("get_rank_title")) == "Private", "New profile starts at Rank 0 (Private)")
	_assert_true(int(pm.call("get_vehicle_level", "tank")) == 1, "New Tank mastery starts at Level 1")

	var report: Dictionary = pm.call("record_match_result", {
		"map_id": "map_01_coastal_bastion",
		"mode": "skirmish",
		"won": true,
		"captures": 3,
		"flag_building_breaches": 1,
		"structures_destroyed": 3,
		"objective_holds": 2,
		"vehicles_destroyed": 5,
		"deaths": 0,
		"score": 1650,
		"elapsed_sec": 88.0,
		"primary_vehicle": "tank",
		"vehicles_used": ["tank", "jeep"],
		"trial_id": "trial_speed_extract",
	})

	_assert_true(int(report.get("gained_xp", 0)) >= 1500, "Post-match XP calculation awards captures + breach + holds + kills + victory + Gold trial bonus (%d XP)" % int(report.get("gained_xp", 0)))
	_assert_true(bool(report.get("promoted", false)) and int(pm.call("get_rank_index")) >= 2, "XP gain promotes player permanently through military ranks (now %s)" % str(pm.call("get_rank_title")))
	_assert_true(int(pm.call("get_vehicle_level", "tank")) >= 4, "Tank mastery XP promotes Tank to Level %d" % int(pm.call("get_vehicle_level", "tank")))
	_assert_true(str(report.get("trial_medal", "")) == "gold", "Speed Extract completed in 88.0s awards GOLD medal")
	_assert_true((pm.call("get_leaderboard_for_map", "map_01_coastal_bastion") as Array).size() == 1, "Local leaderboard records map entry cleanly")
	pm.free()


func _test_sidegrades_tradeoffs_and_standard_mode() -> void:
	var pm: Node = _make_isolated_pm()
	# Verify every non-standard sidegrade has at least one buff AND at least one drawback (no flat P2W buffs)
	var all_balanced: bool = true
	for vid: String in ["jeep", "tank", "asv", "helicopter"]:
		for sg_v: Variant in pm.call("get_sidegrades_for_vehicle", vid):
			var sg := sg_v as Dictionary
			var mods: Dictionary = sg.get("modifiers", {})
			if mods.is_empty():
				continue
			var has_buff: bool = false
			var has_tradeoff: bool = false
			for mk: String in mods.keys():
				var val: float = float(mods[mk])
				if mk == "primary_cooldown_mult":
					if val < 1.0:
						has_buff = true
					elif val > 1.0:
						has_tradeoff = true
				else:
					if val > 1.0:
						has_buff = true
					elif val < 1.0:
						has_tradeoff = true
			if not (has_buff and has_tradeoff):
				all_balanced = false
	_assert_true(all_balanced, "Every unlockable sidegrade pairs a tactical buff with a meaningful trade-off (zero P2W)")

	# Unlock Tank Lv 3+ and equip HE Siege Shells
	pm.call("_add_vehicle_xp", "tank", 600)
	_assert_true(bool(pm.call("set_equipped_sidegrade", "tank", "tank_he_shells")), "Unlocked Tank HE Siege Shells equips cleanly")

	var std_mods: Dictionary = pm.call("get_active_sidegrade_modifiers", "tank", false)
	var cust_mods: Dictionary = pm.call("get_active_sidegrade_modifiers", "tank", true)
	_assert_true(std_mods.is_empty(), "LOADOUTS: STANDARD disables custom sidegrade modifiers (symmetric 2P fairness)")
	_assert_true(float(cust_mods.get("structure_damage_mult", 1.0)) > 1.1 and float(cust_mods.get("primary_cooldown_mult", 1.0)) > 1.1, "LOADOUTS: CUSTOM applies equipped balanced sidegrade modifiers")

	# Apply to a real TankController and confirm stats shift only in CUSTOM mode
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var t_std := TankController.new()
		var t_cust := TankController.new()
		tree.root.add_child(t_std)
		tree.root.add_child(t_cust)
		t_std.apply_progression_loadout(pm.call("get_camo_definition", "default"), std_mods)
		t_cust.apply_progression_loadout(pm.call("get_camo_definition", "desert_recon"), cust_mods)
		_assert_true(t_cust.structure_damage_multiplier > t_std.structure_damage_multiplier and t_cust.primary_cooldown_sec > t_std.primary_cooldown_sec, "TankController applies HE Siege Shells (+structure dmg, +reload) only when CUSTOM enabled")
		tree.root.remove_child(t_std)
		tree.root.remove_child(t_cust)
		t_std.free()
		t_cust.free()
	pm.free()


func _test_achievement_idempotency_and_persistence() -> void:
	var pm: Node = _make_isolated_pm()
	var svc: AchievementService = pm.achievement_service
	var adapter_calls: Array[String] = []
	svc.platform_adapter = func(ach_id: String, _def: Dictionary) -> void:
		adapter_calls.append(ach_id)

	var first: bool = svc.unlock(pm, "ach_first_flag")
	var second: bool = svc.unlock(pm, "ach_first_flag")
	_assert_true(first and not second, "AchievementService unlocks 'ach_first_flag' exactly once (idempotent)")
	_assert_true(adapter_calls.size() == 1 and adapter_calls[0] == "ach_first_flag", "Platform adapter hook fires exactly once on unlock")

	# Reload into a fresh ProfileManager instance and verify persistence
	var pm_script: Script = load("res://src/autoload/profile_manager.gd")
	var pm2: Node = pm_script.new()
	pm2.load_static_configs()
	pm2.achievement_service = AchievementService.new()
	pm2.load_profile(TEST_PROFILE_PATH)
	_assert_true(bool(pm2.call("has_achievement", "ach_first_flag")), "Unlocked achievement persists across ProfileManager reloads")
	pm.free()
	pm2.free()
