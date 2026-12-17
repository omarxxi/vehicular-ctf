extends RefCounted
## Standalone JSON schema validation tests against docs/DATA_SCHEMA.md & AGENTS.md.
## Gracefully skips empty data/vehicles/ or data/maps/ directories before feature streams merge,
## and enforces full schema + asymmetry rules whenever JSON files are present.

const VEHICLES_DIR: String = "res://data/vehicles"
const MAPS_DIR: String = "res://data/maps"
const AUDIO_MANIFEST_PATH: String = "res://data/audio_manifest.json"

const VALID_ARMOR_CLASSES: Array[String] = ["fragile", "light", "medium", "heavy"]
const VALID_DOMAINS: Array[String] = ["ground", "air", "water"]
const VALID_TURRET_TYPES: Array[String] = ["anti_ground", "anti_air", "dual"]
const REQUIRED_AUDIO_BUSES: Array[String] = ["Master", "Music", "SFX", "UI", "Voice"]
const VALID_ENTRY_BUSES: Array[String] = ["Music", "SFX", "UI", "Voice"]

var _passed: int = 0
var _failed: int = 0
var _skipped: int = 0


func run() -> Dictionary:
	_passed = 0
	_failed = 0
	_skipped = 0

	print("--- [Suite] test_json_schemas ---")
	_test_audio_manifest()
	_test_vehicle_schemas()
	_test_map_schemas()

	return {
		"passed": _passed,
		"failed": _failed,
		"skipped": _skipped,
	}


func _pass(msg: String) -> void:
	_passed += 1
	print("  PASS: %s" % msg)


func _fail(msg: String) -> void:
	_failed += 1
	print("  FAIL: %s" % msg)


func _skip(msg: String) -> void:
	_skipped += 1
	print("  SKIP: %s" % msg)


func _is_number(val: Variant) -> bool:
	var t := typeof(val)
	return t == TYPE_INT or t == TYPE_FLOAT


func _is_int_value(val: Variant) -> bool:
	if typeof(val) == TYPE_INT:
		return true
	if typeof(val) == TYPE_FLOAT:
		var f: float = val
		return is_equal_approx(f, round(f))
	return false


func _parse_json_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	return json.data


func _list_json_files(dir_path: String) -> Array[String]:
	var files: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return files
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.ends_with(".json"):
			files.append(dir_path.path_join(name))
		name = dir.get_next()
	dir.list_dir_end()
	files.sort()
	return files


func _test_audio_manifest() -> void:
	if not FileAccess.file_exists(AUDIO_MANIFEST_PATH):
		_fail("audio_manifest.json missing at %s" % AUDIO_MANIFEST_PATH)
		return

	var data: Variant = _parse_json_file(AUDIO_MANIFEST_PATH)
	if not (data is Dictionary):
		_fail("audio_manifest.json is not a valid JSON object")
		return

	var root: Dictionary = data
	var errors: Array[String] = []

	if not root.has("schema_version") or not (root["schema_version"] is String) or str(root["schema_version"]).is_empty():
		errors.append("missing or invalid 'schema_version'")

	var buses_set: Dictionary = {}
	if not root.has("buses") or not (root["buses"] is Array):
		errors.append("missing or invalid 'buses' array")
	else:
		var buses: Array = root["buses"]
		for b: Variant in buses:
			if b is String:
				buses_set[b] = true
		for req_bus: String in REQUIRED_AUDIO_BUSES:
			if not buses_set.has(req_bus):
				errors.append("missing required bus '%s'" % req_bus)

	if not root.has("entries") or not (root["entries"] is Dictionary):
		errors.append("missing or invalid 'entries' object")
	else:
		var entries: Dictionary = root["entries"]
		for key_var: Variant in entries.keys():
			var key := str(key_var)
			var entry_var: Variant = entries[key_var]
			if not (entry_var is Dictionary):
				errors.append("entry '%s' is not an object" % key)
				continue
			var entry: Dictionary = entry_var

			if not entry.has("path") or not (entry["path"] is String) or not str(entry["path"]).begins_with("res://"):
				errors.append("entry '%s' missing valid res:// 'path'" % key)
			if not entry.has("bus") or not (entry["bus"] is String):
				errors.append("entry '%s' missing 'bus'" % key)
			elif not VALID_ENTRY_BUSES.has(str(entry["bus"])):
				errors.append("entry '%s' invalid bus '%s'" % [key, str(entry["bus"])])
			if not entry.has("volume_db") or not _is_number(entry["volume_db"]):
				errors.append("entry '%s' missing numeric 'volume_db'" % key)
			if not entry.has("max_distance") or not _is_number(entry["max_distance"]) or float(entry["max_distance"]) < 0.0:
				errors.append("entry '%s' missing non-negative numeric 'max_distance'" % key)
			if not entry.has("loop") or typeof(entry["loop"]) != TYPE_BOOL:
				errors.append("entry '%s' missing boolean 'loop'" % key)

			# Enforce AGENTS.md §5 audio format rules (.ogg for music, .wav for short rapid-fire SFX/UI)
			if entry.has("path") and entry["path"] is String and entry.has("bus") and entry["bus"] is String:
				var p: String = str(entry["path"]).to_lower()
				var bus: String = str(entry["bus"])
				var is_loop: bool = bool(entry.get("loop", false))
				if bus == "Music" and not p.ends_with(".ogg"):
					errors.append("entry '%s' on Music bus must use .ogg (got '%s')" % [key, p])
				elif (bus == "SFX" or bus == "UI"):
					if not is_loop and not p.ends_with(".wav"):
						errors.append("entry '%s' on %s bus (non-looping) must use .wav (got '%s')" % [key, bus, p])
					elif is_loop and not (p.ends_with(".ogg") or p.ends_with(".wav")):
						errors.append("entry '%s' on %s bus (looping) must use .ogg or .wav (got '%s')" % [key, bus, p])
				elif bus == "Voice" and not (p.ends_with(".wav") or p.ends_with(".ogg")):
					errors.append("entry '%s' on Voice bus must use .wav or .ogg (got '%s')" % [key, p])

	if errors.is_empty():
		var count := (root["entries"] as Dictionary).size()
		_pass("audio_manifest.json schema valid (%d entries)" % count)
	else:
		_fail("audio_manifest.json schema errors: %s" % "; ".join(errors))


