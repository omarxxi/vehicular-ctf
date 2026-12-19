extends RefCounted
## Headless integration tests for Milestone 6 (v0.6.0 — Family-Ready Visual, Environment & Procedural Audio Upgrade).

var _passed: int = 0
var _failed: int = 0


func run() -> Dictionary:
	print("--- [M6] Family-Ready Visual, Environment & Procedural Audio ---")
	_test_generated_wav_sfx_files()
	_test_visual_manifest_and_stylized_models()
	_test_lighting_aces_and_biome_fog()
	_test_terrain_shader_and_canyon_scatter()
	print("M6 Family Polish: %d passed, %d failed" % [_passed, _failed])
	return {"passed": _passed, "failed": _failed, "skipped": 0}


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("  FAIL: %s" % msg)


func _test_generated_wav_sfx_files() -> void:
	var expected_wavs: Array[String] = [
		"mg_fire.wav",
		"tank_cannon.wav",
		"missile_launch.wav",
		"aa_lock_beep.wav",
		"explosion_small.wav",
		"explosion_large.wav",
		"hit_armor.wav",
		"capture_tick.wav",
		"capture_complete.wav",
		"flag_pickup.wav",
		"flag_score.wav",
		"bailout.wav",
		"vehicle_loss_laugh.wav",
		"ui_hover.wav",
		"ui_click.wav",
		"ui_deploy.wav",
		"ui_back.wav",
		"heli_rotor_loop.wav",
		"engine_hum_loop.wav",
	]
	for fname: String in expected_wavs:
		var path: String = "res://assets/audio/sfx/%s" % fname
		_assert(FileAccess.file_exists(path), "Generated WAV exists: %s" % path)
		if FileAccess.file_exists(path):
			var fh: FileAccess = FileAccess.open(path, FileAccess.READ)
			_assert(fh != null and fh.get_length() > 44, "WAV file non-empty (>44B header): %s" % fname)
			if fh != null:
				var magic: String = fh.get_buffer(4).get_string_from_ascii()
				_assert(magic == "RIFF", "WAV file starts with RIFF header: %s" % fname)
				fh.close()

	# Verify AudioManager loads and triggers wired SFX cleanly without errors
	var am_script: Script = load("res://src/autoload/audio_manager.gd")
	var am: Node = am_script.new() if am_script != null else null
	_assert(am != null, "AudioManager script instantiates cleanly")
	if am != null:
		var loaded: bool = bool(am.call("load_manifest"))
		_assert(loaded, "AudioManager loads audio_manifest.json cleanly")
		_assert(bool(am.call("has_key", &"tank_cannon_fire")), "audio_manifest contains tank_cannon_fire")
		_assert(bool(am.call("has_key", &"ui_bay_deploy")), "audio_manifest contains ui_bay_deploy")
		_assert(bool(am.call("has_key", &"unit_lost_laugh")), "audio_manifest contains unit_lost_laugh")
		am.free()


func _test_visual_manifest_and_stylized_models() -> void:
	var entries: Dictionary = VisualManifest.get_entries()
	var required_keys: Array[StringName] = [
		&"jeep",
		&"tank",
		&"asv",
		&"helicopter",
		&"flag_building",
		&"turret_ground",
		&"turret_aa",
		&"radar_node",
	]
	for key: StringName in required_keys:
		_assert(entries.has(String(key)), "visual_manifest.json defines key '%s'" % String(key))
		var resolved: String = VisualManifest.resolve_scene_path(key)
		_assert(resolved != "" and ResourceLoader.exists(resolved), "VisualManifest resolves '%s' -> %s" % [String(key), resolved])
		var inst: Node3D = VisualManifest.instantiate_visual(key, DataTypes.TEAM_BLUE)
		_assert(inst != null, "VisualManifest instantiates stylized scene for '%s'" % String(key))
		if inst != null:
			if key == &"helicopter":
				_assert(inst.get_node_or_null("MainRotor") != null, "Helicopter model includes MainRotor")
				_assert(inst.get_node_or_null("TailRotor") != null, "Helicopter model includes TailRotor")
			elif key == &"tank":
				_assert(inst.get_node_or_null("VisualTurret") != null, "Tank model includes VisualTurret")
			elif key == &"radar_node":
				_assert(inst.get_node_or_null("RadarDish") != null, "Radar model includes RadarDish")
			inst.free()


func _test_lighting_aces_and_biome_fog() -> void:
	var lm := LightingManager.new()
	lm.configure(null, Rect2(0.0, 0.0, 480.0, 320.0), LightingManager.PRESET_DAY, LightingManager.QUALITY_MEDIUM)
	_assert(lm.world_env != null and lm.world_env.environment != null, "LightingManager creates WorldEnvironment")
	if lm.world_env != null and lm.world_env.environment != null:
		_assert(lm.world_env.environment.tonemap_mode == Environment.TONE_MAPPER_ACES, "LightingManager enables ACES filmic tonemapping")
		lm.apply_biome_atmosphere(&"desert")
		_assert(lm.world_env.environment.fog_light_color.r > lm.world_env.environment.fog_light_color.b, "Desert biome sets warm dust fog")
		lm.apply_biome_atmosphere(&"coastal")
		_assert(lm.world_env.environment.fog_light_color.b >= lm.world_env.environment.fog_light_color.r, "Coastal biome sets cool maritime haze")
	lm.free()


func _test_terrain_shader_and_canyon_scatter() -> void:
	_assert(ResourceLoader.exists("res://src/maps/terrain_detail.gdshader"), "terrain_detail.gdshader exists")
	var shader_res: Resource = load("res://src/maps/terrain_detail.gdshader")
	_assert(shader_res is Shader, "terrain_detail.gdshader loads as Shader")

	var reg_script: Script = load("res://src/autoload/data_registry.gd")
	var reg: Node = reg_script.new() if reg_script != null else null
	_assert(reg != null, "DataRegistry script instantiates cleanly")
	if reg != null:
		reg.call("_ready")
		var map_data: DataTypes.MapData = reg.call("get_map_data", &"map_02_canyon_run") as DataTypes.MapData
		_assert(map_data != null, "DataRegistry loads map_02_canyon_run")
		if map_data != null:
			var mb := MapBuilder.new()
			var root: Node3D = mb.build_from_map_data(map_data)
			_assert(root != null, "MapBuilder builds map_02_canyon_run cleanly")
			var scatter: Node = root.get_node_or_null("EnvironmentScatter") if root != null else null
			_assert(scatter != null and scatter.get_child_count() > 0, "EnvironmentScatter spawns decorative props on map_02_canyon_run")
			if scatter != null:
				_assert(scatter.get_child_count() <= 36, "EnvironmentScatter capped at <= 36 props for 180 FPS budget")
				var has_collider: bool = false
				var has_shadow_caster: bool = false
				for prop: Node in scatter.get_children():
					for ch: Node in prop.get_children():
						if ch is CollisionObject3D or ch is CollisionShape3D:
							has_collider = true
						if ch is GeometryInstance3D and (ch as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
							has_shadow_caster = true
				_assert(not has_collider, "EnvironmentScatter props are strictly non-blocking (zero colliders)")
				_assert(not has_shadow_caster, "EnvironmentScatter props have cast_shadow = OFF")
			mb.free()
		reg.free()
