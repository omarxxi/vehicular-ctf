extends RefCounted
## Milestone 3 (Living Battlefield — v0.3.0) Headless Integration Tests.
## Verifies:
## 1. All 5 infantry archetypes load from data/infantry.json and deal positive projectile damage.
## 2. Ejected DriverUnit has hp==1, can_capture_nodes==true, can_enter_bay==true, and is rejected by FlagController.
## 3. Destroyed structures spawn non-blocking rubble mounds traversable by ground vehicles.
## 4. Night headlights and WeatherManager (CLEAR/RAIN/WINDY) preserve quality-invariant gameplay modifiers.
## 5. map_02_canyon_run.json loads cleanly in MapBuilder with bases, Flag Buildings, towers, shallow water, and infantry.

var _passed: int = 0
var _failed: int = 0


func run() -> Dictionary:
	print("--- [Integration] Milestone 3: Living Battlefield (v0.3.0) ---")
	_test_infantry_archetypes_and_combat()
	_test_driver_1hp_bailout_and_flag_rejection()
	_test_destructible_rubble_mounds_non_blocking()
	_test_night_headlights_and_weather_fairness()
	_test_map_02_canyon_run_loads_cleanly()
	return {"passed": _passed, "failed": _failed, "skipped": 0}


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: %s" % msg)
	else:
		_failed += 1
		print("  FAIL: %s" % msg)


func _test_infantry_archetypes_and_combat() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for infantry test")
		return

	var specs: Dictionary = InfantryUnit.load_all_archetypes()
	_assert_true(specs.size() >= 5, "data/infantry.json loads all 5 infantry archetypes (found %d)" % specs.size())

	var arena := Node3D.new()
	arena.name = "M3InfantryArena"
	tree.root.add_child(arena)

	var enemy_tank := TankController.new()
	enemy_tank.team_id = DataTypes.TEAM_RED
	enemy_tank.is_player_controlled = false
	arena.add_child(enemy_tank)
	enemy_tank.hp_max = 750.0
	enemy_tank.hp = 750.0
	enemy_tank.global_position = Vector3(20.0, 1.0, 0.0)

	var enemy_heli := HelicopterController.new()
	enemy_heli.team_id = DataTypes.TEAM_RED
	enemy_heli.is_player_controlled = false
	arena.add_child(enemy_heli)
	enemy_heli.hp_max = 220.0
	enemy_heli.hp = 220.0
	enemy_heli.global_position = Vector3(22.0, 6.5, 0.0)

	for arch: StringName in InfantryUnit.VALID_ARCHETYPES:
		var unit := InfantryUnit.new()
		arena.add_child(unit)
		unit.configure(arch, DataTypes.TEAM_BLUE, Vector3.ZERO)
		_assert_true(unit.hp_max > 0.0 and unit.damage_per_shot > 0.0, "Infantry archetype '%s' loads valid HP (%.0f) and damage (%.1f)" % [String(arch), unit.hp_max, unit.damage_per_shot])
		var target: Node3D = enemy_heli if arch == &"aa_trooper" else enemy_tank
		var hp_before: float = float(target.get("hp"))
		var proj: Projectile = unit.fire_at_target(target)
		_assert_true(proj != null, "Infantry '%s' spawns valid Projectile" % String(arch))
		if proj != null:
			if arch == &"aa_trooper":
				_assert_true(proj.homing_target == enemy_heli, "aa_trooper fires homing AA projectile locked onto Helicopter")
			else:
				_assert_true(is_equal_approx(proj.global_position.y, 1.2), "Ground infantry '%s' fires on flat combat plane y=1.2m" % String(arch))
			proj._handle_hit(target)
			_assert_true(float(target.get("hp")) < hp_before, "Infantry '%s' deals positive damage to target" % String(arch))
		arena.remove_child(unit)
		unit.free()

	tree.root.remove_child(arena)
	arena.free()


