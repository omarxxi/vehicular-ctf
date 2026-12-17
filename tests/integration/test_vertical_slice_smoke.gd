extends RefCounted
## Headless integration smoke test for Milestone 2 (Playable Vertical Slice).
## Instantiates src/main.tscn, starts a 1P vs CPU match, steps physics frames,
## verifies P1/P2 input conflict-freedom, pause/menu transitions, and exits cleanly.

var _passed: int = 0
var _failed: int = 0
var _skipped: int = 0


func run() -> Dictionary:
	print("[SUITE] integration/test_vertical_slice_smoke.gd")
	_test_p1_p2_input_bindings_conflict_free()
	_test_main_scene_1p_vs_cpu_smoke()
	return {"passed": _passed, "failed": _failed, "skipped": _skipped}


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("  PASS: %s" % label)
	else:
		_failed += 1
		print("  FAIL: %s" % label)


func _test_p1_p2_input_bindings_conflict_free() -> void:
	VehicleInput.ensure_actions_registered(false)
	var p1_keys: Dictionary = {}
	var conflict_found: bool = false
	var conflict_desc: String = ""

	for base_action: StringName in VehicleInput.PLAYER_ACTIONS:
		var p1_action: StringName = VehicleInput.get_player_action_name(0, base_action)
		_assert_true(InputMap.has_action(p1_action), "InputMap registered P1 action '%s'" % str(p1_action))
		for ev: InputEvent in InputMap.action_get_events(p1_action):
			if ev is InputEventKey:
				var key_ev := ev as InputEventKey
				var kc: int = key_ev.physical_keycode if key_ev.physical_keycode != 0 else key_ev.keycode
				if kc != 0:
					p1_keys[kc] = str(p1_action)

	for base_action: StringName in VehicleInput.PLAYER_ACTIONS:
		var p2_action: StringName = VehicleInput.get_player_action_name(1, base_action)
		_assert_true(InputMap.has_action(p2_action), "InputMap registered P2 action '%s'" % str(p2_action))
		for ev: InputEvent in InputMap.action_get_events(p2_action):
			if ev is InputEventKey:
				var key_ev := ev as InputEventKey
				var kc: int = key_ev.physical_keycode if key_ev.physical_keycode != 0 else key_ev.keycode
				if kc != 0 and p1_keys.has(kc):
					conflict_found = true
					conflict_desc = "%s conflicts with %s on keycode %d" % [str(p2_action), str(p1_keys[kc]), kc]

	_assert_true(not conflict_found, "P1 and P2 default keyboard bindings have zero conflicts (%s)" % (conflict_desc if conflict_found else "ok"))


func _test_main_scene_1p_vs_cpu_smoke() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_failed += 1
		print("  FAIL: Could not access SceneTree root for vertical slice smoke test")
		return

	# Ensure autoload singletons exist on /root during standalone -s test execution
	var added_autoloads: Array[Node] = []
	var autoload_defs: Array = [
		{"name": &"GameEvents", "path": "res://src/autoload/game_events.gd"},
		{"name": &"DataRegistry", "path": "res://src/autoload/data_registry.gd"},
		{"name": &"AudioManager", "path": "res://src/autoload/audio_manager.gd"},
	]
	for spec: Dictionary in autoload_defs:
		var node_name: StringName = spec["name"]
		if tree.root.get_node_or_null(NodePath(str(node_name))) == null:
			var scr: Script = load(str(spec["path"]))
			var inst: Node = scr.new()
			inst.name = node_name
			tree.root.add_child(inst)
			added_autoloads.append(inst)

	var main_packed: PackedScene = load("res://src/main.tscn")
	_assert_true(main_packed != null, "res://src/main.tscn loads as PackedScene")
	if main_packed == null:
		_cleanup_nodes(tree.root, added_autoloads)
		return

	var main_node: Node = main_packed.instantiate()
	tree.root.add_child(main_node)
	_assert_true(main_node is MainMatchScene, "Main scene root is MainMatchScene")

	var main := main_node as MainMatchScene
	var started: bool = main.start_match(false, &"map_01_coastal_bastion")
	_assert_true(started, "1P vs CPU match starts cleanly on map_01_coastal_bastion")
	_assert_true(main.is_match_active(), "Match is active after start_match(false)")
	_assert_true(main.map_builder != null and main.map_builder.flags.size() == 2, "MapBuilder instantiated both teams' FlagControllers")
	_assert_true(main.match_controller != null, "MatchController is wired")
	_assert_true(main.split_screen_manager != null and not main.split_screen_manager.is_split_screen(), "SplitScreenManager configured in 1P full viewport mode")
	_assert_true(main.bot_brain != null, "BotBrain instantiated for Team Red in 1P vs CPU mode")
	_assert_true(main.get_active_vehicle(DataTypes.TEAM_BLUE) != null, "Team Blue player vehicle spawned")
	_assert_true(main.get_active_vehicle(DataTypes.TEAM_RED) != null, "Team Red CPU vehicle spawned")

	# Step 10 physics frames manually to validate tick loop with zero null/SCRIPT errors
	var dt: float = 1.0 / 60.0
	for _step: int in range(10):
		main._physics_process(dt)
		var blue_v: VehicleBase = main.get_active_vehicle(DataTypes.TEAM_BLUE)
		if blue_v != null:
			blue_v._physics_process(dt)
		var red_v: VehicleBase = main.get_active_vehicle(DataTypes.TEAM_RED)
		if red_v != null:
			red_v._physics_process(dt)

	_assert_true(main.match_controller.time_remaining_sec < main.match_controller.match_time_limit_sec, "Match timer decremented cleanly across physics frames")

	# Verify pause & resume toggle
	main.set_paused(true)
	_assert_true(tree.paused, "set_paused(true) pauses SceneTree")
	main.set_paused(false)
	_assert_true(not tree.paused, "set_paused(false) resumes SceneTree")

	# Verify clean return to Main Menu teardown
	main.return_to_main_menu()
	_assert_true(not main.is_match_active(), "return_to_main_menu() cleanly deactivates match")

	tree.root.remove_child(main_node)
	main_node.free()
	_cleanup_nodes(tree.root, added_autoloads)


func _cleanup_nodes(parent: Node, nodes: Array[Node]) -> void:
	for i: int in range(nodes.size() - 1, -1, -1):
		var n: Node = nodes[i]
		if is_instance_valid(n):
			if n.get_parent() == parent:
				parent.remove_child(n)
			n.free()
