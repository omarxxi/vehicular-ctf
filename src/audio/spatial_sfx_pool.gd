class_name SpatialSfxPool
extends Node
## Fixed-size audio player pool: 24 spatial AudioStreamPlayer3D nodes
## plus 8 non-spatial AudioStreamPlayer nodes with round-robin voice stealing.

const SPATIAL_POOL_SIZE: int = 24
const NON_SPATIAL_POOL_SIZE: int = 8

var _spatial_players: Array[AudioStreamPlayer3D] = []
var _non_spatial_players: Array[AudioStreamPlayer] = []
var _spatial_cursor: int = 0
var _non_spatial_cursor: int = 0
var _initialized: bool = false


func _ready() -> void:
	ensure_initialized()


func ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true

	for i: int in range(SPATIAL_POOL_SIZE):
		var player_3d := AudioStreamPlayer3D.new()
		player_3d.name = StringName("SpatialSfx3D_%02d" % i)
		player_3d.bus = &"SFX"
		player_3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(player_3d)
		_spatial_players.append(player_3d)

	for j: int in range(NON_SPATIAL_POOL_SIZE):
		var player_2d := AudioStreamPlayer.new()
		player_2d.name = StringName("NonSpatialSfx_%02d" % j)
		player_2d.bus = &"UI"
		add_child(player_2d)
		_non_spatial_players.append(player_2d)


func play_spatial(
	stream: AudioStream,
	world_pos: Vector3,
	bus: StringName = &"SFX",
	volume_db: float = 0.0,
	max_distance: float = 80.0
) -> AudioStreamPlayer3D:
	if stream == null:
		return null
	ensure_initialized()
	var player: AudioStreamPlayer3D = _acquire_spatial_player()
	if player == null:
		return null
	player.stop()
	player.stream = stream
	player.bus = bus
	player.volume_db = volume_db
	player.max_distance = maxf(max_distance, 1.0)
	player.position = world_pos
	if player.is_inside_tree():
		player.global_position = world_pos
		player.play()
	return player


func play_non_spatial(
	stream: AudioStream,
	bus: StringName = &"UI",
	volume_db: float = 0.0
) -> AudioStreamPlayer:
	if stream == null:
		return null
	ensure_initialized()
	var player: AudioStreamPlayer = _acquire_non_spatial_player()
	if player == null:
		return null
	player.stop()
	player.stream = stream
	player.bus = bus
	player.volume_db = volume_db
	if player.is_inside_tree():
		player.play()
	return player


func stop_all() -> void:
	for player_3d: AudioStreamPlayer3D in _spatial_players:
		if is_instance_valid(player_3d):
			player_3d.stop()
	for player_2d: AudioStreamPlayer in _non_spatial_players:
		if is_instance_valid(player_2d):
			player_2d.stop()


func get_spatial_pool_size() -> int:
	ensure_initialized()
	return _spatial_players.size()


func get_non_spatial_pool_size() -> int:
	ensure_initialized()
	return _non_spatial_players.size()


func get_active_spatial_count() -> int:
	var count: int = 0
	for player_3d: AudioStreamPlayer3D in _spatial_players:
		if is_instance_valid(player_3d) and player_3d.playing:
			count += 1
	return count


func get_active_non_spatial_count() -> int:
	var count: int = 0
	for player_2d: AudioStreamPlayer in _non_spatial_players:
		if is_instance_valid(player_2d) and player_2d.playing:
			count += 1
	return count


func _acquire_spatial_player() -> AudioStreamPlayer3D:
	for player_3d: AudioStreamPlayer3D in _spatial_players:
		if is_instance_valid(player_3d) and not player_3d.playing:
			return player_3d
	if _spatial_players.is_empty():
		return null
	var stolen: AudioStreamPlayer3D = _spatial_players[_spatial_cursor]
	_spatial_cursor = (_spatial_cursor + 1) % _spatial_players.size()
	return stolen


func _acquire_non_spatial_player() -> AudioStreamPlayer:
	for player_2d: AudioStreamPlayer in _non_spatial_players:
		if is_instance_valid(player_2d) and not player_2d.playing:
			return player_2d
	if _non_spatial_players.is_empty():
		return null
	var stolen: AudioStreamPlayer = _non_spatial_players[_non_spatial_cursor]
	_non_spatial_cursor = (_non_spatial_cursor + 1) % _non_spatial_players.size()
	return stolen
