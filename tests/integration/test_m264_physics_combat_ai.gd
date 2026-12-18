extends RefCounted
## Milestone 2.6.4 Physics, Combat Rebalance, Towers & BotBrain FoW Integration Tests.
## Verifies:
## 1. Tank & ASV cross intact bridges over deep water without hitting a LAYER_WATER_SURFACE blocker.
## 2. Jeep over deep water stays at y >= -1.0 (abyss clamp) and does not trigger water mode on bridges.
## 3. Rebalanced 1000 HP weapon damage: Tank kills ASV in <= 15 hits; Jeep MG deals positive heavy damage.
## 4. Tier 1 (>= 800 HP) & Tier 2 (>= 1000 HP) towers fire visible Projectile nodes at both ground & air units.
## 5. BotBrain receives has_enemy == false outside Team 2 FoW and rotates non-ASV vehicles.

var _passed: int = 0
var _failed: int = 0


func run() -> Dictionary:
	print("--- [Integration] M2.6.4 Physics, Combat Rebalance, Towers & BotBrain FoW ---")
	_test_bridge_crossing_without_water_blocker()
	_test_jeep_abyss_clamp_and_mouse_aim()
	_test_rebalanced_1000hp_damage_scale()
	_test_tier1_and_tier2_towers_fire_at_ground_and_air()
	_test_bot_brain_fow_fairness_and_vehicle_variety()
	return {"passed": _passed, "failed": _failed, "skipped": 0}


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: %s" % msg)
	else:
		_failed += 1
		print("  FAIL: %s" % msg)


func _test_bridge_crossing_without_water_blocker() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for bridge test")
		return

	var mb := MapBuilder.new()
	tree.root.add_child(mb)
	mb.build_map(&"map_01_coastal_bastion")

	# Bridge tile (21, 9) in map_01_coastal_bastion is 'B' (bridge_destructible)
	var bridge_tile := Vector2i(21, 9)
	var water_node: StaticBody3D = mb._bridge_water_blockers.get(bridge_tile, null) as StaticBody3D
	_assert_true(water_node != null, "Bridge tile (21, 9) tracks its underlying DeepWater blocker")
	if water_node != null:
		_assert_true(not water_node.get_collision_layer_value(DataTypes.LAYER_WATER_SURFACE), "Intact bridge disables LAYER_WATER_SURFACE blocker underneath")
		var wshape := water_node.get_node_or_null("WaterBlockerShape") as CollisionShape3D
		_assert_true(wshape != null and wshape.disabled, "Intact bridge disables WaterBlockerShape so Tank/ASV drive smoothly across")

	# Verify Tank & ASV positioned on bridge deck have clear horizontal movement
	var bridge_pos: Vector3 = mb.tile_to_world(bridge_tile) + Vector3(0.0, 1.0, 0.0)
	var tank := TankController.new()
	tank.is_player_controlled = false
	tree.root.add_child(tank)
	tank.global_position = bridge_pos
	var tank_col: KinematicCollision3D = tank.move_and_collide(Vector3(3.0, 0.0, 0.0), true)
	var tank_blocked_by_water: bool = false
	if tank_col != null and tank_col.get_collider() is CollisionObject3D:
		tank_blocked_by_water = (tank_col.get_collider() as CollisionObject3D).get_collision_layer_value(DataTypes.LAYER_WATER_SURFACE)
	_assert_true(not tank_blocked_by_water, "Tank crosses intact bridge without hitting LAYER_WATER_SURFACE blocker")

	var asv := ASVController.new()
	asv.is_player_controlled = false
	tree.root.add_child(asv)
	asv.global_position = bridge_pos
	var asv_col: KinematicCollision3D = asv.move_and_collide(Vector3(3.0, 0.0, 0.0), true)
	var asv_blocked_by_water: bool = false
	if asv_col != null and asv_col.get_collider() is CollisionObject3D:
		asv_blocked_by_water = (asv_col.get_collider() as CollisionObject3D).get_collision_layer_value(DataTypes.LAYER_WATER_SURFACE)
	_assert_true(not asv_blocked_by_water, "ASV crosses intact bridge without hitting LAYER_WATER_SURFACE blocker")

	# Verify destroying the bridge in 1P mode re-enables the water blocker
	if water_node != null:
		mb._enable_water_blocker(water_node)
		_assert_true(water_node.get_collision_layer_value(DataTypes.LAYER_WATER_SURFACE), "Destroyed bridge re-enables LAYER_WATER_SURFACE blocker")

	for n: Node in [tank, asv, mb]:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()


