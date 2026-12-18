extends RefCounted
## Milestone 2.6 headless unit & integration tests:
## - P1 (device=0) vs P2 (device=1) gamepad separation (no Joystick 0 on P2)
## - 1P KB/M Mouse Aim + 2P Shared Keyboard zero-conflict bindings + short label formatting
## - LightingManager day/dusk/night presets + Low/Medium/High quality tiers + SSR + no SDFGI/volumetric fog
## - 2P Split-Screen HUD layout (both P1 & P2 cards mounted on HUDLayer, single top bar, P2 visible)

var _passed: int = 0
var _failed: int = 0
var _skipped: int = 0


func run() -> Dictionary:
	print("--- [Unit] M2.6 Controls, 2P HUD & Lighting ---")
	_test_gamepad_device_separation()
	_test_shared_keyboard_and_mouse_aim()
	_test_short_event_labels()
	_test_lighting_manager_presets_and_tiers()
	_test_split_screen_hud_and_lighting_integration()
	return {"passed": _passed, "failed": _failed, "skipped": _skipped}


func _test_gamepad_device_separation() -> void:
	VehicleInput.reset_to_defaults(false)

	var p1_gamepad_count: int = 0
	var p1_bad_device: bool = false
	for base_action: StringName in VehicleInput.PLAYER_ACTIONS:
		var act: StringName = VehicleInput.get_player_action_name(0, base_action)
		for ev: InputEvent in InputMap.action_get_events(act):
			if ev is InputEventJoypadMotion or ev is InputEventJoypadButton:
				p1_gamepad_count += 1
				if ev.device != 0:
					p1_bad_device = true

	_assert_true(p1_gamepad_count >= 10, "P1 has gamepad bindings registered (%d)" % p1_gamepad_count)
	_assert_true(not p1_bad_device, "All P1 gamepad bindings strictly locked to device 0")

	var p2_gamepad_count: int = 0
	var p2_uses_dev0: bool = false
	var p2_bad_device: bool = false
	for base_action: StringName in VehicleInput.PLAYER_ACTIONS:
		var act: StringName = VehicleInput.get_player_action_name(1, base_action)
		for ev: InputEvent in InputMap.action_get_events(act):
			if ev is InputEventJoypadMotion or ev is InputEventJoypadButton:
				p2_gamepad_count += 1
				if ev.device == 0:
					p2_uses_dev0 = true
				if ev.device != 1:
					p2_bad_device = true

	_assert_true(p2_gamepad_count >= 10, "P2 has gamepad bindings registered (%d)" % p2_gamepad_count)
	_assert_true(not p2_uses_dev0, "P2 NEVER uses Joystick/Device 0")
	_assert_true(not p2_bad_device, "All P2 gamepad bindings strictly locked to device 1")


