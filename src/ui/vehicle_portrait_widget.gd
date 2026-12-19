class_name VehiclePortraitWidget
extends PanelContainer
## Dual-Mode Vehicle Status Portrait Dashboard (Milestone 5 — v0.5.0).
## Supports:
## - 3D_LIVE: Compact 160x112 SubViewport (throttled ~20 Hz to protect 180 FPS target)
##   rendering a live rotating 3D miniature of the active vehicle with damage tinting.
## - 2D_PAPERDOLL: Lightweight 2D tactical schematic with HP color shift (green -> amber -> red)
##   and cracked/scorched overlay layers as HP drops.
## - AUTO (default): Starts in 3D_LIVE (or 2D in headless) and monitors rolling FPS after a
##   3.0s match-load warmup; falls back to 2D_PAPERDOLL if < 55 FPS sustained for >= 3.0s.

signal auto_fallback_triggered(notice_text: String)

const MODE_AUTO: String = "AUTO"
const MODE_3D_LIVE: String = "3D LIVE"
const MODE_2D_PAPERDOLL: String = "2D PAPERDOLL"

const LOW_FPS_THRESHOLD: float = 55.0
const FALLBACK_SUSTAIN_SEC: float = 3.0
const WARMUP_IGNORE_SEC: float = 3.0
const FALLBACK_NOTICE_TEXT: String = "HUD portrait switched to 2D for performance"

var configured_mode: String = MODE_AUTO
var active_renderer: String = MODE_3D_LIVE
var vehicle_id: StringName = &"tank"
var team_id: int = DataTypes.TEAM_BLUE
var hp_ratio: float = 1.0
var accent_color: Color = Color(0.38, 0.90, 0.58, 1.0)

var _match_warmup_sec: float = 0.0
var _low_fps_accum_sec: float = 0.0
var _auto_fallback_fired: bool = false
var _turntable_angle: float = 0.0
var _render_throttle_accum: float = 0.0

var _viewport_container: SubViewportContainer = null
var _subviewport: SubViewport = null
var _model_pivot: Node3D = null
var _model_mat: StandardMaterial3D = null
var _paperdoll_2d: Control = null
var _damage_badge: Label = null


class Paperdoll2DCanvas extends Control:
	var vehicle_id: StringName = &"tank"
	var hp_ratio: float = 1.0
	var accent: Color = Color(0.38, 0.90, 0.58, 1.0)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.05, 0.065, 0.95), true)
		var g_col := Color(accent.r, accent.g, accent.b, 0.14)
		var gx: float = 16.0
		while gx < size.x:
			draw_line(Vector2(gx, 0.0), Vector2(gx, size.y), g_col, 1.0)
			gx += 16.0
		var gy: float = 16.0
		while gy < size.y:
			draw_line(Vector2(0.0, gy), Vector2(size.x, gy), g_col, 1.0)
			gy += 16.0

		var state_col: Color = Color(0.28, 0.88, 0.48, 0.94)
		if hp_ratio <= 0.30:
			state_col = Color(0.96, 0.24, 0.22, 0.96)
		elif hp_ratio <= 0.65:
			state_col = Color(0.96, 0.72, 0.20, 0.95)
		var hi: Color = state_col.lightened(0.22)
		var dk: Color = state_col.darkened(0.45)

		var c := size * 0.5
		var s: float = minf(size.x / 140.0, size.y / 84.0)
		match vehicle_id:
			&"jeep":
				draw_rect(Rect2(c + Vector2(-34 * s, -12 * s), Vector2(68 * s, 24 * s)), state_col, true)
				draw_rect(Rect2(c + Vector2(-12 * s, -8 * s), Vector2(24 * s, 16 * s)), hi, true)
				draw_rect(Rect2(c + Vector2(14 * s, -3 * s), Vector2(20 * s, 6 * s)), accent, true)
			&"asv":
				draw_rect(Rect2(c + Vector2(-42 * s, -20 * s), Vector2(82 * s, 40 * s)), dk, true)
				draw_rect(Rect2(c + Vector2(-36 * s, -14 * s), Vector2(70 * s, 28 * s)), state_col, true)
				draw_rect(Rect2(c + Vector2(34 * s, -18 * s), Vector2(9 * s, 36 * s)), accent, true)
			&"helicopter":
				draw_rect(Rect2(c + Vector2(-46 * s, -4 * s), Vector2(36 * s, 8 * s)), dk, true)
				draw_rect(Rect2(c + Vector2(-16 * s, -11 * s), Vector2(48 * s, 22 * s)), state_col, true)
				draw_line(c + Vector2(-18 * s, -26 * s), c + Vector2(32 * s, 26 * s), accent, 2.2 * s)
				draw_line(c + Vector2(32 * s, -26 * s), c + Vector2(-18 * s, 26 * s), accent, 2.2 * s)
			_: # tank
				draw_rect(Rect2(c + Vector2(-40 * s, -20 * s), Vector2(80 * s, 9 * s)), dk, true)
				draw_rect(Rect2(c + Vector2(-40 * s, 11 * s), Vector2(80 * s, 9 * s)), dk, true)
				draw_rect(Rect2(c + Vector2(-34 * s, -13 * s), Vector2(68 * s, 26 * s)), state_col, true)
				draw_circle(c + Vector2(-4 * s, 0.0), 12.0 * s, hi)
				draw_rect(Rect2(c + Vector2(4 * s, -3 * s), Vector2(44 * s, 6 * s)), accent, true)

		# Cracked / scorched overlay layers when damaged (< 65% HP)
		if hp_ratio <= 0.65:
			var scorch_alpha: float = clampf((0.65 - hp_ratio) * 1.1, 0.18, 0.70)
			draw_circle(c + Vector2(-10 * s, -4 * s), 14.0 * s, Color(0.08, 0.05, 0.04, scorch_alpha))
			draw_line(c + Vector2(-24 * s, -12 * s), c + Vector2(-4 * s, 4 * s), Color(0.96, 0.34, 0.14, scorch_alpha), 1.6)
			draw_line(c + Vector2(-4 * s, 4 * s), c + Vector2(12 * s, -6 * s), Color(0.96, 0.34, 0.14, scorch_alpha), 1.4)
		if hp_ratio <= 0.30:
			draw_line(c + Vector2(-28 * s, 14 * s), c + Vector2(24 * s, -16 * s), Color(1.0, 0.22, 0.18, 0.85), 2.0)
			draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), Color(1.0, 0.22, 0.18, 0.85), false, 2.0)


