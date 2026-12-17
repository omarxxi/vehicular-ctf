class_name MinimapOverlay
extends Control
## Toggleable 2D tactical radar/minimap rendering team bases, flags, and vehicle markers
## mapped from 3D world coordinates (X, Z) into 2D minimap space.

signal minimap_visibility_changed(is_visible: bool)

const DEFAULT_WORLD_BOUNDS: Rect2 = Rect2(0.0, 0.0, 480.0, 320.0)
const COLOR_BG: Color = Color(0.06, 0.09, 0.13, 0.82)
const COLOR_BORDER: Color = Color(0.32, 0.42, 0.56, 0.95)
const COLOR_GRID: Color = Color(0.2, 0.28, 0.38, 0.35)
const COLOR_BLUE: Color = Color(0.24, 0.56, 0.96, 1.0)
const COLOR_RED: Color = Color(0.92, 0.28, 0.28, 1.0)
const COLOR_NEUTRAL: Color = Color(0.85, 0.85, 0.85, 1.0)
const COLOR_FLAG_DROPPED: Color = Color(1.0, 0.88, 0.22, 1.0)
const COLOR_MINE: Color = Color(1.0, 0.45, 0.1, 0.9)

@export var world_bounds: Rect2 = DEFAULT_WORLD_BOUNDS
@export var minimap_padding_px: float = 10.0
@export var toggle_action: StringName = &"hud_toggle"

var _team_bases: Dictionary = {}
var _flags: Dictionary = {}
var _vehicles: Dictionary = {}
var _mines: Dictionary = {}
var _minimap_visible: bool = true


