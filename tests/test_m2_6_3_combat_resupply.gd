extends RefCounted
## Milestone 2.6.3 Combat, Resupply, Flag Building, Turrets & BotBrain Integration Tests.
## Deterministic headless test suite wired into tests/run_tests.gd (CI exits non-zero on failure).

var _passed: int = 0
var _failed: int = 0
var _skipped: int = 0


func run() -> Dictionary:
	print("--- [Integration] M2.6.3 Combat, Resupply, Turrets & BotBrain ---")
	_test_1_projectile_travel_and_hit_registration()
	_test_2_resupply_pad_refuel_and_rearm_helicopter()
	_test_3_flag_building_hp_bar_and_hit_feedback()
	_test_4_base_defensive_turrets_mg_and_aa_firing()
	_test_5_bot_brain_advancing_engaging_and_resupply()
	return {"passed": _passed, "failed": _failed, "skipped": _skipped}


func _test_1_projectile_travel_and_hit_registration() -> void:
	var arena := Node3D.new()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(arena)

	var heli := HelicopterController.new()
	heli.team_id = DataTypes.TEAM_BLUE
	heli.player_id = 0
	heli.is_player_controlled = false
	heli.position = Vector3(0.0, 6.0, 0.0)
	arena.add_child(heli)

	var enemy_tank := TankController.new()
	enemy_tank.team_id = DataTypes.TEAM_RED
	enemy_tank.player_id = 1
	enemy_tank.is_player_controlled = false
	enemy_tank.position = Vector3(0.0, 1.0, -24.0)
	arena.add_child(enemy_tank)

	var heli_start_hp: float = heli.hp
	var tank_start_hp: float = enemy_tank.hp

	# Fire Helicopter primary & secondary weapons
	var fired_pri: bool = heli.try_fire_primary()
	var fired_sec: bool = heli.try_fire_secondary()
	_assert_true(fired_pri and fired_sec, "Helicopter fires primary and secondary weapons cleanly")

	# Find spawned projectiles
	var projs: Array[Projectile] = []
	for child: Node in arena.get_children():
		if child is Projectile:
			projs.append(child as Projectile)
	_assert_true(projs.size() >= 3, "Helicopter spawned primary round + 2 secondary micro-missiles (%d)" % projs.size())

	if not projs.is_empty():
		var p: Projectile = projs[0]
		# Verify shooter and shooter's MineScannerArea are strictly rejected by is_valid_target()
		_assert_true(not p.is_valid_target(heli), "Projectile ignores shooter body (no self-hit)")
		_assert_true(not p.is_valid_target(heli.mine_scanner_area), "Projectile ignores shooter MineScannerArea trigger")

		var spawn_pos: Vector3 = p.global_position
		# Step projectile forward 15 physics ticks (0.25s)
		for _i: int in range(15):
			p._physics_process(1.0 / 60.0)
		var travel_dist: float = spawn_pos.distance_to(p.global_position)
		_assert_true(travel_dist > 5.0 and not p._has_impacted, "Projectile travels smoothly downrange past muzzle (%.1fm) without self-exploding" % travel_dist)
		_assert_true(is_equal_approx(heli.hp, heli_start_hp), "Shooter Helicopter HP remains completely unchanged")

		# Simulate direct hit on enemy tank and verify expected damage-matrix reduction
		var expected_dmg: float = VehicleBase.compute_effective_damage(p.damage, p.weapon_class, enemy_tank.armor_class, enemy_tank.armor_percent)
		p._handle_hit(enemy_tank)
		_assert_true(enemy_tank.hp < tank_start_hp, "Enemy Tank HP decreases on projectile hit (%.1f -> %.1f)" % [tank_start_hp, enemy_tank.hp])
		_assert_true(is_equal_approx(tank_start_hp - enemy_tank.hp, expected_dmg), "Damage matches weapon-vs-target matrix (expected %.2f, got %.2f)" % [expected_dmg, tank_start_hp - enemy_tank.hp])

	# Also fire from a friendly Tank and verify its cannon shell travels > 3.0m without self-hit
	var blue_tank := TankController.new()
	blue_tank.team_id = DataTypes.TEAM_BLUE
	blue_tank.player_id = 0
	blue_tank.is_player_controlled = false
	blue_tank.position = Vector3(40.0, 1.0, 0.0)
	arena.add_child(blue_tank)
	var bt_start_hp: float = blue_tank.hp
	var bt_fired: bool = blue_tank.try_fire_primary()
	_assert_true(bt_fired, "Tank fires primary cannon cleanly")
	var tank_proj: Projectile = null
	for child: Node in arena.get_children():
		if child is Projectile and (child as Projectile).owner_node == blue_tank:
			tank_proj = child as Projectile
	if tank_proj != null:
		var tp_start: Vector3 = tank_proj.global_position
		for _i: int in range(10):
			tank_proj._physics_process(1.0 / 60.0)
		var tp_dist: float = tp_start.distance_to(tank_proj.global_position)
		_assert_true(tp_dist > 3.0 and not tank_proj._has_impacted and is_equal_approx(blue_tank.hp, bt_start_hp), "Tank cannon shell travels >3.0m (%.1fm) with zero self-hit" % tp_dist)

	if arena.get_parent() != null:
		arena.get_parent().remove_child(arena)
	arena.free()


