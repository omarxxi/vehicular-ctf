extends Node
## Manifest-driven audio router stub (Autoload: AudioManager).
## Owned by @camera-ui-ai for Milestone 1 expansion (3D pooling, bus routing, crossfading).

const MANIFEST_PATH: String = "res://data/audio_manifest.json"

var _entries: Dictionary = {}
var _warned_missing_keys: Dictionary = {}


func _ready() -> void:
	load_manifest(MANIFEST_PATH)
	var events := get_node_or_null("/root/GameEvents")
	if events != null and events.has_signal(&"sfx_requested"):
		if not events.is_connected(&"sfx_requested", _on_sfx_requested):
			events.connect(&"sfx_requested", _on_sfx_requested)


func load_manifest(path: String = MANIFEST_PATH) -> bool:
	_entries.clear()
	if not FileAccess.file_exists(path):
		push_warning("AudioManager: Manifest not found at %s" % path)
		return false
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		push_error("AudioManager: Invalid JSON manifest at %s" % path)
		return false
	var root: Dictionary = json.data
	var raw_entries: Variant = root.get("entries", {})
	if raw_entries is Dictionary:
		for key_str: Variant in raw_entries.keys():
			var val: Variant = raw_entries[key_str]
			if val is Dictionary:
				var key := StringName(str(key_str))
				_entries[key] = DataTypes.AudioEntry.from_dict(key, val)
	return true


func has_key(event_key: StringName) -> bool:
	return _entries.has(event_key)


func play_sfx(event_key: StringName, _world_pos: Vector3 = Vector3.ZERO, _is_spatial: bool = false) -> bool:
	if not _entries.has(event_key):
		_warn_once(event_key, "AudioManager: Missing manifest key '%s'" % str(event_key))
		return false
	var entry: DataTypes.AudioEntry = _entries[event_key]
	if entry.path == "" or not ResourceLoader.exists(entry.path):
		_warn_once(event_key, "AudioManager: Audio resource not yet present for '%s' (%s)" % [str(event_key), entry.path])
		return false
	return true


func play_music(event_key: StringName) -> bool:
	return play_sfx(event_key, Vector3.ZERO, false)


func _on_sfx_requested(event_key: StringName, world_pos: Vector3, is_spatial: bool) -> void:
	play_sfx(event_key, world_pos, is_spatial)


func _warn_once(key: StringName, message: String) -> void:
	if not _warned_missing_keys.has(key):
		_warned_missing_keys[key] = true
		push_warning(message)
