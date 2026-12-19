class_name LightingManager
extends Node3D
## Manages time-of-day lighting presets (day / dusk / night), horizon distance fog,
## video quality tiers (Low / Medium / High), optional High-tier SSR, base interior lights,
## beacon OmniLight3Ds, water reflection strength, and single High-tier ReflectionProbe.
## Deliberately keeps SDFGI, VoxelGI, and volumetric fog OFF for 2P split-screen & Android perf.

const PRESET_DAY: StringName = &"day"
const PRESET_DUSK: StringName = &"dusk"
const PRESET_NIGHT: StringName = &"night"

const QUALITY_LOW: String = "Low"
const QUALITY_MEDIUM: String = "Medium"
const QUALITY_HIGH: String = "High"

const VALID_TIME_OF_DAY: Array[StringName] = [PRESET_DAY, PRESET_DUSK, PRESET_NIGHT]

var sun_light: DirectionalLight3D = null
var world_env: WorldEnvironment = null
var environment: Environment = null
var reflection_probe: ReflectionProbe = null

var current_time_of_day: StringName = PRESET_DAY
var current_quality: String = QUALITY_MEDIUM
var current_ssr_enabled: bool = false

var _base_lights: Array = []
var _beacon_lights: Array = []
var _water_materials: Array = []
var _map_bounds: Rect2 = Rect2(0.0, 0.0, 480.0, 320.0)


func configure(
	existing_sun: DirectionalLight3D,
	map_bounds: Rect2,
	time_of_day: StringName = PRESET_DAY,
	quality_tier: String = QUALITY_MEDIUM,
	ssr_enabled: bool = false
) -> void:
	_map_bounds = map_bounds
	_ensure_nodes(existing_sun)
	apply_time_of_day(time_of_day)
	apply_quality_tier(quality_tier, ssr_enabled)


func register_map_lighting(base_lights: Array, beacon_lights: Array, water_materials: Array) -> void:
	_base_lights = base_lights.duplicate()
	_beacon_lights = beacon_lights.duplicate()
	_water_materials = water_materials.duplicate()
	_sync_registered_lights()


func apply_time_of_day(preset: StringName) -> void:
	var norm: StringName = StringName(str(preset).to_lower())
	if not VALID_TIME_OF_DAY.has(norm):
		norm = PRESET_DAY
	current_time_of_day = norm
	_ensure_nodes(sun_light)

	var sky_mat: ProceduralSkyMaterial = _get_sky_material()

	match current_time_of_day:
		PRESET_DUSK:
			# Lower angle (25° pitch), warm amber key + cool blue ambient fill
			sun_light.rotation_degrees = Vector3(-25.0, -52.0, 0.0)
			sun_light.light_color = Color(1.0, 0.66, 0.36, 1.0)
			sun_light.light_energy = 1.05
			environment.ambient_light_color = Color(0.28, 0.38, 0.58, 1.0)
			environment.ambient_light_energy = 0.50
			environment.fog_light_color = Color(0.18, 0.17, 0.22, 1.0)
			if sky_mat != null:
				sky_mat.sky_top_color = Color(0.16, 0.20, 0.34, 1.0)
				sky_mat.sky_horizon_color = Color(0.68, 0.40, 0.26, 1.0)
				sky_mat.ground_bottom_color = Color(0.12, 0.14, 0.18, 1.0)
				sky_mat.ground_horizon_color = Color(0.24, 0.20, 0.22, 1.0)
		PRESET_NIGHT:
			# Dim cool-blue moonlight (0.22 energy) + slightly boosted flat ambient for readability
			sun_light.rotation_degrees = Vector3(-42.0, -28.0, 0.0)
			sun_light.light_color = Color(0.50, 0.66, 0.96, 1.0)
			sun_light.light_energy = 0.22
			environment.ambient_light_color = Color(0.24, 0.32, 0.48, 1.0)
			environment.ambient_light_energy = 0.58
			environment.fog_light_color = Color(0.08, 0.11, 0.16, 1.0)
			if sky_mat != null:
				sky_mat.sky_top_color = Color(0.03, 0.05, 0.10, 1.0)
				sky_mat.sky_horizon_color = Color(0.08, 0.12, 0.19, 1.0)
				sky_mat.ground_bottom_color = Color(0.05, 0.07, 0.10, 1.0)
				sky_mat.ground_horizon_color = Color(0.08, 0.11, 0.16, 1.0)
		_:
			# Day: Warm-white overhead-angled sun (50° pitch), crisp tactical shadows
			sun_light.rotation_degrees = Vector3(-50.0, -32.0, 0.0)
			sun_light.light_color = Color(1.0, 0.96, 0.88, 1.0)
			sun_light.light_energy = 1.25
			environment.ambient_light_color = Color(0.58, 0.66, 0.74, 1.0)
			environment.ambient_light_energy = 0.38
			environment.fog_light_color = Color(0.14, 0.18, 0.21, 1.0)
			if sky_mat != null:
				sky_mat.sky_top_color = Color(0.24, 0.44, 0.68, 1.0)
				sky_mat.sky_horizon_color = Color(0.54, 0.64, 0.72, 1.0)
				sky_mat.ground_bottom_color = Color(0.12, 0.16, 0.19, 1.0)
				sky_mat.ground_horizon_color = Color(0.14, 0.18, 0.21, 1.0)

	# ACES Filmic tonemapping & balanced sky contrast so vehicles pop cleanly against terrain
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 1.06
	environment.tonemap_white = 6.0

	# Keep heavy GI / volumetric fog strictly OFF
	environment.sdfgi_enabled = false
	environment.volumetric_fog_enabled = false
	_sync_registered_lights()


