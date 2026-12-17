class_name MainMatchScene
extends Node3D
## Playable Vertical Slice orchestrator for Vehicular CTF (Milestone 2).
## Wires Launch Menu, MapBuilder, FlagController, MatchController, SplitScreenManager,
## TacticalCamera, MatchHUD, MinimapOverlay, VehicleBayUI, BotBrain, Pause, and Post-Match UI.

const DEFAULT_MAP_ID: StringName = &"map_01_coastal_bastion"
const DEFAULT_SCORE_LIMIT: int = 3
const DEFAULT_TIME_LIMIT_SEC: float = 600.0
const RESPAWN_DELAY_SEC: float = 3.0
const CAPTURE_PAD_RADIUS_M: float = 7.5
const ZOOM_STEP_M: float = 2.5

@onready var world_3d: Node3D = $World3D
@onready var viewport_layer: CanvasLayer = $ViewportLayer
@onready var hud_layer: CanvasLayer = $HUDLayer

var map_builder: MapBuilder = null
var match_controller: MatchController = null
var split_screen_manager: SplitScreenManager = null
var minimap: MinimapOverlay = null
var bot_brain: BotBrain = null

var _is_split_screen: bool = false
var _match_active: bool = false
var _is_paused: bool = false

## Per-team active state keyed by team_id (0 = Blue, 1 = Red)
var _active_vehicles: Dictionary = {}
var _respawn_timers: Dictionary = {}
var _active_mines_by_team: Dictionary = {
	DataTypes.TEAM_BLUE: [],
	DataTypes.TEAM_RED: [],
}

## Per-human-player UI keyed by player_id (0 = P1, 1 = P2)
var _player_huds: Dictionary = {}
var _player_bays: Dictionary = {}

## Overlays inside HUDLayer
var _launch_overlay: Control = null
var _pause_overlay: Control = null
var _post_match_overlay: Control = null
var _post_match_title_label: Label = null
var _post_match_score_label: Label = null
var _post_match_reason_label: Label = null


func _ready() -> void:
	VehicleInput.ensure_actions_registered()
	_build_overlays()
	_connect_global_events()
	_show_launch_menu()


func _unhandled_input(event: InputEvent) -> void:
	if not _match_active:
		return
	if InputMap.has_action(&"pause") and event.is_action_pressed(&"pause"):
		set_paused(not _is_paused)
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if not _match_active or _is_paused:
		return

	if match_controller != null:
		match_controller.tick(delta)

	_tick_respawn_timers(delta)
	_tick_human_controls()
	_tick_bot_controller()
	_tick_capture_pads()
	_tick_ui_and_minimap()


# ------------------------------------------------------------------------------
# Public Match Lifecycle API (used by UI buttons and headless integration tests)
# ------------------------------------------------------------------------------

