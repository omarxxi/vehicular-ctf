class_name MapBuilder
extends Node3D
## Runtime JSON-to-graybox 3D map instancer.
## Reads DataTypes.MapData (or DataRegistry.get_map_data(map_id)) and builds
## StaticBody3D tiles, destructible structures, turrets, resupply bays, and CTF objectives
## with all graybox CSGBox3D visuals isolated inside VisualRoot children.

const GROUND_SLAB_HEIGHT: float = 1.0
const SOLID_WALL_HEIGHT: float = 12.0
const DESTRUCTIBLE_WALL_HEIGHT: float = 5.0
const BRIDGE_DECK_HEIGHT: float = 0.6
const WATER_SURFACE_Y: float = -1.5
const COMMAND_CORE_DEFAULT_HP: int = 500
const DESTRUCTIBLE_WALL_DEFAULT_HP: int = 200

const COLOR_GROUND: Color = Color(0.42, 0.48, 0.36)
const COLOR_WALL_SOLID: Color = Color(0.26, 0.28, 0.31)
const COLOR_WALL_DESTRUCTIBLE: Color = Color(0.68, 0.44, 0.24)
const COLOR_DEEP_WATER: Color = Color(0.08, 0.24, 0.44)
const COLOR_BRIDGE: Color = Color(0.54, 0.54, 0.58)
const COLOR_BASE_BLUE: Color = Color(0.20, 0.38, 0.64)
const COLOR_BASE_RED: Color = Color(0.64, 0.22, 0.22)
const COLOR_VAULT_DOOR: Color = Color(0.82, 0.66, 0.20)
const COLOR_COMMAND_CORE: Color = Color(0.86, 0.86, 0.90)
const COLOR_TURRET: Color = Color(0.32, 0.32, 0.36)
const COLOR_BAY: Color = Color(0.24, 0.72, 0.42)
const COLOR_CAPTURE_PAD: Color = Color(0.92, 0.84, 0.26)

const WATER_SHADER_PATH: String = "res://src/maps/water_surface.gdshader"
const TERRAIN_SHADER_PATH: String = "res://src/maps/terrain_detail.gdshader"
const COLOR_BEACON_BLUE: Color = Color(0.20, 0.58, 1.0, 1.0)
const COLOR_BEACON_RED: Color = Color(0.98, 0.22, 0.20, 1.0)
const HIGH_GROUND_HEIGHT: float = 4.0

var map_root: Node3D = null
var current_map_data: DataTypes.MapData = null
var flags: Dictionary = {}
var structures: Dictionary = {}
var turrets: Array[BaseTurret] = []
var resupply_bays: Array[ResupplyBay] = []
var capture_pads: Dictionary = {}
var capture_nodes: Array[CaptureNode] = []
var infantry_units: Array[InfantryUnit] = []
var ramp_positions: Array[Vector3] = []
var base_lights: Array = []
var beacon_lights: Array = []
var water_materials: Array = []
var _shared_water_material: ShaderMaterial = null
var _terrain_material_cache: Dictionary = {}
var _flag_beacon_materials: Array = []
var _bridge_water_blockers: Dictionary = {}
var _beacon_pulse_time: float = 0.0


func build_map(map_id: StringName) -> Node3D:
	var registry: Node = _get_data_registry()
	if registry == null:
		push_error("MapBuilder: DataRegistry autoload not available.")
		return null
	var map_data: DataTypes.MapData = registry.call("get_map_data", map_id)
	if map_data == null:
		push_error("MapBuilder: Unknown map_id '%s'." % str(map_id))
		return null
	return build_from_map_data(map_data)


func build_from_map_data(map_data: DataTypes.MapData) -> Node3D:
	clear_map()
	if map_data == null:
		push_error("MapBuilder: map_data is null.")
		return null

	current_map_data = map_data
	map_root = Node3D.new()
	map_root.name = "MapRoot_%s" % str(map_data.map_id)
	add_child(map_root)

	var tiles_root := Node3D.new()
	tiles_root.name = "Tiles"
	map_root.add_child(tiles_root)

	var structures_root := Node3D.new()
	structures_root.name = "Structures"
	map_root.add_child(structures_root)

	var objectives_root := Node3D.new()
	objectives_root.name = "Objectives"
	map_root.add_child(objectives_root)

	var tile_size: float = map_data.tile_size_m
	_build_outer_apron(tiles_root, map_data.grid_width, map_data.grid_height, tile_size)
	_build_map_boundaries(tiles_root, map_data.grid_width, map_data.grid_height, tile_size)
	var wall_overrides: Dictionary = _index_destructible_walls(map_data.destructible_walls)
	var bridge_tile_set: Dictionary = _index_bridge_tiles(map_data.destructible_bridges)

	for row_idx: int in range(map_data.grid.size()):
		var row_str: String = str(map_data.grid[row_idx])
		for col_idx: int in range(row_str.length()):
			var code: String = row_str.substr(col_idx, 1)
			var tile_type: String = str(map_data.tile_legend.get(code, "ground"))
			var tile_coord := Vector2i(col_idx, row_idx)
			_build_tile(
				tiles_root,
				structures_root,
				tile_coord,
				tile_type,
				tile_size,
				wall_overrides,
				bridge_tile_set
			)

	_build_bridges(structures_root, map_data.destructible_bridges, tile_size)
	_build_flag_vaults(structures_root, objectives_root, map_data.flag_vaults, tile_size)
	_build_team_bases(structures_root, objectives_root, map_data.team_bases, tile_size)
	_build_spawn_bays(objectives_root, map_data.spawn_bays, tile_size)
	_build_turrets(structures_root, map_data.turrets, tile_size)
	_build_neutral_nodes(objectives_root, map_data.neutral_nodes, tile_size)
	_build_infantry_squads(objectives_root, map_data.infantry_squads, tile_size)
	_attach_stylized_structure_models()
	_build_environment_scatter(map_root, map_data, tile_size)

	return map_root


func _process(delta: float) -> void:
	if _flag_beacon_materials.is_empty():
		return
	_beacon_pulse_time += delta * 3.0
	var energy: float = 1.6 + 1.8 * (0.5 + 0.5 * sin(_beacon_pulse_time))
	for mat_v: Variant in _flag_beacon_materials:
		if mat_v is StandardMaterial3D:
			(mat_v as StandardMaterial3D).emission_energy_multiplier = energy


func clear_map() -> void:
	if map_root != null and is_instance_valid(map_root):
		remove_child(map_root)
		map_root.queue_free()
	map_root = null
	current_map_data = null
	flags.clear()
	structures.clear()
	turrets.clear()
	resupply_bays.clear()
	capture_pads.clear()
	capture_nodes.clear()
	infantry_units.clear()
	ramp_positions.clear()
	base_lights.clear()
	beacon_lights.clear()
	water_materials.clear()
	_flag_beacon_materials.clear()
	_bridge_water_blockers.clear()
	_shared_water_material = null
	_terrain_material_cache.clear()


func set_bridges_destructible(enabled: bool) -> void:
	for sid: Variant in structures.keys():
		var st: Variant = structures[sid]
		if st is DestructibleStructure and is_instance_valid(st):
			var ds := st as DestructibleStructure
			if ds.structure_type == &"bridge_destructible":
				ds.is_invulnerable = not enabled


static func tile_to_world(tile: Vector2i, tile_size: float = 10.0, y: float = 0.0) -> Vector3:
	return Vector3(
		(float(tile.x) + 0.5) * tile_size,
		y,
		(float(tile.y) + 0.5) * tile_size
	)