func _test_vehicle_schemas() -> void:
	var files := _list_json_files(VEHICLES_DIR)
	if files.is_empty():
		_skip("No vehicle JSON files found under %s (pending @vehicles merge)" % VEHICLES_DIR)
		return

	for path: String in files:
		var data: Variant = _parse_json_file(path)
		if not (data is Dictionary):
			_fail("%s is not a valid JSON object" % path)
			continue
		var v: Dictionary = data
		var errors: Array[String] = []
		var stem := path.get_file().get_basename()

		if not v.has("id") or not (v["id"] is String) or str(v["id"]).is_empty():
			errors.append("missing 'id'")
		elif str(v["id"]) != stem:
			errors.append("id '%s' does not match filename '%s'" % [str(v["id"]), stem])

		if not v.has("display_name") or not (v["display_name"] is String) or str(v["display_name"]).is_empty():
			errors.append("missing 'display_name'")

		if not v.has("phase") or not _is_int_value(v["phase"]) or not (int(v["phase"]) in [1, 2]):
			errors.append("invalid 'phase' (expected 1 or 2)")

		if not v.has("hp") or not _is_int_value(v["hp"]) or int(v["hp"]) < 1:
			errors.append("invalid 'hp' (expected int >= 1)")

		for num_field: String in ["speed", "accel", "turn_rate", "fuel_max"]:
			if not v.has(num_field) or not _is_number(v[num_field]) or float(v[num_field]) <= 0.0:
				errors.append("invalid '%s' (expected number > 0)" % num_field)

		for nonneg_field: String in ["fuel_drain_move_per_sec", "fuel_drain_idle_per_sec"]:
			if not v.has(nonneg_field) or not _is_number(v[nonneg_field]) or float(v[nonneg_field]) < 0.0:
				errors.append("invalid '%s' (expected number >= 0)" % nonneg_field)

		for ammo_field: String in ["ammo_primary", "ammo_secondary"]:
			if not v.has(ammo_field) or not _is_int_value(v[ammo_field]) or int(v[ammo_field]) < 0:
				errors.append("invalid '%s' (expected int >= 0)" % ammo_field)

		if not v.has("armor_class") or not (v["armor_class"] is String) or not VALID_ARMOR_CLASSES.has(str(v["armor_class"])):
			errors.append("invalid 'armor_class'")

		if not v.has("domain") or not (v["domain"] is String) or not VALID_DOMAINS.has(str(v["domain"])):
			errors.append("invalid 'domain'")

		if not v.has("can_carry_flag") or typeof(v["can_carry_flag"]) != TYPE_BOOL:
			errors.append("missing boolean 'can_carry_flag'")
		else:
			var vid := str(v.get("id", ""))
			var carry := bool(v["can_carry_flag"])
			if vid == "jeep" and not carry:
				errors.append("jeep must have can_carry_flag == true")
			elif vid != "jeep" and carry:
				errors.append("non-jeep '%s' must have can_carry_flag == false" % vid)

		if not v.has("can_clear_mines") or typeof(v["can_clear_mines"]) != TYPE_BOOL:
			errors.append("missing boolean 'can_clear_mines'")
		else:
			var vid := str(v.get("id", ""))
			var clear := bool(v["can_clear_mines"])
			if vid == "helicopter" and not clear:
				errors.append("helicopter must have can_clear_mines == true")
			elif vid != "helicopter" and clear:
				errors.append("non-helicopter '%s' must have can_clear_mines == false" % vid)

		if not v.has("visual_scene_path") or not (v["visual_scene_path"] is String):
			errors.append("missing string 'visual_scene_path'")
		else:
			var vsp := str(v["visual_scene_path"])
			if not vsp.is_empty() and not vsp.begins_with("res://"):
				errors.append("visual_scene_path must be empty or start with res://")

		if not v.has("sfx_keys") or not (v["sfx_keys"] is Dictionary):
			errors.append("missing object 'sfx_keys'")
		else:
			var sfx: Dictionary = v["sfx_keys"]
			for sk: Variant in sfx.keys():
				if not (sfx[sk] is String) or str(sfx[sk]).is_empty():
					errors.append("sfx_keys['%s'] must be a non-empty string" % str(sk))

		for opt_num: String in ["turret_turn_rate", "structure_damage_multiplier", "min_forward_speed", "vertical_boost_capacity"]:
			if v.has(opt_num) and not _is_number(v[opt_num]):
				errors.append("optional field '%s' must be numeric" % opt_num)

		if errors.is_empty():
			_pass("Vehicle schema valid: %s" % path.get_file())
		else:
			_fail("Vehicle schema errors in %s: %s" % [path.get_file(), "; ".join(errors)])