func start_match(is_split_screen: bool = false, map_id: StringName = DEFAULT_MAP_ID) -> bool:
	_teardown_match()
	VehicleInput.ensure_actions_registered()

	_is_split_screen = is_split_screen
	_is_paused = false
	_set_tree_paused(false)

	# 1. Build graybox map via MapBuilder
	map_builder = MapBuilder.new()
	map_builder.name = &"MapBuilder"
	world_3d.add_child(map_builder)

	var map_root: Node3D = map_builder.build_map(map_id)
	if map_root == null:
		push_error("MainMatchScene: Failed to build map '%s'." % str(map_id))
		_show_launch_menu()
		return false

	# 2. Initialize MatchController and wire FlagControllers
	match_controller = MatchController.new()
	match_controller.name = &"MatchController"
	world_3d.add_child(match_controller)
	match_controller.match_ended.connect(_on_match_ended)
	match_controller.start_match(DEFAULT_SCORE_LIMIT, DEFAULT_TIME_LIMIT_SEC, true)

	for flag_team_id: Variant in map_builder.flags.keys():
		var flag: FlagController = map_builder.flags[flag_team_id]
		if flag != null and not flag.flag_scored.is_connected(_on_flag_scored):
			flag.flag_scored.connect(_on_flag_scored)

	# 3. Configure SplitScreenManager (1P full 1080p+ vs 2P dual SubViewport)
	split_screen_manager = SplitScreenManager.new()
	split_screen_manager.name = &"SplitScreenManager"
	split_screen_manager.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport_layer.add_child(split_screen_manager)

	if _is_split_screen:
		split_screen_manager.configure_split_screen(world_3d, null, null, false)
	else:
		split_screen_manager.configure_single_player(world_3d, null)

	# 4. Build per-player MatchHUD and VehicleBayUI
	var human_count: int = 2 if _is_split_screen else 1
	for p_idx: int in range(human_count):
		var team_id: int = DataTypes.TEAM_BLUE if p_idx == 0 else DataTypes.TEAM_RED
		var layer: CanvasLayer = split_screen_manager.get_hud_layer(p_idx)
		if layer == null:
			layer = hud_layer

		var hud := MatchHUD.new()
		hud.name = StringName("Player%dHUD" % (p_idx + 1))
		hud.player_id = p_idx
		hud.team_id = team_id
		hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.add_child(hud)
		_player_huds[p_idx] = hud

		var bay_ui := VehicleBayUI.new()
		bay_ui.name = StringName("Player%dBayUI" % (p_idx + 1))
		bay_ui.player_id = p_idx
		bay_ui.team_id = team_id
		bay_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bay_ui.vehicle_selected.connect(_on_bay_vehicle_selected)
		layer.add_child(bay_ui)
		_player_bays[p_idx] = bay_ui
		bay_ui.open_bay(p_idx, team_id)

	# 5. Configure shared toggleable MinimapOverlay
	minimap = MinimapOverlay.new()
	minimap.name = &"MinimapOverlay"
	minimap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	minimap.offset_left = -244.0
	minimap.offset_top = -176.0
	minimap.offset_right = -20.0
	minimap.offset_bottom = -20.0
	hud_layer.add_child(minimap)
	minimap.configure_from_map_data(map_builder.current_map_data)

	# 6. Spawn default initial vehicles & wire PvCPU BotBrain when 1P
	_spawn_vehicle_for_team(DataTypes.TEAM_BLUE, 0, &"tank", true)
	if _is_split_screen:
		_spawn_vehicle_for_team(DataTypes.TEAM_RED, 1, &"tank", true)
	else:
		_setup_cpu_bot()

	_match_active = true
	_launch_overlay.visible = false
	_pause_overlay.visible = false
	_post_match_overlay.visible = false

	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and audio.has_method("play_music"):
		audio.call("play_music", &"music_battle_theme")

	return true


func return_to_main_menu() -> void:
	_teardown_match()
	_show_launch_menu()


func set_paused(paused: bool) -> void:
	if not _match_active:
		return
	_is_paused = paused
	_set_tree_paused(_is_paused)
	if _pause_overlay != null:
		_pause_overlay.visible = _is_paused


func _set_tree_paused(paused: bool) -> void:
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.paused = paused


func is_match_active() -> bool:
	return _match_active


func get_active_vehicle(team_id: int) -> VehicleBase:
	var v: Variant = _active_vehicles.get(team_id, null)
	if v is VehicleBase and is_instance_valid(v):
		return v
	return null


# ------------------------------------------------------------------------------
# Vehicle Spawning, Bot AI & Mine Management
# ------------------------------------------------------------------------------

