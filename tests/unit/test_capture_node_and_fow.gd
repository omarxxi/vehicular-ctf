extends RefCounted
## Milestone 2.5 unit tests covering:
## - vision_radius schema & vehicle fuel burn bounds (150-240s active, 0 idle drain)
## - VehicleBase idle & ResupplyBay fuel halt
## - CaptureNode 25.0s uncontested hold, contest pause, Radar (48m) & Tower (30m) vision
## - FogOfWarManager per-team visibility hiding
## - AnnouncerService FIFO queue & cooldowns
## - Required M2.5 audio_manifest.json keys (unit_lost_laugh + 7 classical war .ogg tracks)

var _passed: int = 0
var _failed: int = 0
var _skipped: int = 0


func run() -> Dictionary:
	print("[SUITE] unit/test_capture_node_and_fow.gd")
	_test_vehicle_vision_and_fuel_bounds()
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


func _test_vehicle_vision_and_fuel_bounds() -> void:
	var expected_vision: Dictionary = {
		"jeep": 34.0,
		"helicopter": 30.0,
		"tank": 24.0,
		"asv": 18.0,
	}
	for vid: String in expected_vision.keys():
		var path: String = "res://data/vehicles/%s.json" % vid
		var text: String = FileAccess.get_file_as_string(path)
		var json := JSON.new()
		_assert_true(json.parse(text) == OK and json.data is Dictionary, "%s.json parses cleanly" % vid)
		var d: Dictionary = json.data
		var vr: float = float(d.get("vision_radius", 0.0))
		_assert_true(is_equal_approx(vr, float(expected_vision[vid])), "%s vision_radius == %.1fm" % [vid, float(expected_vision[vid])])

		var fuel_max: float = float(d.get("fuel_max", 0.0))
		var drain_move: float = float(d.get("fuel_drain_move_per_sec", 0.0))
		var drain_idle: float = float(d.get("fuel_drain_idle_per_sec", -1.0))
		var endurance: float = fuel_max / maxf(drain_move, 0.0001)
		_assert_true(endurance >= 150.0 and endurance <= 240.0, "%s active fuel endurance %.1fs in [150, 240]s" % [vid, endurance])
		_assert_true(is_equal_approx(drain_idle, 0.0), "%s idle fuel drain == 0.0" % vid)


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

	# Idle: zero fuel drain
	jeep._update_fuel(10.0, Vector2.ZERO)
	_assert_true(is_equal_approx(jeep.fuel, 180.0), "VehicleBase stops draining fuel while idle")

	# Moving: drains strictly by drain_rate * delta
	jeep._update_fuel(5.0, Vector2(0.0, 1.0))
	_assert_true(is_equal_approx(jeep.fuel, 175.0), "VehicleBase drains fuel * delta when actively moving")

	# Parked on ResupplyBay: zero drain even with move input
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

	# Hold uncontested for 10s
	radar.step_capture(10.0, [DataTypes.TEAM_BLUE])
	_assert_true(is_equal_approx(radar.capture_progress_sec, 10.0), "10s uncontested Blue hold sets progress to 10s")
	_assert_true(radar.owner_team_id == DataTypes.TEAM_NEUTRAL, "Node not yet captured at 10s / 25s")

	# Contest (Blue + Red together) pauses progress
	radar.step_capture(5.0, [DataTypes.TEAM_BLUE, DataTypes.TEAM_RED])
	_assert_true(radar.is_contested, "Presence of both teams marks CaptureNode contested")
	_assert_true(is_equal_approx(radar.capture_progress_sec, 10.0), "Contested CaptureNode pauses progress at 10s")

	# Resume uncontested for remaining 15s -> captured!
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
		"voice_radar_captured",
		"voice_tower_captured",
	]:
		_assert_true(entries.has(key), "audio_manifest.json contains M2.5 key '%s'" % key)