func apply_biome_atmosphere(biome: StringName) -> void:
	if environment == null:
		return
	if current_time_of_day == PRESET_NIGHT:
		environment.fog_light_color = Color(0.07, 0.11, 0.18, 1.0)
	elif biome == &"desert":
		environment.fog_light_color = Color(0.46, 0.37, 0.27, 1.0) if current_time_of_day == PRESET_DAY else Color(0.32, 0.22, 0.18, 1.0)
	else:
		environment.fog_light_color = Color(0.20, 0.28, 0.34, 1.0) if current_time_of_day == PRESET_DAY else Color(0.18, 0.17, 0.24, 1.0)


func apply_quality_tier(tier: String, ssr_enabled: bool = false) -> void:
	var norm: String = tier if tier in [QUALITY_LOW, QUALITY_MEDIUM, QUALITY_HIGH] else QUALITY_MEDIUM
	current_quality = norm
	current_ssr_enabled = ssr_enabled
	_ensure_nodes(sun_light)

	# Hard guard: never enable SDFGI or volumetric fog on any tier
	environment.sdfgi_enabled = false
	environment.volumetric_fog_enabled = false

	match current_quality:
		QUALITY_LOW:
			sun_light.shadow_enabled = true
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun_light.directional_shadow_max_distance = 90.0
			environment.ssao_enabled = false
			environment.glow_enabled = false
			environment.ssr_enabled = false
			if reflection_probe != null:
				reflection_probe.visible = false
			_set_shadow_atlas_size(1024)
		QUALITY_HIGH:
			sun_light.shadow_enabled = true
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun_light.directional_shadow_max_distance = 220.0
			environment.ssao_enabled = true
			environment.ssao_radius = 1.8
			environment.ssao_intensity = 1.6
			environment.glow_enabled = true
			environment.glow_hdr_threshold = 1.05
			environment.glow_intensity = 0.65
			environment.glow_bloom = 0.25
			environment.ssr_enabled = current_ssr_enabled
			if reflection_probe != null:
				reflection_probe.visible = true
			_set_shadow_atlas_size(4096)
		_:
			# Medium (Default)
			sun_light.shadow_enabled = true
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun_light.directional_shadow_max_distance = 160.0
			environment.ssao_enabled = true
			environment.ssao_radius = 1.2
			environment.ssao_intensity = 1.1
			environment.glow_enabled = true
			environment.glow_hdr_threshold = 1.15
			environment.glow_intensity = 0.45
			environment.glow_bloom = 0.15
			environment.ssr_enabled = false
			if reflection_probe != null:
				reflection_probe.visible = false
			_set_shadow_atlas_size(2048)

	_sync_registered_lights()


