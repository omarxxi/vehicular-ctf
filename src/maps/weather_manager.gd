class_name WeatherManager
extends Node3D
## Lightweight Weather Manager for Vehicular CTF (Milestone 3 — Living Battlefield).
## Supports CLEAR, RAIN, and WINDY presets with strict competitive fairness:
## - Gameplay modifiers (-12% vision in RAIN, gentle Helicopter drift in WINDY) are IDENTICAL
##   across Low / Medium / High graphics presets.
## - Visual particle budgets scale cleanly by Video Quality tier (Low = off/audio-only,
##   Medium = 200 drops, High = 450 drops). Zero volumetric fog or real-time puddles.

signal weather_changed(preset: StringName)

const WEATHER_CLEAR: StringName = &"clear"
const WEATHER_RAIN: StringName = &"rain"
const WEATHER_WINDY: StringName = &"windy"
const VALID_WEATHERS: Array[StringName] = [WEATHER_CLEAR, WEATHER_RAIN, WEATHER_WINDY]

const RAIN_VISION_MULTIPLIER: float = 0.88
const WINDY_HELI_DRIFT: Vector3 = Vector3(2.8, 0.0, 1.2)

var current_weather: StringName = WEATHER_CLEAR
var current_quality: String = LightingManager.QUALITY_MEDIUM
var current_biome: StringName = &"coastal"

var _camera_emitters: Array[GPUParticles3D] = []
var _lighting_manager: LightingManager = null
var _droplet_overlay: RainDropletOverlay = null
var _water_materials: Array = []


func configure(
	p_weather: StringName = WEATHER_CLEAR,
	p_quality: String = LightingManager.QUALITY_MEDIUM,
	p_biome: StringName = &"coastal",
	p_lighting_manager: LightingManager = null
) -> void:
	_lighting_manager = p_lighting_manager
	current_biome = p_biome
	current_quality = p_quality if p_quality in [LightingManager.QUALITY_LOW, LightingManager.QUALITY_MEDIUM, LightingManager.QUALITY_HIGH] else LightingManager.QUALITY_MEDIUM
	apply_weather(p_weather)


func register_visual_targets(droplet_overlay: RainDropletOverlay, water_materials: Array = []) -> void:
	_droplet_overlay = droplet_overlay
	_water_materials = water_materials.duplicate()
	_sync_emitters()
	_sync_lighting_and_fog()


func apply_weather(preset: StringName) -> void:
	var norm: StringName = StringName(str(preset).to_lower())
	if not VALID_WEATHERS.has(norm):
		norm = WEATHER_CLEAR
	current_weather = norm
	_sync_emitters()
	_sync_lighting_and_fog()
	_sync_weather_audio()
	weather_changed.emit(current_weather)


func apply_quality_tier(tier: String) -> void:
	current_quality = tier if tier in [LightingManager.QUALITY_LOW, LightingManager.QUALITY_MEDIUM, LightingManager.QUALITY_HIGH] else LightingManager.QUALITY_MEDIUM
	_sync_emitters()


## Fairness invariant: vision radius multiplier is IDENTICAL across Low/Medium/High quality tiers.
func get_vision_radius_multiplier() -> float:
	if current_weather == WEATHER_RAIN:
		return RAIN_VISION_MULTIPLIER
	return 1.0


## Fairness invariant: gentle Helicopter wind drift is IDENTICAL across Low/Medium/High quality tiers.
## Ground projectiles are never affected by wind drift.
func get_helicopter_wind_drift() -> Vector3:
	if current_weather == WEATHER_WINDY:
		return WINDY_HELI_DRIFT
	return Vector3.ZERO


## Rain uses subtle screen-margin droplets (0 intrusive 3D streaks); Wind cuts 3D streaks by >=75% (0/20/40).
func get_particle_budget_for_quality(tier: String = current_quality) -> int:
	if current_weather == WEATHER_RAIN:
		return 0
	match tier:
		LightingManager.QUALITY_LOW:
			return 0
		LightingManager.QUALITY_HIGH:
			return 40
		_:
			return 20


func uses_droplet_rain_overlay() -> bool:
	return current_weather == WEATHER_RAIN


