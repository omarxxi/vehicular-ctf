extends RefCounted
## Milestone 2.5 unit tests covering:
## - 1000 HP scale, armor_percent, vision_radius, and fuel endurance bounds (150-240s, 0 idle)
## - Weapon-vs-target damage matrix math (VehicleBase.compute_effective_damage)
## - 1200 HP Flag Building gating FlagController.try_pickup
## - Jeep water float speed multiplier (0.30) and WaterPontoonVisual toggle
## - 1P vs 2P Split-Screen bridge destructibility (DestructibleStructure.is_invulnerable)
## - VehicleBase idle & ResupplyBay fuel halt
## - CaptureNode 25.0s uncontested hold, contest pause, Radar (48m) & Tower (30m) vision
## - FogOfWarManager per-team visibility hiding
## - AnnouncerService FIFO queue & cooldowns
## - Required M2.5 audio_manifest.json keys

var _passed: int = 0
var _failed: int = 0
var _skipped: int = 0


func run() -> Dictionary:
	print("[SUITE] unit/test_capture_node_and_fow.gd")
	_test_vehicle_1000hp_vision_and_fuel_bounds()
	_test_weapon_damage_matrix_math()
	_test_flag_building_1200hp_gate()
	_test_jeep_water_float_multiplier()
	_test_bridge_invulnerability_in_2p()
	_test_vehicle_idle_and_bay_fuel_halt()
	_test_capture_node_25s_and_contest()
	_test_fog_of_war_visibility()
	_test_announcer_fifo_and_cooldown()
	_test_m25_audio_manifest_keys()
	return {"passed": _passed, "failed": _failed, "skipped": _skipped}


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("  PASS: %s" % label)
	else:
		_failed += 1
		print("  FAIL: %s" % label)


func _test_vehicle_1000hp_vision_and_fuel_bounds() -> void:
	var expected: Dictionary = {
		"jeep": {"hp": 180, "armor": 0.05, "vision": 34.0, "water": 0.30},
		"helicopter": {"hp": 220, "armor": 0.10, "vision": 30.0, "water": 0.0},
		"tank": {"hp": 750, "armor": 0.35, "vision": 24.0, "water": 0.0},
		"asv": {"hp": 1000, "armor": 0.50, "vision": 18.0, "water": 0.0},
	}
	for vid: String in expected.keys():
		var path: String = "res://data/vehicles/%s.json" % vid
		var text: String = FileAccess.get_file_as_string(path)
		var json := JSON.new()
		_assert_true(json.parse(text) == OK and json.data is Dictionary, "%s.json parses cleanly" % vid)
		var d: Dictionary = json.data
		var exp: Dictionary = expected[vid]

		_assert_true(int(d.get("hp", 0)) == int(exp["hp"]), "%s HP == %d (1000 HP scale)" % [vid, int(exp["hp"])])
		_assert_true(is_equal_approx(float(d.get("armor_percent", -1.0)), float(exp["armor"])), "%s armor_percent == %.2f" % [vid, float(exp["armor"])])
		_assert_true(is_equal_approx(float(d.get("vision_radius", 0.0)), float(exp["vision"])), "%s vision_radius == %.1fm" % [vid, float(exp["vision"])])
		_assert_true(is_equal_approx(float(d.get("water_speed_multiplier", 0.0)), float(exp["water"])), "%s water_speed_multiplier == %.2f" % [vid, float(exp["water"])])

		var fuel_max: float = float(d.get("fuel_max", 0.0))
		var drain_move: float = float(d.get("fuel_drain_move_per_sec", 0.0))
		var drain_idle: float = float(d.get("fuel_drain_idle_per_sec", -1.0))
		var endurance: float = fuel_max / maxf(drain_move, 0.0001)
		_assert_true(endurance >= 150.0 and endurance <= 240.0, "%s active fuel endurance %.1fs in [150, 240]s" % [vid, endurance])
		_assert_true(is_equal_approx(drain_idle, 0.0), "%s idle fuel drain == 0.0" % vid)


func _test_weapon_damage_matrix_math() -> void:
	# Tank cannon (100 base) vs ASV (heavy, 0.75 mult, 50% armor) = 100 * 0.75 * 0.50 = 37.5
	var dmg_asv: float = VehicleBase.compute_effective_damage(100.0, &"tank_cannon", DataTypes.ARMOR_HEAVY, 0.50)
	_assert_true(is_equal_approx(dmg_asv, 37.5), "Tank cannon vs ASV (50% armor) == 37.5")

	# Tank cannon (100 base) vs Jeep (fragile, 1.25 mult, 5% armor) = 100 * 1.25 * 0.95 = 118.75
	var dmg_jeep: float = VehicleBase.compute_effective_damage(100.0, &"tank_cannon", DataTypes.ARMOR_FRAGILE, 0.05)
	_assert_true(is_equal_approx(dmg_jeep, 118.75), "Tank cannon vs Jeep (5% armor) == 118.75")

	# Landmine vs Helicopter (airborne light, 0.0 mult) = 0.0
	var dmg_heli: float = VehicleBase.compute_effective_damage(100.0, &"landmine", DataTypes.ARMOR_LIGHT, 0.10)
	_assert_true(is_equal_approx(dmg_heli, 0.0), "Landmine vs airborne Helicopter == 0.0")