func _build_tile(
	tiles_root: Node3D,
	structures_root: Node3D,
	tile: Vector2i,
	tile_type: String,
	tile_size: float,
	wall_overrides: Dictionary,
	bridge_tile_set: Dictionary
) -> void:
	match tile_type:
		"ground":
			tiles_root.add_child(_create_ground_tile(tile, tile_size, COLOR_GROUND))
		"base_floor_blue":
			tiles_root.add_child(_create_ground_tile(tile, tile_size, COLOR_BASE_BLUE))
		"base_floor_red":
			tiles_root.add_child(_create_ground_tile(tile, tile_size, COLOR_BASE_RED))
		"wall_solid":
			tiles_root.add_child(_create_solid_wall_tile(tile, tile_size))
		"wall_destructible":
			tiles_root.add_child(_create_ground_tile(tile, tile_size, COLOR_GROUND))
			var meta: Dictionary = wall_overrides.get(tile, {})
			var wall_id: StringName = StringName(str(meta.get("id", "dwall_%d_%d" % [tile.x, tile.y])))
			var wall_hp: int = int(meta.get("hp", DESTRUCTIBLE_WALL_DEFAULT_HP))
			var wall: DestructibleStructure = _create_destructible_box(
				wall_id,
				&"wall_destructible",
				DataTypes.TEAM_NEUTRAL,
				wall_hp,
				false,
				tile_to_world(tile, tile_size, DESTRUCTIBLE_WALL_HEIGHT * 0.5),
				Vector3(tile_size, DESTRUCTIBLE_WALL_HEIGHT, tile_size),
				COLOR_WALL_DESTRUCTIBLE,
				DataTypes.LAYER_WALLS_STRUCTURES
			)
			structures_root.add_child(wall)
			structures[wall_id] = wall
		"deep_water":
			tiles_root.add_child(_create_deep_water_tile(tile, tile_size, true))
		"shallow_water":
			tiles_root.add_child(_create_shallow_water_tile(tile, tile_size))
		"high_ground":
			tiles_root.add_child(_create_high_ground_tile(tile, tile_size))
		"ramp":
			tiles_root.add_child(_create_ramp_tile(tile, tile_size))
		"bridge_destructible":
			# Place deep-water visual beneath bridge tiles with its blocker DISABLED while the bridge is intact
			# so Tank & ASV drive smoothly across bridges; re-enabled automatically if/when the bridge is destroyed.
			var water_under: StaticBody3D = _create_deep_water_tile(tile, tile_size, false)
			tiles_root.add_child(water_under)
			_bridge_water_blockers[tile] = water_under
			if not bridge_tile_set.has(tile):
				var fallback_id: StringName = StringName("bridge_%d_%d" % [tile.x, tile.y])
				var span: DestructibleStructure = _create_destructible_box(
					fallback_id,
					&"bridge_destructible",
					DataTypes.TEAM_NEUTRAL,
					350,
					false,
					tile_to_world(tile, tile_size, -BRIDGE_DECK_HEIGHT * 0.5),
					Vector3(tile_size, BRIDGE_DECK_HEIGHT, tile_size),
					COLOR_BRIDGE,
					DataTypes.LAYER_TERRAIN_GROUND
				)
				span.set_collision_layer_value(DataTypes.LAYER_WALLS_STRUCTURES, true)
				span.destroyed.connect(func(_s: DestructibleStructure) -> void: _enable_water_blocker(water_under))
				structures_root.add_child(span)
				structures[fallback_id] = span
		_:
			tiles_root.add_child(_create_ground_tile(tile, tile_size, COLOR_GROUND))


func _build_bridges(structures_root: Node3D, bridges_data: Array, tile_size: float) -> void:
	for entry: Variant in bridges_data:
		if not (entry is Dictionary):
			continue
		var d: Dictionary = entry as Dictionary
		var bridge_id: StringName = StringName(str(d.get("id", "bridge")))
		var bridge_hp: int = int(d.get("hp", 350))
		var is_repairable: bool = bool(d.get("repairable", false))
		var raw_tiles: Variant = d.get("tiles", [])
		if not (raw_tiles is Array) or (raw_tiles as Array).is_empty():
			continue

		var bridge := DestructibleStructure.new()
		bridge.name = str(bridge_id)
		bridge.configure(bridge_id, &"bridge_destructible", DataTypes.TEAM_NEUTRAL, bridge_hp, is_repairable)
		bridge.collision_layer = 0
		bridge.set_collision_layer_value(DataTypes.LAYER_TERRAIN_GROUND, true)
		bridge.set_collision_layer_value(DataTypes.LAYER_WALLS_STRUCTURES, true)
		bridge.collision_mask = 0

		var visual_root := Node3D.new()
		visual_root.name = "VisualRoot"
		bridge.add_child(visual_root)

		var mat := _make_material(Color(0.36, 0.37, 0.40))
		var curb_mat := _make_material(Color(0.76, 0.72, 0.60))
		var stripe_mat := _make_material(Color(0.95, 0.78, 0.22))
		var min_row: int = 99999
		var max_row: int = -99999
		for raw_coord_chk: Variant in (raw_tiles as Array):
			var c_chk: Vector2i = _parse_tile_coord(raw_coord_chk)
			min_row = mini(min_row, c_chk.y)
			max_row = maxi(max_row, c_chk.y)

		for raw_coord: Variant in (raw_tiles as Array):
			var coord: Vector2i = _parse_tile_coord(raw_coord)
			var local_pos: Vector3 = tile_to_world(coord, tile_size, -BRIDGE_DECK_HEIGHT * 0.5)

			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(tile_size, BRIDGE_DECK_HEIGHT, tile_size)
			col.shape = box
			col.position = local_pos
			bridge.add_child(col)

			var csg := CSGBox3D.new()
			csg.size = Vector3(tile_size, BRIDGE_DECK_HEIGHT, tile_size)
			csg.position = local_pos
			csg.use_collision = false
			csg.material = mat
			visual_root.add_child(csg)

			# Subtle center yellow dashed road stripe so bridges read unmistakably as road decks
			var stripe := CSGBox3D.new()
			stripe.size = Vector3(tile_size * 0.55, 0.06, 0.45)
			stripe.position = local_pos + Vector3(0.0, BRIDGE_DECK_HEIGHT * 0.5 + 0.03, 0.0)
			stripe.use_collision = false
			stripe.material = stripe_mat
			visual_root.add_child(stripe)

			# Raised side curbs/rails on outer bridge edges
			if coord.y == min_row:
				var curb_n := CSGBox3D.new()
				curb_n.size = Vector3(tile_size, 0.65, 0.55)
				curb_n.position = local_pos + Vector3(0.0, BRIDGE_DECK_HEIGHT * 0.5 + 0.32, -tile_size * 0.5 + 0.28)
				curb_n.use_collision = false
				curb_n.material = curb_mat
				visual_root.add_child(curb_n)
			if coord.y == max_row:
				var curb_s := CSGBox3D.new()
				curb_s.size = Vector3(tile_size, 0.65, 0.55)
				curb_s.position = local_pos + Vector3(0.0, BRIDGE_DECK_HEIGHT * 0.5 + 0.32, tile_size * 0.5 - 0.28)
				curb_s.use_collision = false
				curb_s.material = curb_mat
				visual_root.add_child(curb_s)

		var bridge_coords: Array[Vector2i] = []
		for raw_coord_b: Variant in (raw_tiles as Array):
			bridge_coords.append(_parse_tile_coord(raw_coord_b))
		bridge.destroyed.connect(func(_s: DestructibleStructure) -> void:
			for bc: Vector2i in bridge_coords:
				var wb: StaticBody3D = _bridge_water_blockers.get(bc, null) as StaticBody3D
				if wb != null and is_instance_valid(wb):
					_enable_water_blocker(wb)
		)

		structures_root.add_child(bridge)
		structures[bridge_id] = bridge