func _sync_registered_lights() -> void:
	var base_energy: float = 0.95
	if current_time_of_day == PRESET_DUSK:
		base_energy = 1.75
	elif current_time_of_day == PRESET_NIGHT:
		base_energy = 3.20

	var enable_base_shadows: bool = (current_quality == QUALITY_HIGH)
	for entry: Variant in _base_lights:
		if entry is Light3D and is_instance_valid(entry):
			var light := entry as Light3D
			light.light_energy = base_energy
			light.shadow_enabled = enable_base_shadows and (light is SpotLight3D)

	var enable_beacon_lights: bool = (current_quality != QUALITY_LOW)
	for entry: Variant in _beacon_lights:
		if entry is OmniLight3D and is_instance_valid(entry):
			var omni := entry as OmniLight3D
			omni.visible = enable_beacon_lights
			omni.shadow_enabled = false

	var water_refl: float = 0.20 if current_quality == QUALITY_LOW else (0.85 if current_quality == QUALITY_HIGH else 0.55)
	var water_sky: Color = Color(0.45, 0.68, 0.88, 1.0)
	if current_time_of_day == PRESET_DUSK:
		water_sky = Color(0.76, 0.48, 0.34, 1.0)
	elif current_time_of_day == PRESET_NIGHT:
		water_sky = Color(0.18, 0.28, 0.44, 1.0)

	for mat_v: Variant in _water_materials:
		if mat_v is ShaderMaterial:
			var sm := mat_v as ShaderMaterial
			sm.set_shader_parameter("reflection_strength", water_refl)
			sm.set_shader_parameter("sky_tint", water_sky)


func _ensure_nodes(existing_sun: DirectionalLight3D) -> void:
	if sun_light == null or not is_instance_valid(sun_light):
		if existing_sun != null and is_instance_valid(existing_sun):
			sun_light = existing_sun
		else:
			sun_light = DirectionalLight3D.new()
			sun_light.name = &"TacticalSunLight"
			sun_light.position = Vector3(_map_bounds.size.x * 0.5, 60.0, _map_bounds.size.y * 0.5)
			add_child(sun_light)

	if world_env == null or not is_instance_valid(world_env):
		world_env = WorldEnvironment.new()
		world_env.name = &"TacticalWorldEnvironment"
		environment = Environment.new()
		environment.background_mode = Environment.BG_SKY
		var sky := Sky.new()
		var sky_mat := ProceduralSkyMaterial.new()
		sky.sky_material = sky_mat
		environment.sky = sky
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.tonemap_mode = Environment.TONE_MAPPER_ACES
		# Subtle horizon distance fog softening the 48x32 grid border
		environment.fog_enabled = true
		environment.fog_mode = Environment.FOG_MODE_DEPTH
		environment.fog_depth_begin = 115.0
		environment.fog_depth_end = 360.0
		environment.fog_density = 0.52
		environment.sdfgi_enabled = false
		environment.volumetric_fog_enabled = false
		world_env.environment = environment
		add_child(world_env)

	if reflection_probe == null or not is_instance_valid(reflection_probe):
		reflection_probe = ReflectionProbe.new()
		reflection_probe.name = &"ArenaReflectionProbe"
		reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE
		reflection_probe.box_projection = true
		reflection_probe.intensity = 0.75
		reflection_probe.size = Vector3(
			maxf(100.0, _map_bounds.size.x + 40.0),
			80.0,
			maxf(100.0, _map_bounds.size.y + 40.0)
		)
		reflection_probe.position = Vector3(
			_map_bounds.position.x + _map_bounds.size.x * 0.5,
			16.0,
			_map_bounds.position.y + _map_bounds.size.y * 0.5
		)
		reflection_probe.visible = false
		add_child(reflection_probe)


func _get_sky_material() -> ProceduralSkyMaterial:
	if environment == null or environment.sky == null:
		return null
	if environment.sky.sky_material is ProceduralSkyMaterial:
		return environment.sky.sky_material as ProceduralSkyMaterial
	return null


func _set_shadow_atlas_size(size_px: int) -> void:
	RenderingServer.directional_shadow_atlas_set_size(size_px, true)
	if is_inside_tree() and get_viewport() != null:
		get_viewport().positional_shadow_atlas_size = size_px