func _setup_cpu_bot() -> void:
	bot_brain = BotBrain.new()
	bot_brain.name = &"RedBotBrain"
	bot_brain.team_id = DataTypes.TEAM_RED
	bot_brain.bot_player_id = 99
	world_3d.add_child(bot_brain)

	var red_bay_pos: Vector3 = _get_bay_position(DataTypes.TEAM_RED)
	var red_cap_pos: Vector3 = _get_capture_pad_position(DataTypes.TEAM_RED)
	var blue_vault_pos: Vector3 = _get_flag_vault_position(DataTypes.TEAM_BLUE)
	var blue_door_pos: Vector3 = _get_vault_door_position(DataTypes.TEAM_BLUE, blue_vault_pos)

	bot_brain.configure_map_objectives(red_bay_pos, red_cap_pos, blue_vault_pos, blue_door_pos)
	bot_brain.vehicle_choice_requested.connect(_on_bot_vehicle_choice_requested)

	var initial_choice: StringName = bot_brain.choose_recommended_vehicle()
	_spawn_vehicle_for_team(DataTypes.TEAM_RED, bot_brain.bot_player_id, initial_choice, false)
	bot_brain.set_active_vehicle(initial_choice)


func _spawn_vehicle_for_team(
	team_id: int,
	player_id: int,
	vehicle_id: StringName,
	is_human: bool
) -> VehicleBase:
	var existing: VehicleBase = get_active_vehicle(team_id)
	if existing != null:
		existing.queue_free()
		_active_vehicles.erase(team_id)

	var vehicle: VehicleBase = _instantiate_vehicle(vehicle_id)
	vehicle.vehicle_id = vehicle_id
	vehicle.team_id = team_id
	vehicle.player_id = player_id
	vehicle.is_player_controlled = is_human

	var bay: ResupplyBay = _get_resupply_bay(team_id)
	var spawn_pos: Vector3 = _get_bay_position(team_id)
	spawn_pos.y = 6.0 if vehicle_id == &"helicopter" else 1.2
	vehicle.position = spawn_pos
	if bay != null:
		vehicle.rotation.y = deg_to_rad(bay.exit_facing_deg)

	world_3d.add_child(vehicle)
	_active_vehicles[team_id] = vehicle

	if vehicle is ASVController:
		var asv := vehicle as ASVController
		asv.mine_deploy_requested.connect(_on_mine_deploy_requested)

	if is_human and split_screen_manager != null:
		split_screen_manager.set_player_target(player_id, vehicle, true)

	return vehicle


func _instantiate_vehicle(vehicle_id: StringName) -> VehicleBase:
	match vehicle_id:
		&"jeep":
			return JeepController.new()
		&"tank":
			return TankController.new()
		&"asv":
			return ASVController.new()
		&"helicopter":
			return HelicopterController.new()
		_:
			return TankController.new()


func _on_bay_vehicle_selected(player_id: int, team_id: int, vehicle_id: StringName) -> void:
	if not _match_active:
		return
	_spawn_vehicle_for_team(team_id, player_id, vehicle_id, true)


func _on_bot_vehicle_choice_requested(vehicle_id: StringName) -> void:
	if not _match_active or _is_split_screen or bot_brain == null:
		return
	if _respawn_timers.has(DataTypes.TEAM_RED):
		return
	var current: VehicleBase = get_active_vehicle(DataTypes.TEAM_RED)
	if current != null and current.vehicle_id == vehicle_id and not current.is_destroyed:
		return
	_spawn_vehicle_for_team(DataTypes.TEAM_RED, bot_brain.bot_player_id, vehicle_id, false)
	bot_brain.set_active_vehicle(vehicle_id)


func _on_mine_deploy_requested(team_id: int, player_id: int, world_pos: Vector3) -> void:
	if not _match_active or world_3d == null:
		return
	var team_mines: Array = _active_mines_by_team.get(team_id, [])
	# Clean freed mines
	for i: int in range(team_mines.size() - 1, -1, -1):
		if not is_instance_valid(team_mines[i]):
			team_mines.remove_at(i)
	# Enforce cap of 6 active mines per team
	while team_mines.size() >= ASVController.MAX_ACTIVE_MINES:
		var oldest: Node = team_mines.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()

	var mine := Landmine.new()
	mine.configure(team_id, player_id)
	mine.position = Vector3(world_pos.x, 0.2, world_pos.z)
	world_3d.add_child(mine)
	team_mines.append(mine)
	_active_mines_by_team[team_id] = team_mines


# ------------------------------------------------------------------------------
# Per-Frame Gameplay Ticks
# ------------------------------------------------------------------------------

