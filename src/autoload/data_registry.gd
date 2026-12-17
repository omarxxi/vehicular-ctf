extends Node
## JSON data loader & registry (Autoload: DataRegistry).
## Loads /data/vehicles/*.json and /data/maps/*.json into typed DataTypes structs.

const VEHICLES_DIR: String = "res://data/vehicles"
const MAPS_DIR: String = "res://data/maps"

var _vehicles: Dictionary = {}
var _maps: Dictionary = {}


func _ready() -> void:
	reload_all()


func reload_all() -> void:
	_vehicles.clear()
	_maps.clear()
	_load_directory(VEHICLES_DIR, _register_vehicle)
	_load_directory(MAPS_DIR, _register_map)


func get_vehicle_data(vehicle_id: StringName) -> DataTypes.VehicleData:
	return _vehicles.get(vehicle_id, null)


func get_all_vehicle_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for key: StringName in _vehicles.keys():
		ids.append(key)
	return ids


func get_map_data(map_id: StringName) -> DataTypes.MapData:
	return _maps.get(map_id, null)


func get_all_map_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for key: StringName in _maps.keys():
		ids.append(key)
	return ids


func _load_directory(dir_path: String, registrar: Callable) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".json"):
			var full_path := dir_path.path_join(file_name)
			var parsed: Variant = _parse_json_file(full_path)
			if parsed is Dictionary:
				registrar.call(parsed)
		file_name = dir.get_next()
	dir.list_dir_end()


func _parse_json_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		push_error("DataRegistry: Failed to parse JSON at %s: %s" % [path, json.get_error_message()])
		return null
	return json.data


func _register_vehicle(raw: Dictionary) -> void:
	var data := DataTypes.VehicleData.from_dict(raw)
	if data.id != &"":
		_vehicles[data.id] = data


func _register_map(raw: Dictionary) -> void:
	var data := DataTypes.MapData.from_dict(raw)
	if data.map_id != &"":
		_maps[data.map_id] = data