func _test_2_resupply_pad_refuel_and_rearm_helicopter() -> void:
	var arena := Node3D.new()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(arena)

	var bay := ResupplyBay.new()
	bay.configure(DataTypes.TEAM_BLUE, 90.0)
	bay.position = Vector3(45.0, 0.0, 205.0)
	arena.add_child(bay)

	# Friendly Helicopter hovering at y = 6.0m over the pad with depleted fuel and 0 ammo
	var heli := HelicopterController.new()
	heli.team_id = DataTypes.TEAM_BLUE
	heli.is_player_controlled = false
	heli.position = Vector3(45.0, 6.0, 205.0)
	arena.add_child(heli)
	heli.fuel = heli.fuel_max * 0.52
	heli.ammo_primary = 0
	heli.ammo_secondary = 0

	# Friendly Ground Tank parked on the pad with partially depleted fuel & ammo
	var tank := TankController.new()
	tank.team_id = DataTypes.TEAM_BLUE
	tank.is_player_controlled = false
	tank.position = Vector3(46.0, 1.0, 205.0)
	arena.add_child(tank)
	tank.fuel = tank.fuel_max * 0.45
	tank.ammo_primary = 10
	tank.ammo_secondary = 4

	# Enemy Tank on the same Blue pad (must NOT be resupplied)
	var enemy := TankController.new()
	enemy.team_id = DataTypes.TEAM_RED
	enemy.is_player_controlled = false
	enemy.position = Vector3(45.0, 1.0, 205.0)
	arena.add_child(enemy)
	enemy.fuel = enemy.fuel_max * 0.40
	enemy.ammo_primary = 0
	enemy.ammo_secondary = 0

	_assert_true(bay.is_vehicle_in_pad_volume(heli), "Hovering Helicopter at y=6.0m is inside ResupplyBay trigger volume (height=%.1fm)" % bay.bay_size.y)
	_assert_true(bay.is_vehicle_in_pad_volume(tank), "Grounded Tank at y=1.0m is inside ResupplyBay trigger volume")

	# Simulate occupant entry and 2.0s of resupply ticks
	bay._on_body_entered(heli)
	bay._on_body_entered(tank)
	bay._on_body_entered(enemy)
	for _i: int in range(20):
		bay._physics_process(0.1)

	_assert_true(heli.fuel > heli.fuel_max * 0.90, "Friendly Helicopter fuel refills toward max (%.1f/%.1f)" % [heli.fuel, heli.fuel_max])
	_assert_true(heli.ammo_primary > 0, "Friendly Helicopter primary ammo refills (%d/%d)" % [heli.ammo_primary, heli.ammo_primary_max])
	_assert_true(heli.ammo_secondary > 0, "Friendly Helicopter secondary ammo refills (%d/%d)" % [heli.ammo_secondary, heli.ammo_secondary_max])
	_assert_true(tank.fuel > tank.fuel_max * 0.85 and tank.ammo_primary > 10 and tank.ammo_secondary > 4, "Friendly Ground Tank refills fuel and both ammo pools")
	_assert_true(is_equal_approx(enemy.fuel, enemy.fuel_max * 0.40) and enemy.ammo_primary == 0, "Enemy unit is team-gated and does NOT resupply on Blue pad")

	if arena.get_parent() != null:
		arena.get_parent().remove_child(arena)
	arena.free()


