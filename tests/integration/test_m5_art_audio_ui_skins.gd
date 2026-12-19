extends RefCounted
## Headless Integration Test Suite for Option B / Milestone 5 (v0.5.0):
## 1. Unified master_tactical_theme.tres loads cleanly across all menus & overlays
## 2. Swappable HUD Skin Architecture: data/hud_skins.json, 9-slice StyleBoxTexture generation,
##    backward-compatible ProfileManager migration, Sergeant -> olive_field unlock,
##    metadata-driven all-desert-maps -> desert_steel unlock, and dynamic MatchHUD skin swap
## 3. Dual-Mode VehiclePortraitWidget: 2D_PAPERDOLL, 3D_LIVE, and AUTO <55 FPS sustained fallback
##    (ignoring first 3.0s warmup and paused frames) with HUD notice
## 4. Audio manifest completeness (classical music .ogg, weapon fire, explosions, turret_lock,
##    node capture, driver_bailout, unit_lost_laugh .wav)

const TEST_PROFILE_PATH: String = "user://test_m5_skins_profile.json"

var _passed: int = 0
var _failed: int = 0


func run() -> Dictionary:
	_passed = 0
	_failed = 0
	print("--- Suite: Option B Art/Audio Polish & Unified UI/HUD Skins (v0.5.0) ---")

	_test_unified_master_theme()
	_test_hud_skins_manifest_9slice_and_unlocks()
	_test_dual_mode_vehicle_portrait_and_auto_fallback()
	_test_audio_manifest_completeness()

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


func _test_unified_master_theme() -> void:
	_assert_true(ResourceLoader.exists("res://ui/themes/master_tactical_theme.tres"), "Unified master_tactical_theme.tres exists")
	var th: Resource = load("res://ui/themes/master_tactical_theme.tres")
	_assert_true(th is Theme, "master_tactical_theme.tres loads cleanly as a Theme")
	_assert_true(
		MainMenuUI.TACTICAL_THEME_PATH == "res://ui/themes/master_tactical_theme.tres"
		and VehicleBayUI.TACTICAL_THEME_PATH == "res://ui/themes/master_tactical_theme.tres"
		and SettingsMenu.TACTICAL_THEME_PATH == "res://ui/themes/master_tactical_theme.tres"
		and BarracksMenu.TACTICAL_THEME_PATH == "res://ui/themes/master_tactical_theme.tres",
		"All major menus share res://ui/themes/master_tactical_theme.tres"
	)


func _test_hud_skins_manifest_9slice_and_unlocks() -> void:
	var skins: Array = HudSkinManager.get_all_skins()
	_assert_true(skins.size() >= 3, "data/hud_skins.json defines at least 3 starter free HUD skins (count=%d)" % skins.size())

	var ids: Array[String] = []
	for s_v: Variant in skins:
		if s_v is Dictionary:
			ids.append(str((s_v as Dictionary).get("id", "")))
	_assert_true(
		ids.has("tactical_mgs1") and ids.has("olive_field") and ids.has("desert_steel"),
		"Starter skins include tactical_mgs1, olive_field, and desert_steel"
	)

	# Verify crisp 9-slice StyleBoxTexture generation for all 3 skins
	for sid: String in ["tactical_mgs1", "olive_field", "desert_steel"]:
		var sb: StyleBoxTexture = HudSkinManager.build_9slice_stylebox(sid)
		_assert_true(
			sb != null and sb.texture != null and is_equal_approx(sb.texture_margin_left, 10.0) and sb.axis_stretch_horizontal == StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT,
			"Skin '%s' generates crisp 9-slice StyleBoxTexture (margin=10px, TILE_FIT)" % sid
		)

	# Verify backward-compatible migration and default lock state in ProfileManager
	var pm_script: Script = load("res://src/autoload/profile_manager.gd")
	var pm: Node = pm_script.new()
	pm.load_static_configs()
	pm.achievement_service = AchievementService.new()
	if FileAccess.file_exists(TEST_PROFILE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PROFILE_PATH))
	var fh: FileAccess = FileAccess.open(TEST_PROFILE_PATH, FileAccess.WRITE)
	fh.store_string(JSON.stringify({"schema_version": 1, "callsign": "LEGACY_V042", "total_xp": 100}))
	fh.close()
	pm.load_profile(TEST_PROFILE_PATH)

	_assert_true(str(pm.call("get_active_hud_skin_id")) == "tactical_mgs1", "Legacy profile migrates with active_hud_skin == 'tactical_mgs1'")
	_assert_true(bool(pm.call("is_hud_skin_unlocked", "tactical_mgs1")), "tactical_mgs1 is unlocked by default")
	_assert_true(not bool(pm.call("is_hud_skin_unlocked", "olive_field")), "olive_field starts locked before Sergeant rank")
	_assert_true(not bool(pm.call("is_hud_skin_unlocked", "desert_steel")), "desert_steel starts locked before winning all desert maps")
	_assert_true(not bool(pm.call("set_active_hud_skin", "olive_field")), "Equipping locked HUD skin is rejected")

	# Dev preview flag allows switching without corrupting normal lock state
	pm.dev_unlock_all_hud_skins = true
	_assert_true(bool(pm.call("is_hud_skin_unlocked", "olive_field")), "dev_unlock_all_hud_skins enables skin preview")
	pm.dev_unlock_all_hud_skins = false
	_assert_true(not bool(pm.call("is_hud_skin_unlocked", "olive_field")), "Disabling dev preview restores true lock state")

	# Reaching Sergeant (1,000 XP) unlocks olive_field
	pm.profile_data["total_xp"] = 1050
	pm.call("_sync_rank_and_unlocks")
	_assert_true(bool(pm.call("is_hud_skin_unlocked", "olive_field")), "Reaching Sergeant rank automatically unlocks 'olive_field'")
	_assert_true(bool(pm.call("set_active_hud_skin", "olive_field")), "Unlocked 'olive_field' equips cleanly")

	# Winning all desert-biome maps (discovered dynamically from map JSON metadata) unlocks desert_steel
	var desert_maps: Array[String] = pm.call("get_desert_biome_map_ids")
	_assert_true(desert_maps.size() >= 3, "Metadata scan discovers >= 3 desert-biome maps (count=%d)" % desert_maps.size())
	for mid: String in desert_maps:
		pm.call("record_map_win", mid)
	_assert_true(
		bool(pm.call("is_hud_skin_unlocked", "desert_steel")) and bool(pm.call("has_achievement", "ach_desert_veteran")),
		"Winning all desert-biome maps unlocks 'desert_steel' and grants 'ach_desert_veteran'"
	)

	# Verify dynamic HUD skin swap on single canonical MatchHUD
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var hud := MatchHUD.new()
		tree.root.add_child(hud)
		hud.apply_hud_skin("desert_steel")
		_assert_true(hud.get_active_hud_skin_id() == "desert_steel", "Canonical MatchHUD dynamically swaps to 'desert_steel' skin at runtime")
		tree.root.remove_child(hud)
		hud.free()
	pm.free()