func _build_flag_vaults(
	structures_root: Node3D,
	objectives_root: Node3D,
	vaults_data: Array,
	tile_size: float
) -> void:
	for entry: Variant in vaults_data:
		if not (entry is Dictionary):
			continue
		var d: Dictionary = entry as Dictionary
		var team_id: int = int(d.get("team_id", DataTypes.TEAM_BLUE))
		var flag_tile: Vector2i = _parse_tile_coord(d.get("tile", [0, 0]))
		var door_tile: Vector2i = _parse_tile_coord(d.get("vault_door_tile", [0, 0]))
		var door_hp: int = int(d.get("vault_door_hp", 1200))

		var team_col: Color = COLOR_BASE_BLUE if team_id == DataTypes.TEAM_BLUE else COLOR_BASE_RED
		var door_id: StringName = StringName("vault_door_team_%d" % team_id)
		var compound_h: float = 7.2
		var door: DestructibleStructure = _create_destructible_box(
			door_id,
			&"vault_door",
			team_id,
			door_hp,
			false,
			tile_to_world(door_tile, tile_size, compound_h * 0.5),
			Vector3(tile_size * 1.15, compound_h, tile_size * 1.15),
			COLOR_VAULT_DOOR,
			DataTypes.LAYER_WALLS_STRUCTURES
		)
		# Fortified compound parapet + team-colored accent band + world-space HP bar
		var door_vr: Node3D = door.get_node_or_null("VisualRoot") as Node3D
		if door_vr != null:
			var parapet := CSGBox3D.new()
			parapet.name = "CompoundParapet"
			parapet.size = Vector3(tile_size * 0.85, 1.4, tile_size * 0.85)
			parapet.position = Vector3(0.0, compound_h * 0.5 + 0.7, 0.0)
			parapet.use_collision = false
			parapet.material = _make_material(team_col)
			door_vr.add_child(parapet)

			var hp_bg := CSGBox3D.new()
			hp_bg.name = "HPBarBG"
			hp_bg.size = Vector3(8.4, 0.65, 0.65)
			hp_bg.position = Vector3(0.0, compound_h * 0.5 + 3.4, 0.0)
			hp_bg.use_collision = false
			hp_bg.material = _make_material(Color(0.08, 0.10, 0.14))
			door_vr.add_child(hp_bg)

			var hp_fill := CSGBox3D.new()
			hp_fill.name = "HPBarFill"
			hp_fill.size = Vector3(8.0, 0.72, 0.72)
			hp_fill.position = Vector3(0.0, compound_h * 0.5 + 3.4, 0.0)
			hp_fill.use_collision = false
			var hp_mat := StandardMaterial3D.new()
			hp_mat.albedo_color = team_col
			hp_mat.emission_enabled = true
			hp_mat.emission = team_col
			hp_mat.emission_energy_multiplier = 1.8
			hp_fill.material = hp_mat
			door_vr.add_child(hp_fill)

			var hp_label := Label3D.new()
			hp_label.name = "FlagBuildingHPLabel"
			hp_label.text = "FLAG BUILDING %d/%d" % [door_hp, door_hp]
			hp_label.position = Vector3(0.0, compound_h * 0.5 + 4.7, 0.0)
			hp_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			hp_label.font_size = 72
			hp_label.pixel_size = 0.025
			hp_label.modulate = Color(1.0, 0.96, 0.85, 1.0)
			hp_label.outline_size = 12
			door_vr.add_child(hp_label)

			door.damaged.connect(func(structure: DestructibleStructure, _amount: float, remaining_hp: int) -> void:
				var max_v: int = structure.hp_max if structure != null else door_hp
				var ratio: float = clampf(float(remaining_hp) / maxf(float(max_v), 1.0), 0.0, 1.0)
				if is_instance_valid(hp_fill):
					hp_fill.scale = Vector3(maxf(0.02, ratio), 1.0, 1.0)
					hp_fill.visible = remaining_hp > 0
				if is_instance_valid(hp_bg):
					hp_bg.visible = remaining_hp > 0
				if is_instance_valid(hp_label):
					hp_label.text = "FLAG BUILDING %d/%d" % [remaining_hp, max_v]
					hp_label.visible = remaining_hp > 0
			)

		_attach_flag_building_beacon(door, team_id, compound_h * 0.5 + 2.0)
		structures_root.add_child(door)
		structures[door_id] = door

		var flag := FlagController.new()
		flag.name = "Flag_Team_%d" % team_id
		var flag_pos: Vector3 = tile_to_world(flag_tile, tile_size, 0.0)
		flag.configure(team_id, flag_pos, door)

		# Bright, unmistakable Flag mesh (pole + glowing team banner + gold finial + beacon light)
		var flag_visual_root := Node3D.new()
		flag_visual_root.name = "VisualRoot"
		var pole := CSGBox3D.new()
		pole.size = Vector3(0.35, 6.2, 0.35)
		pole.position = Vector3(0.0, 3.1, 0.0)
		pole.use_collision = false
		pole.material = _make_material(Color(0.88, 0.90, 0.94))
		flag_visual_root.add_child(pole)

		var banner := CSGBox3D.new()
		banner.name = "FlagBanner"
		banner.size = Vector3(3.4, 2.0, 0.25)
		banner.position = Vector3(1.85, 4.9, 0.0)
		banner.use_collision = false
		var banner_mat := StandardMaterial3D.new()
		banner_mat.albedo_color = team_col
		banner_mat.emission_enabled = true
		banner_mat.emission = team_col
		banner_mat.emission_energy_multiplier = 2.4
		banner.material = banner_mat
		flag_visual_root.add_child(banner)

		var flag_light := OmniLight3D.new()
		flag_light.name = "FlagBeaconLight"
		flag_light.position = Vector3(0.0, 6.6, 0.0)
		flag_light.omni_range = 8.0
		flag_light.light_color = team_col
		flag_light.light_energy = 2.2
		flag_light.shadow_enabled = false
		flag_visual_root.add_child(flag_light)
		beacon_lights.append(flag_light)

		flag.add_child(flag_visual_root)

		objectives_root.add_child(flag)
		flags[team_id] = flag


func _build_team_bases(
	structures_root: Node3D,
	objectives_root: Node3D,
	bases_data: Array,
	tile_size: float
) -> void:
	for entry: Variant in bases_data:
		if not (entry is Dictionary):
			continue
		var d: Dictionary = entry as Dictionary
		var team_id: int = int(d.get("team_id", DataTypes.TEAM_BLUE))
		var core_tile: Vector2i = _parse_tile_coord(d.get("command_core_tile", [0, 0]))
		var cap_tile: Vector2i = _parse_tile_coord(d.get("capture_pad_tile", [0, 0]))

		var core_id: StringName = StringName("command_core_team_%d" % team_id)
		var core: DestructibleStructure = _create_destructible_box(
			core_id,
			&"command_core",
			team_id,
			COMMAND_CORE_DEFAULT_HP,
			false,
			tile_to_world(core_tile, tile_size, 3.0),
			Vector3(tile_size * 0.8, 6.0, tile_size * 0.8),
			COLOR_COMMAND_CORE,
			DataTypes.LAYER_WALLS_STRUCTURES
		)
		structures_root.add_child(core)
		structures[core_id] = core

		var pad := Area3D.new()
		pad.name = "CapturePad_Team_%d" % team_id
		pad.position = tile_to_world(cap_tile, tile_size, 0.0)
		pad.collision_layer = 0
		pad.set_collision_layer_value(DataTypes.LAYER_TRIGGERS, true)
		pad.collision_mask = 0
		pad.set_collision_mask_value(DataTypes.LAYER_GROUND_VEHICLES, true)
		pad.monitoring = true
		pad.monitorable = true

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(tile_size * 0.8, 3.0, tile_size * 0.8)
		col.shape = box
		col.position = Vector3(0.0, 1.5, 0.0)
		pad.add_child(col)

		var visual_root := Node3D.new()
		visual_root.name = "VisualRoot"
		var csg := CSGBox3D.new()
		csg.size = Vector3(tile_size * 0.8, 0.2, tile_size * 0.8)
		csg.position = Vector3(0.0, 0.1, 0.0)
		csg.use_collision = false
		csg.material = _make_material(COLOR_CAPTURE_PAD)
		visual_root.add_child(csg)
		pad.add_child(visual_root)

		# Warm-white base interior floodlight over Capture Pad
		_attach_base_floodlight(visual_root, Vector3(0.0, 12.0, 0.0), Color(1.0, 0.90, 0.72, 1.0), true)

		pad.body_entered.connect(_on_capture_pad_body_entered.bind(team_id))
		objectives_root.add_child(pad)
		capture_pads[team_id] = pad