func _tick_respawn_timers(delta: float) -> void:
	for team_id: Variant in _respawn_timers.keys().duplicate():
		var remaining: float = float(_respawn_timers[team_id]) - delta
		if remaining <= 0.0:
			_respawn_timers.erase(team_id)
			var tid: int = int(team_id)
			if tid == DataTypes.TEAM_BLUE:
				var p1_bay: VehicleBayUI = _player_bays.get(0, null)
				if p1_bay != null:
					p1_bay.open_bay(0, DataTypes.TEAM_BLUE)
				else:
					_spawn_vehicle_for_team(DataTypes.TEAM_BLUE, 0, &"tank", true)
			elif _is_split_screen:
				var p2_bay: VehicleBayUI = _player_bays.get(1, null)
				if p2_bay != null:
					p2_bay.open_bay(1, DataTypes.TEAM_RED)
				else:
					_spawn_vehicle_for_team(DataTypes.TEAM_RED, 1, &"tank", true)
			elif bot_brain != null:
				var choice: StringName = bot_brain.choose_recommended_vehicle()
				_spawn_vehicle_for_team(DataTypes.TEAM_RED, bot_brain.bot_player_id, choice, false)
				bot_brain.set_active_vehicle(choice)
		else:
			_respawn_timers[team_id] = remaining


func _tick_human_controls() -> void:
	var human_count: int = 2 if _is_split_screen else 1
	for p_idx: int in range(human_count):
		var team_id: int = DataTypes.TEAM_BLUE if p_idx == 0 else DataTypes.TEAM_RED
		var cam: TacticalCamera = split_screen_manager.get_camera(p_idx) if split_screen_manager != null else null
		if cam != null:
			if VehicleInput.is_action_just_pressed_for_player(p_idx, &"camera_zoom_in"):
				cam.adjust_zoom(-ZOOM_STEP_M)
			elif VehicleInput.is_action_just_pressed_for_player(p_idx, &"camera_zoom_out"):
				cam.adjust_zoom(ZOOM_STEP_M)

		var bay_ui: VehicleBayUI = _player_bays.get(p_idx, null)
		if bay_ui != null and bay_ui.is_bay_open():
			if VehicleInput.is_action_just_pressed_for_player(p_idx, &"vehicle_swap_next"):
				bay_ui.cycle_selection(1)
			elif VehicleInput.is_action_just_pressed_for_player(p_idx, &"vehicle_swap_prev"):
				bay_ui.cycle_selection(-1)
			elif VehicleInput.is_action_just_pressed_for_player(p_idx, &"bay_interact"):
				bay_ui.confirm_deploy()
			continue

		if VehicleInput.is_action_just_pressed_for_player(p_idx, &"bay_interact"):
			var vehicle: VehicleBase = get_active_vehicle(team_id)
			var bay: ResupplyBay = _get_resupply_bay(team_id)
			if vehicle != null and bay != null:
				if vehicle.global_position.distance_to(bay.global_position) <= 8.0:
					bay.request_bay_action(p_idx, &"enter")


func _tick_bot_controller() -> void:
	if _is_split_screen or bot_brain == null:
		return
	var bot_vehicle: VehicleBase = get_active_vehicle(DataTypes.TEAM_RED)
	if bot_vehicle == null or bot_vehicle.is_destroyed:
		return
	var forward: Vector3 = -bot_vehicle.global_transform.basis.z
	var action: Dictionary = bot_brain.compute_action(bot_vehicle.global_position, forward)
	var move_vec: Vector2 = action.get("move_input", Vector2.ZERO)
	var aim_target: Vector3 = action.get("aim_target", bot_vehicle.global_position + forward)
	var aim_dir: Vector3 = aim_target - bot_vehicle.global_position
	aim_dir.y = 0.0
	bot_vehicle.external_move_input = move_vec
	bot_vehicle.external_aim_dir = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else forward
	bot_vehicle.external_fire_primary = bool(action.get("fire_primary", false))
	bot_vehicle.external_fire_secondary = bool(action.get("fire_secondary", false))


