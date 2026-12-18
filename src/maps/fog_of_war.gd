class_name FogOfWarManager
extends Node3D
## Lightweight per-team Fog of War manager (ADR-001).
## Computes friendly vision circles from active vehicles (vision_radius), base turrets (32m),
## captured Central Radar (48m), and captured Firing Towers (30m).
## Hides enemy vehicles & mines outside friendly vision and exposes a lightweight shaded
## world-plane overlay + minimap circle list (performant for desktop & future Android builds).

const BASE_TURRET_VISION_RADIUS_M: float = 32.0
const FOW_GRID_COLS: int = 24
const FOW_GRID_ROWS: int = 16

var world_bounds: Rect2 = Rect2(0.0, 0.0, 480.0, 320.0)
var viewer_team_id: int = DataTypes.TEAM_BLUE
var enabled: bool = true

## Keyed by team_id -> Array[Dictionary] of { "pos": Vector3, "radius": float }
var _vision_sources: Dictionary = {
	DataTypes.TEAM_BLUE: [],
	DataTypes.TEAM_RED: [],
}

var _world_overlay_root: Node3D = null
var _world_fog_cells: Array[MeshInstance3D] = []
var _fog_material: StandardMaterial3D = null


func configure(bounds: Rect2, p_viewer_team_id: int = DataTypes.TEAM_BLUE, build_world_overlay: bool = true) -> void:
	world_bounds = bounds
	viewer_team_id = p_viewer_team_id
	if build_world_overlay:
		_rebuild_world_overlay()


func clear_sources() -> void:
	_vision_sources[DataTypes.TEAM_BLUE] = []
	_vision_sources[DataTypes.TEAM_RED] = []


func add_vision_source(team_id: int, world_pos: Vector3, radius_m: float) -> void:
	if team_id != DataTypes.TEAM_BLUE and team_id != DataTypes.TEAM_RED:
		return
	if radius_m <= 0.0:
		return
	var list: Array = _vision_sources[team_id]
	list.append({"pos": world_pos, "radius": radius_m})


func get_vision_sources(team_id: int) -> Array:
	return _vision_sources.get(team_id, [])


func is_point_visible_to_team(team_id: int, world_pos: Vector3) -> bool:
	if not enabled:
		return true
	var list: Array = _vision_sources.get(team_id, [])
	for src: Variant in list:
		if not (src is Dictionary):
			continue
		var d: Dictionary = src as Dictionary
		var src_pos: Vector3 = d.get("pos", Vector3.ZERO)
		var radius: float = float(d.get("radius", 0.0))
		var dx: float = world_pos.x - src_pos.x
		var dz: float = world_pos.z - src_pos.z
		if (dx * dx + dz * dz) <= (radius * radius):
			return true
	return false


## Updates visibility of enemy vehicles and mines for the viewer team and updates the world fog grid.
func apply_visibility(
	vehicles: Array,
	mines: Array,
	is_split_screen: bool = false
) -> void:
	for v_var: Variant in vehicles:
		if not (v_var is Node3D) or not is_instance_valid(v_var):
			continue
		var v := v_var as Node3D
		if is_split_screen or not enabled:
			v.visible = true
			continue
		var tid: int = int(v.get("team_id"))
		if tid == viewer_team_id:
			v.visible = true
		else:
			v.visible = is_point_visible_to_team(viewer_team_id, v.global_position)

	for m_var: Variant in mines:
		if not (m_var is Node3D) or not is_instance_valid(m_var):
			continue
		var m := m_var as Node3D
		if not enabled:
			m.visible = true
			continue
		var tid: int = int(m.get("team_id"))
		if tid == viewer_team_id:
			m.visible = true
		else:
			m.visible = is_point_visible_to_team(viewer_team_id, m.global_position)

	_update_world_overlay(is_split_screen)


func _rebuild_world_overlay() -> void:
	if _world_overlay_root != null and is_instance_valid(_world_overlay_root):
		_world_overlay_root.queue_free()
	_world_fog_cells.clear()

	_world_overlay_root = Node3D.new()
	_world_overlay_root.name = "FogOfWarOverlay"
	add_child(_world_overlay_root)

	_fog_material = StandardMaterial3D.new()
	_fog_material.albedo_color = Color(0.03, 0.05, 0.08, 0.42)
	_fog_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fog_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var cell_w: float = world_bounds.size.x / float(FOW_GRID_COLS)
	var cell_h: float = world_bounds.size.y / float(FOW_GRID_ROWS)
	var quad := PlaneMesh.new()
	quad.size = Vector2(cell_w + 0.5, cell_h + 0.5)

	for row: int in range(FOW_GRID_ROWS):
		for col: int in range(FOW_GRID_COLS):
			var cell := MeshInstance3D.new()
			cell.mesh = quad
			cell.material_override = _fog_material
			cell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cell.position = Vector3(
				world_bounds.position.x + (float(col) + 0.5) * cell_w,
				12.6,
				world_bounds.position.y + (float(row) + 0.5) * cell_h
			)
			_world_overlay_root.add_child(cell)
			_world_fog_cells.append(cell)


func _update_world_overlay(is_split_screen: bool) -> void:
	if _world_fog_cells.is_empty():
		return
	var show_world_fog: bool = enabled and not is_split_screen
	for cell: MeshInstance3D in _world_fog_cells:
		if not is_instance_valid(cell):
			continue
		if not show_world_fog:
			cell.visible = false
		else:
			cell.visible = not is_point_visible_to_team(viewer_team_id, cell.position)