func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(260.0, 180.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_connect_game_events()
	queue_redraw()


func configure_from_map_data(map_data: DataTypes.MapData) -> void:
	if map_data == null:
		return
	var width_m: float = maxf(float(map_data.grid_width) * map_data.tile_size_m, 1.0)
	var height_m: float = maxf(float(map_data.grid_height) * map_data.tile_size_m, 1.0)
	world_bounds = Rect2(0.0, 0.0, width_m, height_m)

	_team_bases.clear()
	for base_raw: Variant in map_data.team_bases:
		if base_raw is Dictionary:
			var base_dict: Dictionary = base_raw
			var t_id: int = int(base_dict.get("team_id", DataTypes.TEAM_NEUTRAL))
			var tile: Variant = base_dict.get("center_tile", [0, 0])
			if tile is Array and tile.size() >= 2:
				var world_pos := Vector3(
					(float(tile[0]) + 0.5) * map_data.tile_size_m,
					0.0,
					(float(tile[1]) + 0.5) * map_data.tile_size_m
				)
				set_team_base(t_id, world_pos)

	for vault_raw: Variant in map_data.flag_vaults:
		if vault_raw is Dictionary:
			var vault_dict: Dictionary = vault_raw
			var t_id: int = int(vault_dict.get("team_id", DataTypes.TEAM_NEUTRAL))
			var tile: Variant = vault_dict.get("tile", [0, 0])
			if tile is Array and tile.size() >= 2:
				var world_pos := Vector3(
					(float(tile[0]) + 0.5) * map_data.tile_size_m,
					0.0,
					(float(tile[1]) + 0.5) * map_data.tile_size_m
				)
				set_flag_marker(t_id, world_pos, DataTypes.FLAG_VAULT)

	queue_redraw()


func set_team_base(team_id: int, world_pos: Vector3) -> void:
	_team_bases[team_id] = world_pos
	queue_redraw()


func set_flag_marker(team_id: int, world_pos: Vector3, state: StringName) -> void:
	_flags[team_id] = {
		"pos": world_pos,
		"state": state,
	}
	queue_redraw()


func set_vehicle_marker(
	unit_id: int,
	team_id: int,
	world_pos: Vector3,
	vehicle_type: StringName = &""
) -> void:
	_vehicles[unit_id] = {
		"team_id": team_id,
		"pos": world_pos,
		"vehicle_type": vehicle_type,
	}
	queue_redraw()


func remove_vehicle_marker(unit_id: int) -> void:
	if _vehicles.erase(unit_id):
		queue_redraw()


func clear_vehicle_markers() -> void:
	_vehicles.clear()
	queue_redraw()


func set_mine_marker(mine_id: StringName, world_pos: Vector3) -> void:
	_mines[mine_id] = world_pos
	queue_redraw()


func remove_mine_marker(mine_id: StringName) -> void:
	if _mines.erase(mine_id):
		queue_redraw()


func set_minimap_visible(enabled: bool) -> void:
	_minimap_visible = enabled
	visible = enabled
	minimap_visibility_changed.emit(enabled)


func toggle_minimap() -> bool:
	set_minimap_visible(not _minimap_visible)
	return _minimap_visible


func is_minimap_visible() -> bool:
	return _minimap_visible


func get_vehicle_marker_count() -> int:
	return _vehicles.size()


func get_flag_marker(team_id: int) -> Dictionary:
	var raw: Variant = _flags.get(team_id, {})
	return raw if raw is Dictionary else {}


func world_to_minimap(world_pos: Vector3) -> Vector2:
	var draw_size: Vector2 = size if size.x > 0.0 and size.y > 0.0 else custom_minimum_size
	var usable_w: float = maxf(draw_size.x - minimap_padding_px * 2.0, 1.0)
	var usable_h: float = maxf(draw_size.y - minimap_padding_px * 2.0, 1.0)
	var bounds_w: float = maxf(world_bounds.size.x, 0.001)
	var bounds_h: float = maxf(world_bounds.size.y, 0.001)
	var norm_x: float = clampf((world_pos.x - world_bounds.position.x) / bounds_w, 0.0, 1.0)
	var norm_y: float = clampf((world_pos.z - world_bounds.position.y) / bounds_h, 0.0, 1.0)
	return Vector2(
		minimap_padding_px + norm_x * usable_w,
		minimap_padding_px + norm_y * usable_h
	)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size if size.x > 0.0 and size.y > 0.0 else custom_minimum_size)
	draw_rect(rect, COLOR_BG, true)
	draw_rect(rect, COLOR_BORDER, false, 2.0)

	# Subtle tactical quadrant grid lines
	var mid_x: float = rect.size.x * 0.5
	var mid_y: float = rect.size.y * 0.5
	draw_line(Vector2(mid_x, 2.0), Vector2(mid_x, rect.size.y - 2.0), COLOR_GRID, 1.0)
	draw_line(Vector2(2.0, mid_y), Vector2(rect.size.x - 2.0, mid_y), COLOR_GRID, 1.0)

	# Render team bases (squares)
	for t_id: Variant in _team_bases.keys():
		var base_pos: Vector3 = _team_bases[t_id]
		var p: Vector2 = world_to_minimap(base_pos)
		var base_rect := Rect2(p - Vector2(7.0, 7.0), Vector2(14.0, 14.0))
		draw_rect(base_rect, _team_color(int(t_id)), false, 2.0)

	# Render detected mines (small orange diamonds/circles)
	for m_id: Variant in _mines.keys():
		var mine_pos: Vector3 = _mines[m_id]
		draw_circle(world_to_minimap(mine_pos), 2.5, COLOR_MINE)

	# Render vehicles (filled circles; air units outlined in white)
	for u_id: Variant in _vehicles.keys():
		var v_data: Dictionary = _vehicles[u_id]
		var p: Vector2 = world_to_minimap(v_data.get("pos", Vector3.ZERO))
		var t_id: int = int(v_data.get("team_id", DataTypes.TEAM_NEUTRAL))
		var v_type: StringName = v_data.get("vehicle_type", &"")
		draw_circle(p, 4.5, _team_color(t_id))
		if v_type == &"helicopter":
			draw_arc(p, 6.5, 0.0, TAU, 16, Color.WHITE, 1.2)

	# Render flags (triangles)
	for f_team: Variant in _flags.keys():
		var f_data: Dictionary = _flags[f_team]
		var p: Vector2 = world_to_minimap(f_data.get("pos", Vector3.ZERO))
		var state: StringName = f_data.get("state", DataTypes.FLAG_VAULT)
		var flag_color: Color = COLOR_FLAG_DROPPED if state == DataTypes.FLAG_DROPPED else _team_color(int(f_team))
		var tri := PackedVector2Array([
			p + Vector2(0.0, -7.0),
			p + Vector2(6.0, 5.0),
			p + Vector2(-6.0, 5.0),
		])
		draw_colored_polygon(tri, flag_color)


func _connect_game_events() -> void:
	var events := get_node_or_null("/root/GameEvents")
	if events == null:
		return
	if events.has_signal(&"flag_state_changed") and not events.is_connected(&"flag_state_changed", _on_flag_state_changed):
		events.connect(&"flag_state_changed", _on_flag_state_changed)
	if events.has_signal(&"unit_destroyed") and not events.is_connected(&"unit_destroyed", _on_unit_destroyed):
		events.connect(&"unit_destroyed", _on_unit_destroyed)


func _on_flag_state_changed(
	team_id: int,
	new_state: StringName,
	_carrier_id: int,
	world_pos: Vector3
) -> void:
	set_flag_marker(team_id, world_pos, new_state)


func _on_unit_destroyed(
	unit_id: int,
	_team_id: int,
	_vehicle_type: StringName,
	_killer_id: int,
	_world_pos: Vector3
) -> void:
	remove_vehicle_marker(unit_id)


func _team_color(team_id: int) -> Color:
	if team_id == DataTypes.TEAM_BLUE:
		return COLOR_BLUE
	if team_id == DataTypes.TEAM_RED:
		return COLOR_RED
	return COLOR_NEUTRAL
