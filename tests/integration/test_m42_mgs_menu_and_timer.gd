extends RefCounted
## Headless Integration Test Suite for Milestone 4.2 (v0.4.2):
## 1. MainMenuUI renders all 8 left-aligned vertical menu buttons and updates highlight/description on focus change
## 2. MapSetupMenu exposes 30 MIN (1800s) and UNLIMITED (0.0) timer options
## 3. Stepping match time with UNLIMITED timer active never triggers timeout/overtime & HUD formats '∞ UNLIMITED'
## 4. Sub-menus (MapSetupMenu, BarracksMenu, SettingsMenu) open/close cleanly without leaving blocking mouse_filter states

var _passed: int = 0
var _failed: int = 0


func run() -> Dictionary:
	_passed = 0
	_failed = 0
	print("--- Suite: Milestone 4.2 MGS1 Main Menu & Extended Match Timers (v0.4.2) ---")

	_test_mgs_main_menu_layout_and_focus()
	_test_extended_match_timer_options_and_unlimited()
	_test_submenus_open_close_mouse_filter_safety()

	return {"passed": _passed, "failed": _failed, "skipped": 0}


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: %s" % msg)
	else:
		_failed += 1
		print("  FAIL: %s" % msg)


func _test_mgs_main_menu_layout_and_focus() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for MainMenuUI test")
		return

	var menu := MainMenuUI.new()
	tree.root.add_child(menu)

	var ids: Array[StringName] = menu.get_menu_item_ids()
	_assert_true(ids.size() == 8, "MainMenuUI defines all 8 left-vertical menu entries (count=%d)" % ids.size())
	_assert_true(
		ids.has(&"play_1p") and ids.has(&"play_2p") and ids.has(&"match_setup")
		and ids.has(&"barracks") and ids.has(&"solo_trials") and ids.has(&"settings")
		and ids.has(&"how_to_play") and ids.has(&"quit"),
		"MainMenuUI exposes all required menu action IDs"
	)

	var accent: Control = menu.find_child("LeftVerticalAccentBar", true, false) as Control
	var highlight: Control = menu.find_child("SlidingHighlightBar", true, false) as Control
	_assert_true(accent != null and highlight != null, "MainMenuUI creates LeftVerticalAccentBar and SlidingHighlightBar")

	menu.focus_item(0, false)
	var desc_0: String = menu.get_description_text()
	menu.focus_item(2, false)
	var desc_2: String = menu.get_description_text()
	_assert_true(menu.get_focused_index() == 2 and desc_2 != desc_0 and desc_2.contains("UNLIMITED"), "Focusing a different menu entry updates focused index and contextual description")

	tree.root.remove_child(menu)
	menu.free()


func _test_extended_match_timer_options_and_unlimited() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for timer test")
		return

	_assert_true(MapSetupMenu.MATCH_TIMERS_SEC.has(1800.0), "MapSetupMenu exposes 30 MIN (1800s) timer option")
	_assert_true(MapSetupMenu.MATCH_TIMERS_SEC.has(0.0), "MapSetupMenu exposes UNLIMITED (0.0) timer option")

	var setup := MapSetupMenu.new()
	tree.root.add_child(setup)
	var has_30_label: bool = false
	var has_unlim_label: bool = false
	if setup._timer_btn != null:
		for i: int in range(setup._timer_btn.item_count):
			var txt: String = setup._timer_btn.get_item_text(i)
			if txt == "30 MIN":
				has_30_label = true
			elif txt == "UNLIMITED":
				has_unlim_label = true
	_assert_true(has_30_label and has_unlim_label, "MapSetupMenu timer dropdown renders '30 MIN' and 'UNLIMITED' items")
	tree.root.remove_child(setup)
	setup.free()

	# Step MatchController with UNLIMITED timer for 10,000 seconds -> never times out or enters overtime
	var mc := MatchController.new()
	tree.root.add_child(mc)
	mc.start_match(3, MatchController.UNLIMITED_TIME_SENTINEL, true)
	_assert_true(mc.is_unlimited_time and mc.time_remaining_sec < 0.0, "MatchController enters UNLIMITED mode with negative display sentinel")
	for _i: int in range(100):
		mc.tick(100.0)
	_assert_true(not mc.is_match_over and not mc.is_overtime and mc.elapsed_time_sec >= 9999.0, "Stepping 10,000s in UNLIMITED mode never triggers timeout or overtime")

	var hud := MatchHUD.new()
	tree.root.add_child(hud)
	var formatted: String = hud.format_timer_text(mc.time_remaining_sec, false)
	_assert_true(formatted.contains("UNLIMITED"), "MatchHUD formats UNLIMITED timer cleanly ('%s')" % formatted)

	tree.root.remove_child(hud)
	hud.free()
	tree.root.remove_child(mc)
	mc.free()


func _test_submenus_open_close_mouse_filter_safety() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for submenu test")
		return

	var setup := MapSetupMenu.new()
	var barracks := BarracksMenu.new()
	var settings := SettingsMenu.new()
	tree.root.add_child(setup)
	tree.root.add_child(barracks)
	tree.root.add_child(settings)

	setup.open_setup()
	setup.close_setup()
	_assert_true(not setup.visible and setup.mouse_filter == Control.MOUSE_FILTER_IGNORE, "MapSetupMenu closes cleanly with visible=false and MOUSE_FILTER_IGNORE")

	barracks.open_barracks(0)
	barracks.close_barracks()
	_assert_true(not barracks.visible and barracks.mouse_filter == Control.MOUSE_FILTER_IGNORE, "BarracksMenu closes cleanly with visible=false and MOUSE_FILTER_IGNORE")

	settings.open_settings(&"HELP")
	settings.close_settings()
	_assert_true(not settings.visible and settings.mouse_filter == Control.MOUSE_FILTER_IGNORE, "SettingsMenu closes cleanly with visible=false and MOUSE_FILTER_IGNORE")

	for n: Node in [setup, barracks, settings]:
		tree.root.remove_child(n)
		n.free()