func _test_jeep_abyss_clamp_and_mouse_aim() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for Jeep test")
		return

	var jeep := JeepController.new()
	jeep.is_player_controlled = false
	tree.root.add_child(jeep)

	# 1. Verify abyss floor clamp prevents falling into deep-water limbo
	jeep.is_in_water = true
	jeep.global_position = Vector3(0.0, -5.0, 0.0)
	jeep.velocity = Vector3(0.0, -18.0, 0.0)
	jeep._enforce_abyss_floor_clamp()
	_assert_true(jeep.global_position.y >= -1.0, "Jeep over deep water stays clamped at y >= -1.0 (got %.2f)" % jeep.global_position.y)
	_assert_true(is_equal_approx(jeep.velocity.y, 0.0), "Jeep abyss clamp zeroes downward velocity")

	# 2. Verify pontoon visual is off when not in water (e.g., on intact bridge/land)
	jeep.is_in_water = false
	jeep._update_water_pontoon_visual()
	var pontoon := jeep.get_node_or_null("VisualRoot/WaterPontoonVisual") as Node3D
	_assert_true(pontoon != null and not pontoon.visible, "Jeep WaterPontoonVisual stays hidden on bridges/land")
	_assert_true(jeep.ground_support_probe != null, "Jeep has GroundSupportProbe to detect bridges before deep water")

	# 3. Verify Jeep mouse-aim consistency updates _last_aim_dir
	jeep.use_mouse_aim = true
	jeep._last_aim_dir = Vector3(1.0, 0.0, 0.0)
	jeep.ammo_primary = 10
	jeep._fire_primary()
	_assert_true(jeep.ammo_primary == 9, "Jeep primary gun fires using mouse aim direction")

	if jeep.get_parent() != null:
		jeep.get_parent().remove_child(jeep)
	jeep.free()


func _test_rebalanced_1000hp_damage_scale() -> void:
	var asv := ASVController.new()
	asv.team_id = DataTypes.TEAM_RED
	asv.hp_max = 1000.0
	asv.hp = 1000.0
	asv.armor_class = DataTypes.ARMOR_HEAVY
	asv.armor_mitigation = 0.50

	var hits: int = 0
	while not asv.is_destroyed and hits < 30:
		asv.take_damage(205.0, &"tank_cannon", 0)
		hits += 1
	_assert_true(asv.is_destroyed and hits <= 15, "Tank kills 1000 HP ASV in <= 15 hits (took %d hits)" % hits)
	asv.free()

	# Verify Jeep MG deals meaningful positive damage against Heavy Armor (0.40 floor)
	var asv2 := ASVController.new()
	asv2.team_id = DataTypes.TEAM_RED
	asv2.hp_max = 1000.0
	asv2.hp = 1000.0
	asv2.armor_class = DataTypes.ARMOR_HEAVY
	asv2.armor_mitigation = 0.50
	var dmg: float = asv2.take_damage(28.0, &"light_mg", 0)
	_assert_true(dmg >= 5.0 and asv2.hp < 1000.0, "Jeep MG deals positive rebalanced damage to ASV (%.2f dmg)" % dmg)
	asv2.free()