func _test_driver_1hp_bailout_and_flag_rejection() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for driver test")
		return

	var arena := Node3D.new()
	arena.name = "M3DriverArena"
	tree.root.add_child(arena)

	var drv := DriverUnit.new()
	drv.is_player_controlled = false
	arena.add_child(drv)
	drv.configure(0, DataTypes.TEAM_BLUE, &"tank", Vector3.ZERO)

	_assert_true(is_equal_approx(drv.hp, 1.0) and is_equal_approx(drv.hp_max, 1.0), "Ejected DriverUnit has strictly 1 HP")
	_assert_true(drv.can_capture_nodes, "Ejected DriverUnit has can_capture_nodes == true")
	_assert_true(drv.can_enter_bay, "Ejected DriverUnit has can_enter_bay == true")
	_assert_true(not drv.can_carry_flag, "Ejected DriverUnit has can_carry_flag == false")

	# FlagController MUST reject DriverUnit even when the enemy Flag Building is destroyed
	var flag := FlagController.new()
	arena.add_child(flag)
	flag.configure(DataTypes.TEAM_RED, Vector3.ZERO, null)
	flag.vault_door_intact = false
	_assert_true(not flag.try_pickup(drv), "FlagController explicitly rejects ejected DriverUnit (Jeep only)")

	# Any hit kills the 1-HP DriverUnit immediately
	drv.take_damage(1.0, &"light_mg", 99)
	_assert_true(drv.is_destroyed and is_equal_approx(drv.hp, 0.0), "Single hit destroys 1-HP DriverUnit immediately")

	tree.root.remove_child(arena)
	arena.free()


func _test_destructible_rubble_mounds_non_blocking() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for rubble test")
		return

	var arena := Node3D.new()
	arena.name = "M3RubbleArena"
	tree.root.add_child(arena)

	var wall := DestructibleStructure.new()
	wall.configure(&"test_wall_rubble", &"wall_destructible", DataTypes.TEAM_NEUTRAL, 200, false)
	wall.collision_layer = 0
	wall.set_collision_layer_value(DataTypes.LAYER_WALLS_STRUCTURES, true)
	arena.add_child(wall)
	wall.global_position = Vector3(10.0, 2.0, 0.0)

	wall.apply_damage(250.0)
	_assert_true(wall.is_destroyed, "Destructible wall reaches destroyed state at 0 HP")
	_assert_true(wall.spawned_rubble_mound is Area3D, "Destroyed wall spawns low-profile RubbleMound Area3D")
	if wall.spawned_rubble_mound != null:
		_assert_true(not wall.spawned_rubble_mound.get_collision_layer_value(DataTypes.LAYER_WALLS_STRUCTURES), "Rubble mound has zero solid WALLS_STRUCTURES collision (never blocks corridors)")

	# Ground vehicle traverses freely across the destroyed wall tile
	var tank := TankController.new()
	tank.is_player_controlled = false
	arena.add_child(tank)
	tank.global_position = Vector3(6.0, 1.0, 0.0)
	var col: KinematicCollision3D = tank.move_and_collide(Vector3(8.0, 0.0, 0.0), true)
	_assert_true(col == null, "Tank traverses freely across destroyed wall rubble mound without blocking")

	tree.root.remove_child(arena)
	arena.free()