func _test_dual_mode_vehicle_portrait_and_auto_fallback() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for VehiclePortraitWidget test")
		return

	var widget := VehiclePortraitWidget.new()
	tree.root.add_child(widget)

	widget.set_portrait_mode(VehiclePortraitWidget.MODE_2D_PAPERDOLL)
	_assert_true(widget.get_active_renderer() == VehiclePortraitWidget.MODE_2D_PAPERDOLL, "2D PAPERDOLL mode activates lightweight 2D schematic renderer")

	widget.set_portrait_mode(VehiclePortraitWidget.MODE_3D_LIVE)
	_assert_true(widget.get_active_renderer() == VehiclePortraitWidget.MODE_3D_LIVE, "3D LIVE mode activates compact SubViewport renderer")

	# Test AUTO mode: ignores first 3.0s warmup + ignores paused frames + falls back after 3.0s sustained <55 FPS
	widget.set_portrait_mode(VehiclePortraitWidget.MODE_AUTO)
	var captured_notices: Array[String] = []
	widget.auto_fallback_triggered.connect(func(msg: String) -> void: captured_notices.append(msg))

	# 2.5s of low FPS during initial 3.0s match-load warmup -> must NOT fall back yet
	for _i: int in range(5):
		widget.step_fps_monitor(0.5, 30.0, true)
	_assert_true(widget.get_active_renderer() == VehiclePortraitWidget.MODE_3D_LIVE, "AUTO mode ignores low FPS during first 3.0s match-load warmup")

	# Finish warmup (0.6s) + 4.0s of paused low FPS -> must NOT fall back while paused
	widget.step_fps_monitor(0.6, 60.0, true)
	for _i: int in range(8):
		widget.step_fps_monitor(0.5, 25.0, false)
	_assert_true(widget.get_active_renderer() == VehiclePortraitWidget.MODE_3D_LIVE, "AUTO mode ignores low FPS while paused")

	# Now 3.2s of sustained <55 FPS during active unpaused match -> must fall back to 2D_PAPERDOLL and emit notice
	for _i: int in range(7):
		widget.step_fps_monitor(0.5, 42.0, true)
	_assert_true(widget.get_active_renderer() == VehiclePortraitWidget.MODE_2D_PAPERDOLL, "AUTO mode falls back to 2D PAPERDOLL after 3.0s sustained <55 FPS")
	_assert_true(
		captured_notices.size() == 1 and captured_notices[0] == VehiclePortraitWidget.FALLBACK_NOTICE_TEXT,
		"AUTO fallback emits non-intrusive HUD notice ('%s')" % (captured_notices[0] if not captured_notices.is_empty() else "")
	)

	tree.root.remove_child(widget)
	widget.free()


func _test_audio_manifest_completeness() -> void:
	var fh: FileAccess = FileAccess.open("res://data/audio_manifest.json", FileAccess.READ)
	_assert_true(fh != null, "data/audio_manifest.json opens cleanly")
	if fh == null:
		return
	var parsed: Variant = JSON.parse_string(fh.get_as_text())
	fh.close()
	_assert_true(parsed is Dictionary, "data/audio_manifest.json parses as valid Dictionary")
	if not (parsed is Dictionary):
		return
	var entries: Dictionary = (parsed as Dictionary).get("entries", {})
	var required_cues: Array[String] = [
		"music_main_menu",
		"music_tank_march",
		"tank_cannon_fire",
		"turret_lock",
		"driver_bailout",
		"unit_lost_laugh",
		"voice_radar_captured",
	]
	var all_present: bool = true
	for k: String in required_cues:
		if not entries.has(k):
			all_present = false
	_assert_true(all_present, "audio_manifest.json contains all required music, weapon, turret_lock, bailout, capture, and unit_lost_laugh cues")