func _test_flag_building_1200hp_gate() -> void:
	var map_text: String = FileAccess.get_file_as_string("res://data/maps/map_01_coastal_bastion.json")
	var json := JSON.new()
	_assert_true(json.parse(map_text) == OK and json.data is Dictionary, "map_01_coastal_bastion.json parses cleanly")
	var vaults: Array = (json.data as Dictionary).get("flag_vaults", [])
	_assert_true(vaults.size() == 2, "Map defines 2 Flag Buildings")
	for fv: Variant in vaults:
		if fv is Dictionary:
			_assert_true(int((fv as Dictionary).get("vault_door_hp", 0)) == 1200, "Flag Building HP == 1200")

	var building := DestructibleStructure.new()
	building.configure(&"red_flag_building", &"vault_door", DataTypes.TEAM_RED, 1200, false)
	var flag := FlagController.new()
	flag.configure(DataTypes.TEAM_RED, Vector3.ZERO, building)

	var jeep := JeepController.new()
	jeep.team_id = DataTypes.TEAM_BLUE
	jeep.can_carry_flag = true

	# Blocked while 1200 HP Flag Building is intact
	_assert_true(not flag.try_pickup(jeep), "Jeep cannot pick up flag while 1200 HP Flag Building is intact")

	# Destroy Flag Building with ASV 2.5x multiplier (480 base * 2.5 = 1200)
	building.apply_damage(480.0, 2.5)
	_assert_true(building.is_destroyed, "1200 HP Flag Building destroyed after 1200 effective damage")
	_assert_true(flag.try_pickup(jeep), "Jeep picks up flag immediately once Flag Building is destroyed")

	jeep.free()
	flag.free()
	building.free()


func _test_jeep_water_float_multiplier() -> void:
	var jeep := JeepController.new()
	jeep.load_vehicle_data(&"jeep")
	jeep.water_speed_multiplier = 0.30
	jeep.stats.speed = 24.0

	jeep.set_in_water(false)
	_assert_true(is_equal_approx(jeep.get_effective_max_speed(), 24.0), "Jeep land speed == 24.0 m/s")

	jeep.set_in_water(true)
	_assert_true(is_equal_approx(jeep.get_effective_max_speed(), 7.2), "Jeep water float speed == 7.2 m/s (0.30x)")
	jeep.free()


func _test_bridge_invulnerability_in_2p() -> void:
	var bridge := DestructibleStructure.new()
	bridge.configure(&"north_bridge", &"bridge_destructible", DataTypes.TEAM_NEUTRAL, 350, false)

	# 2P Split-Screen: invulnerable
	bridge.is_invulnerable = true
	var dealt_2p: float = bridge.apply_damage(500.0, 2.5)
	_assert_true(is_equal_approx(dealt_2p, 0.0) and not bridge.is_destroyed, "Bridge ignores damage in 2P Split-Screen mode")

	# 1P vs CPU: destructible
	bridge.is_invulnerable = false
	var dealt_1p: float = bridge.apply_damage(200.0, 2.5)
	_assert_true(dealt_1p > 0.0 and bridge.is_destroyed, "Bridge takes damage and destroys in 1P vs CPU mode")
	bridge.free()


func _test_vehicle_idle_and_bay_fuel_halt() -> void:
	var jeep := JeepController.new()
	var stats := DataTypes.VehicleData.new()
	stats.id = &"jeep"
	stats.fuel_max = 180.0
	stats.fuel_drain_move_per_sec = 1.0
	stats.fuel_drain_idle_per_sec = 0.0
	stats.vision_radius = 34.0
	jeep.stats = stats
	jeep.fuel_max = 180.0
	jeep.fuel = 180.0

	jeep._update_fuel(10.0, Vector2.ZERO)
	_assert_true(is_equal_approx(jeep.fuel, 180.0), "VehicleBase stops draining fuel while idle")

	jeep._update_fuel(5.0, Vector2(0.0, 1.0))
	_assert_true(is_equal_approx(jeep.fuel, 175.0), "VehicleBase drains fuel * delta when actively moving")

	jeep.is_on_resupply_bay = true
	jeep._update_fuel(5.0, Vector2(0.0, 1.0))
	_assert_true(is_equal_approx(jeep.fuel, 175.0), "VehicleBase halts fuel drain while on ResupplyBay")
	jeep.free()