func _ready() -> void:
	custom_minimum_size = Vector2(150.0, 92.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	set_portrait_mode(SettingsManager.get_portrait_mode())
	set_vehicle_state(vehicle_id, team_id, hp_ratio)


func _process(delta: float) -> void:
	if not visible:
		return
	var tree: SceneTree = get_tree()
	var is_active_unpaused: bool = (tree == null or not tree.paused)
	if configured_mode == MODE_AUTO and active_renderer == MODE_3D_LIVE:
		step_fps_monitor(delta, float(Engine.get_frames_per_second()), is_active_unpaused)

	if active_renderer == MODE_3D_LIVE and _model_pivot != null and _subviewport != null:
		_turntable_angle += delta * 0.85
		_model_pivot.rotation.y = _turntable_angle
		_render_throttle_accum += delta
		if _render_throttle_accum >= 0.05:
			_render_throttle_accum = 0.0
			_subviewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func set_portrait_mode(mode: String) -> void:
	configured_mode = mode if mode in [MODE_AUTO, MODE_3D_LIVE, MODE_2D_PAPERDOLL] else MODE_AUTO
	_auto_fallback_fired = false
	_low_fps_accum_sec = 0.0
	_match_warmup_sec = 0.0
	if configured_mode == MODE_2D_PAPERDOLL:
		_apply_active_renderer(MODE_2D_PAPERDOLL)
	else:
		_apply_active_renderer(MODE_3D_LIVE)


func set_accent_color(col: Color) -> void:
	accent_color = col
	if _paperdoll_2d is Paperdoll2DCanvas:
		(_paperdoll_2d as Paperdoll2DCanvas).accent = col
		_paperdoll_2d.queue_redraw()


func set_vehicle_state(p_vehicle_id: StringName, p_team_id: int, p_hp_ratio: float) -> void:
	var changed_vid: bool = (vehicle_id != p_vehicle_id)
	vehicle_id = p_vehicle_id if p_vehicle_id != &"" else &"tank"
	team_id = p_team_id
	hp_ratio = clampf(p_hp_ratio, 0.0, 1.0)

	if changed_vid:
		_rebuild_3d_mini_mesh()
	_update_damage_tint()

	if _paperdoll_2d is Paperdoll2DCanvas:
		var pd := _paperdoll_2d as Paperdoll2DCanvas
		pd.vehicle_id = vehicle_id
		pd.hp_ratio = hp_ratio
		pd.queue_redraw()

	if _damage_badge != null:
		if hp_ratio <= 0.30:
			_damage_badge.text = "CRITICAL"
			_damage_badge.add_theme_color_override("font_color", Color(1.0, 0.28, 0.24, 1.0))
		elif hp_ratio <= 0.65:
			_damage_badge.text = "DAMAGED"
			_damage_badge.add_theme_color_override("font_color", Color(0.96, 0.74, 0.20, 1.0))
		else:
			_damage_badge.text = "NOMINAL"
			_damage_badge.add_theme_color_override("font_color", Color(0.38, 0.92, 0.56, 1.0))


## Deterministic rolling FPS monitor usable by both runtime _process and headless tests.
func step_fps_monitor(delta: float, measured_fps: float, is_match_running_unpaused: bool) -> bool:
	if configured_mode != MODE_AUTO or active_renderer != MODE_3D_LIVE or _auto_fallback_fired:
		return false
	if not is_match_running_unpaused or delta <= 0.0:
		return false

	# Ignore the first 3.0 seconds of match load warm-up
	if _match_warmup_sec < WARMUP_IGNORE_SEC:
		_match_warmup_sec += delta
		return false

	if measured_fps > 0.0 and measured_fps < LOW_FPS_THRESHOLD:
		_low_fps_accum_sec += delta
		if _low_fps_accum_sec >= FALLBACK_SUSTAIN_SEC:
			_auto_fallback_fired = true
			_apply_active_renderer(MODE_2D_PAPERDOLL)
			auto_fallback_triggered.emit(FALLBACK_NOTICE_TEXT)
			return true
	else:
		_low_fps_accum_sec = maxf(0.0, _low_fps_accum_sec - delta * 0.5)
	return false


func get_active_renderer() -> String:
	return active_renderer


func _apply_active_renderer(renderer_mode: String) -> void:
	active_renderer = renderer_mode
	var show_3d: bool = (active_renderer == MODE_3D_LIVE)
	if _viewport_container != null:
		_viewport_container.visible = show_3d
	if _paperdoll_2d != null:
		_paperdoll_2d.visible = not show_3d
		if not show_3d:
			_paperdoll_2d.queue_redraw()


func _build_ui() -> void:
	var stack := Control.new()
	stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stack)

	# 3D Live SubViewport (160x112, own World3D)
	_viewport_container = SubViewportContainer.new()
	_viewport_container.name = &"Portrait3DContainer"
	_viewport_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport_container.stretch = true
	_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_viewport_container)

	_subviewport = SubViewport.new()
	_subviewport.name = &"Portrait3DViewport"
	_subviewport.size = Vector2i(160, 112)
	_subviewport.own_world_3d = true
	_subviewport.transparent_bg = false
	_subviewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_viewport_container.add_child(_subviewport)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 2.6, 4.4)
	cam.look_at_from_position(Vector3(0.0, 2.6, 4.4), Vector3(0.0, 0.4, 0.0), Vector3.UP)
	_subviewport.add_child(cam)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45.0, 35.0, 0.0)
	light.light_energy = 1.6
	_subviewport.add_child(light)

	_model_pivot = Node3D.new()
	_model_pivot.name = &"MiniVehiclePivot"
	_subviewport.add_child(_model_pivot)

	# 2D Paperdoll fallback/mode
	_paperdoll_2d = Paperdoll2DCanvas.new()
	_paperdoll_2d.name = &"Portrait2DPaperdoll"
	_paperdoll_2d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_paperdoll_2d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_paperdoll_2d)

	# Corner damage state badge
	_damage_badge = Label.new()
	_damage_badge.name = &"PortraitDamageBadge"
	_damage_badge.text = "NOMINAL"
	_damage_badge.position = Vector2(6.0, 4.0)
	_damage_badge.add_theme_font_size_override("font_size", 10)
	stack.add_child(_damage_badge)

	_rebuild_3d_mini_mesh()


