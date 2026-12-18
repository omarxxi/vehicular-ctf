class_name MinimapOverlay
extends Control
## Tactical 2D radar/minimap rendering faint water/bridge silhouettes, team bases,
## flags, neutral Radar/Tower capture nodes, mines, vehicles, and Fog of War shading.

signal minimap_visibility_changed(is_visible: bool)

const DEFAULT_WORLD_BOUNDS: Rect2 = Rect2(0.0, 0.0, 480.0, 320.0)
const COLOR_BG: Color = Color(0.05, 0.07, 0.10, 0.92)
const COLOR_BORDER: Color = Color(0.36, 0.48, 0.62, 0.95)
const COLOR_GRID: Color = Color(0.20, 0.28, 0.38, 0.28)
const COLOR_WATER: Color = Color(0.10, 0.26, 0.44, 0.65)
const COLOR_BRIDGE: Color = Color(0.56, 0.48, 0.36, 0.85)
const COLOR_WALL: Color = Color(0.24, 0.28, 0.34, 0.72)
const COLOR_BLUE: Color = Color(0.24, 0.58, 0.98, 1.0)
const COLOR_RED: Color = Color(0.94, 0.28, 0.26, 1.0)
const COLOR_NEUTRAL: Color = Color(0.76, 0.82, 0.88, 1.0)
const COLOR_FLAG_DROPPED: Color = Color(1.0, 0.86, 0.20, 1.0)
const COLOR_MINE: Color = Color(1.0, 0.45, 0.12, 0.92)
const COLOR_FOW_SHADE: Color = Color(0.02, 0.03, 0.05, 0.48)

@export var world_bounds: Rect2 = DEFAULT_WORLD_BOUNDS
@export var minimap_toggle_action: StringName = &"hud_toggle"

var _team_bases: Dictionary = {}
var _flags: Dictionary = {}
var _vehicles: Dictionary = {}
var _mines: Dictionary = {}
var _capture_nodes: Dictionary = {}
var _fow_sources: Array = []
var _terrain_rects: Array[Dictionary] = []
var _minimap_visible: bool = true