func _tick_capture_pads() -> void:
	if map_builder == null:
		return
	for flag_team_id: Variant in map_builder.flags.keys():
		var flag: FlagController = map_builder.flags[flag_team_id]
		if flag == null or flag.state != DataTypes.FLAG_CARRIED or flag.carrier == null:
			continue
		if not is_instance_valid(flag.carrier):
			continue
		var carrier_team: int = int(flag.carrier.get("team_id"))
		var pad_pos: Vector3 = _get_capture_pad_position(carrier_team)
		if flag.carrier is Node3D:
			var carrier_node := flag.carrier as Node3D
			if carrier_node.global_position.distance_to(pad_pos) <= CAPTURE_PAD_RADIUS_M:
				flag.try_score(flag.carrier)


func _tick_ui_and_minimap() -> void:
	var blue_score: int = match_controller.get_score(DataTypes.TEAM_BLUE) if match_controller != null else 0
	var red_score: int = match_controller.get_score(DataTypes.TEAM_RED) if match_controller != null else 0
	var time_left: float = match_controller.time_remaining_sec if match_controller != null else 0.0
	var overtime: bool = match_controller.is_overtime if match_controller != null else false

	for p_idx: Variant in _player_huds.keys():
		var hud: MatchHUD = _player_huds[p_idx]
		if hud == null:
			continue
		var team_id: int = DataTypes.TEAM_BLUE if int(p_idx) == 0 else DataTypes.TEAM_RED
		hud.update_scores(blue_score, red_score, DEFAULT_SCORE_LIMIT)
		hud.update_timer(time_left, overtime)
		var vehicle: VehicleBase = get_active_vehicle(team_id)
		if vehicle != null:
			var display_name: String = vehicle.stats.display_name if vehicle.stats != null else str(vehicle.vehicle_id)
			hud.update_vehicle_stats(
				int(ceilf(vehicle.hp)),
				int(ceilf(vehicle.hp_max)),
				vehicle.fuel,
				vehicle.fuel_max,
				vehicle.ammo_primary,
				vehicle.ammo_secondary,
				display_name
			)

	if minimap != null:
		minimap.clear_vehicle_markers()
		for tid: Variant in _active_vehicles.keys():
			var v: VehicleBase = get_active_vehicle(int(tid))
			if v != null and not v.is_destroyed:
				minimap.set_vehicle_marker(v.get_instance_id(), v.team_id, v.global_position, v.vehicle_id)
		if map_builder != null:
			for ftid: Variant in map_builder.flags.keys():
				var flag: FlagController = map_builder.flags[ftid]
				if flag != null:
					minimap.set_flag_marker(flag.team_id, flag.global_position, flag.state)


# ------------------------------------------------------------------------------
# Event Handlers
# ------------------------------------------------------------------------------

func _connect_global_events() -> void:
	var events := get_node_or_null("/root/GameEvents")
	if events == null:
		return
	if events.has_signal(&"unit_destroyed") and not events.is_connected(&"unit_destroyed", _on_unit_destroyed):
		events.connect(&"unit_destroyed", _on_unit_destroyed)
	if events.has_signal(&"vehicle_bay_requested") and not events.is_connected(&"vehicle_bay_requested", _on_vehicle_bay_requested):
		events.connect(&"vehicle_bay_requested", _on_vehicle_bay_requested)


func _on_flag_scored(scoring_team_id: int, _flag_team_id: int) -> void:
	if match_controller != null:
		match_controller.record_flag_capture(scoring_team_id)


func _on_unit_destroyed(_unit_id: int, team_id: int, _vehicle_type: StringName, _killer_id: int, _world_pos: Vector3) -> void:
	if not _match_active:
		return
	_respawn_timers[team_id] = RESPAWN_DELAY_SEC