func _test_3_flag_building_hp_bar_and_hit_feedback() -> void:
	var arena := Node3D.new()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(arena)

	var mb := MapBuilder.new()
	arena.add_child(mb)
	mb.build_map(&"map_01_coastal_bastion")

	var red_door: DestructibleStructure = mb.structures.get(&"vault_door_team_1", null) as DestructibleStructure
	var red_flag: FlagController = mb.flags.get(DataTypes.TEAM_RED, null) as FlagController
	_assert_true(red_door != null and red_door.hp == 1200 and red_door.hp_max == 1200, "Red Flag Building starts at 1200/1200 HP")
	_assert_true(red_flag != null and not red_flag.is_vault_unlocked(), "Red Flag is locked while Flag Building is intact")

	if red_door != null and red_flag != null:
		var feedback_fired: Array[bool] = [false]
		red_door.hit_feedback_triggered.connect(func(_s: DestructibleStructure, _rem: int, _ratio: float) -> void:
			feedback_fired[0] = true
		)

		var hp_fill: Node3D = red_door.find_child("HPBarFill", true, false) as Node3D
		var hp_label: Label3D = red_door.find_child("FlagBuildingHPLabel", true, false) as Label3D
		_assert_true(hp_fill != null and hp_label != null, "Flag Building has world-space HPBarFill and billboarded Label3D")

		# Apply 300 damage via 3-arg Projectile-style call
		red_door.take_damage(300.0, &"tank_cannon", 0)
		_assert_true(red_door.hp == 900, "Flag Building HP drops strictly below 1200 on hit (900/1200)")
		_assert_true(feedback_fired[0] and red_door.last_hit_flash_active, "Flag Building triggers hit feedback signal and emissive hit flash")
		if hp_fill != null:
			_assert_true(is_equal_approx(hp_fill.scale.x, 0.75), "World-space HP bar scale reflects 0.75 ratio (got %.2f)" % hp_fill.scale.x)
		if hp_label != null:
			_assert_true(hp_label.text.contains("900/1200"), "Billboarded HP label updates to '900/1200' (got '%s')" % hp_label.text)

		# Destroy remaining 900 HP and verify flag unlocks & HP bar hides
		red_door.take_damage(900.0, &"asv_mortar", 0)
		_assert_true(red_door.is_destroyed and red_door.hp == 0, "Flag Building reaches 0 HP and marks destroyed")
		_assert_true(red_flag.is_vault_unlocked(), "Destroying Flag Building unlocks enemy flag extraction")
		if hp_fill != null:
			_assert_true(not hp_fill.visible, "World-space HP bar hides cleanly when Flag Building is destroyed")

	if arena.get_parent() != null:
		arena.get_parent().remove_child(arena)
	arena.free()


func _test_4_base_defensive_turrets_mg_and_aa_firing() -> void:
	var arena := Node3D.new()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(arena)

	# MG (anti_ground) Turret vs Enemy Ground Tank
	var mg_turret := BaseTurret.new()
	mg_turret.position = Vector3(0.0, 0.0, 0.0)
	mg_turret.configure_turret(&"test_mg", DataTypes.TEAM_BLUE, BaseTurret.TURRET_ANTI_GROUND, 150, 42.0)
	arena.add_child(mg_turret)

	var enemy_tank := TankController.new()
	enemy_tank.team_id = DataTypes.TEAM_RED
	enemy_tank.is_player_controlled = false
	enemy_tank.position = Vector3(0.0, 1.0, -20.0)
	arena.add_child(enemy_tank)

	# AA (anti_air) Turret vs Enemy Helicopter
	var aa_turret := BaseTurret.new()
	aa_turret.position = Vector3(100.0, 0.0, 0.0)
	aa_turret.configure_turret(&"test_aa", DataTypes.TEAM_BLUE, BaseTurret.TURRET_ANTI_AIR, 130, 48.0)
	arena.add_child(aa_turret)

	var enemy_heli := HelicopterController.new()
	enemy_heli.team_id = DataTypes.TEAM_RED
	enemy_heli.is_player_controlled = false
	enemy_heli.position = Vector3(100.0, 6.0, -22.0)
	arena.add_child(enemy_heli)

	var mg_start_hp: int = mg_turret.hp
	var aa_start_hp: int = aa_turret.hp
	var tank_start_hp: float = enemy_tank.hp
	var heli_start_hp: float = enemy_heli.hp

	# Tick turrets to acquire targets and fire real projectiles
	mg_turret._physics_process(0.1)
	aa_turret._physics_process(0.1)

	_assert_true(mg_turret.current_target == enemy_tank, "MG Turret acquires enemy ground Tank in range")
	_assert_true(aa_turret.current_target == enemy_heli, "AA Turret acquires enemy Helicopter in range")
	_assert_true(mg_turret.last_fired_projectile != null and is_instance_valid(mg_turret.last_fired_projectile), "MG Turret fires a real Projectile")
	_assert_true(aa_turret.last_fired_projectile != null and is_instance_valid(aa_turret.last_fired_projectile), "AA Turret fires a real Projectile")

	if mg_turret.last_fired_projectile != null:
		var mp: Projectile = mg_turret.last_fired_projectile
		var m_start: Vector3 = mp.global_position
		for _i: int in range(10):
			mp._physics_process(1.0 / 60.0)
		_assert_true(m_start.distance_to(mp.global_position) > 4.0 and not mp._has_impacted, "MG Turret projectile travels cleanly without self-hit")
		mp._handle_hit(enemy_tank)
		_assert_true(enemy_tank.hp < tank_start_hp and mg_turret.hp == mg_start_hp, "MG Turret projectile damages enemy Tank with zero self-damage")

	if aa_turret.last_fired_projectile != null:
		var ap: Projectile = aa_turret.last_fired_projectile
		var a_start: Vector3 = ap.global_position
		for _i: int in range(10):
			ap._physics_process(1.0 / 60.0)
		_assert_true(a_start.distance_to(ap.global_position) > 4.0 and not ap._has_impacted, "AA Turret projectile travels cleanly without self-hit")
		ap._handle_hit(enemy_heli)
		_assert_true(enemy_heli.hp < heli_start_hp and aa_turret.hp == aa_start_hp, "AA Turret projectile damages enemy Helicopter with zero self-damage")

	if arena.get_parent() != null:
		arena.get_parent().remove_child(arena)
	arena.free()