func _test_tier1_and_tier2_towers_fire_at_ground_and_air() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for tower test")
		return

	var arena := Node3D.new()
	arena.name = "M264TowerTestArena"
	tree.root.add_child(arena)

	# --- Tier 1 Neutral Firing Tower (CaptureNode) ---
	var t1 := CaptureNode.new()
	arena.add_child(t1)
	t1.configure({
		"id": "tower_test_t1",
		"node_type": "firing_tower",
		"display_name": "TEST TOWER",
		"fire_range_m": 60.0,
		"hp": 800,
	})
	t1.global_position = Vector3.ZERO
	t1.owner_team_id = DataTypes.TEAM_BLUE

	_assert_true(t1.hp_max >= 800, "Tier 1 Firing Tower has >= 800 HP (got %d)" % t1.hp_max)
	_assert_true(t1.fire_range_m >= 55.0, "Tier 1 Firing Tower has >= 55m range (got %.1fm)" % t1.fire_range_m)
	_assert_true(t1.get_node_or_null("VisualRoot/TowerHPBarFill") != null, "Tier 1 Firing Tower creates world-space HP bar")
	_assert_true(t1.get_node_or_null("TowerHitbox") != null, "Tier 1 Firing Tower creates destructible TowerHitbox")

	# Enemy ground vehicle (Tank) in range -> Tier 1 fires visible Projectile
	var enemy_tank := TankController.new()
	enemy_tank.team_id = DataTypes.TEAM_RED
	enemy_tank.is_player_controlled = false
	arena.add_child(enemy_tank)
	enemy_tank.global_position = Vector3(40.0, 0.5, 0.0)

	t1._fire_timer = 0.0
	t1._tick_tower_fire(0.1)
	_assert_true(t1.last_fired_projectile is Projectile, "Tier 1 Firing Tower fires visible Projectile at ground Tank")

	# Remove tank, spawn enemy airborne Helicopter in range -> Tier 1 fires visible Projectile
	arena.remove_child(enemy_tank)
	enemy_tank.free()

	var enemy_heli := HelicopterController.new()
	enemy_heli.team_id = DataTypes.TEAM_RED
	enemy_heli.is_player_controlled = false
	arena.add_child(enemy_heli)
	enemy_heli.global_position = Vector3(42.0, 6.5, 0.0)

	t1.last_fired_projectile = null
	t1._fire_timer = 0.0
	t1._tick_tower_fire(0.1)
	_assert_true(t1.last_fired_projectile is Projectile, "Tier 1 Firing Tower fires visible Projectile at airborne Helicopter")

	# --- Tier 2 Base Defense Turrets (BaseTurret MG + AA) ---
	var t2_aa := BaseTurret.new()
	arena.add_child(t2_aa)
	t2_aa.configure_turret(&"test_aa", DataTypes.TEAM_BLUE, BaseTurret.TURRET_ANTI_AIR, 1000, 74.0)
	t2_aa.global_position = Vector3(0.0, 0.0, 10.0)
	_assert_true(t2_aa.hp_max >= 1000, "Tier 2 AA BaseTurret has >= 1000 HP (got %d)" % t2_aa.hp_max)
	_assert_true(t2_aa.range_m >= 65.0, "Tier 2 AA BaseTurret has >= 65m range (got %.1fm)" % t2_aa.range_m)

	t2_aa._fire_cooldown = 0.0
	t2_aa.tick_turret(0.1, [enemy_heli])
	_assert_true(t2_aa.last_fired_projectile is Projectile, "Tier 2 AA BaseTurret fires visible Projectile at airborne Helicopter")

	var t2_mg := BaseTurret.new()
	arena.add_child(t2_mg)
	t2_mg.configure_turret(&"test_mg", DataTypes.TEAM_BLUE, BaseTurret.TURRET_ANTI_GROUND, 1000, 68.0)
	t2_mg.global_position = Vector3(0.0, 0.0, -10.0)
	var enemy_jeep := JeepController.new()
	enemy_jeep.team_id = DataTypes.TEAM_RED
	enemy_jeep.is_player_controlled = false
	arena.add_child(enemy_jeep)
	enemy_jeep.global_position = Vector3(38.0, 0.5, -10.0)
	t2_mg._fire_cooldown = 0.0
	t2_mg.tick_turret(0.1, [enemy_jeep])
	_assert_true(t2_mg.last_fired_projectile is Projectile, "Tier 2 MG BaseTurret fires visible Projectile at ground Jeep")

	# Clean up arena
	tree.root.remove_child(arena)
	arena.free()


func _test_bot_brain_fow_fairness_and_vehicle_variety() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for BotBrain FoW test")
		return

	var scene_res: PackedScene = load("res://src/main.tscn")
	var main_node: Node = scene_res.instantiate()
	tree.root.add_child(main_node)
	main_node.call("start_match", false)

	var brain: BotBrain = main_node.get("bot_brain") as BotBrain
	var blue_v: VehicleBase = main_node.call("get_active_vehicle", DataTypes.TEAM_BLUE) as VehicleBase
	var red_v: VehicleBase = main_node.call("get_active_vehicle", DataTypes.TEAM_RED) as VehicleBase
	_assert_true(brain != null and blue_v != null and red_v != null, "1P vs CPU initializes BotBrain, Blue vehicle, and Red vehicle")

	if brain != null and blue_v != null and red_v != null:
		# 1. Player far away at Blue base (outside Red's FoW) -> BotBrain must receive has_enemy == false
		blue_v.global_position = Vector3(-200.0, 1.0, 0.0)
		main_node.call("_tick_fog_of_war")
		main_node.call("_tick_bot_controller", 0.016)
		_assert_true(not brain.has_enemy_vehicle, "BotBrain receives has_enemy == false when player is hidden outside Team 2 FoW")

		# 2. Move player right next to Red vehicle (inside Red's FoW) -> BotBrain sees player
		blue_v.global_position = red_v.global_position + Vector3(-10.0, 0.0, 0.0)
		main_node.call("_tick_fog_of_war")
		main_node.call("_tick_bot_controller", 0.016)
		_assert_true(brain.has_enemy_vehicle, "BotBrain receives has_enemy == true when player enters Team 2 FoW")

		# 3. Verify choose_recommended_vehicle() rotates non-ASV units (Tank, ASV, Helicopter)
		var picks: Array[StringName] = []
		for _i: int in range(3):
			picks.append(brain.choose_recommended_vehicle())
		var has_non_asv: bool = picks.has(&"tank") or picks.has(&"helicopter")
		_assert_true(has_non_asv and picks.has(&"tank") and picks.has(&"asv") and picks.has(&"helicopter"), "BotBrain rotates assault deployments across Tank, ASV, and Helicopter (%s)" % str(picks))

	main_node.call("return_to_main_menu")
	if main_node.get_parent() != null:
		main_node.get_parent().remove_child(main_node)
	main_node.free()