func _on_vehicle_bay_requested(player_id: int, team_id: int, action: StringName) -> void:
	if not _match_active:
		return
	if action == &"enter" or action == &"swap":
		var bay_ui: VehicleBayUI = _player_bays.get(player_id, null)
		if bay_ui != null and not bay_ui.is_bay_open():
			bay_ui.open_bay(player_id, team_id)


func _on_match_ended(winner_team_id: int, reason: StringName) -> void:
	_match_active = false
	_is_paused = false
	_set_tree_paused(false)

	var winner_text: String = "DRAW"
	if winner_team_id == DataTypes.TEAM_BLUE:
		winner_text = "BLUE TEAM WINS"
	elif winner_team_id == DataTypes.TEAM_RED:
		winner_text = "RED TEAM WINS"

	var blue_score: int = match_controller.get_score(DataTypes.TEAM_BLUE) if match_controller != null else 0
	var red_score: int = match_controller.get_score(DataTypes.TEAM_RED) if match_controller != null else 0

	if _post_match_title_label != null:
		_post_match_title_label.text = winner_text
	if _post_match_score_label != null:
		_post_match_score_label.text = "Captures: BLUE %d  -  %d RED" % [blue_score, red_score]
	if _post_match_reason_label != null:
		_post_match_reason_label.text = "Victory Reason: %s" % str(reason).replace("_", " ").to_upper()

	if _pause_overlay != null:
		_pause_overlay.visible = false
	if _post_match_overlay != null:
		_post_match_overlay.visible = true


# ------------------------------------------------------------------------------
# Overlays & Teardown
# ------------------------------------------------------------------------------

func _build_overlays() -> void:
	_launch_overlay = _create_centered_menu(
		&"LaunchOverlay",
		"VEHICULAR CTF",
		"Map: Coastal Bastion (map_01_coastal_bastion)",
		[
			{"label": "1P vs CPU", "callback": func() -> void: start_match(false)},
			{"label": "2P Split-Screen", "callback": func() -> void: start_match(true)},
			{"label": "Quit", "callback": func() -> void: get_tree().quit()},
		]
	)
	hud_layer.add_child(_launch_overlay)

	_pause_overlay = _create_centered_menu(
		&"PauseOverlay",
		"PAUSED",
		"Press Esc / Start to resume",
		[
			{"label": "Resume", "callback": func() -> void: set_paused(false)},
			{"label": "Restart", "callback": func() -> void: start_match(_is_split_screen)},
			{"label": "Main Menu", "callback": func() -> void: return_to_main_menu()},
		]
	)
	_pause_overlay.visible = false
	hud_layer.add_child(_pause_overlay)

	_build_post_match_overlay()
	hud_layer.add_child(_post_match_overlay)


func _create_centered_menu(
	overlay_name: StringName,
	title_text: String,
	subtitle_text: String,
	buttons: Array
) -> Control:
	var root := ColorRect.new()
	root.name = overlay_name
	root.color = Color(0.04, 0.06, 0.1, 0.78)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(440.0, 280.0)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = subtitle_text
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 15)
	vbox.add_child(subtitle)

	for spec: Dictionary in buttons:
		var btn := Button.new()
		btn.text = str(spec.get("label", "Button"))
		btn.custom_minimum_size = Vector2(260.0, 44.0)
		var cb: Variant = spec.get("callback", null)
		if cb is Callable:
			btn.pressed.connect(cb)
		vbox.add_child(btn)

	return root