func _test_shared_keyboard_and_mouse_aim() -> void:
	VehicleInput.reset_to_defaults(false)

	# Verify 1P Mouse fire bindings
	var has_lmb: bool = false
	for ev: InputEvent in InputMap.action_get_events(&"p1_fire_primary"):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			has_lmb = true
	var has_rmb: bool = false
	for ev: InputEvent in InputMap.action_get_events(&"p1_fire_secondary"):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
			has_rmb = true
	_assert_true(has_lmb, "P1 primary fire includes Left Mouse Button (LMB)")
	_assert_true(has_rmb, "P1 secondary fire includes Right Mouse Button (RMB)")

	# Verify zero keyboard physical_keycode overlap between P1 and P2
	var p1_keys: Dictionary = {}
	for base_action: StringName in VehicleInput.PLAYER_ACTIONS:
		var act: StringName = VehicleInput.get_player_action_name(0, base_action)
		for ev: InputEvent in InputMap.action_get_events(act):
			if ev is InputEventKey:
				var k := ev as InputEventKey
				var kc: int = k.physical_keycode if k.physical_keycode != 0 else k.keycode
				if kc != 0:
					p1_keys[kc] = str(act)

	var overlap_found: bool = false
	var overlap_detail: String = ""
	for base_action: StringName in VehicleInput.PLAYER_ACTIONS:
		var act: StringName = VehicleInput.get_player_action_name(1, base_action)
		for ev: InputEvent in InputMap.action_get_events(act):
			if ev is InputEventKey:
				var k := ev as InputEventKey
				var kc: int = k.physical_keycode if k.physical_keycode != 0 else k.keycode
				if kc != 0 and p1_keys.has(kc):
					overlap_found = true
					overlap_detail = "%s vs %s (keycode=%d)" % [str(p1_keys[kc]), str(act), kc]

	_assert_true(not overlap_found, "Zero keyboard conflicts between P1 and P2 shared defaults (%s)" % overlap_detail)

	# Verify compute_mouse_aim_direction math with an overhead Camera3D
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 30.0, 20.0)
	cam.look_at_from_position(Vector3(0.0, 30.0, 20.0), Vector3(0.0, 0.0, 0.0), Vector3.UP)
	# Detached Camera3D returns Vector3.ZERO cleanly (no crash)
	var dir: Vector3 = VehicleInput.compute_mouse_aim_direction(cam, Vector3.ZERO, Vector2(640.0, 360.0), 0.0)
	_assert_true(dir == Vector3.ZERO or is_equal_approx(dir.y, 0.0), "compute_mouse_aim_direction handles headless camera safely without errors")
	cam.free()


func _test_short_event_labels() -> void:
	var ev_stick := InputEventJoypadMotion.new()
	ev_stick.axis = JOY_AXIS_LEFT_Y
	ev_stick.axis_value = -1.0
	_assert_true(VehicleInput.format_event_short(ev_stick) == "L-Stick Up", "Short label for Left Stick Up is 'L-Stick Up'")

	var ev_rstick := InputEventJoypadMotion.new()
	ev_rstick.axis = JOY_AXIS_RIGHT_X
	ev_rstick.axis_value = -1.0
	_assert_true(VehicleInput.format_event_short(ev_rstick) == "R-Stick Left", "Short label for Right Stick Left is 'R-Stick Left'")

	var ev_rb := InputEventJoypadButton.new()
	ev_rb.button_index = JOY_BUTTON_RIGHT_SHOULDER
	_assert_true(VehicleInput.format_event_short(ev_rb) == "RB", "Short label for Right Shoulder is 'RB'")

	var ev_lmb := InputEventMouseButton.new()
	ev_lmb.button_index = MOUSE_BUTTON_LEFT
	_assert_true(VehicleInput.format_event_short(ev_lmb) == "Mouse L", "Short label for LMB is 'Mouse L'")

	var ev_space := InputEventKey.new()
	ev_space.physical_keycode = KEY_SPACE
	_assert_true(VehicleInput.format_event_short(ev_space) == "Space", "Short label for Space is 'Space'")


