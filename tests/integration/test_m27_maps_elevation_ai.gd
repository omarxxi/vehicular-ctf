extends RefCounted
## Milestone 2.7 Maps, Elevation, Friendly-Fire Fix, Speedometer & Aggressive AI Integration Tests.
## Verifies:
## 1. No friendly-fire towers (Blue/Red turrets & captured towers deal 0.0 dmg to allied structures).
## 2. No persistent bullets (both configured and unconfigured Projectiles auto-free <= 3.0s).
## 3. All 6 new map variants (36x22 & 40x26) load cleanly with base-to-objective symmetry delta <= 1.0 tile.
## 4. Two-tier elevation (HG +20% vision, RP ramp climb, cross-tier 3D pitch shooting ignores ramps).
## 5. History-only bridge destruction (bridges invulnerable in Skirmish & 2P Split-Screen).
## 6. Live km/h HUD speedometer math (24.0 m/s -> 86 km/h).
## 7. Aggressive BotBrain RP ramp routing & 4-vehicle rotation.

var _passed: int = 0
var _failed: int = 0


func run() -> Dictionary:
	print("--- [Integration] M2.7 Maps, Elevation, Friendly-Fire, Speedometer & AI ---")
	_test_no_friendly_fire_towers()
	_test_no_persistent_bullets()
	_test_six_new_maps_symmetry_and_loading()
	_test_elevation_and_cross_tier_shooting()
	_test_history_only_bridges_and_speedometer()
	_test_aggressive_ai_ramp_routing_and_rotation()
	return {"passed": _passed, "failed": _failed, "skipped": 0}


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: %s" % msg)
	else:
		_failed += 1
		print("  FAIL: %s" % msg)


func _test_no_friendly_fire_towers() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for friendly-fire test")
		return

	var arena := Node3D.new()
	arena.name = "M27FriendlyFireArena"
	tree.root.add_child(arena)

	var blue_flag_bldg := DestructibleStructure.new()
	blue_flag_bldg.configure(&"blue_vault_door", &"vault_door", DataTypes.TEAM_BLUE, 1200, false)
	arena.add_child(blue_flag_bldg)

	var blue_core := DestructibleStructure.new()
	blue_core.configure(&"blue_core", &"command_core", DataTypes.TEAM_BLUE, 1500, false)
	arena.add_child(blue_core)

	var blue_turret := BaseTurret.new()
	arena.add_child(blue_turret)
	blue_turret.configure_turret(&"blue_t2", DataTypes.TEAM_BLUE, BaseTurret.TURRET_ANTI_GROUND, 1000, 68.0)

	# Projectile fired by Blue Tier-2 turret or Blue captured Tier-1 tower
	var proj := Projectile.new()
	arena.add_child(proj)
	proj.configure({
		"direction": Vector3.RIGHT,
		"speed": 75.0,
		"damage": 165.0,
		"weapon_class": &"turret_ap",
		"owner_team_id": DataTypes.TEAM_BLUE,
		"owner_node": blue_turret,
		"max_lifetime": 2.0,
	})

	_assert_true(not proj.is_valid_target(blue_flag_bldg), "Blue tower projectile rejects allied Flag Building")
	_assert_true(not proj.is_valid_target(blue_core), "Blue tower projectile rejects allied Command Core")
	_assert_true(not proj.is_valid_target(blue_turret), "Blue tower projectile rejects allied BaseTurret")

	proj._handle_hit(blue_flag_bldg)
	proj._handle_hit(blue_core)
	proj._handle_hit(blue_turret)
	_assert_true(blue_flag_bldg.hp == 1200 and blue_core.hp == 1500 and blue_turret.hp == 1000, "Friendly tower projectiles deal 0.0 damage to allied Flag Building, Command Core, and turrets")

	tree.root.remove_child(arena)
	arena.free()