func _build_post_match_overlay() -> void:
	var root := ColorRect.new()
	root.name = &"PostMatchOverlay"
	root.color = Color(0.03, 0.05, 0.09, 0.84)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.visible = false

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(480.0, 300.0)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	_post_match_title_label = Label.new()
	_post_match_title_label.text = "MATCH COMPLETE"
	_post_match_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_post_match_title_label.add_theme_font_size_override("font_size", 34)
	vbox.add_child(_post_match_title_label)

	_post_match_score_label = Label.new()
	_post_match_score_label.text = "Captures: BLUE 0 - 0 RED"
	_post_match_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_post_match_score_label.add_theme_font_size_override("font_size", 20)
	vbox.add_child(_post_match_score_label)

	_post_match_reason_label = Label.new()
	_post_match_reason_label.text = ""
	_post_match_reason_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_post_match_reason_label.add_theme_font_size_override("font_size", 15)
	vbox.add_child(_post_match_reason_label)

	var rematch_btn := Button.new()
	rematch_btn.text = "Rematch"
	rematch_btn.custom_minimum_size = Vector2(260.0, 44.0)
	rematch_btn.pressed.connect(func() -> void: start_match(_is_split_screen))
	vbox.add_child(rematch_btn)

	var menu_btn := Button.new()
	menu_btn.text = "Main Menu"
	menu_btn.custom_minimum_size = Vector2(260.0, 44.0)
	menu_btn.pressed.connect(func() -> void: return_to_main_menu())
	vbox.add_child(menu_btn)

	_post_match_overlay = root


func _show_launch_menu() -> void:
	_match_active = false
	_is_paused = false
	_set_tree_paused(false)
	if _launch_overlay != null:
		_launch_overlay.visible = true
	if _pause_overlay != null:
		_pause_overlay.visible = false
	if _post_match_overlay != null:
		_post_match_overlay.visible = false


func _teardown_match() -> void:
	_match_active = false
	_is_paused = false
	_set_tree_paused(false)

	_respawn_timers.clear()
	_player_huds.clear()
	_player_bays.clear()

	for tid: Variant in _active_vehicles.keys():
		var v: Variant = _active_vehicles[tid]
		if v is Node and is_instance_valid(v):
			v.queue_free()
	_active_vehicles.clear()

	for tid: Variant in _active_mines_by_team.keys():
		var mines: Array = _active_mines_by_team[tid]
		for m: Variant in mines:
			if m is Node and is_instance_valid(m):
				m.queue_free()
		mines.clear()

	if bot_brain != null and is_instance_valid(bot_brain):
		bot_brain.queue_free()
	bot_brain = null

	if match_controller != null and is_instance_valid(match_controller):
		match_controller.queue_free()
	match_controller = null

	if map_builder != null and is_instance_valid(map_builder):
		map_builder.clear_map()
		map_builder.queue_free()
	map_builder = null

	if split_screen_manager != null and is_instance_valid(split_screen_manager):
		split_screen_manager.queue_free()
	split_screen_manager = null

	if minimap != null and is_instance_valid(minimap):
		minimap.queue_free()
	minimap = null


# ------------------------------------------------------------------------------
# Map Position Helpers
# ------------------------------------------------------------------------------

func _get_resupply_bay(team_id: int) -> ResupplyBay:
	if map_builder == null:
		return null
	for bay: ResupplyBay in map_builder.resupply_bays:
		if bay != null and bay.team_id == team_id:
			return bay
	return null


func _get_bay_position(team_id: int) -> Vector3:
	var bay: ResupplyBay = _get_resupply_bay(team_id)
	if bay != null:
		return bay.global_position
	return Vector3(45.0, 0.0, 205.0) if team_id == DataTypes.TEAM_BLUE else Vector3(435.0, 0.0, 115.0)


func _get_capture_pad_position(team_id: int) -> Vector3:
	if map_builder != null and map_builder.capture_pads.has(team_id):
		var pad: Variant = map_builder.capture_pads[team_id]
		if pad is Node3D and is_instance_valid(pad):
			return pad.global_position
	return _get_bay_position(team_id)


func _get_flag_vault_position(team_id: int) -> Vector3:
	if map_builder != null and map_builder.flags.has(team_id):
		var flag: FlagController = map_builder.flags[team_id]
		if flag != null:
			return flag.vault_position
	return _get_bay_position(team_id)


func _get_vault_door_position(team_id: int, fallback: Vector3) -> Vector3:
	if map_builder != null and map_builder.flags.has(team_id):
		var flag: FlagController = map_builder.flags[team_id]
		if flag != null and flag.vault_door != null and is_instance_valid(flag.vault_door):
			return flag.vault_door.global_position
	return fallback