func _test_lighting_manager_presets_and_tiers() -> void:
	var lm := LightingManager.new()
	var spot := SpotLight3D.new()
	var beacon := OmniLight3D.new()
	lm.configure(null, Rect2(0.0, 0.0, 480.0, 320.0), &"day", "Medium", false)
	lm.register_map_lighting([spot], [beacon], [])

	# Day preset checks
	var day_base_energy: float = spot.light_energy
	_assert_true(lm.current_time_of_day == &"day", "LightingManager defaults to 'day' preset")
	_assert_true(lm.environment != null and lm.environment.fog_enabled, "Horizon distance fog is enabled")
	_assert_true(not lm.environment.sdfgi_enabled and not lm.environment.volumetric_fog_enabled, "SDFGI and Volumetric Fog stay OFF on Day")

	# Dusk & Night preset checks
	lm.apply_time_of_day(&"dusk")
	_assert_true(lm.current_time_of_day == &"dusk", "LightingManager switches to 'dusk' preset")
	lm.apply_time_of_day(&"night")
	_assert_true(lm.current_time_of_day == &"night", "LightingManager switches to 'night' preset")
	_assert_true(lm.sun_light.light_energy >= 0.18 and lm.sun_light.light_energy <= 0.25, "Night moonlight energy in [0.18, 0.25]")
	_assert_true(spot.light_energy > day_base_energy, "Base interior floodlights brighten automatically on Night preset")

	# Low tier
	lm.apply_quality_tier("Low", true)
	_assert_true(lm.sun_light.directional_shadow_mode == DirectionalLight3D.SHADOW_ORTHOGONAL, "Low tier uses Orthogonal shadows")
	_assert_true(not lm.environment.ssao_enabled and not lm.environment.glow_enabled, "Low tier disables SSAO and Glow")
	_assert_true(not beacon.visible and not spot.shadow_enabled, "Low tier disables beacon OmniLight3D and base light shadows")
	_assert_true(not lm.reflection_probe.visible and not lm.environment.ssr_enabled, "Low tier disables ReflectionProbe and SSR")

	# Medium tier
	lm.apply_quality_tier("Medium", true)
	_assert_true(lm.sun_light.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "Medium tier uses PSSM 2-Splits")
	_assert_true(lm.environment.ssao_enabled and lm.environment.glow_enabled, "Medium tier enables SSAO and subtle Glow")
	_assert_true(beacon.visible and not spot.shadow_enabled, "Medium tier enables unshadowed beacon lights and keeps base shadows OFF")
	_assert_true(not lm.reflection_probe.visible and not lm.environment.ssr_enabled, "Medium tier keeps ReflectionProbe and SSR OFF")

	# High tier (SSR off then on)
	lm.apply_quality_tier("High", false)
	_assert_true(spot.shadow_enabled and lm.reflection_probe.visible, "High tier enables key base spotlight shadows and arena ReflectionProbe")
	_assert_true(not lm.environment.ssr_enabled, "High tier respects SSR toggle = false")
	lm.apply_quality_tier("High", true)
	_assert_true(lm.environment.ssr_enabled, "High tier respects SSR toggle = true")
	_assert_true(not lm.environment.sdfgi_enabled and not lm.environment.volumetric_fog_enabled, "High tier still keeps SDFGI & Volumetric Fog OFF")

	spot.free()
	beacon.free()
	lm.free()


func _test_split_screen_hud_and_lighting_integration() -> void:
	var scene_res: PackedScene = load("res://src/main.tscn")
	if scene_res == null:
		_assert_true(false, "Could not load res://src/main.tscn")
		return

	var main_node: Node = scene_res.instantiate()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(main_node)

	var started: bool = bool(main_node.call("start_match", true))
	_assert_true(started, "2P Split-Screen match starts cleanly")

	var huds: Dictionary = main_node.get("_player_huds")
	_assert_true(huds.has(0) and huds.has(1), "2P Split-Screen mounts both P1 and P2 MatchHUD instances")
	if huds.has(0) and huds.has(1):
		var h1: MatchHUD = huds[0] as MatchHUD
		var h2: MatchHUD = huds[1] as MatchHUD
		var hud_layer: CanvasLayer = main_node.get("hud_layer") as CanvasLayer
		_assert_true(h1.get_parent() == hud_layer and h2.get_parent() == hud_layer, "Both P1 & P2 HUDs mounted on shared HUDLayer")
		_assert_true(h1.dock_left and not h2.dock_left, "P1 HUD docked Bottom-Left, P2 HUD docked Bottom-Right")
		_assert_true(h1.is_hud_visible() and h2.is_hud_visible(), "Both P1 & P2 HUDs remain visible in 2P Split-Screen")

	_assert_true(main_node.get("_shared_top_bar") != null, "Single shared top score/timer bar exists in 2P Split-Screen")
	_assert_true(main_node.get("lighting_manager") != null, "LightingManager is initialized during match start")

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
