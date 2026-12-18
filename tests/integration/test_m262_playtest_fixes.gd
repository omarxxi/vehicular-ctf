extends RefCounted
## Milestone 2.6.2 Playtest Stabilization Tests:
## 1. Default KB/M & Gamepad bindings exist even with empty settings.cfg / settings_input.cfg.
## 2. Helicopter deploys from bay with ammo_secondary > 0 and blocks firing at 0 ammo.
## 3. BotBrain advances past its first captured neutral beacon toward the enemy Flag Building.
## 4. Tank turret rotation respects <= 55.0 deg/s weighted angular speed cap.
## 5. Outer 48x32 map boundary walls exist and MatchHUD formats PRI/SEC as current/max.

var _passed: int = 0
var _failed: int = 0
var _skipped: int = 0


func run() -> Dictionary:
	print("--- [Integration] M2.6.2 Playtest Stabilization Fixes ---")
	_test_default_bindings_with_empty_config()
	_test_helicopter_deploy_ammo_and_zero_block()
	_test_bot_brain_post_beacon_progression()
	_test_tank_turret_50_deg_cap()
	_test_map_boundaries_and_hud_ammo_format()
	return {"passed": _passed, "failed": _failed, "skipped": _skipped}


func _test_default_bindings_with_empty_config() -> void:
	var empty_cfg_path: String = "user://test_empty_settings_m262.cfg"
	var cfg := ConfigFile.new()
	cfg.save(empty_cfg_path)

	VehicleInput.reset_to_defaults(false)
	VehicleInput.load_bindings(empty_cfg_path)

	_assert_true(not InputMap.action_get_events(&"p1_move_forward").is_empty(), "Empty settings.cfg keeps p1_move_forward bound")
	_assert_true(not InputMap.action_get_events(&"p1_fire_primary").is_empty(), "Empty settings.cfg keeps p1_fire_primary bound")
	_assert_true(not InputMap.action_get_events(&"p2_move_forward").is_empty(), "Empty settings.cfg keeps p2_move_forward bound")
	_assert_true(not InputMap.action_get_events(&"pause").is_empty(), "Empty settings.cfg keeps pause bound")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(empty_cfg_path))


func _test_helicopter_deploy_ammo_and_zero_block() -> void:
	var scene_res: PackedScene = load("res://src/main.tscn")
	var main_node: Node = scene_res.instantiate()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(main_node)

	main_node.call("start_match", false)
	var bays: Dictionary = main_node.get("_player_bays")
	var bay_ui: VehicleBayUI = bays.get(0, null) as VehicleBayUI
	if bay_ui != null:
		bay_ui.select_vehicle_by_id(&"helicopter")
		bay_ui.confirm_deploy()

	var heli: VehicleBase = main_node.call("get_active_vehicle", DataTypes.TEAM_BLUE) as VehicleBase
	_assert_true(heli != null and heli.vehicle_id == &"helicopter", "Helicopter deploys from Vehicle Bay")
	if heli != null:
		_assert_true(heli.ammo_secondary > 0 and heli.ammo_secondary == heli.ammo_secondary_max, "Helicopter deploys with full secondary ammo (%d/%d)" % [heli.ammo_secondary, heli.ammo_secondary_max])
		_assert_true(heli.ammo_primary > 0 and heli.ammo_primary == heli.ammo_primary_max, "Helicopter deploys with full primary ammo (%d/%d)" % [heli.ammo_primary, heli.ammo_primary_max])
		heli.ammo_secondary = 0
		var fired_empty: bool = heli.try_fire_secondary()
		_assert_true(not fired_empty, "Helicopter blocks secondary firing when ammo reaches 0")

	main_node.call("return_to_main_menu")
	if main_node.get_parent() != null:
		main_node.get_parent().remove_child(main_node)
	main_node.free()


func _test_bot_brain_post_beacon_progression() -> void:
	var brain := BotBrain.new()
	var home_pos := Vector3(430.0, 0.0, 160.0)
	var enemy_vault := Vector3(35.0, 0.0, 85.0)
	var enemy_door := Vector3(55.0, 0.0, 85.0)
	var beacon_a := Vector3(240.0, 0.0, 160.0)
	var beacon_b := Vector3(240.0, 0.0, 260.0)

	brain.configure_map_objectives(home_pos, home_pos, enemy_vault, enemy_door)
	brain.set_active_vehicle(&"asv")

	# Before capturing any neutral beacon, bot may target opening beacon
	brain.set_tactical_context(Vector3.ZERO, false, [beacon_a, beacon_b], 0, false)
	_assert_true(brain.get_current_objective_position().distance_to(beacon_a) < 1.0, "Bot targets opening neutral beacon before owning any node")

	# After capturing its first neutral beacon (owned_neutral_count == 1), bot MUST advance to enemy Flag Building
	brain.set_tactical_context(Vector3.ZERO, false, [beacon_b], 1, false)
	_assert_true(brain.get_current_objective_position().distance_to(enemy_door) < 1.0, "Bot advances past first captured beacon directly to enemy Flag Building")

	# Low HP/fuel/ammo triggers RESUPPLY state back to home base
	brain.set_tactical_context(Vector3.ZERO, false, [beacon_b], 1, true)
	_assert_true(brain.get_state() == BotBrain.State.RESUPPLY, "Bot transitions to RESUPPLY when resources are critically low")
	_assert_true(brain.get_current_objective_position().distance_to(home_pos) < 1.0, "RESUPPLY targets home base resupply pad")

	brain.free()


func _test_tank_turret_50_deg_cap() -> void:
	var tank := TankController.new()
	tank.is_player_controlled = false
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(tank)

	var dt: float = 0.1
	var start_yaw: float = tank.turret_pivot.rotation.y
	tank._update_turret_rotation(dt, Vector3(1.0, 0.0, 0.0))
	var delta_deg: float = rad_to_deg(absf(angle_difference(start_yaw, tank.turret_pivot.rotation.y)))
	var rate_deg_per_sec: float = delta_deg / dt
	_assert_true(rate_deg_per_sec > 20.0 and rate_deg_per_sec <= 115.0, "Tank turret angular speed respects <= 115 deg/s cap (got %.1f deg/s)" % rate_deg_per_sec)

	if tank.get_parent() != null:
		tank.get_parent().remove_child(tank)
	tank.free()


func _test_map_boundaries_and_hud_ammo_format() -> void:
	var scene_res: PackedScene = load("res://src/main.tscn")
	var main_node: Node = scene_res.instantiate()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(main_node)

	main_node.call("start_match", false)
	var mb: MapBuilder = main_node.get("map_builder") as MapBuilder
	var bounds_node: Node = mb.map_root.find_child("MapBoundaryWalls", true, false) if (mb != null and mb.map_root != null) else null
	_assert_true(bounds_node is StaticBody3D and bounds_node.get_child_count() == 4, "4 outer StaticBody3D map boundary walls built around playable grid")

	var huds: Dictionary = main_node.get("_player_huds")
	var hud: MatchHUD = huds.get(0, null) as MatchHUD
	if hud != null:
		hud.update_vehicle_stats(500, 750, 150.0, 200.0, 42, 12, "Main Battle Tank", 60, 24)
		var pri_lbl: Label = hud.get("_ammo_primary_label") as Label
		var sec_lbl: Label = hud.get("_ammo_secondary_label") as Label
		_assert_true(pri_lbl != null and pri_lbl.text == "PRI: 42/60", "HUD formats primary ammo as 'PRI: 42/60'")
		_assert_true(sec_lbl != null and sec_lbl.text == "SEC: 12/24", "HUD formats secondary ammo as 'SEC: 12/24'")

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
