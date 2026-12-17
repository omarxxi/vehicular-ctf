class_name SplitScreenManager
extends Control
## Manages single full 1080p+ viewport (PvCPU) vs. Local 2P Split-Screen
## using HBoxContainer/VBoxContainer and 2 SubViewportContainers sharing a single World3D.

enum Mode {
	SINGLE_PLAYER,
	SPLIT_SCREEN_HORIZONTAL,
	SPLIT_SCREEN_VERTICAL,
}

const DIVIDER_THICKNESS_PX: int = 4
const DIVIDER_COLOR: Color = Color(0.08, 0.1, 0.14, 1.0)

var _mode: Mode = Mode.SINGLE_PLAYER
var _shared_world_node: Node3D = null
var _split_container: BoxContainer = null
var _viewports: Array[SubViewport] = []
var _viewport_containers: Array[SubViewportContainer] = []
var _cameras: Array[TacticalCamera] = []
var _hud_layers: Array[CanvasLayer] = []
var _audio_listener: AudioListener3D = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if is_split_screen() and is_instance_valid(_audio_listener):
		_update_midpoint_audio_listener()


func configure_single_player(shared_world: Node3D, target: Node3D = null) -> TacticalCamera:
	_clear_layout()
	_mode = Mode.SINGLE_PLAYER
	_shared_world_node = shared_world

	var world_3d: World3D = _resolve_world_3d(shared_world)
	var container := _create_viewport_container(&"P1ViewportContainer")
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(container)

	var viewport := _create_sub_viewport(&"P1Viewport", world_3d)
	container.add_child(viewport)

	var cam := _create_tactical_camera(&"P1Camera", target)
	viewport.add_child(cam)

	var hud_layer := CanvasLayer.new()
	hud_layer.name = &"P1HUDLayer"
	viewport.add_child(hud_layer)

	_viewport_containers.append(container)
	_viewports.append(viewport)
	_cameras.append(cam)
	_hud_layers.append(hud_layer)
	return cam


func configure_split_screen(
	shared_world: Node3D,
	p1_target: Node3D = null,
	p2_target: Node3D = null,
	vertical: bool = false
) -> void:
	_clear_layout()
	_mode = Mode.SPLIT_SCREEN_VERTICAL if vertical else Mode.SPLIT_SCREEN_HORIZONTAL
	_shared_world_node = shared_world

	var world_3d: World3D = _resolve_world_3d(shared_world)
	var box: BoxContainer = VBoxContainer.new() if vertical else HBoxContainer.new()
	box.name = &"SplitScreenContainer"
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_split_container = box

	var targets: Array[Node3D] = [p1_target, p2_target]
	for idx: int in range(2):
		if idx == 1:
			var divider := ColorRect.new()
			divider.name = &"Divider"
			divider.color = DIVIDER_COLOR
			divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if vertical:
				divider.custom_minimum_size = Vector2(0.0, float(DIVIDER_THICKNESS_PX))
			else:
				divider.custom_minimum_size = Vector2(float(DIVIDER_THICKNESS_PX), 0.0)
			box.add_child(divider)

		var label_prefix := "P%d" % (idx + 1)
		var container := _create_viewport_container(StringName(label_prefix + "ViewportContainer"))
		box.add_child(container)

		var viewport := _create_sub_viewport(StringName(label_prefix + "Viewport"), world_3d)
		container.add_child(viewport)

		var cam := _create_tactical_camera(StringName(label_prefix + "Camera"), targets[idx])
		viewport.add_child(cam)

		var hud_layer := CanvasLayer.new()
		hud_layer.name = StringName(label_prefix + "HUDLayer")
		viewport.add_child(hud_layer)

		_viewport_containers.append(container)
		_viewports.append(viewport)
		_cameras.append(cam)
		_hud_layers.append(hud_layer)

	_setup_midpoint_audio_listener(shared_world)


func set_player_target(player_index: int, target: Node3D, snap: bool = false) -> void:
	if player_index < 0 or player_index >= _cameras.size():
		return
	var cam := _cameras[player_index]
	if is_instance_valid(cam):
		cam.set_target(target, snap)


func get_camera(player_index: int) -> TacticalCamera:
	if player_index < 0 or player_index >= _cameras.size():
		return null
	return _cameras[player_index] if is_instance_valid(_cameras[player_index]) else null


func get_sub_viewport(player_index: int) -> SubViewport:
	if player_index < 0 or player_index >= _viewports.size():
		return null
	return _viewports[player_index] if is_instance_valid(_viewports[player_index]) else null


func get_hud_layer(player_index: int) -> CanvasLayer:
	if player_index < 0 or player_index >= _hud_layers.size():
		return null
	return _hud_layers[player_index] if is_instance_valid(_hud_layers[player_index]) else null


func get_split_container() -> BoxContainer:
	return _split_container if is_instance_valid(_split_container) else null


func get_mode() -> Mode:
	return _mode


func is_split_screen() -> bool:
	return _mode != Mode.SINGLE_PLAYER


func has_shared_world_3d() -> bool:
	if _viewports.size() < 2:
		return false
	return _viewports[0].world_3d != null and _viewports[0].world_3d == _viewports[1].world_3d


func _create_viewport_container(node_name: StringName) -> SubViewportContainer:
	var container := SubViewportContainer.new()
	container.name = node_name
	container.stretch = true
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return container


func _create_sub_viewport(node_name: StringName, world_3d: World3D) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.name = node_name
	viewport.handle_input_locally = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if world_3d != null:
		viewport.world_3d = world_3d
	return viewport


func _create_tactical_camera(node_name: StringName, target: Node3D) -> TacticalCamera:
	var cam := TacticalCamera.new()
	cam.name = node_name
	cam.current = true
	if is_instance_valid(target):
		cam.set_target(target, true)
	return cam


func _resolve_world_3d(shared_world: Node3D) -> World3D:
	if is_instance_valid(shared_world):
		var existing: World3D = shared_world.get_world_3d()
		if existing != null:
			return existing
	return World3D.new()


func _setup_midpoint_audio_listener(shared_world: Node3D) -> void:
	if not is_instance_valid(shared_world):
		return
	var listener := AudioListener3D.new()
	listener.name = &"SplitScreenAudioListener"
	shared_world.add_child(listener)
	listener.make_current()
	_audio_listener = listener
	_update_midpoint_audio_listener()


func _update_midpoint_audio_listener() -> void:
	if _cameras.size() < 2:
		return
	var t1: Node3D = _cameras[0].get_target()
	var t2: Node3D = _cameras[1].get_target()
	if is_instance_valid(t1) and is_instance_valid(t2):
		_audio_listener.global_position = (t1.global_position + t2.global_position) * 0.5
	elif is_instance_valid(t1):
		_audio_listener.global_position = t1.global_position
	elif is_instance_valid(t2):
		_audio_listener.global_position = t2.global_position


func _clear_layout() -> void:
	if is_instance_valid(_audio_listener):
		_audio_listener.queue_free()
	_audio_listener = null
	if is_instance_valid(_split_container):
		_split_container.queue_free()
	_split_container = null
	for container: SubViewportContainer in _viewport_containers:
		if is_instance_valid(container) and container.get_parent() == self:
			container.queue_free()
	_viewport_containers.clear()
	_viewports.clear()
	_cameras.clear()
	_hud_layers.clear()
