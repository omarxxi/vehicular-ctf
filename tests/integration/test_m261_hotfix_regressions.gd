extends RefCounted
## Milestone 2.6.1 Hotfix Regression Integration Tests:
## 1. src/main.tscn loads with SettingsMenu closed (MOUSE_FILTER_IGNORE) and get_tree().paused == false.
## 2. Pressing KEY_ESCAPE toggles pause on and off cleanly (and closes SettingsMenu if open).
## 3. Tank turret rotation rate stays clamped within max deg/s per physics step and ignores <1.5m cursor jitter.
## 4. In 1P vs CPU mode, stepping physics frames causes Team 2 CPU vehicle to displace from spawn (not idle).

var _passed: int = 0
var _failed: int = 0
var _skipped: int = 0


func run() -> Dictionary:
	print("--- [Integration] M2.6.1 Input, Aim & CPU Bot Regressions ---")
	_test_main_scene_initial_state_and_esc_pause()
	_test_vehicle_bay_and_corrupt_settings_guard()
	_test_tank_turret_clamped_rate_and_cursor_deadzone()
	_test_cpu_enemy_displaces_in_1p_vs_cpu()
	return {"passed": _passed, "failed": _failed, "skipped": _skipped}


func _test_main_scene_initial_state_and_esc_pause() -> void:
	var scene_res: PackedScene = load("res://src/main.tscn")
	if scene_res == null:
		_assert_true(false, "Could not load res://src/main.tscn")
		return

	var main_node: Node = scene_res.instantiate()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(main_node)

	var settings_menu: SettingsMenu = main_node.get("_settings_menu") as SettingsMenu
	var map_setup: MapSetupMenu = main_node.get("_map_setup_menu") as MapSetupMenu
	var pause_overlay: Control = main_node.get("_pause_overlay") as Control

	_assert_true(settings_menu != null and not settings_menu.visible, "SettingsMenu starts closed on launch")
	_assert_true(settings_menu != null and settings_menu.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Closed SettingsMenu uses MOUSE_FILTER_IGNORE")
	_assert_true(map_setup != null and not map_setup.visible and map_setup.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Closed MapSetupMenu uses MOUSE_FILTER_IGNORE")
	_assert_true(pause_overlay != null and not pause_overlay.visible and pause_overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Closed PauseOverlay uses MOUSE_FILTER_IGNORE")
	_assert_true(tree == null or not tree.paused, "SceneTree starts unpaused (paused == false)")

	# Start 1P vs CPU match and send KEY_ESCAPE to pause and unpause
	var started: bool = bool(main_node.call("start_match", false))
	_assert_true(started, "1P vs CPU match starts cleanly")

	var esc_event := InputEventKey.new()
	esc_event.physical_keycode = KEY_ESCAPE
	esc_event.keycode = KEY_ESCAPE
	esc_event.pressed = true

	main_node.call("_input", esc_event)
	_assert_true(bool(main_node.get("_is_paused")), "Pressing Esc during active match toggles pause ON")
	_assert_true(tree == null or tree.paused, "SceneTree.paused becomes true when paused")
	_assert_true(pause_overlay != null and pause_overlay.visible, "PauseOverlay becomes visible on Esc")

	main_node.call("_input", esc_event)
	_assert_true(not bool(main_node.get("_is_paused")), "Pressing Esc again toggles pause OFF cleanly")
	_assert_true(tree == null or not tree.paused, "SceneTree.paused returns to false on second Esc")
	_assert_true(pause_overlay != null and not pause_overlay.visible and pause_overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE, "PauseOverlay resets to hidden + MOUSE_FILTER_IGNORE")

	main_node.call("return_to_main_menu")
	if main_node.get_parent() != null:
		main_node.get_parent().remove_child(main_node)
	main_node.free()


func _test_vehicle_bay_and_corrupt_settings_guard() -> void:
	# Verify corrupt/empty saved bindings file NEVER wipes default VehicleInput actions
	var tmp_path: String = "user://test_corrupt_input_guard.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value(VehicleInput.SECTION_BINDINGS, "p1_move_forward", [])
	cfg.set_value(VehicleInput.SECTION_BINDINGS, "pause", [{"type": "invalid_junk"}])
	cfg.save(tmp_path)

	VehicleInput.reset_to_defaults(false)
	VehicleInput.load_bindings(tmp_path)
	_assert_true(not InputMap.action_get_events(&"p1_move_forward").is_empty(), "Corrupt empty saved action does not wipe p1_move_forward defaults")
	_assert_true(not InputMap.action_get_events(&"pause").is_empty(), "Corrupt saved action does not wipe pause defaults")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))

	# Verify VehicleBayUI mounts on HUDLayer and switches vehicle on [1]-[4] + confirm_deploy
	var scene_res: PackedScene = load("res://src/main.tscn")
	var main_node: Node = scene_res.instantiate()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(main_node)

	main_node.call("start_match", false)
	var bays: Dictionary = main_node.get("_player_bays")
	var hud_layer: CanvasLayer = main_node.get("hud_layer") as CanvasLayer
	var bay_ui: VehicleBayUI = bays.get(0, null) as VehicleBayUI
	_assert_true(bay_ui != null and bay_ui.get_parent() == hud_layer, "VehicleBayUI is mounted directly on HUDLayer (not trapped inside SubViewport)")
	if bay_ui != null:
		bay_ui.select_vehicle_by_index(3) # Helicopter
		var deployed: StringName = bay_ui.confirm_deploy()
		_assert_true(deployed == &"helicopter", "VehicleBayUI confirms deploy of selected vehicle (helicopter)")
		_assert_true(not bay_ui.is_bay_open() and bay_ui.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Closed VehicleBayUI sets MOUSE_FILTER_IGNORE")
		var active_blue: VehicleBase = main_node.call("get_active_vehicle", DataTypes.TEAM_BLUE) as VehicleBase
		_assert_true(active_blue != null and active_blue.vehicle_id == &"helicopter", "Player 1 active vehicle switches to helicopter after bay deploy")

	main_node.call("return_to_main_menu")
	if main_node.get_parent() != null:
		main_node.get_parent().remove_child(main_node)
	main_node.free()


func _test_tank_turret_clamped_rate_and_cursor_deadzone() -> void:
	# 1. Verify horizontal plane aim deadzone (< 1.5m returns Vector3.ZERO)
	var near_dir: Vector3 = VehicleInput.compute_plane_aim_direction(
		Vector3(0.4, 30.0, 0.4),
		Vector3(0.0, -1.0, 0.0),
		Vector3.ZERO,
		0.0
	)
	_assert_true(near_dir == Vector3.ZERO, "Plane mouse aim ignores cursor within 1.5m deadzone around vehicle center")

	var far_dir: Vector3 = VehicleInput.compute_plane_aim_direction(
		Vector3(10.0, 30.0, 0.0),
		Vector3(0.0, -1.0, 0.0),
		Vector3.ZERO,
		0.0
	)
	_assert_true(far_dir.distance_to(Vector3(1.0, 0.0, 0.0)) < 0.001, "Plane mouse aim returns exact normalized direction outside deadzone")

	# 2. Verify Tank turret rotation rate stays clamped within MAX_TURRET_TURN_RATE_DEG per physics step
	var tank := TankController.new()
	tank.is_player_controlled = false
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(tank)

	var dt: float = 0.05
	var start_yaw: float = tank.turret_pivot.rotation.y
	# Aim 90 degrees to the right (+X)
	tank._update_turret_rotation(dt, Vector3(1.0, 0.0, 0.0))
	var delta_deg: float = rad_to_deg(absf(angle_difference(start_yaw, tank.turret_pivot.rotation.y)))
	var max_allowed_deg: float = TankController.MAX_TURRET_TURN_RATE_DEG * dt + 0.05
	_assert_true(delta_deg > 0.1 and delta_deg <= max_allowed_deg, "Tank turret rotation clamped to <= %.2f deg per step (got %.2f deg)" % [max_allowed_deg, delta_deg])

	# Verify zero aim vector (inside deadzone) causes zero turret wobble
	var hold_yaw: float = tank.turret_pivot.rotation.y
	tank._update_turret_rotation(dt, Vector3.ZERO)
	_assert_true(is_equal_approx(tank.turret_pivot.rotation.y, hold_yaw), "Tank turret holds steady with zero wobble when aim is inside deadzone")

	if tank.get_parent() != null:
		tank.get_parent().remove_child(tank)
	tank.free()


func _test_cpu_enemy_displaces_in_1p_vs_cpu() -> void:
	var scene_res: PackedScene = load("res://src/main.tscn")
	var main_node: Node = scene_res.instantiate()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(main_node)

	main_node.call("start_match", false)
	var bot_v: VehicleBase = main_node.call("get_active_vehicle", DataTypes.TEAM_RED) as VehicleBase
	_assert_true(bot_v != null and not bot_v.is_player_controlled, "Team 2 CPU vehicle spawns in 1P vs CPU mode")

	if bot_v != null:
		var start_pos: Vector3 = bot_v.global_position
		var dt: float = 1.0 / 60.0
		# Step 30 physics ticks (~0.5s); integrate velocity via move_and_collide since synchronous _process frame 0 has 0.0 engine delta for move_and_slide
		for _i: int in range(30):
			main_node.call("_physics_process", dt)
			bot_v.call("_physics_process", dt)
			bot_v.move_and_collide(Vector3(bot_v.velocity.x, 0.0, bot_v.velocity.z) * dt)
		var horiz_speed: float = Vector3(bot_v.velocity.x, 0.0, bot_v.velocity.z).length()
		var displaced_m: float = Vector3(
			bot_v.global_position.x - start_pos.x,
			0.0,
			bot_v.global_position.z - start_pos.z
		).length()
		_assert_true(bot_v.external_move_input.length() > 0.2, "BotBrain commands active throttle/steering (len=%.2f)" % bot_v.external_move_input.length())
		_assert_true(horiz_speed > 1.0, "Team 2 CPU vehicle accelerates under BotBrain control (speed=%.2f m/s)" % horiz_speed)
		_assert_true(displaced_m > 0.5, "Team 2 CPU vehicle actively displaces from spawn (moved %.2fm)" % displaced_m)

	main_node.call("return_to_main_menu")
	if main_node.get_parent() != null:
		main_node.get_parent().remove_child(main_node)
	main_node.free()


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("  PASS: %s" % label)
	else:
		_failed += 1
		print("  FAIL: %s" % label)
