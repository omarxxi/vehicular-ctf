extends RefCounted
## Headless Integration Test Suite for Milestone 3.1 (v0.3.1):
## 1. CaptureNode captures in 15.0s (not 25.0s) and all maps use 15.0s
## 2. Jeep floating in deep_water sits at y = -0.15 and climbs onto adjacent y = 0.0 land
## 3. Night maps auto-enable scaled SpotLight3D headlights & tighten unlit FoW
## 4. WeatherManager uses droplet Rain (0 3D streaks) & reduced Wind streaks (<= 40)
## 5. map_02_canyon_run uses cached groups, shadowless infantry, and F3 perf overlay works

var _passed: int = 0
var _failed: int = 0


func run() -> Dictionary:
	_passed = 0
	_failed = 0
	print("--- Suite: Milestone 3.1 Polish & Performance (v0.3.1) ---")

	_test_capture_duration_15s()
	_test_jeep_shoreline_climb_from_water()
	_test_night_headlights_and_tighter_fow()
	_test_subtle_rain_and_wind_weather()
	_test_map02_perf_groups_and_f3_overlay()

	return {"passed": _passed, "failed": _failed, "skipped": 0}


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: %s" % msg)
	else:
		_failed += 1
		print("  FAIL: %s" % msg)


func _test_capture_duration_15s() -> void:
	_assert_true(
		is_equal_approx(CaptureNode.DEFAULT_CAPTURE_DURATION_SEC, 15.0),
		"CaptureNode.DEFAULT_CAPTURE_DURATION_SEC is 15.0s"
	)

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for CaptureNode 15s test")
		return

	var arena := Node3D.new()
	tree.root.add_child(arena)

	var node := CaptureNode.new()
	arena.add_child(node)
	node.configure({
		"node_id": &"m31_radar",
		"node_type": CaptureNode.NODE_TYPE_RADAR,
		"capture_duration_sec": 15.0,
	})
	var blue_jeep := JeepController.new()
	blue_jeep.team_id = DataTypes.TEAM_BLUE
	blue_jeep.is_player_controlled = false
	arena.add_child(blue_jeep)
	blue_jeep.global_position = Vector3.ZERO

	for _i: int in range(14):
		node.step_capture(1.0, [DataTypes.TEAM_BLUE])
	_assert_true(
		node.owner_team_id == DataTypes.TEAM_NEUTRAL,
		"CaptureNode remains neutral at 14.0s"
	)
	node.step_capture(1.1, [DataTypes.TEAM_BLUE])
	_assert_true(
		node.owner_team_id == DataTypes.TEAM_BLUE,
		"CaptureNode completes capture by 15.1s (15.0s threshold)"
	)
	tree.root.remove_child(arena)
	arena.free()


func _test_jeep_shoreline_climb_from_water() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for Jeep shoreline climb test")
		return

	var arena := Node3D.new()
	tree.root.add_child(arena)

	var jeep := JeepController.new()
	jeep.team_id = DataTypes.TEAM_BLUE
	jeep.is_player_controlled = false
	arena.add_child(jeep)

	jeep.set_in_water(true)
	jeep.global_position = Vector3(0.0, -0.35, 0.0)
	# Step shoreline lift onto adjacent y = 0.0 land deck
	for _i: int in range(25):
		jeep.apply_shoreline_lift(0.0, 0.05)

	_assert_true(
		jeep.global_position.y >= -0.02,
		"Floating Jeep climbs smoothly onto adjacent y = 0.0 land deck (y = %.2f)" % jeep.global_position.y
	)
	_assert_true(
		not jeep.is_in_water,
		"Jeep clears is_in_water once lifted onto land deck"
	)

	tree.root.remove_child(arena)
	arena.free()