func _is_valid_tile_coord(coord: Variant, width: int, height: int) -> bool:
	if not (coord is Array):
		return false
	var arr: Array = coord
	if arr.size() != 2:
		return false
	if not _is_int_value(arr[0]) or not _is_int_value(arr[1]):
		return false
	var x := int(arr[0])
	var z := int(arr[1])
	return x >= 0 and x < width and z >= 0 and z < height


func _test_map_schemas() -> void:
	var files := _list_json_files(MAPS_DIR)
	if files.is_empty():
		_skip("No map JSON files found under %s (pending @map-objectives merge)" % MAPS_DIR)
		return

	for path: String in files:
		var data: Variant = _parse_json_file(path)
		if not (data is Dictionary):
			_fail("%s is not a valid JSON object" % path)
			continue
		var m: Dictionary = data
		var errors: Array[String] = []
		var stem := path.get_file().get_basename()

		if not m.has("map_id") or not (m["map_id"] is String) or str(m["map_id"]).is_empty():
			errors.append("missing 'map_id'")
		elif str(m["map_id"]) != stem:
			errors.append("map_id '%s' does not match filename '%s'" % [str(m["map_id"]), stem])

		if not m.has("display_name") or not (m["display_name"] is String) or str(m["display_name"]).is_empty():
			errors.append("missing 'display_name'")

		if not m.has("tile_size_m") or not _is_number(m["tile_size_m"]) or float(m["tile_size_m"]) <= 0.0:
			errors.append("invalid 'tile_size_m'")

		var width := 0
		var height := 0
		if not m.has("grid_width") or not _is_int_value(m["grid_width"]) or int(m["grid_width"]) <= 0:
			errors.append("invalid 'grid_width'")
		else:
			width = int(m["grid_width"])

		if not m.has("grid_height") or not _is_int_value(m["grid_height"]) or int(m["grid_height"]) <= 0:
			errors.append("invalid 'grid_height'")
		else:
			height = int(m["grid_height"])

		var legend: Dictionary = {}
		if not m.has("tile_legend") or not (m["tile_legend"] is Dictionary) or (m["tile_legend"] as Dictionary).is_empty():
			errors.append("missing or empty 'tile_legend'")
		else:
			legend = m["tile_legend"]
			for k: Variant in legend.keys():
				if not (k is String) or str(k).length() != 1:
					errors.append("tile_legend key '%s' must be a single character" % str(k))
				if not (legend[k] is String) or str(legend[k]).is_empty():
					errors.append("tile_legend value for '%s' must be a non-empty string" % str(k))

		if not m.has("grid") or not (m["grid"] is Array):
			errors.append("missing 'grid' array")
		else:
			var grid: Array = m["grid"]
			if height > 0 and grid.size() != height:
				errors.append("grid row count %d != grid_height %d" % [grid.size(), height])
			for r_idx: int in range(grid.size()):
				var row_var: Variant = grid[r_idx]
				if not (row_var is String):
					errors.append("grid row %d is not a string" % r_idx)
					continue
				var row: String = row_var
				if width > 0 and row.length() != width:
					errors.append("grid row %d length %d != grid_width %d" % [r_idx, row.length(), width])
				if not legend.is_empty():
					for c_idx: int in range(row.length()):
						var ch := row.substr(c_idx, 1)
						if not legend.has(ch):
							errors.append("grid[%d][%d] char '%s' not in tile_legend" % [r_idx, c_idx, ch])
							break

		for req_arr: String in ["team_bases", "flag_vaults", "spawn_bays", "destructible_walls", "destructible_bridges", "turrets", "deep_water_channels"]:
			if not m.has(req_arr) or not (m[req_arr] is Array):
				errors.append("missing array '%s'" % req_arr)

		if width > 0 and height > 0:
			if m.has("team_bases") and m["team_bases"] is Array:
				var bases: Array = m["team_bases"]
				if bases.size() < 2:
					errors.append("team_bases must have at least 2 entries")
				for b_var: Variant in bases:
					if not (b_var is Dictionary):
						errors.append("team_bases entry not an object")
						continue
					var b: Dictionary = b_var
					if not _is_int_value(b.get("team_id", null)):
						errors.append("team_base missing int 'team_id'")
					for tf: String in ["center_tile", "capture_pad_tile", "command_core_tile"]:
						if not _is_valid_tile_coord(b.get(tf, null), width, height):
							errors.append("team_base invalid '%s'" % tf)

			if m.has("flag_vaults") and m["flag_vaults"] is Array:
				var vaults: Array = m["flag_vaults"]
				if vaults.size() < 2:
					errors.append("flag_vaults must have at least 2 entries")
				for fv_var: Variant in vaults:
					if not (fv_var is Dictionary):
						errors.append("flag_vaults entry not an object")
						continue
					var fv: Dictionary = fv_var
					if not _is_int_value(fv.get("team_id", null)):
						errors.append("flag_vault missing int 'team_id'")
					if not _is_valid_tile_coord(fv.get("tile", null), width, height):
						errors.append("flag_vault invalid 'tile'")
					if not _is_valid_tile_coord(fv.get("vault_door_tile", null), width, height):
						errors.append("flag_vault invalid 'vault_door_tile'")
					if not _is_int_value(fv.get("vault_door_hp", null)) or int(fv["vault_door_hp"]) <= 0:
						errors.append("flag_vault invalid 'vault_door_hp'")

			if m.has("spawn_bays") and m["spawn_bays"] is Array:
				var bays: Array = m["spawn_bays"]
				if bays.size() < 2:
					errors.append("spawn_bays must have at least 2 entries")
				for sb_var: Variant in bays:
					if not (sb_var is Dictionary):
						errors.append("spawn_bays entry not an object")
						continue
					var sb: Dictionary = sb_var
					if not _is_int_value(sb.get("team_id", null)):
						errors.append("spawn_bay missing int 'team_id'")
					if not _is_valid_tile_coord(sb.get("tile", null), width, height):
						errors.append("spawn_bay invalid 'tile'")
					if not _is_number(sb.get("exit_facing_deg", null)):
						errors.append("spawn_bay invalid 'exit_facing_deg'")

			if m.has("turrets") and m["turrets"] is Array:
				for t_var: Variant in m["turrets"]:
					if not (t_var is Dictionary):
						errors.append("turrets entry not an object")
						continue
					var t: Dictionary = t_var
					if not VALID_TURRET_TYPES.has(str(t.get("turret_type", ""))):
						errors.append("turret '%s' invalid turret_type" % str(t.get("id", "")))
					if not _is_valid_tile_coord(t.get("tile", null), width, height):
						errors.append("turret '%s' invalid tile" % str(t.get("id", "")))

		if errors.is_empty():
			_pass("Map schema valid: %s (%dx%d)" % [path.get_file(), width, height])
		else:
			_fail("Map schema errors in %s: %s" % [path.get_file(), "; ".join(errors)])