func _test_capture_node_25s_and_contest() -> void:
	var radar := CaptureNode.new()
	radar.configure({
		"id": "radar_center",
		"node_type": "radar",
		"capture_duration_sec": 25.0,
		"vision_radius_m": 48.0,
	})
	_assert_true(radar.owner_team_id == DataTypes.TEAM_NEUTRAL, "CaptureNode starts neutral")
	_assert_true(is_equal_approx(radar.get_effective_vision_radius(), 0.0), "Neutral Radar grants 0m vision before capture")

	radar.step_capture(10.0, [DataTypes.TEAM_BLUE])
	_assert_true(is_equal_approx(radar.capture_progress_sec, 10.0), "10s uncontested Blue hold sets progress to 10s")
	_assert_true(radar.owner_team_id == DataTypes.TEAM_NEUTRAL, "Node not yet captured at 10s / 25s")

	radar.step_capture(5.0, [DataTypes.TEAM_BLUE, DataTypes.TEAM_RED])
	_assert_true(radar.is_contested, "Presence of both teams marks CaptureNode contested")
	_assert_true(is_equal_approx(radar.capture_progress_sec, 10.0), "Contested CaptureNode pauses progress at 10s")

	radar.step_capture(15.0, [DataTypes.TEAM_BLUE])
	_assert_true(not radar.is_contested, "Uncontested hold clears contested state")
	_assert_true(radar.owner_team_id == DataTypes.TEAM_BLUE, "25.0s total uncontested hold captures Radar for Blue")
	_assert_true(is_equal_approx(radar.get_effective_vision_radius(), 48.0), "Captured Radar grants 48.0m vision radius")
	radar.free()

	var tower := CaptureNode.new()
	tower.configure({"id": "tower_north", "node_type": "firing_tower"})
	tower.step_capture(25.0, [DataTypes.TEAM_RED])
	_assert_true(tower.owner_team_id == DataTypes.TEAM_RED, "25.0s hold captures Firing Tower for Red")
	_assert_true(is_equal_approx(tower.get_effective_vision_radius(), 30.0), "Captured Firing Tower grants 30.0m vision radius")
	tower.free()


func _test_fog_of_war_visibility() -> void:
	var fow := FogOfWarManager.new()
	fow.configure(Rect2(0.0, 0.0, 480.0, 320.0), DataTypes.TEAM_BLUE, false)
	fow.add_vision_source(DataTypes.TEAM_BLUE, Vector3(100.0, 0.0, 100.0), 34.0)

	_assert_true(fow.is_point_visible_to_team(DataTypes.TEAM_BLUE, Vector3(120.0, 0.0, 100.0)), "Point within 34m Jeep vision is visible")
	_assert_true(not fow.is_point_visible_to_team(DataTypes.TEAM_BLUE, Vector3(200.0, 0.0, 100.0)), "Point outside 34m Jeep vision is hidden by FoW")
	fow.free()


func _test_announcer_fifo_and_cooldown() -> void:
	var svc := AnnouncerService.new()
	var ok1: bool = svc.enqueue_callout(&"voice_radar_captured", "[COMMAND] CENTRAL RADAR SECURED", 4.0)
	var dup: bool = svc.enqueue_callout(&"voice_radar_captured", "[COMMAND] DUPLICATE", 4.0)
	var ok2: bool = svc.enqueue_callout(&"voice_flag_stolen", "[COMMAND] FLAG STOLEN", 4.0)
	_assert_true(ok1, "First announcer callout enqueued")
	_assert_true(not dup, "Duplicate callout rejected during cooldown")
	_assert_true(ok2 and svc.get_queue_size() == 1, "Second distinct callout queued non-overlapping in FIFO")
	svc.free()


func _test_m25_audio_manifest_keys() -> void:
	var text: String = FileAccess.get_file_as_string("res://data/audio_manifest.json")
	var json := JSON.new()
	_assert_true(json.parse(text) == OK and json.data is Dictionary, "audio_manifest.json parses cleanly")
	var entries: Dictionary = (json.data as Dictionary).get("entries", {})
	for key: String in [
		"unit_lost_laugh",
		"music_menu",
		"music_jeep_chase",
		"music_tank_march",
		"music_asv_siege",
		"music_heli_raid",
		"music_flag_carrier",
		"music_overtime",
		"voice_flag_building_destroyed",
		"voice_radar_captured",
		"voice_tower_captured",
	]:
		_assert_true(entries.has(key), "audio_manifest.json contains M2.5 key '%s'" % key)