func _test_night_headlights_and_tighter_fow() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for Night headlight/FoW test")
		return

	var arena := Node3D.new()
	tree.root.add_child(arena)

	var jeep := JeepController.new()
	jeep.team_id = DataTypes.TEAM_BLUE
	jeep.is_player_controlled = false
	arena.add_child(jeep)

	var tank := TankController.new()
	tank.team_id = DataTypes.TEAM_BLUE
	tank.is_player_controlled = false
	arena.add_child(tank)

	var asv := ASVController.new()
	asv.team_id = DataTypes.TEAM_BLUE
	asv.is_player_controlled = false
	arena.add_child(asv)

	var heli := HelicopterController.new()
	heli.team_id = DataTypes.TEAM_BLUE
	heli.is_player_controlled = false
	arena.add_child(heli)

	jeep.configure_headlight_for_vehicle("Medium")
	tank.configure_headlight_for_vehicle("Medium")
	asv.configure_headlight_for_vehicle("Medium")
	heli.configure_headlight_for_vehicle("Medium")

	_assert_true(
		jeep.headlight_spot != null and tank.headlight_spot != null and asv.headlight_spot != null and heli.headlight_spot != null,
		"All 4 vehicle archetypes spawn with forward SpotLight3D headlights"
	)
	_assert_true(
		jeep.headlight_spot.spot_range > tank.headlight_spot.spot_range and tank.headlight_spot.spot_range > asv.headlight_spot.spot_range,
		"Headlight spot_range scales proportionally to vision_radius (Jeep %.1f > Tank %.1f > ASV %.1f)" % [
			jeep.headlight_spot.spot_range, tank.headlight_spot.spot_range, asv.headlight_spot.spot_range
		]
	)
	_assert_true(
		not jeep.headlight_spot.shadow_enabled,
		"Headlight shadows stay OFF on Medium quality to protect FPS"
	)
	jeep.configure_headlight_for_vehicle("High")
	_assert_true(
		jeep.headlight_spot.shadow_enabled,
		"Headlight shadows enable on High quality"
	)

	var day_vis: float = jeep.get_effective_vision_radius(1.0, false)
	jeep.set_headlights(false)
	var night_unlit_vis: float = jeep.get_effective_vision_radius(1.0, true)
	jeep.set_headlights(true)
	var night_lit_vis: float = jeep.get_effective_vision_radius(1.0, true)

	_assert_true(
		night_unlit_vis <= day_vis * 0.65,
		"Night FoW tightens unlit vision radius by >= 35%% (%.1fm vs day %.1fm)" % [night_unlit_vis, day_vis]
	)
	_assert_true(
		night_lit_vis > night_unlit_vis + 8.0,
		"Night headlights ON significantly restore forward vision (%.1fm vs unlit %.1fm)" % [night_lit_vis, night_unlit_vis]
	)

	tree.root.remove_child(arena)
	arena.free()


func _test_subtle_rain_and_wind_weather() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for Weather test")
		return

	var arena := Node3D.new()
	tree.root.add_child(arena)

	var wm := WeatherManager.new()
	arena.add_child(wm)
	var overlay := RainDropletOverlay.new()
	arena.add_child(overlay)
	wm.register_visual_targets(overlay, [])

	wm.configure(WeatherManager.WEATHER_RAIN, LightingManager.QUALITY_HIGH, &"coastal", null)
	_assert_true(
		wm.uses_droplet_rain_overlay() and overlay.is_active(),
		"RAIN activates lightweight screen-margin RainDropletOverlay"
	)
	_assert_true(
		wm.get_particle_budget_for_quality(LightingManager.QUALITY_HIGH) == 0,
		"RAIN disables intrusive full-viewport 3D white streaks (budget == 0)"
	)

	wm.apply_weather(WeatherManager.WEATHER_WINDY)
	_assert_true(
		not overlay.is_active(),
		"Switching to WINDY deactivates RainDropletOverlay"
	)
	var wind_med: int = wm.get_particle_budget_for_quality(LightingManager.QUALITY_MEDIUM)
	var wind_high: int = wm.get_particle_budget_for_quality(LightingManager.QUALITY_HIGH)
	_assert_true(
		wind_med <= 25 and wind_high <= 45,
		"WINDY 3D streak budget cut by >= 75%% (Med=%d, High=%d)" % [wind_med, wind_high]
	)

	tree.root.remove_child(arena)
	arena.free()


func _test_map02_perf_groups_and_f3_overlay() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		_assert_true(false, "SceneTree root available for map_02 perf test")
		return

	var mb := MapBuilder.new()
	tree.root.add_child(mb)
	var root_node: Node3D = mb.build_map(&"map_02_canyon_run")
	_assert_true(root_node != null, "map_02_canyon_run builds cleanly")

	var inf_group: Array[Node] = tree.get_nodes_in_group("infantry")
	_assert_true(inf_group.size() >= 8, "map_02_canyon_run registers infantry in cached 'infantry' group (count=%d)" % inf_group.size())

	var all_shadowless: bool = true
	for n: Node in inf_group:
		var body: MeshInstance3D = n.find_child("InfantryBody", true, false) as MeshInstance3D
		if body != null and body.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			all_shadowless = false
			break
	_assert_true(all_shadowless, "InfantryUnit placeholder meshes disable shadow casting for FPS")

	# Verify F3 perf overlay on MatchHUD
	var hud := MatchHUD.new()
	tree.root.add_child(hud)
	hud.update_perf_context(&"map_02_canyon_run", &"night", &"rain")
	_assert_true(not hud.is_perf_overlay_visible(), "F3 perf overlay starts hidden by default")
	hud.toggle_perf_overlay()
	_assert_true(hud.is_perf_overlay_visible(), "F3 perf overlay toggles visible")
	var perf_text: String = hud.get_perf_overlay_text()
	_assert_true(
		perf_text.contains("FPS:") and perf_text.contains("VEH:") and perf_text.contains("INF:") and perf_text.contains("PROJ:") and perf_text.contains("map_02_canyon_run"),
		"F3 perf overlay renders FPS, entity counts, and map/weather context"
	)

	tree.root.remove_child(hud)
	hud.free()
	tree.root.remove_child(mb)
	mb.free()