func _test_no_persistent_bullets() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for persistent bullet test")
		return

	# 1. Unconfigured projectile auto-frees
	var p1 := Projectile.new()
	p1.max_lifetime = 0.4
	tree.root.add_child(p1)
	p1._physics_process(0.5)
	_assert_true(p1.is_queued_for_deletion(), "Unconfigured Projectile auto-frees within max_lifetime")

	# 2. Configured projectile with oversized max_lifetime is hard-capped at 3.0s
	var p2 := Projectile.new()
	tree.root.add_child(p2)
	p2.configure({"direction": Vector3.FORWARD, "speed": 50.0, "max_lifetime": 99.0})
	p2._physics_process(3.1)
	_assert_true(p2.is_queued_for_deletion(), "Configured Projectile hard-caps lifetime at 3.0s and auto-frees")

	# 3. AutoFreeVFX frees cleanly on _process countdown
	var vfx := AutoFreeVFX.new()
	vfx.lifetime_sec = 0.2
	tree.root.add_child(vfx)
	vfx._process(0.25)
	_assert_true(vfx.is_queued_for_deletion(), "AutoFreeVFX frees cleanly via self-contained _process timer")

	for n: Node in [p1, p2, vfx]:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()


func _test_six_new_maps_symmetry_and_loading() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for map pack test")
		return

	var map_ids: Array[StringName] = [
		&"map_canyon_crossing_36x22",
		&"map_canyon_crossing_40x26",
		&"map_fortress_divide_36x22",
		&"map_fortress_divide_40x26",
		&"map_coastal_pass_36x22",
		&"map_coastal_pass_40x26",
	]

	var mb := MapBuilder.new()
	tree.root.add_child(mb)

	for mid: StringName in map_ids:
		var root_node: Node3D = mb.build_map(mid)
		_assert_true(root_node != null and mb.current_map_data != null, "Map '%s' builds cleanly in MapBuilder" % String(mid))
		if mb.current_map_data != null:
			var bases: Array = mb.current_map_data.team_bases
			var nodes: Array = mb.current_map_data.neutral_nodes
			var b_arr: Array = (bases[0] as Dictionary).get("center_tile", [0, 0])
			var r_arr: Array = (bases[1] as Dictionary).get("center_tile", [0, 0])
			var b_pt := Vector2(float(b_arr[0]), float(b_arr[1]))
			var r_pt := Vector2(float(r_arr[0]), float(r_arr[1]))
			var radar_arr: Array = (nodes[0] as Dictionary).get("tile", [0, 0])
			var radar_pt := Vector2(float(radar_arr[0]), float(radar_arr[1]))
			var delta_tiles: float = absf(b_pt.distance_to(radar_pt) - r_pt.distance_to(radar_pt))
			_assert_true(delta_tiles <= 1.0, "Map '%s' Blue/Red base-to-Radar symmetry delta <= 1.0 tile (%.2f)" % [String(mid), delta_tiles])
			_assert_true(mb.ramp_positions.size() >= 2, "Map '%s' builds wide RP ramps (count=%d)" % [String(mid), mb.ramp_positions.size()])

	mb.clear_map()
	tree.root.remove_child(mb)
	mb.free()


func _test_elevation_and_cross_tier_shooting() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for elevation test")
		return

	var arena := Node3D.new()
	arena.name = "M27ElevationArena"
	tree.root.add_child(arena)

	var tank_hg := TankController.new()
	tank_hg.team_id = DataTypes.TEAM_BLUE
	tank_hg.is_player_controlled = false
	arena.add_child(tank_hg)
	tank_hg.global_position = Vector3(0.0, 4.0, 0.0)

	var asv_low := ASVController.new()
	asv_low.team_id = DataTypes.TEAM_RED
	asv_low.is_player_controlled = false
	arena.add_child(asv_low)
	asv_low.hp_max = 1000.0
	asv_low.hp = 1000.0
	asv_low.global_position = Vector3(25.0, 0.0, 0.0)

	# 1. Ramp climb angle and +20% HG vision bonus
	_assert_true(tank_hg.floor_max_angle >= deg_to_rad(35.0) and asv_low.floor_max_angle >= deg_to_rad(35.0), "Tank & ASV support smooth RP ramp climbing (floor_max_angle >= 35 deg)")
	var hg_vis: float = tank_hg.get_effective_vision_radius(1.0, false)
	_assert_true(hg_vis > tank_hg.vision_radius * 1.15, "Unit on HG plateau (+4.0m) gains +20% vision radius (%.1fm vs %.1fm)" % [hg_vis, tank_hg.vision_radius])

	# 2. Cross-elevation shot from HG (+4m) to Low Ground (0m) solves downward 3D pitch and hits target
	var proj_down: Projectile = tank_hg._spawn_projectile({
		"direction": Vector3(1.0, 0.0, 0.0),
		"target_pos": asv_low.global_position,
		"speed": 70.0,
		"damage": 205.0,
		"weapon_class": &"tank_cannon",
		"max_lifetime": 2.0,
	})
	_assert_true(proj_down.velocity.y < -2.0, "HG-to-Low shot auto-solves downward vertical pitch (vy=%.2f)" % proj_down.velocity.y)
	proj_down._handle_hit(asv_low)
	_assert_true(asv_low.hp < 1000.0, "Cross-elevation shot from HG reduces low-ground ASV HP (%.1f/1000)" % asv_low.hp)

	# 3. Cross-elevation shot from Low Ground (0m) to HG (+4m) solves upward pitch and ignores RP ramp
	var ramp := StaticBody3D.new()
	ramp.add_to_group("elevation_ramps")
	arena.add_child(ramp)
	var proj_up: Projectile = asv_low._spawn_projectile({
		"direction": Vector3(-1.0, 0.0, 0.0),
		"target_pos": tank_hg.global_position,
		"speed": 60.0,
		"damage": 165.0,
		"weapon_class": &"asv_mortar",
		"max_lifetime": 2.0,
	})
	_assert_true(proj_up.velocity.y > 2.0, "Low-to-HG shot auto-solves upward vertical pitch (vy=%.2f)" % proj_up.velocity.y)
	_assert_true(not proj_up.is_valid_target(ramp), "Cross-elevation projectile ignores RP ramp collider")

	tree.root.remove_child(arena)
	arena.free()