func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(240.0, 160.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_connect_game_events()
	queue_redraw()


func configure_from_map_data(map_data: DataTypes.MapData) -> void:
	if map_data == null:
		return
	var width_m: float = maxf(float(map_data.grid_width) * map_data.tile_size_m, 1.0)
	var height_m: float = maxf(float(map_data.grid_height) * map_data.tile_size_m, 1.0)
	world_bounds = Rect2(0.0, 0.0, width_m, height_m)

	# Cache water, bridge, and wall silhouettes for crisp minimap readability
	_terrain_rects.clear()
	for row_idx: int in range(map_data.grid.size()):
		var row_str: String = str(map_data.grid[row_idx])
		for col_idx: int in range(row_str.length()):
			var code: String = row_str.substr(col_idx, 1)
			var t_type: String = str(map_data.tile_legend.get(code, "ground"))
			if t_type == "deep_water" or t_type == "bridge_destructible" or t_type == "wall_solid":
				_terrain_rects.append({
					"type": t_type,
					"col": col_idx,
					"row": row_idx,
					"gw": map_data.grid_width,
					"gh": map_data.grid_height,
				})

	_team_bases.clear()
	for base_raw: Variant in map_data.team_bases:
		if base_raw is Dictionary:
			var d: Dictionary = base_raw as Dictionary
			var t_id: int = int(d.get("team_id", DataTypes.TEAM_NEUTRAL))
			var tile: Variant = d.get("center_tile", [0, 0])
			if tile is Array and (tile as Array).size() >= 2:
				var arr: Array = tile as Array
				set_team_base(t_id, Vector3((float(arr[0]) + 0.5) * map_data.tile_size_m, 0.0, (float(arr[1]) + 0.5) * map_data.tile_size_m))

	for vault_raw: Variant in map_data.flag_vaults:
		if vault_raw is Dictionary:
			var d: Dictionary = vault_raw as Dictionary
			var t_id: int = int(d.get("team_id", DataTypes.TEAM_NEUTRAL))
			var tile: Variant = d.get("tile", [0, 0])
			if tile is Array and (tile as Array).size() >= 2:
				var arr: Array = tile as Array
				set_flag_marker(t_id, Vector3((float(arr[0]) + 0.5) * map_data.tile_size_m, 0.0, (float(arr[1]) + 0.5) * map_data.tile_size_m), DataTypes.FLAG_VAULT)

	_capture_nodes.clear()
	for node_raw: Variant in map_data.neutral_nodes:
		if node_raw is Dictionary:
			var d: Dictionary = node_raw as Dictionary
			var nid: StringName = StringName(str(d.get("id", "node")))
			var ntype: StringName = StringName(str(d.get("node_type", "radar")))
			var tile: Variant = d.get("tile", [24, 16])
			if tile is Array and (tile as Array).size() >= 2:
				var arr: Array = tile as Array
				set_capture_node_marker(nid, ntype, DataTypes.TEAM_NEUTRAL, Vector3((float(arr[0]) + 0.5) * map_data.tile_size_m, 0.0, (float(arr[1]) + 0.5) * map_data.tile_size_m))

	queue_redraw()


func set_team_base(team_id: int, world_pos: Vector3) -> void:
	_team_bases[team_id] = world_pos
	queue_redraw()


func set_flag_marker(team_id: int, world_pos: Vector3, state: StringName) -> void:
	_flags[team_id] = {"pos": world_pos, "state": state}
	queue_redraw()


func set_capture_node_marker(node_id: StringName, node_type: StringName, owner_team_id: int, world_pos: Vector3) -> void:
	_capture_nodes[node_id] = {
		"type": node_type,
		"owner": owner_team_id,
		"pos": world_pos,
	}
	queue_redraw()


func set_fow_sources(sources: Array) -> void:
	_fow_sources = sources
	queue_redraw()


func set_vehicle_marker(unit_id: int, team_id: int, world_pos: Vector3, vehicle_type: StringName = &"") -> void:
	_vehicles[unit_id] = {"team_id": team_id, "pos": world_pos, "vehicle_type": vehicle_type}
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
	minimap_visibility_changed.emit(_minimap_visible)


func toggle_minimap() -> bool:
	set_minimap_visible(not _minimap_visible)
	return _minimap_visible


func is_minimap_visible() -> bool:
	return _minimap_visible


func get_vehicle_marker_count() -> int:
	return _vehicles.size()


func get_flag_marker(team_id: int) -> Dictionary:
	return _flags.get(team_id, {})


func world_to_minimap(world_pos: Vector3) -> Vector2:
	var w: float = maxf(world_bounds.size.x, 1.0)
	var h: float = maxf(world_bounds.size.y, 1.0)
	var nx: float = clampf((world_pos.x - world_bounds.position.x) / w, 0.0, 1.0)
	var ny: float = clampf((world_pos.z - world_bounds.position.y) / h, 0.0, 1.0)
	var pad: float = 5.0
	var inner := Vector2(maxf(size.x - pad * 2.0, 1.0), maxf(size.y - pad * 2.0, 1.0))
	return Vector2(pad + nx * inner.x, pad + ny * inner.y)


func _draw() -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return

	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BG, true)

	# Terrain silhouettes (water channels, bridges, walls)
	var pad: float = 5.0
	var inner_w: float = maxf(size.x - pad * 2.0, 1.0)
	var inner_h: float = maxf(size.y - pad * 2.0, 1.0)
	for tr: Dictionary in _terrain_rects:
		var cw: float = inner_w / float(maxi(1, int(tr["gw"])))
		var ch: float = inner_h / float(maxi(1, int(tr["gh"])))
		var rx: float = pad + float(int(tr["col"])) * cw
		var ry: float = pad + float(int(tr["row"])) * ch
		var col: Color = COLOR_WALL
		if tr["type"] == "deep_water":
			col = COLOR_WATER
		elif tr["type"] == "bridge_destructible":
			col = COLOR_BRIDGE
		draw_rect(Rect2(rx, ry, cw + 0.5, ch + 0.5), col, true)

	# Subtle tactical grid lines
	for i: int in range(1, 4):
		var gx: float = size.x * (float(i) / 4.0)
		var gy: float = size.y * (float(i) / 4.0)
		draw_line(Vector2(gx, 2.0), Vector2(gx, size.y - 2.0), COLOR_GRID, 1.0)
		draw_line(Vector2(2.0, gy), Vector2(size.x - 2.0, gy), COLOR_GRID, 1.0)

	# Fog of War shaded veil + bright friendly vision circles
	if not _fow_sources.is_empty():
		draw_rect(Rect2(Vector2(pad, pad), Vector2(inner_w, inner_h)), COLOR_FOW_SHADE, true)
		var scale_x: float = inner_w / maxf(world_bounds.size.x, 1.0)
		for src_v: Variant in _fow_sources:
			if src_v is Dictionary:
				var d: Dictionary = src_v as Dictionary
				var pt: Vector2 = world_to_minimap(d.get("pos", Vector3.ZERO))
				var rad_px: float = float(d.get("radius", 24.0)) * scale_x
				draw_circle(pt, rad_px, Color(0.28, 0.42, 0.58, 0.22))
				draw_arc(pt, rad_px, 0.0, TAU, 24, Color(0.42, 0.68, 0.92, 0.45), 1.0)

	# Bases
	for tid: Variant in _team_bases.keys():
		var pt: Vector2 = world_to_minimap(_team_bases[tid])
		draw_rect(Rect2(pt - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), _team_color(int(tid)), true)

	# Neutral / Captured Radar & Tower nodes
	for nid: Variant in _capture_nodes.keys():
		var nd: Dictionary = _capture_nodes[nid]
		var pt: Vector2 = world_to_minimap(nd["pos"])
		var col: Color = _team_color(int(nd["owner"]))
		if nd["type"] == CaptureNode.NODE_TYPE_RADAR:
			draw_arc(pt, 6.0, 0.0, TAU, 16, col, 1.8)
			draw_circle(pt, 2.5, col)
		else:
			var tri := PackedVector2Array([pt + Vector2(0, -5), pt + Vector2(5, 4), pt + Vector2(-5, 4)])
			draw_colored_polygon(tri, col)

	# Mines
	for mine_id: Variant in _mines.keys():
		draw_circle(world_to_minimap(_mines[mine_id]), 2.5, COLOR_MINE)

	# Flags / Flag Buildings (unmistakable diamond + outer halo ring)
	for tid: Variant in _flags.keys():
		var fd: Dictionary = _flags[tid]
		var pt: Vector2 = world_to_minimap(fd["pos"])
		var col: Color = COLOR_FLAG_DROPPED if fd["state"] == DataTypes.FLAG_DROPPED else _team_color(int(tid))
		draw_arc(pt, 7.5, 0.0, TAU, 16, Color(1.0, 0.94, 0.55, 0.90), 1.5)
		var diamond := PackedVector2Array([pt + Vector2(0, -6), pt + Vector2(6, 0), pt + Vector2(0, 6), pt + Vector2(-6, 0)])
		draw_colored_polygon(diamond, col)

	# Vehicles
	for uid: Variant in _vehicles.keys():
		var vd: Dictionary = _vehicles[uid]
		draw_circle(world_to_minimap(vd["pos"]), 3.5, _team_color(int(vd["team_id"])))

	# Crisp outer hairline border
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BORDER, false, 1.5)


func _team_color(tid: int) -> Color:
	if tid == DataTypes.TEAM_BLUE:
		return COLOR_BLUE
	if tid == DataTypes.TEAM_RED:
		return COLOR_RED
	return COLOR_NEUTRAL


func _connect_game_events() -> void:
	var events := get_node_or_null("/root/GameEvents")
	if events == null:
		return
	if events.has_signal(&"flag_state_changed") and not events.is_connected(&"flag_state_changed", _on_flag_state_changed):
		events.connect(&"flag_state_changed", _on_flag_state_changed)
	if events.has_signal(&"capture_node_changed") and not events.is_connected(&"capture_node_changed", _on_capture_node_changed):
		events.connect(&"capture_node_changed", _on_capture_node_changed)


func _on_flag_state_changed(team_id: int, new_state: StringName, _carrier_id: int, world_pos: Vector3) -> void:
	set_flag_marker(team_id, world_pos, new_state)


func _on_capture_node_changed(node_id: StringName, node_type: StringName, owner_team_id: int, world_pos: Vector3) -> void:
	set_capture_node_marker(node_id, node_type, owner_team_id, world_pos)