func _rebuild_3d_mini_mesh() -> void:
	if _model_pivot == null:
		return
	for c: Node in _model_pivot.get_children():
		c.queue_free()

	_model_mat = StandardMaterial3D.new()
	_update_damage_tint()

	var hull := MeshInstance3D.new()
	var box := BoxMesh.new()
	match vehicle_id:
		&"jeep":
			box.size = Vector3(1.5, 0.7, 2.4)
		&"asv":
			box.size = Vector3(2.2, 1.3, 3.0)
		&"helicopter":
			box.size = Vector3(1.2, 0.9, 2.8)
		_:
			box.size = Vector3(2.0, 0.95, 2.8)
	hull.mesh = box
	hull.position = Vector3(0.0, 0.45, 0.0)
	hull.material_override = _model_mat
	_model_pivot.add_child(hull)

	if vehicle_id == &"tank":
		var barrel := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.24, 0.24, 2.2)
		barrel.mesh = bm
		barrel.position = Vector3(0.0, 1.0, -1.2)
		barrel.material_override = _model_mat
		_model_pivot.add_child(barrel)
	elif vehicle_id == &"helicopter":
		var rotor := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(3.4, 0.08, 0.22)
		rotor.mesh = rm
		rotor.position = Vector3(0.0, 1.2, 0.0)
		rotor.material_override = _model_mat
		_model_pivot.add_child(rotor)


func _update_damage_tint() -> void:
	if _model_mat == null:
		return
	var base: Color = Color(0.20, 0.54, 0.94, 1.0) if team_id == DataTypes.TEAM_BLUE else Color(0.92, 0.26, 0.24, 1.0)
	if hp_ratio <= 0.30:
		_model_mat.albedo_color = base.lerp(Color(0.95, 0.22, 0.16, 1.0), 0.60)
		_model_mat.emission_enabled = true
		_model_mat.emission = Color(0.90, 0.24, 0.10, 1.0)
		_model_mat.emission_energy_multiplier = 0.65
	elif hp_ratio <= 0.65:
		_model_mat.albedo_color = base.lerp(Color(0.92, 0.64, 0.18, 1.0), 0.35)
		_model_mat.emission_enabled = false
	else:
		_model_mat.albedo_color = base
		_model_mat.emission_enabled = false
