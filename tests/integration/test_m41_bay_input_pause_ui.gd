extends RefCounted
## Headless Integration Test Suite for Milestone 4.1 (v0.4.1):
## 1. Holding fire_primary while VehicleBayUI is open spawns zero Projectiles
## 2. Deploying a vehicle while fire_primary is pressed spawns zero Projectiles on frame 1 (0.25s + release lockout)
## 3. On match start, zero Projectile nodes exist in the scene tree
## 4. Pause Menu z_index is strictly higher than VehicleBayUI (and Settings > Pause)
## 5. VehicleBayUI instantiates cleanly with all 4 unit cards, comparison panel, and deploy button

var _passed: int = 0
var _failed: int = 0


func run() -> Dictionary:
	_passed = 0
	_failed = 0
	print("--- Suite: Milestone 4.1 Bay Input Lockout, Pause Z-Order & Dossier UI (v0.4.1) ---")

	_test_bay_open_blocks_firing_and_deploy_lockout()
	_test_match_start_zero_projectiles_and_pause_z_order()
	_test_dossier_vehicle_bay_ui_structure()

	return {"passed": _passed, "failed": _failed, "skipped": 0}


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: %s" % msg)
	else:
		_failed += 1
		print("  FAIL: %s" % msg)


func _test_bay_open_blocks_firing_and_deploy_lockout() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for bay input test")
		return

	var arena := Node3D.new()
	tree.root.add_child(arena)

	var tank := TankController.new()
	tank.team_id = DataTypes.TEAM_BLUE
	tank.player_id = 0
	tank.is_player_controlled = false
	arena.add_child(tank)

	# 1. While in bay, holding fire_primary spawns zero projectiles
	tank.is_in_bay = true
	tank.external_fire_primary = true
	var before_count: int = tree.get_nodes_in_group("projectiles").size()
	for _i: int in range(5):
		tank._physics_process(0.05)
	var during_bay_count: int = tree.get_nodes_in_group("projectiles").size()
	_assert_true(
		during_bay_count == before_count,
		"Holding fire_primary while VehicleBayUI is open spawns zero Projectiles"
	)

	# 2. Deploy while fire_primary is still held: frame 1 and 0.25s lockout spawn zero projectiles
	tank.is_in_bay = false
	tank.arm_deploy_fire_lockout(VehicleBase.DEPLOY_FIRE_LOCKOUT_SEC)
	tank._physics_process(0.016)
	_assert_true(
		tree.get_nodes_in_group("projectiles").size() == before_count and tank.is_fire_locked_out(),
		"Deploying while fire_primary is held spawns zero Projectiles on frame 1"
	)

	# Even after 0.30s, holding fire continuously still waits for button release
	for _i: int in range(6):
		tank._physics_process(0.05)
	_assert_true(
		tree.get_nodes_in_group("projectiles").size() == before_count,
		"Continuous held fire button after deploy stays blocked until released"
	)

	# Release button, then press again -> fires cleanly
	tank.external_fire_primary = false
	tank._physics_process(0.05)
	_assert_true(not tank.is_fire_locked_out(), "Releasing fire after 0.25s clears deploy fire lockout")
	tank.external_fire_primary = true
	tank._physics_process(0.05)
	_assert_true(
		tree.get_nodes_in_group("projectiles").size() > before_count,
		"Pressing fire cleanly after release + lockout spawns a Projectile"
	)

	for p: Node in tree.get_nodes_in_group("projectiles"):
		if is_instance_valid(p):
			p.free()
	tree.root.remove_child(arena)
	arena.free()


func _test_match_start_zero_projectiles_and_pause_z_order() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for MainMatchScene test")
		return

	var packed: PackedScene = load("res://src/main.tscn") as PackedScene
	var main_inst: MainMatchScene = packed.instantiate() as MainMatchScene
	tree.root.add_child(main_inst)

	var started: bool = main_inst.start_match(false, &"map_01_coastal_bastion")
	_assert_true(started, "MainMatchScene starts 1P match cleanly")

	# On match start, zero Projectiles exist in tree and P1 initial vehicle is safely locked in bay
	var proj_count: int = tree.get_nodes_in_group("projectiles").size()
	_assert_true(proj_count == 0, "Zero Projectile nodes exist in the scene tree on match start (count=%d)" % proj_count)

	var p1_veh: VehicleBase = main_inst.get_active_vehicle(DataTypes.TEAM_BLUE)
	_assert_true(p1_veh != null and p1_veh.is_in_bay, "P1 initial vehicle starts locked in bay while VehicleBayUI is open")

	# Verify Pause Menu z_index is strictly above VehicleBayUI (and Settings > Pause)
	var bay_ui: VehicleBayUI = main_inst._player_bays.get(0, null)
	_assert_true(bay_ui != null and main_inst._pause_overlay != null and main_inst._settings_menu != null, "Bay, Pause, and Settings overlays exist")
	if bay_ui != null and main_inst._pause_overlay != null and main_inst._settings_menu != null:
		_assert_true(
			main_inst._pause_overlay.z_index > bay_ui.z_index,
			"Pause Menu z_index (%d) is strictly higher than VehicleBayUI (%d)" % [main_inst._pause_overlay.z_index, bay_ui.z_index]
		)
		_assert_true(
			main_inst._settings_menu.z_index > main_inst._pause_overlay.z_index,
			"Settings Menu z_index (%d) is strictly higher than Pause Menu (%d)" % [main_inst._settings_menu.z_index, main_inst._pause_overlay.z_index]
		)

	main_inst.set_paused(true)
	_assert_true(main_inst._pause_overlay.visible and main_inst._pause_overlay.mouse_filter == Control.MOUSE_FILTER_STOP, "Pause Menu opens cleanly on top of open VehicleBayUI")
	main_inst.set_paused(false)

	main_inst.return_to_main_menu()
	tree.root.remove_child(main_inst)
	main_inst.free()


func _test_dossier_vehicle_bay_ui_structure() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for VehicleBayUI dossier test")
		return

	var bay := VehicleBayUI.new()
	tree.root.add_child(bay)
	bay.open_bay(0, DataTypes.TEAM_BLUE)

	var slots_grid: GridContainer = bay.find_child("SlotsGrid", true, false) as GridContainer
	var detail_panel: PanelContainer = bay.find_child("DetailComparisonPanel", true, false) as PanelContainer
	var preview_canvas: Control = bay.find_child("VehiclePreviewCanvas", true, false) as Control
	var deploy_btn: Button = bay.find_child("DeployButton", true, false) as Button

	_assert_true(slots_grid != null and bay._slot_buttons.size() == 4, "VehicleBayUI builds 4-unit card grid (count=%d)" % bay._slot_buttons.size())
	_assert_true(detail_panel != null and preview_canvas != null, "VehicleBayUI builds VehiclePreviewCanvas and DetailComparisonPanel")
	_assert_true(deploy_btn != null and deploy_btn.text.contains("DEPLOY VEHICLE"), "VehicleBayUI builds prominent DEPLOY VEHICLE footer button")

	bay.select_vehicle_by_id(&"helicopter")
	_assert_true(bay.get_selected_vehicle_id() == &"helicopter", "VehicleBayUI switches cleanly to Helicopter dossier")

	tree.root.remove_child(bay)
	bay.free()