func _test_night_headlights_and_weather_fairness() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for weather/headlights test")
		return

	var arena := Node3D.new()
	arena.name = "M3WeatherArena"
	tree.root.add_child(arena)

	# 1. Night headlights toggle & vision radius bonus
	var jeep := JeepController.new()
	jeep.is_player_controlled = false
	arena.add_child(jeep)
	jeep.set_headlights(false)
	var night_off_vis: float = jeep.get_effective_vision_radius(1.0, true)
	jeep.toggle_headlights()
	var night_on_vis: float = jeep.get_effective_vision_radius(1.0, true)
	_assert_true(jeep.headlights_enabled and jeep.headlight_spot != null and jeep.headlight_spot.visible, "Vehicle toggle_headlights() enables forward SpotLight3D")
	_assert_true(night_on_vis > night_off_vis + 5.0, "Night headlights ON extends vision radius (%.1fm vs %.1fm)" % [night_on_vis, night_off_vis])

	# 2. WeatherManager presets & quality-tier fairness invariance
	var wm := WeatherManager.new()
	arena.add_child(wm)
	var cam := Camera3D.new()
	arena.add_child(cam)
	wm.attach_camera_particles(cam)

	wm.configure(WeatherManager.WEATHER_RAIN, LightingManager.QUALITY_LOW, &"coastal", null)
	var rain_low_vis: float = wm.get_vision_radius_multiplier()
	var rain_low_budget: int = wm.get_particle_budget_for_quality(LightingManager.QUALITY_LOW)

	wm.apply_quality_tier(LightingManager.QUALITY_MEDIUM)
	var rain_med_vis: float = wm.get_vision_radius_multiplier()
	var rain_med_budget: int = wm.get_particle_budget_for_quality(LightingManager.QUALITY_MEDIUM)

	wm.apply_quality_tier(LightingManager.QUALITY_HIGH)
	var rain_high_vis: float = wm.get_vision_radius_multiplier()
	var rain_high_budget: int = wm.get_particle_budget_for_quality(LightingManager.QUALITY_HIGH)

	_assert_true(is_equal_approx(rain_low_vis, rain_med_vis) and is_equal_approx(rain_med_vis, rain_high_vis) and rain_med_vis < 1.0, "RAIN vision multiplier is identical across Low/Medium/High (%.2f)" % rain_med_vis)
	_assert_true(wm.uses_droplet_rain_overlay() and rain_low_budget == 0 and rain_med_budget == 0 and rain_high_budget == 0, "RAIN uses lightweight droplet overlay with zero intrusive 3D streaks")

	wm.apply_weather(WeatherManager.WEATHER_WINDY)
	var drift: Vector3 = wm.get_helicopter_wind_drift()
	_assert_true(drift.length() > 1.0, "WINDY preset applies gentle air drift vector to Helicopter")
	_assert_true(wm.get_particle_budget_for_quality(LightingManager.QUALITY_HIGH) <= 40, "WINDY 3D streak budget is subtle (<= 40)")

	wm.apply_weather(WeatherManager.WEATHER_CLEAR)
	_assert_true(is_equal_approx(wm.get_vision_radius_multiplier(), 1.0) and wm.get_helicopter_wind_drift() == Vector3.ZERO, "CLEAR preset restores 1.0x vision and zero wind drift")

	tree.root.remove_child(arena)
	arena.free()


func _test_map_02_canyon_run_loads_cleanly() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for map_02 test")
		return

	var mb := MapBuilder.new()
	tree.root.add_child(mb)
	var root_node: Node3D = mb.build_map(&"map_02_canyon_run")

	_assert_true(root_node != null and mb.current_map_data != null, "map_02_canyon_run builds cleanly in MapBuilder")
	if mb.current_map_data != null:
		_assert_true(mb.current_map_data.biome == &"desert", "map_02_canyon_run uses desert biome")
		_assert_true(mb.flags.size() == 2, "map_02_canyon_run builds 2 team FlagControllers")
		_assert_true(mb.turrets.size() >= 6, "map_02_canyon_run builds >= 6 Tier-2 base defense turrets (got %d)" % mb.turrets.size())
		_assert_true(mb.capture_nodes.size() == 3, "map_02_canyon_run builds 3 neutral objectives (Radar + 2 Tier-1 Towers)")
		_assert_true(mb.infantry_units.size() >= 8, "map_02_canyon_run spawns >= 8 perimeter infantry units (got %d)" % mb.infantry_units.size())
		var shallow: Node = mb.map_root.find_child("ShallowWater_24_15", true, false)
		_assert_true(shallow != null, "map_02_canyon_run includes shallow_water ford tiles")

	tree.root.remove_child(mb)
	mb.free()