func attach_camera_particles(cam: Camera3D) -> GPUParticles3D:
	if cam == null or not is_instance_valid(cam):
		return null
	var existing: GPUParticles3D = cam.get_node_or_null("WeatherParticles3D") as GPUParticles3D
	if existing != null:
		if not _camera_emitters.has(existing):
			_camera_emitters.append(existing)
		_configure_emitter(existing)
		return existing

	var particles := GPUParticles3D.new()
	particles.name = &"WeatherParticles3D"
	particles.position = Vector3(0.0, 12.0, -18.0)
	particles.lifetime = 0.85
	particles.preprocess = 0.4
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var proc_mat := ParticleProcessMaterial.new()
	proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc_mat.emission_box_extents = Vector3(26.0, 4.0, 26.0)
	proc_mat.direction = Vector3(1.0, -0.1, 0.3).normalized()
	proc_mat.spread = 8.0
	proc_mat.initial_velocity_min = 14.0
	proc_mat.initial_velocity_max = 20.0
	proc_mat.gravity = Vector3.ZERO
	particles.process_material = proc_mat

	var drop_mesh := BoxMesh.new()
	drop_mesh.size = Vector3(0.65, 0.03, 0.03)
	var drop_mat := StandardMaterial3D.new()
	drop_mat.albedo_color = Color(0.84, 0.76, 0.62, 0.22)
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mesh.material = drop_mat
	particles.draw_pass_1 = drop_mesh

	cam.add_child(particles)
	_camera_emitters.append(particles)
	_configure_emitter(particles)
	return particles


func _sync_emitters() -> void:
	if _droplet_overlay != null and is_instance_valid(_droplet_overlay):
		_droplet_overlay.set_rain_state(current_weather == WEATHER_RAIN, current_quality)
	for idx: int in range(_camera_emitters.size() - 1, -1, -1):
		var em: GPUParticles3D = _camera_emitters[idx]
		if not is_instance_valid(em):
			_camera_emitters.remove_at(idx)
			continue
		_configure_emitter(em)


func _configure_emitter(em: GPUParticles3D) -> void:
	var budget: int = get_particle_budget_for_quality(current_quality)
	if current_weather != WEATHER_WINDY or budget <= 0:
		em.emitting = false
		em.visible = false
		return

	em.amount = budget
	em.visible = true
	em.emitting = true
	var pmat: ParticleProcessMaterial = em.process_material as ParticleProcessMaterial
	var mesh: BoxMesh = em.draw_pass_1 as BoxMesh
	if pmat != null:
		pmat.direction = Vector3(1.0, -0.08, 0.35).normalized()
		pmat.initial_velocity_min = 14.0
		pmat.initial_velocity_max = 20.0
		pmat.gravity = Vector3.ZERO
	if mesh != null:
		mesh.size = Vector3(0.65, 0.03, 0.03)
		if mesh.material is StandardMaterial3D:
			var dust_col: Color = Color(0.86, 0.72, 0.48, 0.22) if current_biome == &"desert" else Color(0.76, 0.78, 0.80, 0.18)
			(mesh.material as StandardMaterial3D).albedo_color = dust_col


func _sync_lighting_and_fog() -> void:
	# Environmental wind/rain cues on water shader (faster directional scroll & foam in WINDY)
	var wave_a: float = 0.95 if current_weather == WEATHER_WINDY else (0.58 if current_weather == WEATHER_RAIN else 0.42)
	var wave_b: float = 0.68 if current_weather == WEATHER_WINDY else (0.44 if current_weather == WEATHER_RAIN else 0.29)
	var foam_s: float = 0.42 if current_weather == WEATHER_WINDY else (0.30 if current_weather == WEATHER_RAIN else 0.24)
	for mat_v: Variant in _water_materials:
		if mat_v is ShaderMaterial:
			var sm := mat_v as ShaderMaterial
			sm.set_shader_parameter("wave_speed_a", wave_a)
			sm.set_shader_parameter("wave_speed_b", wave_b)
			sm.set_shader_parameter("foam_strength", foam_s)

	if _lighting_manager == null or not is_instance_valid(_lighting_manager):
		return
	if _lighting_manager.sun_light != null and is_instance_valid(_lighting_manager.sun_light):
		var base_energy: float = 1.25
		if _lighting_manager.current_time_of_day == LightingManager.PRESET_DUSK:
			base_energy = 1.05
		elif _lighting_manager.current_time_of_day == LightingManager.PRESET_NIGHT:
			base_energy = 0.22
		_lighting_manager.sun_light.light_energy = base_energy * (0.80 if current_weather == WEATHER_RAIN else 1.0)
	if _lighting_manager.environment != null:
		if current_biome == &"desert" and _lighting_manager.current_time_of_day != LightingManager.PRESET_NIGHT:
			_lighting_manager.environment.fog_light_color = Color(0.68, 0.54, 0.36, 1.0)
			_lighting_manager.environment.fog_density = 0.0024 if current_weather == WEATHER_WINDY else 0.0018
		elif current_weather == WEATHER_RAIN:
			_lighting_manager.environment.fog_density = 0.0028
		else:
			_lighting_manager.environment.fog_density = 0.0014


func _sync_weather_audio() -> void:
	if not is_inside_tree():
		return
	var events: Node = get_node_or_null("/root/GameEvents")
	if events == null or not events.has_signal(&"sfx_requested"):
		return
	if current_weather == WEATHER_RAIN:
		events.emit_signal(&"sfx_requested", &"ambient_rain", Vector3.ZERO, false)
	elif current_weather == WEATHER_WINDY:
		events.emit_signal(&"sfx_requested", &"ambient_wind", Vector3.ZERO, false)
