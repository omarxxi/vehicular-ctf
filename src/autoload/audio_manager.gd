extends Node
## Manifest-driven audio router (Autoload: AudioManager).
## Uses SpatialSfxPool (24x 3D + 8x 2D players) plus 2 crossfading Music players.
## Strictly routes to configured buses (Music, SFX, UI, Voice) and degrades safely
## when keys or placeholder audio assets are missing (returns false, warns once, zero crashes).

const MANIFEST_PATH: String = "res://data/audio_manifest.json"
const ALLOWED_BUSES: Array[StringName] = [&"Music", &"SFX", &"UI", &"Voice"]
const MUSIC_CROSSFADE_SEC: float = 0.75

var _entries: Dictionary = {}
var _warned_missing_keys: Dictionary = {}
var _stream_cache: Dictionary = {}
var _sfx_pool: SpatialSfxPool = null
var _music_players: Array[AudioStreamPlayer] = []
var _active_music_index: int = 0
var _current_music_key: StringName = &""


func _ready() -> void:
	_ensure_audio_nodes()
	load_manifest(MANIFEST_PATH)
	var events := get_node_or_null("/root/GameEvents")
	if events != null and events.has_signal(&"sfx_requested"):
		if not events.is_connected(&"sfx_requested", _on_sfx_requested):
			events.connect(&"sfx_requested", _on_sfx_requested)


func load_manifest(path: String = MANIFEST_PATH) -> bool:
	_entries.clear()
	_stream_cache.clear()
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
				var entry := DataTypes.AudioEntry.from_dict(key, val)
				if not is_valid_bus(entry.bus):
					_warn_once(
						StringName("bus_" + str(key)),
						"AudioManager: Invalid bus '%s' for key '%s'; defaulting to 'SFX'" % [str(entry.bus), str(key)]
					)
					entry.bus = &"SFX"
				_entries[key] = entry
	return true


func has_key(event_key: StringName) -> bool:
	return _entries.has(event_key)


func get_entry(event_key: StringName) -> DataTypes.AudioEntry:
	return _entries.get(event_key, null)


func get_all_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	for key: StringName in _entries.keys():
		keys.append(key)
	return keys


func is_valid_bus(bus_name: StringName) -> bool:
	return ALLOWED_BUSES.has(bus_name)


func get_sfx_pool() -> SpatialSfxPool:
	_ensure_audio_nodes()
	return _sfx_pool


func get_current_music_key() -> StringName:
	return _current_music_key


func clear_warning_cache() -> void:
	_warned_missing_keys.clear()


func play_sfx(event_key: StringName, world_pos: Vector3 = Vector3.ZERO, is_spatial: bool = false) -> bool:
	if not _entries.has(event_key):
		_warn_once(event_key, "AudioManager: Missing manifest key '%s'" % str(event_key))
		return false
	var entry: DataTypes.AudioEntry = _entries[event_key]
	if entry.bus == &"Music":
		return play_music(event_key)

	var stream: AudioStream = _load_stream(event_key, entry)
	if stream == null:
		return false

	_ensure_audio_nodes()
	var resolved_bus: StringName = _resolve_runtime_bus(entry.bus)
	var use_spatial: bool = is_spatial and entry.max_distance > 0.0 and entry.bus == &"SFX"
	if use_spatial:
		return _sfx_pool.play_spatial(stream, world_pos, resolved_bus, entry.volume_db, entry.max_distance) != null
	return _sfx_pool.play_non_spatial(stream, resolved_bus, entry.volume_db) != null


func play_music(event_key: StringName, crossfade_sec: float = MUSIC_CROSSFADE_SEC) -> bool:
	if not _entries.has(event_key):
		_warn_once(event_key, "AudioManager: Missing manifest key '%s'" % str(event_key))
		return false
	var entry: DataTypes.AudioEntry = _entries[event_key]
	var stream: AudioStream = _load_stream(event_key, entry)
	if stream == null:
		return false

	_ensure_audio_nodes()
	if _current_music_key == event_key and _music_players[_active_music_index].playing:
		return true

	var next_index: int = 1 - _active_music_index
	var old_player: AudioStreamPlayer = _music_players[_active_music_index]
	var new_player: AudioStreamPlayer = _music_players[next_index]
	var resolved_bus: StringName = _resolve_runtime_bus(&"Music")

	new_player.stop()
	new_player.stream = stream
	new_player.bus = resolved_bus
	new_player.volume_db = entry.volume_db

	if new_player.is_inside_tree():
		if crossfade_sec > 0.0 and old_player.playing:
			new_player.volume_db = -40.0
			new_player.play()
			var tween := create_tween()
			tween.set_parallel(true)
			tween.tween_property(new_player, "volume_db", entry.volume_db, crossfade_sec)
			tween.tween_property(old_player, "volume_db", -40.0, crossfade_sec)
			tween.chain().tween_callback(old_player.stop)
		else:
			old_player.stop()
			new_player.play()

	_active_music_index = next_index
	_current_music_key = event_key
	return true


func stop_music() -> void:
	for player: AudioStreamPlayer in _music_players:
		if is_instance_valid(player):
			player.stop()
	_current_music_key = &""


func stop_all() -> void:
	stop_music()
	if is_instance_valid(_sfx_pool):
		_sfx_pool.stop_all()


func _ensure_audio_nodes() -> void:
	if not is_instance_valid(_sfx_pool):
		_sfx_pool = SpatialSfxPool.new()
		_sfx_pool.name = &"SpatialSfxPool"
		add_child(_sfx_pool)
		_sfx_pool.ensure_initialized()

	if _music_players.is_empty():
		for i: int in range(2):
			var music_player := AudioStreamPlayer.new()
			music_player.name = StringName("MusicPlayer_%d" % i)
			music_player.bus = _resolve_runtime_bus(&"Music")
			add_child(music_player)
			_music_players.append(music_player)


func _load_stream(event_key: StringName, entry: DataTypes.AudioEntry) -> AudioStream:
	if _stream_cache.has(event_key):
		return _stream_cache[event_key]
	if entry.path == "" or not ResourceLoader.exists(entry.path):
		_warn_once(
			event_key,
			"AudioManager: Audio resource not yet present for '%s' (%s)" % [str(event_key), entry.path]
		)
		return null
	var loaded: Resource = ResourceLoader.load(entry.path)
	if not (loaded is AudioStream):
		_warn_once(
			event_key,
			"AudioManager: Resource for '%s' is not an AudioStream (%s)" % [str(event_key), entry.path]
		)
		return null
	var stream: AudioStream = loaded as AudioStream
	_stream_cache[event_key] = stream
	return stream


func _resolve_runtime_bus(target_bus: StringName) -> StringName:
	var validated: StringName = target_bus if is_valid_bus(target_bus) else &"SFX"
	if AudioServer.get_bus_index(validated) >= 0:
		return validated
	return &"Master"


func _on_sfx_requested(event_key: StringName, world_pos: Vector3, is_spatial: bool) -> void:
	play_sfx(event_key, world_pos, is_spatial)


func _warn_once(key: StringName, message: String) -> void:
	if not _warned_missing_keys.has(key):
		_warned_missing_keys[key] = true
		push_warning(message)