func _build_spawn_bays(objectives_root: Node3D, bays_data: Array, tile_size: float) -> void:
	for entry: Variant in bays_data:
		if not (entry is Dictionary):
			continue
		var d: Dictionary = entry as Dictionary
		var team_id: int = int(d.get("team_id", DataTypes.TEAM_BLUE))
		var bay_tile: Vector2i = _parse_tile_coord(d.get("tile", [0, 0]))
		var exit_deg: float = float(d.get("exit_facing_deg", 90.0))

		var bay := ResupplyBay.new()
		bay.name = "ResupplyBay_Team_%d" % team_id
		bay.position = tile_to_world(bay_tile, tile_size, 0.0)
		bay.configure(team_id, exit_deg)

		var visual_root := Node3D.new()
		visual_root.name = "VisualRoot"
		var csg := CSGBox3D.new()
		csg.size = Vector3(6.0, 0.25, 6.0)
		csg.position = Vector3(0.0, 0.125, 0.0)
		csg.use_collision = false
		csg.material = _make_material(COLOR_BAY)
		visual_root.add_child(csg)
		bay.add_child(visual_root)

		# Warm amber floodlight inside Home Base Vehicle Bay / Resupply Pad
		_attach_base_floodlight(visual_root, Vector3(0.0, 11.0, 0.0), Color(1.0, 0.82, 0.56, 1.0), true)
		_attach_base_floodlight(visual_root, Vector3(0.0, 6.5, 0.0), Color(1.0, 0.92, 0.78, 1.0), false)

		objectives_root.add_child(bay)
		resupply_bays.append(bay)


func _build_turrets(structures_root: Node3D, turrets_data: Array, tile_size: float) -> void:
	for entry: Variant in turrets_data:
		if not (entry is Dictionary):
			continue
		var d: Dictionary = entry as Dictionary
		var turret_id: StringName = StringName(str(d.get("id", "turret")))
		var team_id: int = int(d.get("team_id", DataTypes.TEAM_NEUTRAL))
		var tile: Vector2i = _parse_tile_coord(d.get("tile", [0, 0]))
		var turret_type: StringName = StringName(str(d.get("turret_type", "dual")))
		var hp: int = int(d.get("hp", 140))
		var range_m: float = float(d.get("range_m", 42.0))

		var turret := BaseTurret.new()
		turret.name = str(turret_id)
		turret.position = tile_to_world(tile, tile_size, 0.0)
		turret.configure_turret(turret_id, team_id, turret_type, hp, range_m)
		turret.collision_layer = 0
		turret.set_collision_layer_value(DataTypes.LAYER_WALLS_STRUCTURES, true)
		turret.collision_mask = 0

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(3.0, 3.0, 3.0)
		col.shape = box
		col.position = Vector3(0.0, 1.5, 0.0)
		turret.add_child(col)

		var pivot := Node3D.new()
		pivot.name = "TurretPivot"
		pivot.position = Vector3(0.0, 2.2, 0.0)
		turret.add_child(pivot)

		var visual_root := Node3D.new()
		visual_root.name = "VisualRoot"
		var base_csg := CSGBox3D.new()
		base_csg.size = Vector3(3.4, 2.2, 3.4)
		base_csg.position = Vector3(0.0, 1.1, 0.0)
		base_csg.use_collision = false
		base_csg.material = _make_material(COLOR_TURRET)
		visual_root.add_child(base_csg)

		var team_col: Color = COLOR_BASE_BLUE if team_id == DataTypes.TEAM_BLUE else (COLOR_BASE_RED if team_id == DataTypes.TEAM_RED else COLOR_TURRET)
		var head := Node3D.new()
		head.name = "TurretHeadVisual"
		head.position = Vector3(0.0, 2.4, 0.0)
		visual_root.add_child(head)

		var dome := CSGBox3D.new()
		dome.size = Vector3(2.2, 1.2, 2.2)
		dome.use_collision = false
		dome.material = _make_material(team_col)
		head.add_child(dome)

		var barrel_pitch: float = 0.42 if turret_type == BaseTurret.TURRET_ANTI_AIR else 0.0
		for bx: float in [-0.45, 0.45]:
			var barrel := CSGBox3D.new()
			barrel.size = Vector3(0.24, 0.24, 2.6)
			barrel.position = Vector3(bx, 0.25 if barrel_pitch > 0.0 else 0.0, -1.65)
			barrel.rotation.x = barrel_pitch
			barrel.use_collision = false
			barrel.material = _make_material(Color(0.18, 0.20, 0.24))
			head.add_child(barrel)

		# Compact world-space destructible HP bar above each defensive turret
		var t_hp_bg := CSGBox3D.new()
		t_hp_bg.name = "HPBarBG"
		t_hp_bg.size = Vector3(3.4, 0.30, 0.30)
		t_hp_bg.position = Vector3(0.0, 3.85, 0.0)
		t_hp_bg.use_collision = false
		t_hp_bg.material = _make_material(Color(0.08, 0.10, 0.14))
		visual_root.add_child(t_hp_bg)

		var t_hp_fill := CSGBox3D.new()
		t_hp_fill.name = "HPBarFill"
		t_hp_fill.size = Vector3(3.2, 0.34, 0.34)
		t_hp_fill.position = Vector3(0.0, 3.85, 0.0)
		t_hp_fill.use_collision = false
		var t_hp_mat := StandardMaterial3D.new()
		t_hp_mat.albedo_color = team_col
		t_hp_mat.emission_enabled = true
		t_hp_mat.emission = team_col
		t_hp_mat.emission_energy_multiplier = 1.4
		t_hp_fill.material = t_hp_mat
		visual_root.add_child(t_hp_fill)

		turret.damaged.connect(func(st: DestructibleStructure, _amt: float, rem_hp: int) -> void:
			var max_v: int = st.hp_max if st != null else hp
			var ratio: float = clampf(float(rem_hp) / maxf(float(max_v), 1.0), 0.0, 1.0)
			if is_instance_valid(t_hp_fill):
				t_hp_fill.scale = Vector3(maxf(0.02, ratio), 1.0, 1.0)
				t_hp_fill.visible = rem_hp > 0
			if is_instance_valid(t_hp_bg):
				t_hp_bg.visible = rem_hp > 0
		)

		turret.add_child(visual_root)

		structures_root.add_child(turret)
		structures[turret_id] = turret
		turrets.append(turret)