func _test_history_only_bridges_and_speedometer() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for bridge/speedometer test")
		return

	# 1. History-only bridge destruction in Skirmish (1P) and 2P Split-Screen
	var scene_res: PackedScene = load("res://src/main.tscn")
	var main_node: Node = scene_res.instantiate()
	tree.root.add_child(main_node)
	main_node.call("start_match", false, &"map_canyon_crossing_36x22")
	var mb: MapBuilder = main_node.get("map_builder") as MapBuilder
	var all_bridges_invuln: bool = true
	var bridge_count: int = 0
	if mb != null:
		for st: Variant in mb.structures.values():
			if st is DestructibleStructure and (st as DestructibleStructure).structure_type == &"bridge_destructible":
				bridge_count += 1
				if not (st as DestructibleStructure).is_invulnerable:
					all_bridges_invuln = false
	_assert_true(bridge_count >= 2 and all_bridges_invuln, "Bridges are indestructible (is_invulnerable==true) in Skirmish/CTF mode (%d bridges)" % bridge_count)
	main_node.call("return_to_main_menu")
	tree.root.remove_child(main_node)
	main_node.free()

	# 2. Speedometer math: 24.0 m/s -> 86 km/h
	_assert_true(MatchHUD.mps_to_kmh(24.0) == 86, "MatchHUD.mps_to_kmh(24.0) == 86 km/h")
	var hud := MatchHUD.new()
	tree.root.add_child(hud)
	hud.update_speed(24.0, 28.0)
	var spd_lbl: Label = hud.get("_speed_value_label") as Label
	_assert_true(spd_lbl != null and spd_lbl.text == "SPD: 86 km/h", "MatchHUD renders live speedometer text 'SPD: 86 km/h'")
	tree.root.remove_child(hud)
	hud.free()


func _test_aggressive_ai_ramp_routing_and_rotation() -> void:
	var brain := BotBrain.new()
	brain.set_active_vehicle(&"tank")
	brain.set_ramp_positions([Vector3(30.0, 2.0, 10.0), Vector3(120.0, 2.0, 80.0)])

	var bot_low := Vector3(10.0, 0.0, 10.0)
	var target_hg := Vector3(50.0, 4.0, 10.0)
	var wp: Vector3 = brain.resolve_navigation_waypoint(bot_low, target_hg)
	_assert_true(wp.distance_to(Vector3(30.0, 2.0, 10.0)) < 0.5, "BotBrain routes via nearest RP ramp when target is on HG plateau")

	var picks: Array[StringName] = []
	for _i: int in range(4):
		picks.append(brain.choose_recommended_vehicle())
	_assert_true(picks.has(&"tank") and picks.has(&"asv") and picks.has(&"helicopter") and picks.has(&"jeep"), "BotBrain rotates across all 4 vehicles (Tank, ASV, Helicopter, Jeep)")
	brain.free()