func _test_5_bot_brain_advancing_engaging_and_resupply() -> void:
	var scene_res: PackedScene = load("res://src/main.tscn")
	var main_node: Node = scene_res.instantiate()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(main_node)

	main_node.call("start_match", false)
	var brain: BotBrain = main_node.get("bot_brain") as BotBrain
	var bot_v: VehicleBase = main_node.call("get_active_vehicle", DataTypes.TEAM_RED) as VehicleBase
	_assert_true(brain != null and bot_v != null, "1P vs CPU initializes BotBrain and Team 2 CPU vehicle")

	if brain != null and bot_v != null:
		var home_pos: Vector3 = brain.home_base_pos
		var start_dist_from_home: float = Vector2(bot_v.global_position.x - home_pos.x, bot_v.global_position.z - home_pos.z).length()
		var dt: float = 1.0 / 60.0
		for _i: int in range(90):
			main_node.call("_physics_process", dt)
			bot_v.call("_physics_process", dt)
			bot_v.move_and_collide(Vector3(bot_v.velocity.x, 0.0, bot_v.velocity.z) * dt)

		var end_dist_from_home: float = Vector2(bot_v.global_position.x - home_pos.x, bot_v.global_position.z - home_pos.z).length()
		_assert_true(brain.get_state() != BotBrain.State.SELECT_VEHICLE, "BotBrain transitions out of idle/select state (%s)" % str(brain.get_state_name()))
		_assert_true(end_dist_from_home > start_dist_from_home + 1.0, "CPU vehicle advances away from home base toward objective (%.1fm -> %.1fm)" % [start_dist_from_home, end_dist_from_home])

		# Verify firing when enemy is within weapon range
		var enemy_near: Vector3 = bot_v.global_position + Vector3(-18.0, 0.0, 0.0)
		brain.set_tactical_context(enemy_near, true, [], 1)
		var act: Dictionary = brain.compute_action(bot_v.global_position, Vector3(-1.0, 0.0, 0.0))
		_assert_true(bool(act.get("fire_primary", false)), "BotBrain fires primary weapon when enemy is within range")

		# Verify resupply hysteresis (retreat when low, resume once topped up)
		brain.update_resource_state(0.9, 0.15, 0.5)
		brain.evaluate_state()
		_assert_true(brain.get_state() == BotBrain.State.RESUPPLY, "BotBrain enters RESUPPLY when fuel drops below 22%")
		brain.update_resource_state(0.9, 0.90, 0.90)
		brain.evaluate_state()
		_assert_true(brain.get_state() != BotBrain.State.RESUPPLY, "BotBrain resumes advancing once topped up on resupply pad")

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