func _on_capture_pad_body_entered(body: Node3D, pad_team_id: int) -> void:
	if body == null:
		return
	var enemy_team: int = DataTypes.TEAM_RED if pad_team_id == DataTypes.TEAM_BLUE else DataTypes.TEAM_BLUE
	var enemy_flag: Variant = flags.get(enemy_team, null)
	if enemy_flag is FlagController:
		(enemy_flag as FlagController).try_score(body)


func _create_ground_tile(tile: Vector2i, tile_size: float, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Ground_%d_%d" % [tile.x, tile.y]
	body.position = tile_to_world(tile, tile_size, -GROUND_SLAB_HEIGHT * 0.5)
	body.collision_layer = 0
	body.set_collision_layer_value(DataTypes.LAYER_TERRAIN_GROUND, true)
	body.collision_mask = 0

	var effective_color: Color = color
	if current_map_data != null and current_map_data.biome == &"desert" and color == COLOR_GROUND:
		effective_color = Color(0.70, 0.57, 0.39)
	var size := Vector3(tile_size, GROUND_SLAB_HEIGHT, tile_size)
	_attach_box_collider_and_visual(body, size, effective_color)
	var vroot: Node = body.get_node_or_null("VisualRoot")
	if vroot != null and vroot.get_child_count() > 0:
		var csg := vroot.get_child(0) as CSGBox3D
		if csg != null:
			csg.material = _get_or_create_terrain_material(effective_color)
	return body


func _create_solid_wall_tile(tile: Vector2i, tile_size: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "WallSolid_%d_%d" % [tile.x, tile.y]
	body.position = tile_to_world(tile, tile_size, SOLID_WALL_HEIGHT * 0.5)
	body.collision_layer = 0
	body.set_collision_layer_value(DataTypes.LAYER_WALLS_STRUCTURES, true)
	body.collision_mask = 0

	var wall_col: Color = Color(0.56, 0.40, 0.26) if (current_map_data != null and current_map_data.biome == &"desert") else COLOR_WALL_SOLID
	var size := Vector3(tile_size, SOLID_WALL_HEIGHT, tile_size)
	_attach_box_collider_and_visual(body, size, wall_col)
	return body


func _create_deep_water_tile(tile: Vector2i, tile_size: float, enable_blocker: bool = true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "DeepWater_%d_%d" % [tile.x, tile.y]
	body.position = tile_to_world(tile, tile_size, WATER_SURFACE_Y)
	body.collision_layer = 0
	body.collision_mask = 0
	if enable_blocker:
		# Flat water-surface detection plane only (ground vehicles do NOT collide horizontally with LAYER_WATER_SURFACE;
		# DeepWaterSinkProbe / WaterProbeRay raycast downward onto it).
		body.set_collision_layer_value(DataTypes.LAYER_WATER_SURFACE, true)

	var col := CollisionShape3D.new()
	col.name = "WaterBlockerShape"
	var box := BoxShape3D.new()
	box.size = Vector3(tile_size, 0.4, tile_size)
	col.shape = box
	col.position = Vector3.ZERO
	col.disabled = not enable_blocker
	body.add_child(col)

	var visual_root := Node3D.new()
	visual_root.name = "VisualRoot"
	var csg := CSGBox3D.new()
	csg.size = Vector3(tile_size, 0.4, tile_size)
	csg.use_collision = false
	csg.material = _get_or_create_water_material()
	visual_root.add_child(csg)
	body.add_child(visual_root)

	return body


func _create_shallow_water_tile(tile: Vector2i, tile_size: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "ShallowWater_%d_%d" % [tile.x, tile.y]
	body.position = tile_to_world(tile, tile_size, -0.25)
	body.collision_layer = 0
	body.set_collision_layer_value(DataTypes.LAYER_TERRAIN_GROUND, true)
	body.collision_mask = 0
	body.add_to_group("shallow_water")

	# Solid drivable ford floor slightly below deck level so all ground units (Jeep, Tank, ASV) cross safely
	var col := CollisionShape3D.new()
	col.name = "ShallowFordFloor"
	var box := BoxShape3D.new()
	box.size = Vector3(tile_size, 0.5, tile_size)
	col.shape = box
	col.position = Vector3(0.0, -0.25, 0.0)
	body.add_child(col)

	var visual_root := Node3D.new()
	visual_root.name = "VisualRoot"

	var bed := CSGBox3D.new()
	bed.name = "ShallowBed"
	bed.size = Vector3(tile_size, 0.4, tile_size)
	bed.position = Vector3(0.0, -0.35, 0.0)
	bed.use_collision = false
	bed.material = _make_material(Color(0.38, 0.46, 0.44))
	visual_root.add_child(bed)

	var surf := CSGBox3D.new()
	surf.name = "ShallowSurface"
	surf.size = Vector3(tile_size, 0.14, tile_size)
	surf.position = Vector3(0.0, 0.14, 0.0)
	surf.use_collision = false
	var surf_mat := StandardMaterial3D.new()
	surf_mat.albedo_color = Color(0.24, 0.68, 0.78, 0.72)
	surf_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	surf_mat.roughness = 0.22
	surf.material = surf_mat
	visual_root.add_child(surf)

	body.add_child(visual_root)
	return body


func _create_high_ground_tile(tile: Vector2i, tile_size: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "HighGround_%d_%d" % [tile.x, tile.y]
	body.position = tile_to_world(tile, tile_size, 0.0)
	body.collision_layer = 0
	body.set_collision_layer_value(DataTypes.LAYER_TERRAIN_GROUND, true)
	body.collision_mask = 0
	body.add_to_group("high_ground_tiles")

	# Top drivable deck at y = +4.0m (HIGH_GROUND_HEIGHT)
	var deck_col := CollisionShape3D.new()
	deck_col.name = "PlateauDeckShape"
	var deck_box := BoxShape3D.new()
	deck_box.size = Vector3(tile_size, 0.6, tile_size)
	deck_col.shape = deck_box
	deck_col.position = Vector3(0.0, HIGH_GROUND_HEIGHT - 0.3, 0.0)
	body.add_child(deck_col)

	# Cliff face body (strictly below deck y=0..3.4m) on LAYER_WALLS_STRUCTURES so cliff edges block ground LOS from below
	var cliff_body := StaticBody3D.new()
	cliff_body.name = "CliffFaceCollider"
	cliff_body.collision_layer = 0
	cliff_body.set_collision_layer_value(DataTypes.LAYER_WALLS_STRUCTURES, true)
	cliff_body.collision_mask = 0
	var cliff_col := CollisionShape3D.new()
	var cliff_box := BoxShape3D.new()
	cliff_box.size = Vector3(tile_size * 0.96, HIGH_GROUND_HEIGHT - 0.6, tile_size * 0.96)
	cliff_col.shape = cliff_box
	cliff_col.position = Vector3(0.0, (HIGH_GROUND_HEIGHT - 0.6) * 0.5, 0.0)
	cliff_body.add_child(cliff_col)
	body.add_child(cliff_body)

	var visual_root := Node3D.new()
	visual_root.name = "VisualRoot"
	var is_desert: bool = (current_map_data != null and current_map_data.biome == &"desert")
	var cliff_col_rgb: Color = Color(0.52, 0.38, 0.25) if is_desert else Color(0.32, 0.36, 0.34)
	var top_col_rgb: Color = Color(0.76, 0.62, 0.42) if is_desert else Color(0.38, 0.48, 0.38)

	var cliff_mesh := CSGBox3D.new()
	cliff_mesh.size = Vector3(tile_size, HIGH_GROUND_HEIGHT - 0.3, tile_size)
	cliff_mesh.position = Vector3(0.0, (HIGH_GROUND_HEIGHT - 0.3) * 0.5, 0.0)
	cliff_mesh.use_collision = false
	cliff_mesh.material = _make_material(cliff_col_rgb)
	visual_root.add_child(cliff_mesh)

	var top_mesh := CSGBox3D.new()
	top_mesh.size = Vector3(tile_size, 0.35, tile_size)
	top_mesh.position = Vector3(0.0, HIGH_GROUND_HEIGHT - 0.175, 0.0)
	top_mesh.use_collision = false
	top_mesh.material = _get_or_create_terrain_material(top_col_rgb)
	visual_root.add_child(top_mesh)

	body.add_child(visual_root)
	return body


func _create_ramp_tile(tile: Vector2i, tile_size: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Ramp_%d_%d" % [tile.x, tile.y]
	var world_base: Vector3 = tile_to_world(tile, tile_size, 0.0)
	body.position = world_base
	body.collision_layer = 0
	body.set_collision_layer_value(DataTypes.LAYER_TERRAIN_GROUND, true)
	body.collision_mask = 0
	body.add_to_group("elevation_ramps")

	# Auto-orient ramp uphill toward adjacent high_ground neighbor (N/S/E/W)
	var uphill_dir := Vector2i(1, 0)
	for candidate: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if _get_tile_type_at(tile + candidate) == "high_ground":
			uphill_dir = candidate
			break

	var yaw: float = 0.0
	if uphill_dir == Vector2i(1, 0):
		yaw = -PI * 0.5
	elif uphill_dir == Vector2i(-1, 0):
		yaw = PI * 0.5
	elif uphill_dir == Vector2i(0, 1):
		yaw = PI
	else:
		yaw = 0.0

	var slope_len: float = sqrt(tile_size * tile_size + HIGH_GROUND_HEIGHT * HIGH_GROUND_HEIGHT)
	var pitch_rad: float = atan2(HIGH_GROUND_HEIGHT, tile_size)

	var pivot := Node3D.new()
	pivot.name = "RampPivot"
	pivot.rotation.y = yaw
	body.add_child(pivot)

	var col := CollisionShape3D.new()
	col.name = "RampSlopeShape"
	var box := BoxShape3D.new()
	box.size = Vector3(tile_size, 0.5, slope_len + 0.6)
	col.shape = box
	col.position = Vector3(0.0, HIGH_GROUND_HEIGHT * 0.5 - 0.2, 0.0)
	col.rotation.x = pitch_rad
	body.add_child(col)
	col.rotation = Vector3(pitch_rad, yaw, 0.0)

	var visual_root := Node3D.new()
	visual_root.name = "VisualRoot"
	var csg := CSGBox3D.new()
	csg.size = Vector3(tile_size, 0.45, slope_len + 0.4)
	csg.position = Vector3(0.0, HIGH_GROUND_HEIGHT * 0.5 - 0.18, 0.0)
	csg.rotation = Vector3(pitch_rad, yaw, 0.0)
	csg.use_collision = false
	var is_desert: bool = (current_map_data != null and current_map_data.biome == &"desert")
	csg.material = _make_material(Color(0.66, 0.54, 0.38) if is_desert else Color(0.46, 0.48, 0.50))
	visual_root.add_child(csg)
	body.add_child(visual_root)

	ramp_positions.append(tile_to_world(tile, tile_size, HIGH_GROUND_HEIGHT * 0.5))
	return body


func _get_tile_type_at(tile: Vector2i) -> String:
	if current_map_data == null:
		return "ground"
	if tile.y < 0 or tile.y >= current_map_data.grid.size():
		return "wall_solid"
	var row_str: String = str(current_map_data.grid[tile.y])
	if tile.x < 0 or tile.x >= row_str.length():
		return "wall_solid"
	var code: String = row_str.substr(tile.x, 1)
	return str(current_map_data.tile_legend.get(code, "ground"))


func _get_tile_surface_y(tile: Vector2i) -> float:
	return HIGH_GROUND_HEIGHT if _get_tile_type_at(tile) == "high_ground" else 0.0


func _enable_water_blocker(water_body: StaticBody3D) -> void:
	if water_body == null or not is_instance_valid(water_body):
		return
	water_body.set_collision_layer_value(DataTypes.LAYER_WATER_SURFACE, true)
	var col: CollisionShape3D = water_body.get_node_or_null("WaterBlockerShape") as CollisionShape3D
	if col != null:
		if water_body.is_inside_tree():
			col.set_deferred("disabled", false)
		else:
			col.disabled = false


func _create_destructible_box(
	p_id: StringName,
	p_type: StringName,
	p_team_id: int,
	p_hp: int,
	p_repairable: bool,
	world_pos: Vector3,
	size: Vector3,
	color: Color,
	layer_bit: int
) -> DestructibleStructure:
	var node := DestructibleStructure.new()
	node.name = str(p_id)
	node.position = world_pos
	node.configure(p_id, p_type, p_team_id, p_hp, p_repairable)
	node.collision_layer = 0
	node.set_collision_layer_value(layer_bit, true)
	node.collision_mask = 0
	_attach_box_collider_and_visual(node, size, color)
	return node


func _attach_box_collider_and_visual(parent: Node3D, size: Vector3, color: Color) -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	parent.add_child(col)

	var visual_root := Node3D.new()
	visual_root.name = "VisualRoot"
	var csg := CSGBox3D.new()
	csg.size = size
	csg.use_collision = false
	csg.material = _make_material(color)
	visual_root.add_child(csg)
	parent.add_child(visual_root)


func _make_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	return mat


func _index_destructible_walls(walls_data: Array) -> Dictionary:
	var out: Dictionary = {}
	for entry: Variant in walls_data:
		if entry is Dictionary:
			var d: Dictionary = entry as Dictionary
			var coord: Vector2i = _parse_tile_coord(d.get("tile", [0, 0]))
			out[coord] = d
	return out


func _index_bridge_tiles(bridges_data: Array) -> Dictionary:
	var out: Dictionary = {}
	for entry: Variant in bridges_data:
		if entry is Dictionary:
			var d: Dictionary = entry as Dictionary
			var raw_tiles: Variant = d.get("tiles", [])
			if raw_tiles is Array:
				for raw_coord: Variant in (raw_tiles as Array):
					out[_parse_tile_coord(raw_coord)] = true
	return out


func _parse_tile_coord(raw: Variant) -> Vector2i:
	if raw is Array and (raw as Array).size() >= 2:
		var arr: Array = raw as Array
		return Vector2i(int(arr[0]), int(arr[1]))
	return Vector2i.ZERO


func _get_data_registry() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/DataRegistry")


func _build_outer_apron(tiles_root: Node3D, grid_width: int, grid_height: int, tile_size: float) -> void:
	var map_w: float = float(maxi(1, grid_width)) * tile_size
	var map_h: float = float(maxi(1, grid_height)) * tile_size
	var pad: float = 180.0

	var apron := Node3D.new()
	apron.name = "OuterTerrainApron"
	var visual_root := Node3D.new()
	visual_root.name = "VisualRoot"
	apron.add_child(visual_root)

	var slab := CSGBox3D.new()
	slab.name = "ApronSlab"
	slab.size = Vector3(map_w + pad * 2.0, 0.5, map_h + pad * 2.0)
	slab.position = Vector3(map_w * 0.5, -1.8, map_h * 0.5)
	slab.use_collision = false
	slab.material = _make_material(Color(0.14, 0.18, 0.21, 1.0))
	visual_root.add_child(slab)
	tiles_root.add_child(apron)


func _build_map_boundaries(tiles_root: Node3D, grid_width: int, grid_height: int, tile_size: float) -> void:
	var map_w: float = float(maxi(1, grid_width)) * tile_size
	var map_h: float = float(maxi(1, grid_height)) * tile_size
	var wall_t: float = 4.0
	var wall_h: float = 28.0

	var bounds_root := StaticBody3D.new()
	bounds_root.name = "MapBoundaryWalls"
	bounds_root.collision_layer = 0
	bounds_root.set_collision_layer_value(DataTypes.LAYER_WALLS_STRUCTURES, true)
	bounds_root.collision_mask = 0

	var specs: Array = [
		[Vector3(map_w * 0.5, wall_h * 0.5, -wall_t * 0.5), Vector3(map_w + wall_t * 2.0, wall_h, wall_t)],
		[Vector3(map_w * 0.5, wall_h * 0.5, map_h + wall_t * 0.5), Vector3(map_w + wall_t * 2.0, wall_h, wall_t)],
		[Vector3(-wall_t * 0.5, wall_h * 0.5, map_h * 0.5), Vector3(wall_t, wall_h, map_h + wall_t * 2.0)],
		[Vector3(map_w + wall_t * 0.5, wall_h * 0.5, map_h * 0.5), Vector3(wall_t, wall_h, map_h + wall_t * 2.0)],
	]
	for i: int in range(specs.size()):
		var spec: Array = specs[i] as Array
		var col := CollisionShape3D.new()
		col.name = "BoundaryWall_%d" % i
		var box := BoxShape3D.new()
		box.size = spec[1] as Vector3
		col.shape = box
		col.position = spec[0] as Vector3
		bounds_root.add_child(col)

	tiles_root.add_child(bounds_root)


func _build_neutral_nodes(objectives_root: Node3D, nodes_data: Array, tile_size: float) -> void:
	for entry: Variant in nodes_data:
		if not (entry is Dictionary):
			continue
		var d: Dictionary = entry as Dictionary
		var tile: Vector2i = _parse_tile_coord(d.get("tile", [24, 16]))
		var node := CaptureNode.new()
		node.name = "CaptureNode_%s" % str(d.get("id", "neutral"))
		node.position = tile_to_world(tile, tile_size, _get_tile_surface_y(tile))
		node.configure(d)
		objectives_root.add_child(node)
		capture_nodes.append(node)
		if node.beacon_light != null:
			beacon_lights.append(node.beacon_light)


func _build_infantry_squads(objectives_root: Node3D, squads_data: Array, tile_size: float) -> void:
	for idx: int in range(squads_data.size()):
		var entry: Variant = squads_data[idx]
		if not (entry is Dictionary):
			continue
		var d: Dictionary = entry as Dictionary
		var arch: StringName = StringName(str(d.get("archetype", "rifleman")).to_lower())
		var tid: int = int(d.get("team_id", DataTypes.TEAM_NEUTRAL))
		var tile: Vector2i = _parse_tile_coord(d.get("tile", [24, 16]))
		var spawn_pos: Vector3 = tile_to_world(tile, tile_size, 0.2)

		var unit := InfantryUnit.new()
		unit.name = "Infantry_%s_%d" % [String(arch), idx]
		objectives_root.add_child(unit)
		unit.configure(arch, tid, spawn_pos)
		infantry_units.append(unit)


func _get_or_create_water_material() -> Material:
	if _shared_water_material != null:
		return _shared_water_material
	if ResourceLoader.exists(WATER_SHADER_PATH):
		var shader_res: Resource = load(WATER_SHADER_PATH)
		if shader_res is Shader:
			_shared_water_material = ShaderMaterial.new()
			_shared_water_material.shader = shader_res as Shader
			water_materials.append(_shared_water_material)
			return _shared_water_material
	return _make_material(COLOR_DEEP_WATER)


func _attach_flag_building_beacon(door: Node3D, team_id: int, beacon_y: float) -> void:
	var visual_root: Node3D = door.get_node_or_null("VisualRoot") as Node3D
	if visual_root == null:
		return
	var col: Color = COLOR_BEACON_BLUE if team_id == DataTypes.TEAM_BLUE else COLOR_BEACON_RED
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.6
	_flag_beacon_materials.append(mat)

	var orb := CSGSphere3D.new()
	orb.name = "FlagBuildingLEDBeacon"
	orb.radius = 0.65
	orb.radial_segments = 12
	orb.rings = 8
	orb.use_collision = false
	orb.position = Vector3(0.0, beacon_y, 0.0)
	orb.material = mat
	visual_root.add_child(orb)

	var omni := OmniLight3D.new()
	omni.name = "FlagBeaconOmniLight"
	omni.position = Vector3(0.0, beacon_y + 0.5, 0.0)
	omni.omni_range = 5.5
	omni.omni_attenuation = 1.6
	omni.light_color = col
	omni.light_energy = 1.6
	omni.shadow_enabled = false
	visual_root.add_child(omni)
	beacon_lights.append(omni)


func _attach_base_floodlight(parent: Node3D, local_pos: Vector3, light_color: Color, as_spot: bool) -> void:
	if as_spot:
		var spot := SpotLight3D.new()
		spot.name = "BaseInteriorSpotLight"
		spot.position = local_pos
		spot.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		spot.light_color = light_color
		spot.light_energy = 1.0
		spot.spot_range = 26.0
		spot.spot_angle = 62.0
		spot.spot_attenuation = 1.2
		spot.shadow_enabled = false
		parent.add_child(spot)
		base_lights.append(spot)
	else:
		var omni := OmniLight3D.new()
		omni.name = "BaseInteriorFillLight"
		omni.position = local_pos
		omni.light_color = light_color
		omni.light_energy = 1.0
		omni.omni_range = 18.0
		omni.omni_attenuation = 1.4
		omni.shadow_enabled = false
		parent.add_child(omni)
		base_lights.append(omni)


func _get_or_create_terrain_material(base_color: Color) -> Material:
	var key: String = base_color.to_html(false)
	if _terrain_material_cache.has(key):
		return _terrain_material_cache[key] as Material
	if ResourceLoader.exists(TERRAIN_SHADER_PATH):
		var shader_res: Resource = load(TERRAIN_SHADER_PATH)
		if shader_res is Shader:
			var smat := ShaderMaterial.new()
			smat.shader = shader_res as Shader
			smat.set_shader_parameter("base_color", base_color)
			smat.set_shader_parameter("accent_color", base_color.darkened(0.18))
			smat.set_shader_parameter("noise_scale", 0.085)
			smat.set_shader_parameter("detail_strength", 0.18)
			smat.set_shader_parameter("roughness_val", 0.90)
			_terrain_material_cache[key] = smat
			return smat
	var fallback := _make_material(base_color)
	_terrain_material_cache[key] = fallback
	return fallback


func _attach_stylized_structure_models() -> void:
	# 1. Flag Buildings (vault_door structures)
	for sid: Variant in structures.keys():
		var st_v: Variant = structures[sid]
		if not (st_v is DestructibleStructure):
			continue
		var ds := st_v as DestructibleStructure
		if ds.structure_type != &"vault_door":
			continue
		var vroot: Node3D = ds.get_node_or_null("VisualRoot") as Node3D
		if vroot == null or vroot.get_node_or_null("StylizedModel") != null:
			continue
		var model: Node3D = VisualManifest.instantiate_visual(&"flag_building", ds.owner_team_id)
		if model != null:
			model.name = "StylizedModel"
			model.position = Vector3(0.0, -2.5, 0.0)
			vroot.add_child(model)
			for child: Node in vroot.get_children():
				if child is CSGBox3D and not child.name.begins_with("FlagHPBar"):
					(child as CSGBox3D).visible = false

	# 2. Tier-2 Base Turrets
	for turret: BaseTurret in turrets:
		if not is_instance_valid(turret):
			continue
		var vroot: Node3D = turret.get_node_or_null("VisualRoot") as Node3D
		if vroot == null or vroot.get_node_or_null("StylizedModel") != null:
			continue
		var key: StringName = &"turret_aa" if turret.turret_type == BaseTurret.TURRET_ANTI_AIR else &"turret_ground"
		var model: Node3D = VisualManifest.instantiate_visual(key, turret.team_id)
		if model != null:
			model.name = "StylizedModel"
			vroot.add_child(model)
			var base_box: Node = vroot.get_node_or_null("CSGBox3D")
			if base_box is Node3D:
				(base_box as Node3D).visible = false

	# 3. Neutral Radar & Tier-1 Firing Tower CaptureNodes
	for cnode: CaptureNode in capture_nodes:
		if not is_instance_valid(cnode):
			continue
		var vroot: Node3D = cnode.get_node_or_null("VisualRoot") as Node3D
		if vroot == null or vroot.get_node_or_null("StylizedModel") != null:
			continue
		var key: StringName = &"radar_node" if cnode.node_type == CaptureNode.NODE_TYPE_RADAR else &"turret_ground"
		var model: Node3D = VisualManifest.instantiate_visual(key, cnode.owner_team_id)
		if model != null:
			model.name = "StylizedModel"
			vroot.add_child(model)
			var plain_body: Node = vroot.get_node_or_null("NodeStructure")
			if plain_body is Node3D:
				(plain_body as Node3D).visible = false


func _build_environment_scatter(parent: Node3D, map_data: DataTypes.MapData, tile_size: float) -> void:
	if parent == null or map_data == null:
		return
	var scatter_root := Node3D.new()
	scatter_root.name = "EnvironmentScatter"
	parent.add_child(scatter_root)

	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs(str(map_data.map_id).hash())) + 1337
	var is_desert: bool = (map_data.biome == &"desert")

	# Shared lightweight PBR materials (cast_shadow = OFF for 180 FPS budget)
	var foliage_mat := StandardMaterial3D.new()
	foliage_mat.albedo_color = Color(0.36, 0.44, 0.24) if is_desert else Color(0.14, 0.34, 0.18)
	foliage_mat.roughness = 0.88

	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.32, 0.24, 0.16)
	trunk_mat.roughness = 0.92

	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.58, 0.44, 0.30) if is_desert else Color(0.42, 0.45, 0.48)
	rock_mat.roughness = 0.90

	var sandbag_mat := StandardMaterial3D.new()
	sandbag_mat.albedo_color = Color(0.68, 0.60, 0.44)
	sandbag_mat.roughness = 0.92

	var concrete_mat := StandardMaterial3D.new()
	concrete_mat.albedo_color = Color(0.58, 0.60, 0.62)
	concrete_mat.roughness = 0.86

	var candidates: Array[Vector2i] = []
	for row_idx: int in range(1, map_data.grid.size() - 1):
		var row_str: String = str(map_data.grid[row_idx])
		for col_idx: int in range(1, row_str.length() - 1):
			var tile := Vector2i(col_idx, row_idx)
			var ttype: String = _get_tile_type_at(tile)
			if ttype != "ground" and ttype != "high_ground":
				continue
			# Only place decorative scatter adjacent to solid walls or map perimeter so lanes stay wide open
			var near_edge: bool = (col_idx <= 2 or col_idx >= row_str.length() - 3 or row_idx <= 2 or row_idx >= map_data.grid.size() - 3)
			var near_wall: bool = (
				_get_tile_type_at(tile + Vector2i(1, 0)) == "wall_solid"
				or _get_tile_type_at(tile + Vector2i(-1, 0)) == "wall_solid"
				or _get_tile_type_at(tile + Vector2i(0, 1)) == "wall_solid"
				or _get_tile_type_at(tile + Vector2i(0, -1)) == "wall_solid"
			)
			if near_edge or near_wall:
				candidates.append(tile)

	var max_props: int = mini(36, candidates.size())
	if max_props <= 0:
		return

	var step: int = maxi(1, int(candidates.size() / max_props))
	var placed: int = 0
	for idx: int in range(0, candidates.size(), step):
		if placed >= max_props:
			break
		var tile: Vector2i = candidates[idx]
		var base_y: float = _get_tile_surface_y(tile)
		var jitter := Vector3(rng.randf_range(-2.6, 2.6), 0.0, rng.randf_range(-2.6, 2.6))
		var world_pos: Vector3 = tile_to_world(tile, tile_size, base_y) + jitter
		var kind: int = rng.randi() % 4
		var prop: Node3D = null
		match kind:
			0:
				prop = _make_scatter_tree(foliage_mat, trunk_mat, is_desert)
			1:
				prop = _make_scatter_boulder(rock_mat, rng.randf_range(0.75, 1.35))
			2:
				prop = _make_scatter_sandbags(sandbag_mat)
			_:
				prop = _make_scatter_jersey_barrier(concrete_mat)
		prop.position = world_pos
		prop.rotation.y = rng.randf_range(0.0, TAU)
		scatter_root.add_child(prop)
		placed += 1


func _make_scatter_tree(foliage_mat: Material, trunk_mat: Material, is_desert: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "ScatterTree"
	var trunk := MeshInstance3D.new()
	var tmesh := CylinderMesh.new()
	tmesh.top_radius = 0.14
	tmesh.bottom_radius = 0.22
	tmesh.height = 1.4 if not is_desert else 0.7
	tmesh.radial_segments = 6
	trunk.mesh = tmesh
	trunk.material_override = trunk_mat
	trunk.position = Vector3(0.0, tmesh.height * 0.5, 0.0)
	trunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(trunk)

	var canopy := MeshInstance3D.new()
	var cmesh := CylinderMesh.new()
	cmesh.top_radius = 0.05 if not is_desert else 0.55
	cmesh.bottom_radius = 1.15 if not is_desert else 0.95
	cmesh.height = 2.6 if not is_desert else 0.95
	cmesh.radial_segments = 7
	canopy.mesh = cmesh
	canopy.material_override = foliage_mat
	canopy.position = Vector3(0.0, tmesh.height + cmesh.height * 0.42, 0.0)
	canopy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(canopy)
	return root


func _make_scatter_boulder(rock_mat: Material, scale_val: float) -> Node3D:
	var root := Node3D.new()
	root.name = "ScatterBoulder"
	var mi := MeshInstance3D.new()
	var smesh := SphereMesh.new()
	smesh.radius = 0.75 * scale_val
	smesh.height = 1.05 * scale_val
	smesh.radial_segments = 7
	smesh.rings = 4
	mi.mesh = smesh
	mi.material_override = rock_mat
	mi.position = Vector3(0.0, 0.32 * scale_val, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return root


func _make_scatter_sandbags(sandbag_mat: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "ScatterSandbags"
	for row: int in range(2):
		var mi := MeshInstance3D.new()
		var bmesh := BoxMesh.new()
		bmesh.size = Vector3(2.2 - float(row) * 0.35, 0.36, 0.65)
		mi.mesh = bmesh
		mi.material_override = sandbag_mat
		mi.position = Vector3(0.0, 0.18 + float(row) * 0.34, 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root


func _make_scatter_jersey_barrier(concrete_mat: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "ScatterBarrier"
	var base := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(2.4, 0.45, 0.75)
	base.mesh = bmesh
	base.material_override = concrete_mat
	base.position = Vector3(0.0, 0.225, 0.0)
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(base)

	var top := MeshInstance3D.new()
	var tmesh := BoxMesh.new()
	tmesh.size = Vector3(2.4, 0.55, 0.36)
	top.mesh = tmesh
	top.material_override = concrete_mat
	top.position = Vector3(0.0, 0.68, 0.0)
	top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(top)
	return root


