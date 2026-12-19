class_name MainMatchScene
extends Node3D
## Milestone 2.5 Match Orchestrator for Vehicular CTF (v0.2.5).
## Wires Tactical Main Menu, MapSetupMenu, SettingsMenu, MapBuilder, FogOfWarManager,
## CaptureNodes (25s Radar/Towers), FlagControllers, MatchController, SplitScreenManager,
## C&C MatchHUD (single shared top bar in 2P), MinimapOverlay, VehicleBayUI,
## AnnouncerService, UnitLostOverlay (skull + laugh), dynamic classical music, and BotBrain.

const APP_VERSION_TAG: String = "v0.4.1"
const TACTICAL_THEME_PATH: String = "res://src/ui/tactical_theme.tres"
const DEFAULT_MAP_ID: StringName = &"map_01_coastal_bastion"
const DEFAULT_SCORE_LIMIT: int = 3
const DEFAULT_TIME_LIMIT_SEC: float = 600.0
const RESPAWN_DELAY_SEC: float = 3.0
const CAPTURE_PAD_RADIUS_M: float = 7.5
const ZOOM_STEP_M: float = 3.0

@onready var world_3d: Node3D = $World3D
@onready var viewport_layer: CanvasLayer = $ViewportLayer
@onready var hud_layer: CanvasLayer = $HUDLayer

var map_builder: MapBuilder = null
var lighting_manager: LightingManager = null
var weather_manager: WeatherManager = null
var _rain_droplet_overlay: RainDropletOverlay = null
var match_controller: MatchController = null
var split_screen_manager: SplitScreenManager = null
var fog_of_war: FogOfWarManager = null
var minimap: MinimapOverlay = null
var announcer: AnnouncerService = null
var bot_brain: BotBrain = null
var _active_drivers: Dictionary = {}

var _selected_map_id: StringName = DEFAULT_MAP_ID
var _score_limit: int = DEFAULT_SCORE_LIMIT
var _time_limit_sec: float = DEFAULT_TIME_LIMIT_SEC
var _allow_base_annihilation: bool = true
var _selected_time_of_day: StringName = &""
var _selected_weather: StringName = &""
var _selected_mode: StringName = MapSetupMenu.MODE_SKIRMISH
var _custom_loadouts_enabled: bool = false
var _active_trial_id: String = ""
var _trial_forbidden_vehicle: StringName = &""
var _match_elapsed_sec: float = 0.0
var _match_stats: Dictionary = {}
var _p1_vehicles_used: Array[String] = []

var _is_split_screen: bool = false
var _match_active: bool = false
var _is_paused: bool = false
var _current_music_key: StringName = &""
var _tactical_theme: Theme = null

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
var _player_lost_overlays: Dictionary = {}

## Shared 2P top scoreboard bar (only mounted in 2P Split-Screen so there are zero duplicate banners)
var _shared_top_bar: PanelContainer = null
var _shared_score_label: Label = null
var _shared_timer_label: Label = null
var _shared_flag_label: Label = null

## Menus & Overlays inside HUDLayer
var _launch_overlay: Control = null
var _launch_subtitle_label: Label = null
var _profile_badge_label: Label = null
var _map_setup_menu: MapSetupMenu = null
var _barracks_menu: BarracksMenu = null
var _settings_menu: SettingsMenu = null
var _pause_overlay: Control = null
var _post_match_overlay: Control = null
var _post_match_ui: PostMatchUI = null
var _scoreboard_overlay: ScoreboardOverlay = null
var _post_match_title_label: Label = null
var _post_match_score_label: Label = null
var _post_match_reason_label: Label = null


func _ready() -> void:
	# Always register default KB/M + Gamepad bindings FIRST before loading saved settings
	VehicleInput.ensure_actions_registered(true)
	SettingsManager.load_settings()
	SettingsManager.on_video_quality_changed = _on_video_quality_changed
	_apply_boot_shadow_quality()
	if ResourceLoader.exists(TACTICAL_THEME_PATH):
		_tactical_theme = load(TACTICAL_THEME_PATH)
	_build_overlays()
	_connect_global_events()
	_show_launch_menu()


func _apply_boot_shadow_quality() -> void:
	var tier: String = SettingsManager.get_quality_preset()
	var atlas_px: int = 1024 if tier == "Low" else (4096 if tier == "High" else 2048)
	RenderingServer.directional_shadow_atlas_set_size(atlas_px, true)
	var boot_sun: DirectionalLight3D = world_3d.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if boot_sun != null:
		boot_sun.shadow_enabled = true
		boot_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if tier == "Low" else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS


func _input(event: InputEvent) -> void:
	# Guarantee KEY_ESCAPE always closes active submenus or toggles Pause before any gameplay/UI node can swallow it
	var is_esc: bool = false
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var k_esc := event as InputEventKey
		var esc_kc: int = k_esc.physical_keycode if k_esc.physical_keycode != 0 else k_esc.keycode
		is_esc = (esc_kc == KEY_ESCAPE)

	if is_esc:
		if _settings_menu != null and _settings_menu.visible:
			if _settings_menu.is_listening_for_rebind():
				return
			_settings_menu.close_settings()
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
		if _barracks_menu != null and _barracks_menu.visible:
			_barracks_menu.close_barracks()
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
		if _map_setup_menu != null and _map_setup_menu.visible:
			_map_setup_menu.close_setup()
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
		if _match_active:
			set_paused(not _is_paused)
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
		return

	if not _match_active:
		return
	if _settings_menu != null and _settings_menu.visible:
		return
	# Hold Tab (or Gamepad Back/View button) for live tactical scoreboard
	if not _is_paused and _scoreboard_overlay != null and event is InputEventKey:
		var kt := event as InputEventKey
		var tkc: int = kt.physical_keycode if kt.physical_keycode != 0 else kt.keycode
		if tkc == KEY_TAB and not kt.echo:
			_scoreboard_overlay.set_scoreboard_visible(kt.pressed)
			if kt.pressed:
				_scoreboard_overlay.update_stats(
					str(_selected_map_id),
					_match_stats.get(DataTypes.TEAM_BLUE, {}),
					_match_stats.get(DataTypes.TEAM_RED, {})
				)
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
	if InputMap.has_action(&"pause") and event.is_action_pressed(&"pause"):
		set_paused(not _is_paused)
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return
	# Quick-bay reopen keys: [B] for P1, [Backspace] for P2 (in 2P Split-Screen)
	if not _is_paused and event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var k := event as InputEventKey
		var kc: int = k.physical_keycode if k.physical_keycode != 0 else k.keycode
		if kc == KEY_B:
			_toggle_quick_bay(0, DataTypes.TEAM_BLUE)
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
		elif _is_split_screen and kc == KEY_BACKSPACE:
			_toggle_quick_bay(1, DataTypes.TEAM_RED)
			if get_viewport() != null:
				get_viewport().set_input_as_handled()


func _toggle_quick_bay(player_id: int, team_id: int) -> void:
	var bay_ui: VehicleBayUI = _player_bays.get(player_id, null)
	if bay_ui == null:
		return
	if bay_ui.is_bay_open():
		bay_ui.close_bay()
	else:
		bay_ui.open_bay(player_id, team_id)


func _on_video_quality_changed(quality_tier: String, ssr_enabled: bool) -> void:
	_apply_boot_shadow_quality()
	if lighting_manager != null and is_instance_valid(lighting_manager):
		lighting_manager.apply_quality_tier(quality_tier, ssr_enabled)
	if weather_manager != null and is_instance_valid(weather_manager):
		weather_manager.apply_quality_tier(quality_tier)
	for tid: Variant in _active_vehicles.keys():
		var veh: Variant = _active_vehicles[tid]
		if veh is VehicleBase and is_instance_valid(veh):
			(veh as VehicleBase).configure_headlight_for_vehicle(quality_tier)


func _physics_process(delta: float) -> void:
	if not _match_active or _is_paused:
		return

	_match_elapsed_sec += delta
	if match_controller != null:
		match_controller.tick(delta)

	_tick_respawn_timers(delta)
	_tick_human_controls()
	_tick_fog_of_war()
	_tick_bot_controller(delta)
	_tick_capture_pads()
	_tick_ui_and_minimap()
	_update_dynamic_music()


# ------------------------------------------------------------------------------
# Public Match Lifecycle API (used by UI buttons and headless integration tests)
# ------------------------------------------------------------------------------

func start_match(is_split_screen: bool = false, map_id: StringName = &"") -> bool:
	_teardown_match()
	VehicleInput.ensure_actions_registered()

	var target_map: StringName = map_id if map_id != &"" else _selected_map_id
	_is_split_screen = is_split_screen
	_is_paused = false
	_set_tree_paused(false)

	# 1. Build graybox map + outer apron + 25s neutral CaptureNodes via MapBuilder
	map_builder = MapBuilder.new()
	map_builder.name = &"MapBuilder"
	world_3d.add_child(map_builder)

	var map_root: Node3D = map_builder.build_map(target_map)
	if map_root == null:
		push_error("MainMatchScene: Failed to build map '%s'." % str(target_map))
		_show_launch_menu()
		return false
	# ADR-001: Bridge destruction enabled in 1P vs CPU, disabled in 2P Split-Screen
	# History-only bridge destruction: bridges stay indestructible in Skirmish/CTF and 2P Split-Screen
	map_builder.set_bridges_destructible(_selected_mode == MapSetupMenu.MODE_HISTORY)

	# 2. Initialize MatchController and wire FlagControllers
	match_controller = MatchController.new()
	match_controller.name = &"MatchController"
	world_3d.add_child(match_controller)
	match_controller.match_ended.connect(_on_match_ended)
	match_controller.overtime_started.connect(_on_overtime_started)
	match_controller.start_match(_score_limit, _time_limit_sec, _allow_base_annihilation)

	for flag_team_id: Variant in map_builder.flags.keys():
		var flag: FlagController = map_builder.flags[flag_team_id]
		if flag != null and not flag.flag_scored.is_connected(_on_flag_scored):
			flag.flag_scored.connect(_on_flag_scored)

	# 3. Initialize FogOfWarManager & LightingManager
	fog_of_war = FogOfWarManager.new()
	fog_of_war.name = &"FogOfWarManager"
	world_3d.add_child(fog_of_war)
	var bounds := Rect2(
		0.0,
		0.0,
		float(map_builder.current_map_data.grid_width) * map_builder.current_map_data.tile_size_m,
		float(map_builder.current_map_data.grid_height) * map_builder.current_map_data.tile_size_m
	)
	fog_of_war.configure(bounds, DataTypes.TEAM_BLUE, not _is_split_screen)

	lighting_manager = LightingManager.new()
	lighting_manager.name = &"LightingManager"
	world_3d.add_child(lighting_manager)
	var existing_sun: DirectionalLight3D = world_3d.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	var tod: StringName = _selected_time_of_day if _selected_time_of_day != &"" else map_builder.current_map_data.time_of_day
	lighting_manager.configure(
		existing_sun,
		bounds,
		tod,
		SettingsManager.get_quality_preset(),
		SettingsManager.ssr_enabled
	)
	lighting_manager.register_map_lighting(
		map_builder.base_lights,
		map_builder.beacon_lights,
		map_builder.water_materials
	)

	weather_manager = WeatherManager.new()
	weather_manager.name = &"WeatherManager"
	world_3d.add_child(weather_manager)
	var weather_preset: StringName = _selected_weather if _selected_weather != &"" else map_builder.current_map_data.default_weather
	_rain_droplet_overlay = RainDropletOverlay.new()
	_rain_droplet_overlay.name = &"RainDropletOverlay"
	hud_layer.add_child(_rain_droplet_overlay)
	weather_manager.register_visual_targets(_rain_droplet_overlay, map_builder.water_materials)
	weather_manager.configure(
		weather_preset,
		SettingsManager.get_quality_preset(),
		map_builder.current_map_data.biome,
		lighting_manager
	)

	# 4. Configure SplitScreenManager (1P full 1080p+ vs 2P dual SubViewport)
	split_screen_manager = SplitScreenManager.new()
	split_screen_manager.name = &"SplitScreenManager"
	split_screen_manager.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport_layer.add_child(split_screen_manager)

	if _is_split_screen:
		split_screen_manager.configure_split_screen(world_3d, null, null, false)
	else:
		split_screen_manager.configure_single_player(world_3d, null)

	for cam_v: Variant in [split_screen_manager.get_camera(0), split_screen_manager.get_camera(1)]:
		if cam_v is Camera3D and is_instance_valid(cam_v):
			weather_manager.attach_camera_particles(cam_v as Camera3D)

	# 5. Build shared AnnouncerService & MinimapOverlay
	announcer = AnnouncerService.new()
	announcer.name = &"AnnouncerService"
	announcer.set_viewer_team(DataTypes.TEAM_BLUE)
	var pm_init: Node = get_node_or_null("/root/ProfileManager") if is_inside_tree() else null
	if pm_init != null and pm_init.has_method("get_equipped_flair_definition"):
		var fdef: Dictionary = pm_init.call("get_equipped_flair_definition")
		announcer.set_radio_flair(str(fdef.get("prefix", "[COMMAND]")), str(fdef.get("signoff", "")))
	hud_layer.add_child(announcer)

	minimap = MinimapOverlay.new()
	minimap.name = &"MinimapOverlay"
	minimap.configure_from_map_data(map_builder.current_map_data)

	# 6. Build per-player MatchHUD, VehicleBayUI, and UnitLostOverlay
	# In 2P Split-Screen, mount both P1 (Bottom-Left) and P2 (Bottom-Right) MatchHUD cards directly on
	# hud_layer alongside Top-Center _shared_top_bar and Bottom-Center minimap so both render identically
	# and P2 is never hidden or clipped behind a SubViewport bay.
	var human_count: int = 2 if _is_split_screen else 1
	for p_idx: int in range(human_count):
		var team_id: int = DataTypes.TEAM_BLUE if p_idx == 0 else DataTypes.TEAM_RED
		var viewport_hud_layer: CanvasLayer = split_screen_manager.get_hud_layer(p_idx)
		if viewport_hud_layer == null:
			viewport_hud_layer = hud_layer
		var hud_parent: CanvasLayer = hud_layer if _is_split_screen else viewport_hud_layer

		var hud := MatchHUD.new()
		hud.name = StringName("Player%dHUD" % (p_idx + 1))
		hud.player_id = p_idx
		hud.team_id = team_id
		hud.show_top_scoreboard = not _is_split_screen
		hud.show_minimap_slot = (not _is_split_screen and p_idx == 0)
		hud.dock_left = (_is_split_screen and p_idx == 0)
		hud.low_fuel_warning_triggered.connect(_on_low_fuel_warning)
		hud_parent.add_child(hud)
		hud.update_perf_context(target_map, tod, weather_preset)
		_player_huds[p_idx] = hud

		if not _is_split_screen and p_idx == 0:
			hud.attach_minimap(minimap)

		var lost_overlay := UnitLostOverlay.new()
		lost_overlay.name = StringName("Player%dUnitLostOverlay" % (p_idx + 1))
		if p_idx == 0 and pm_init != null and pm_init.has_method("get_equipped_emblem_definition"):
			lost_overlay.set_emblem_definition(pm_init.call("get_equipped_emblem_definition"))
		viewport_hud_layer.add_child(lost_overlay)
		_player_lost_overlays[p_idx] = lost_overlay

		var bay_ui := VehicleBayUI.new()
		bay_ui.name = StringName("Player%dBayUI" % (p_idx + 1))
		bay_ui.z_index = 20
		bay_ui.player_id = p_idx
		bay_ui.team_id = team_id
		bay_ui.forbidden_vehicle_id = _trial_forbidden_vehicle if p_idx == 0 else &""
		bay_ui.custom_loadouts_enabled = _custom_loadouts_enabled
		bay_ui.vehicle_selected.connect(_on_bay_vehicle_selected)
		bay_ui.bay_opened.connect(func(_pid: int, tid: int) -> void:
			var v: VehicleBase = get_active_vehicle(tid)
			if v != null:
				v.is_in_bay = true
				v.velocity = Vector3.ZERO
			if not _is_split_screen:
				hud.set_hud_visible(false)
		)
		bay_ui.bay_closed.connect(func(_pid: int, tid: int) -> void:
			var v: VehicleBase = get_active_vehicle(tid)
			if v != null:
				v.is_in_bay = false
				v.arm_deploy_fire_lockout(VehicleBase.DEPLOY_FIRE_LOCKOUT_SEC)
			if not _is_split_screen:
				hud.set_hud_visible(true)
		)
		hud_layer.add_child(bay_ui)
		if _is_split_screen:
			bay_ui.anchor_left = 0.0 if p_idx == 0 else 0.5
			bay_ui.anchor_right = 0.5 if p_idx == 0 else 1.0
			bay_ui.anchor_top = 0.0
			bay_ui.anchor_bottom = 1.0
			bay_ui.offset_left = 0.0
			bay_ui.offset_right = 0.0
			bay_ui.offset_top = 0.0
			bay_ui.offset_bottom = 0.0
		_player_bays[p_idx] = bay_ui
		bay_ui.open_bay(p_idx, team_id)

	if _is_split_screen:
		_build_shared_split_screen_header_and_minimap()

	# Reset per-match scoreboard & progression tracking
	_match_elapsed_sec = 0.0
	_p1_vehicles_used.clear()
	_match_stats = {
		DataTypes.TEAM_BLUE: {"captures": 0, "kills": 0, "structures": 0, "breaches": 0, "holds": 0, "deaths": 0, "score": 0},
		DataTypes.TEAM_RED: {"captures": 0, "kills": 0, "structures": 0, "breaches": 0, "holds": 0, "deaths": 0, "score": 0},
	}

	# 7. Spawn default initial vehicles & wire PvCPU BotBrain when 1P
	_spawn_vehicle_for_team(DataTypes.TEAM_BLUE, 0, &"tank", true)
	if _is_split_screen:
		_spawn_vehicle_for_team(DataTypes.TEAM_RED, 1, &"tank", true)
	else:
		_setup_cpu_bot()
	_purge_projectiles_and_vfx()

	_match_active = true
	_set_overlay_visible(_launch_overlay, false)
	_set_overlay_visible(_pause_overlay, false)
	_set_overlay_visible(_post_match_overlay, false)
	if _post_match_ui != null:
		_post_match_ui.hide_results()
	if _barracks_menu != null and _barracks_menu.visible:
		_barracks_menu.close_barracks()
	if _map_setup_menu != null and _map_setup_menu.visible:
		_map_setup_menu.close_setup()
	if _settings_menu != null and _settings_menu.visible:
		_settings_menu.close_settings()

	announcer.announce_match_start()
	_play_music_track(&"music_tank_march")
	return true


func start_solo_trial(trial_id: String) -> bool:
	var pm: Node = get_node_or_null("/root/ProfileManager") if is_inside_tree() else null
	if pm == null or not pm.has_method("get_trial_definition"):
		return false
	var def: Dictionary = pm.call("get_trial_definition", trial_id)
	if def.is_empty():
		return false
	_active_trial_id = trial_id
	_selected_map_id = StringName(str(def.get("map_id", "map_01_coastal_bastion")))
	_score_limit = maxi(1, int(def.get("score_limit", 1)))
	_time_limit_sec = float(def.get("time_limit_sec", 300.0))
	_selected_time_of_day = StringName(str(def.get("time_of_day", "day")))
	_selected_weather = StringName(str(def.get("weather", "clear")))
	_trial_forbidden_vehicle = StringName(str(def.get("forbid_vehicle", "")))
	_selected_mode = MapSetupMenu.MODE_SKIRMISH
	return start_match(false, _selected_map_id)


func return_to_main_menu() -> void:
	_teardown_match()
	_show_launch_menu()


func set_paused(paused: bool) -> void:
	if not _match_active:
		return
	_is_paused = paused
	_set_tree_paused(_is_paused)
	if _is_paused and _pause_overlay != null:
		_pause_overlay.z_index = 100
		_pause_overlay.move_to_front()
	_set_overlay_visible(_pause_overlay, _is_paused)
	if not _is_paused and _settings_menu != null and _settings_menu.visible:
		_settings_menu.close_settings()


func _set_overlay_visible(overlay: Control, show_overlay: bool) -> void:
	if overlay == null:
		return
	overlay.visible = show_overlay
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP if show_overlay else Control.MOUSE_FILTER_IGNORE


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
	if map_builder != null:
		bot_brain.set_ramp_positions(map_builder.ramp_positions)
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
	# Immediately guarantee 100% fuel & full primary/secondary ammo refill and active physics on bay deployment
	vehicle.fuel = vehicle.fuel_max
	vehicle.is_fuel_depleted = false
	vehicle.low_fuel_warned = false
	vehicle.ammo_primary = vehicle.ammo_primary_max
	vehicle.ammo_secondary = vehicle.ammo_secondary_max
	var active_bay: VehicleBayUI = _player_bays.get(player_id, null) if is_human else null
	var bay_currently_open: bool = active_bay != null and active_bay.is_bay_open()
	vehicle.is_in_bay = bay_currently_open
	vehicle.set_physics_process(true)
	if is_human:
		vehicle.arm_deploy_fire_lockout(VehicleBase.DEPLOY_FIRE_LOCKOUT_SEC)
	vehicle.configure_headlight_for_vehicle(SettingsManager.get_quality_preset())
	if lighting_manager != null and is_instance_valid(lighting_manager) and lighting_manager.current_time_of_day == LightingManager.PRESET_NIGHT:
		vehicle.set_headlights(true)
	else:
		vehicle.set_headlights(false)

	var pm: Node = get_node_or_null("/root/ProfileManager") if is_inside_tree() else null
	if is_human and player_id == 0:
		var vid_s: String = String(vehicle_id)
		if not _p1_vehicles_used.has(vid_s):
			_p1_vehicles_used.append(vid_s)
		if pm != null and pm.has_method("get_camo_definition"):
			var camo_id: String = str(pm.call("get_equipped_camo_id", vid_s))
			var camo_def: Dictionary = pm.call("get_camo_definition", camo_id)
			var allow_custom: bool = _custom_loadouts_enabled and (not _is_split_screen or _custom_loadouts_enabled)
			var mods: Dictionary = pm.call("get_active_sidegrade_modifiers", vid_s, allow_custom)
			vehicle.apply_progression_loadout(camo_def, mods)

	_active_vehicles[team_id] = vehicle

	if vehicle is ASVController:
		var asv := vehicle as ASVController
		asv.mine_deploy_requested.connect(_on_mine_deploy_requested)

	if _active_drivers.has(team_id):
		var old_drv: Variant = _active_drivers[team_id]
		if old_drv is Node and is_instance_valid(old_drv):
			(old_drv as Node).queue_free()
		_active_drivers.erase(team_id)

	if is_human:
		vehicle.bailout_requested.connect(_on_vehicle_bailout_requested)

	if is_human and split_screen_manager != null:
		split_screen_manager.set_player_target(player_id, vehicle, true)
		vehicle.aim_camera = split_screen_manager.get_camera(player_id)
		vehicle.use_mouse_aim = (not _is_split_screen and player_id == 0)
	elif not is_human and team_id == DataTypes.TEAM_RED and bot_brain != null:
		bot_brain.set_active_vehicle(vehicle_id)

	return vehicle


func _on_vehicle_bailout_requested(vehicle: VehicleBase) -> void:
	if vehicle == null or not is_instance_valid(vehicle) or vehicle.is_destroyed:
		return
	var team_id: int = vehicle.team_id
	var player_id: int = vehicle.player_id
	var spawn_pos: Vector3 = vehicle.global_position + Vector3(2.2, 0.2, 0.0)
	spawn_pos.y = 0.8
	var source_vid: StringName = vehicle.vehicle_id

	vehicle.is_player_controlled = false
	vehicle.external_move_input = Vector2.ZERO
	vehicle.external_fire_primary = false
	vehicle.external_fire_secondary = false

	var driver := DriverUnit.new()
	driver.name = "Driver_P%d" % player_id
	driver.is_player_controlled = true
	world_3d.add_child(driver)
	driver.configure(player_id, team_id, source_vid, spawn_pos)
	_active_drivers[team_id] = driver
	if split_screen_manager != null:
		split_screen_manager.set_player_target(player_id, driver, true)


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
	_purge_projectiles_and_vfx()
	var spawned: VehicleBase = _spawn_vehicle_for_team(team_id, player_id, vehicle_id, true)
	if spawned != null:
		spawned.is_in_bay = false
		spawned.arm_deploy_fire_lockout(VehicleBase.DEPLOY_FIRE_LOCKOUT_SEC)
	_update_dynamic_music()


func _purge_projectiles_and_vfx() -> void:
	var tree: SceneTree = get_tree()
	if tree != null:
		for proj: Node in tree.get_nodes_in_group("projectiles"):
			if is_instance_valid(proj):
				proj.queue_free()
	if world_3d != null and is_instance_valid(world_3d):
		for child: Node in world_3d.get_children():
			if child is AutoFreeVFX and is_instance_valid(child):
				child.queue_free()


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
	for i: int in range(team_mines.size() - 1, -1, -1):
		if not is_instance_valid(team_mines[i]):
			team_mines.remove_at(i)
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
			continue

		if VehicleInput.is_action_just_pressed_for_player(p_idx, &"bay_interact"):
			var vehicle: VehicleBase = get_active_vehicle(team_id)
			var bay: ResupplyBay = _get_resupply_bay(team_id)
			if vehicle != null and bay != null:
				if vehicle.global_position.distance_to(bay.global_position) <= 10.0:
					bay.request_bay_action(p_idx, &"enter")


func _tick_bot_controller(delta: float = 0.016) -> void:
	if _is_split_screen or bot_brain == null:
		return
	var bot_vehicle: VehicleBase = get_active_vehicle(DataTypes.TEAM_RED)
	if bot_vehicle == null or bot_vehicle.is_destroyed:
		return
	bot_vehicle.is_player_controlled = false
	bot_vehicle.is_in_bay = false
	bot_brain.update_navigation_tick(bot_vehicle.global_position, delta)

	# Feed live tactical context (strictly respecting Team 2 Fog of War visibility!)
	var enemy_v: VehicleBase = get_active_vehicle(DataTypes.TEAM_BLUE)
	var has_enemy: bool = false
	var enemy_pos: Vector3 = Vector3.ZERO
	if enemy_v != null and not enemy_v.is_destroyed:
		var visible_to_bot: bool = true
		if fog_of_war != null:
			visible_to_bot = fog_of_war.is_point_visible_to_team(DataTypes.TEAM_RED, enemy_v.global_position)
		if visible_to_bot:
			has_enemy = true
			enemy_pos = enemy_v.global_position
	var uncaptured_nodes: Array = []
	var owned_neutral_count: int = 0
	if map_builder != null:
		for node: CaptureNode in map_builder.capture_nodes:
			if not is_instance_valid(node):
				continue
			if node.owner_team_id == DataTypes.TEAM_RED:
				owned_neutral_count += 1
			else:
				uncaptured_nodes.append(node.global_position)
		# Sort uncaptured nodes closest-first to the bot so it advances naturally
		uncaptured_nodes.sort_custom(func(a: Vector3, b: Vector3) -> bool:
			return bot_vehicle.global_position.distance_squared_to(a) < bot_vehicle.global_position.distance_squared_to(b)
		)
	var hp_ratio: float = (bot_vehicle.hp / bot_vehicle.hp_max) if bot_vehicle.hp_max > 0.0 else 1.0
	var fuel_ratio: float = (bot_vehicle.fuel / bot_vehicle.fuel_max) if bot_vehicle.fuel_max > 0.0 else 1.0
	var ammo_ratio: float = (float(bot_vehicle.ammo_primary) / float(bot_vehicle.ammo_primary_max)) if bot_vehicle.ammo_primary_max > 0 else 1.0
	bot_brain.update_resource_state(hp_ratio, fuel_ratio, ammo_ratio)
	bot_brain.set_tactical_context(enemy_pos, has_enemy, uncaptured_nodes, owned_neutral_count)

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


func _tick_fog_of_war() -> void:
	if fog_of_war == null or map_builder == null:
		return
	fog_of_war.clear_sources()

	var weather_mult: float = weather_manager.get_vision_radius_multiplier() if weather_manager != null else 1.0
	var is_night: bool = (lighting_manager != null and lighting_manager.current_time_of_day == LightingManager.PRESET_NIGHT)
	var wind_drift: Vector3 = weather_manager.get_helicopter_wind_drift() if weather_manager != null else Vector3.ZERO

	var all_units: Array = []
	for tid: Variant in _active_vehicles.keys():
		var v: VehicleBase = get_active_vehicle(int(tid))
		if v != null and not v.is_destroyed:
			if v.domain == DataTypes.DOMAIN_AIR:
				v.wind_drift_vector = wind_drift
			all_units.append(v)
			fog_of_war.add_vision_source(v.team_id, v.global_position, v.get_effective_vision_radius(weather_mult, is_night))

	for tid: Variant in _active_drivers.keys():
		var drv: DriverUnit = _active_drivers[tid] as DriverUnit
		if drv != null and is_instance_valid(drv) and not drv.is_destroyed:
			all_units.append(drv)
			fog_of_war.add_vision_source(drv.team_id, drv.global_position, drv.vision_radius * weather_mult)

	for inf: InfantryUnit in map_builder.infantry_units:
		if is_instance_valid(inf) and not inf.is_destroyed:
			all_units.append(inf)
			if inf.team_id != DataTypes.TEAM_NEUTRAL:
				fog_of_war.add_vision_source(inf.team_id, inf.global_position, inf.vision_radius * weather_mult)

	for turret: BaseTurret in map_builder.turrets:
		if is_instance_valid(turret) and not turret.is_destroyed:
			fog_of_war.add_vision_source(turret.team_id, turret.global_position, FogOfWarManager.BASE_TURRET_VISION_RADIUS_M * weather_mult)

	for node: CaptureNode in map_builder.capture_nodes:
		if is_instance_valid(node) and node.owner_team_id != DataTypes.TEAM_NEUTRAL:
			fog_of_war.add_vision_source(node.owner_team_id, node.global_position, node.get_effective_vision_radius() * weather_mult)

	var all_mines: Array = []
	for tid: Variant in _active_mines_by_team.keys():
		for m: Variant in (_active_mines_by_team[tid] as Array):
			if is_instance_valid(m):
				all_mines.append(m)

	fog_of_war.apply_visibility(all_units, all_mines, _is_split_screen)
	if minimap != null:
		minimap.set_fow_sources([] if _is_split_screen else fog_of_war.get_vision_sources(DataTypes.TEAM_BLUE))


func _tick_ui_and_minimap() -> void:
	var blue_score: int = match_controller.get_score(DataTypes.TEAM_BLUE) if match_controller != null else 0
	var red_score: int = match_controller.get_score(DataTypes.TEAM_RED) if match_controller != null else 0
	var time_left: float = match_controller.time_remaining_sec if match_controller != null else 0.0
	var overtime: bool = match_controller.is_overtime if match_controller != null else false

	if _shared_top_bar != null:
		if _shared_score_label != null:
			_shared_score_label.text = "BLUE %d  -  %d RED  (FIRST TO %d)" % [blue_score, red_score, _score_limit]
		if _shared_timer_label != null:
			var total: int = maxi(0, int(ceilf(time_left)))
			_shared_timer_label.text = ("OT %02d:%02d" % [total / 60, total % 60]) if overtime else ("%02d:%02d" % [total / 60, total % 60])
		if _shared_flag_label != null and map_builder != null:
			var bf: FlagController = map_builder.flags.get(DataTypes.TEAM_BLUE, null)
			var rf: FlagController = map_builder.flags.get(DataTypes.TEAM_RED, null)
			_shared_flag_label.text = "FLAGS: B[%s] R[%s]" % [
				str(bf.state) if bf != null else "VAULT",
				str(rf.state) if rf != null else "VAULT",
			]

	for p_idx: Variant in _player_huds.keys():
		var hud: MatchHUD = _player_huds[p_idx]
		if hud == null:
			continue
		var team_id: int = DataTypes.TEAM_BLUE if int(p_idx) == 0 else DataTypes.TEAM_RED
		hud.update_scores(blue_score, red_score, _score_limit)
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
				display_name,
				vehicle.ammo_primary_max,
				vehicle.ammo_secondary_max
			)
			var horiz_speed: float = Vector2(vehicle.velocity.x, vehicle.velocity.z).length()
			var max_spd: float = vehicle.stats.speed if vehicle.stats != null else 28.0
			hud.update_speed(horiz_speed, max_spd)
			# Point directional indicator toward enemy Flag Building (if intact) or exposed enemy Flag
			var enemy_team: int = DataTypes.TEAM_RED if team_id == DataTypes.TEAM_BLUE else DataTypes.TEAM_BLUE
			var enemy_flag: FlagController = map_builder.flags.get(enemy_team, null) if map_builder != null else null
			if enemy_flag != null:
				if enemy_flag.is_vault_unlocked():
					hud.update_objective_direction(vehicle.global_position, enemy_flag.global_position, "ENEMY FLAG")
				else:
					var door_pos: Vector3 = _get_vault_door_position(enemy_team, enemy_flag.vault_position)
					hud.update_objective_direction(vehicle.global_position, door_pos, "FLAG BUILDING")

	if minimap != null:
		minimap.clear_vehicle_markers()
		for tid: Variant in _active_vehicles.keys():
			var v: VehicleBase = get_active_vehicle(int(tid))
			if v != null and not v.is_destroyed and v.visible:
				minimap.set_vehicle_marker(v.get_instance_id(), v.team_id, v.global_position, v.vehicle_id)
		if map_builder != null:
			for ftid: Variant in map_builder.flags.keys():
				var flag: FlagController = map_builder.flags[ftid]
				if flag != null:
					minimap.set_flag_marker(flag.team_id, flag.global_position, flag.state)


func _update_dynamic_music() -> void:
	if not _match_active:
		return
	if match_controller != null and match_controller.is_overtime:
		_play_music_track(&"music_overtime")
		return
	if map_builder != null:
		var red_flag: FlagController = map_builder.flags.get(DataTypes.TEAM_RED, null)
		if red_flag != null and red_flag.state == DataTypes.FLAG_CARRIED:
			_play_music_track(&"music_flag_carrier")
			return
	var p1_v: VehicleBase = get_active_vehicle(DataTypes.TEAM_BLUE)
	if p1_v != null:
		match p1_v.vehicle_id:
			&"jeep":
				_play_music_track(&"music_jeep_chase")
			&"tank":
				_play_music_track(&"music_tank_march")
			&"asv":
				_play_music_track(&"music_asv_siege")
			&"helicopter":
				_play_music_track(&"music_heli_raid")


func _play_music_track(track_key: StringName) -> void:
	var mode: String = SettingsManager.get_music_mode()
	if mode == "OFF":
		_current_music_key = &""
		var audio_off := get_node_or_null("/root/AudioManager")
		if audio_off != null and audio_off.has_method("stop_music"):
			audio_off.call("stop_music")
		return
	if _current_music_key == track_key:
		return
	_current_music_key = track_key
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and audio.has_method("play_music"):
		audio.call("play_music", track_key)
	# In TACTICAL CUES mode, schedule stinger stop after 12s so SFX/Voice stay clear
	if mode == "TACTICAL CUES" and is_inside_tree() and track_key != &"music_menu":
		var cue_key: StringName = track_key
		var timer := get_tree().create_timer(12.0)
		timer.timeout.connect(func() -> void:
			if _current_music_key == cue_key and SettingsManager.get_music_mode() == "TACTICAL CUES":
				var a := get_node_or_null("/root/AudioManager")
				if a != null and a.has_method("stop_music"):
					a.call("stop_music")
		)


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
	if events.has_signal(&"structure_destroyed") and not events.is_connected(&"structure_destroyed", _on_structure_destroyed):
		events.connect(&"structure_destroyed", _on_structure_destroyed)
	if events.has_signal(&"capture_node_changed") and not events.is_connected(&"capture_node_changed", _on_capture_node_changed):
		events.connect(&"capture_node_changed", _on_capture_node_changed)


func _on_flag_scored(scoring_team_id: int, _flag_team_id: int) -> void:
	if _match_stats.has(scoring_team_id):
		_match_stats[scoring_team_id]["captures"] = int(_match_stats[scoring_team_id]["captures"]) + 1
		_match_stats[scoring_team_id]["score"] = int(_match_stats[scoring_team_id]["score"]) + 250
	if match_controller != null:
		match_controller.record_flag_capture(scoring_team_id)


func _on_structure_destroyed(_struct_id: StringName, struct_type: StringName, owner_team_id: int, _world_pos: Vector3) -> void:
	if not _match_active:
		return
	var attacker_team: int = DataTypes.TEAM_BLUE if owner_team_id == DataTypes.TEAM_RED else DataTypes.TEAM_RED
	if _match_stats.has(attacker_team):
		_match_stats[attacker_team]["structures"] = int(_match_stats[attacker_team]["structures"]) + 1
		_match_stats[attacker_team]["score"] = int(_match_stats[attacker_team]["score"]) + 100
		if struct_type == &"vault_door":
			_match_stats[attacker_team]["breaches"] = int(_match_stats[attacker_team]["breaches"]) + 1
			_match_stats[attacker_team]["score"] = int(_match_stats[attacker_team]["score"]) + 50


func _on_capture_node_changed(_node_id: StringName, _node_type: StringName, owner_team_id: int, _world_pos: Vector3) -> void:
	if not _match_active:
		return
	if _match_stats.has(owner_team_id):
		_match_stats[owner_team_id]["holds"] = int(_match_stats[owner_team_id]["holds"]) + 1
		_match_stats[owner_team_id]["score"] = int(_match_stats[owner_team_id]["score"]) + 100


func _on_overtime_started(_limit_sec: float) -> void:
	if announcer != null:
		announcer.announce_overtime()
	_play_music_track(&"music_overtime")


func _on_low_fuel_warning(_ratio: float) -> void:
	if announcer != null:
		announcer.announce_low_fuel()


func _on_unit_destroyed(_unit_id: int, team_id: int, vehicle_type: StringName, _killer_id: int, _world_pos: Vector3) -> void:
	if not _match_active:
		return
	if _match_stats.has(team_id):
		_match_stats[team_id]["deaths"] = int(_match_stats[team_id]["deaths"]) + 1
	var killer_team: int = DataTypes.TEAM_BLUE if team_id == DataTypes.TEAM_RED else DataTypes.TEAM_RED
	if _match_stats.has(killer_team):
		_match_stats[killer_team]["kills"] = int(_match_stats[killer_team]["kills"]) + 1
		_match_stats[killer_team]["score"] = int(_match_stats[killer_team]["score"]) + 60
	_respawn_timers[team_id] = RESPAWN_DELAY_SEC
	# Trigger scoped skull & laugh overlay on the affected human player's viewport
	var p_idx: int = 0 if team_id == DataTypes.TEAM_BLUE else (1 if _is_split_screen else -1)
	if p_idx >= 0:
		var lost_overlay: UnitLostOverlay = _player_lost_overlays.get(p_idx, null)
		if lost_overlay != null:
			lost_overlay.trigger(str(vehicle_type))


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
	if _scoreboard_overlay != null:
		_scoreboard_overlay.set_scoreboard_visible(false)

	var winner_text: String = "DRAW"
	if winner_team_id == DataTypes.TEAM_BLUE:
		winner_text = "BLUE TEAM WINS"
		if announcer != null:
			announcer.announce_victory()
	elif winner_team_id == DataTypes.TEAM_RED:
		winner_text = "RED TEAM WINS"
		if announcer != null:
			announcer.announce_defeat()

	var blue_score: int = match_controller.get_score(DataTypes.TEAM_BLUE) if match_controller != null else 0
	var red_score: int = match_controller.get_score(DataTypes.TEAM_RED) if match_controller != null else 0
	var score_line: String = "CAPTURES: BLUE %d  -  %d RED" % [blue_score, red_score]
	var reason_line: String = "VICTORY REASON: %s" % str(reason).replace("_", " ").to_upper()

	var prog_report: Dictionary = {}
	var pm: Node = get_node_or_null("/root/ProfileManager") if is_inside_tree() else null
	if not _is_split_screen and pm != null and pm.has_method("record_match_result"):
		var bs: Dictionary = _match_stats.get(DataTypes.TEAM_BLUE, {})
		var p1_v: VehicleBase = get_active_vehicle(DataTypes.TEAM_BLUE)
		var primary_vid: String = String(p1_v.vehicle_id) if p1_v != null else "tank"
		prog_report = pm.call("record_match_result", {
			"map_id": String(_selected_map_id),
			"mode": String(_selected_mode),
			"won": winner_team_id == DataTypes.TEAM_BLUE,
			"captures": int(bs.get("captures", blue_score)),
			"flag_building_breaches": int(bs.get("breaches", 0)),
			"structures_destroyed": int(bs.get("structures", 0)),
			"objective_holds": int(bs.get("holds", 0)),
			"vehicles_destroyed": int(bs.get("kills", 0)),
			"deaths": int(bs.get("deaths", 0)),
			"score": int(bs.get("score", 0)),
			"elapsed_sec": _match_elapsed_sec,
			"primary_vehicle": primary_vid,
			"vehicles_used": _p1_vehicles_used.duplicate(),
			"trial_id": _active_trial_id,
		})
		_refresh_profile_badge()

	_set_overlay_visible(_pause_overlay, false)
	_set_overlay_visible(_post_match_overlay, false)
	if _post_match_ui != null:
		_post_match_ui.show_results(winner_text, score_line, reason_line, prog_report)
	else:
		if _post_match_title_label != null:
			_post_match_title_label.text = winner_text
		if _post_match_score_label != null:
			_post_match_score_label.text = score_line
		if _post_match_reason_label != null:
			_post_match_reason_label.text = reason_line
		_set_overlay_visible(_post_match_overlay, true)


# ------------------------------------------------------------------------------
# Tactical Overlays & Teardown
# ------------------------------------------------------------------------------

func _build_overlays() -> void:
	_build_tactical_main_menu()
	hud_layer.add_child(_launch_overlay)

	_map_setup_menu = MapSetupMenu.new()
	_map_setup_menu.name = &"MapSetupMenu"
	_map_setup_menu.z_index = 140
	_map_setup_menu.setup_confirmed.connect(func(map_id: StringName, limit: int, timer_s: float, annihilate: bool) -> void:
		_selected_map_id = map_id
		_score_limit = limit
		_time_limit_sec = timer_s
		_allow_base_annihilation = annihilate
		_selected_time_of_day = _map_setup_menu.selected_time_of_day
		_selected_weather = _map_setup_menu.selected_weather
		_selected_mode = _map_setup_menu.selected_mode
		_custom_loadouts_enabled = _map_setup_menu.custom_loadouts_enabled
		_refresh_launch_subtitle()
	)
	hud_layer.add_child(_map_setup_menu)

	_barracks_menu = BarracksMenu.new()
	_barracks_menu.name = &"BarracksMenu"
	_barracks_menu.z_index = 140
	_barracks_menu.trial_launch_requested.connect(start_solo_trial)
	_barracks_menu.closed.connect(_refresh_profile_badge)
	hud_layer.add_child(_barracks_menu)

	_pause_overlay = _create_centered_menu(
		&"PauseOverlay",
		"SYSTEM PAUSED",
		"PRESS ESC / START TO RESUME",
		[
			{"label": "RESUME", "callback": func() -> void: set_paused(false)},
			{"label": "SETTINGS", "callback": func() -> void: _settings_menu.open_settings(&"CONTROLS")},
			{"label": "RESTART MATCH", "callback": func() -> void: start_match(_is_split_screen)},
			{"label": "MAIN MENU", "callback": func() -> void: return_to_main_menu()},
		]
	)
	_pause_overlay.z_index = 100
	_set_overlay_visible(_pause_overlay, false)
	hud_layer.add_child(_pause_overlay)

	_build_post_match_overlay()
	_post_match_overlay.z_index = 110
	hud_layer.add_child(_post_match_overlay)

	_post_match_ui = PostMatchUI.new()
	_post_match_ui.name = &"PostMatchUI"
	_post_match_ui.z_index = 110
	_post_match_ui.rematch_requested.connect(func() -> void:
		if _active_trial_id != "":
			start_solo_trial(_active_trial_id)
		else:
			start_match(_is_split_screen)
	)
	_post_match_ui.main_menu_requested.connect(return_to_main_menu)
	hud_layer.add_child(_post_match_ui)

	_scoreboard_overlay = ScoreboardOverlay.new()
	_scoreboard_overlay.name = &"ScoreboardOverlay"
	_scoreboard_overlay.z_index = 40
	hud_layer.add_child(_scoreboard_overlay)

	_settings_menu = SettingsMenu.new()
	_settings_menu.name = &"SettingsMenu"
	_settings_menu.z_index = 150
	hud_layer.add_child(_settings_menu)


func _build_tactical_main_menu() -> void:
	var root := ColorRect.new()
	root.name = &"LaunchOverlay"
	root.color = Color(0.04, 0.06, 0.09, 0.96)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _tactical_theme != null:
		root.theme = _tactical_theme

	# Top-left utility bar (MAPS / MATCH SETUP, BARRACKS / TRIALS, HOW TO PLAY)
	var top_left := HBoxContainer.new()
	top_left.position = Vector2(24.0, 20.0)
	top_left.add_theme_constant_override("separation", 10)
	root.add_child(top_left)

	var maps_btn := Button.new()
	maps_btn.text = "MAPS / MATCH SETUP"
	maps_btn.custom_minimum_size = Vector2(190.0, 38.0)
	maps_btn.pressed.connect(func() -> void: _map_setup_menu.open_setup())
	top_left.add_child(maps_btn)

	var barracks_btn := Button.new()
	barracks_btn.text = "BARRACKS / TRIALS"
	barracks_btn.custom_minimum_size = Vector2(180.0, 38.0)
	barracks_btn.pressed.connect(func() -> void: _barracks_menu.open_barracks(0))
	top_left.add_child(barracks_btn)

	var how_btn := Button.new()
	how_btn.text = "HOW TO PLAY"
	how_btn.custom_minimum_size = Vector2(140.0, 38.0)
	how_btn.pressed.connect(func() -> void: _settings_menu.open_settings(&"HELP"))
	top_left.add_child(how_btn)

	# Top-right Profile Rank Badge
	_profile_badge_label = Label.new()
	_profile_badge_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_profile_badge_label.offset_left = -360.0
	_profile_badge_label.offset_top = 24.0
	_profile_badge_label.offset_right = -24.0
	_profile_badge_label.offset_bottom = 54.0
	_profile_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_profile_badge_label.add_theme_font_size_override("font_size", 13)
	_profile_badge_label.add_theme_color_override("font_color", Color(0.96, 0.78, 0.24, 1.0))
	root.add_child(_profile_badge_label)

	# Centered title block
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var title_box := VBoxContainer.new()
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.add_theme_constant_override("separation", 10)
	center.add_child(title_box)

	var title := Label.new()
	title.text = "VEHICULAR CTF"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 1.0))
	title_box.add_child(title)

	_launch_subtitle_label = Label.new()
	_launch_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_launch_subtitle_label.add_theme_font_size_override("font_size", 14)
	_launch_subtitle_label.add_theme_color_override("font_color", Color(0.95, 0.72, 0.22, 1.0))
	title_box.add_child(_launch_subtitle_label)

	# Bottom horizontal action bar
	var bottom_center := CenterContainer.new()
	bottom_center.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_center.offset_top = -108.0
	bottom_center.offset_bottom = -34.0
	root.add_child(bottom_center)

	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 12)
	bottom_center.add_child(bar)

	for spec_v: Variant in [
		{"label": "1P VS CPU", "disabled": false, "cb": func() -> void: _active_trial_id = ""; _trial_forbidden_vehicle = &""; start_match(false)},
		{"label": "2P SPLIT-SCREEN", "disabled": false, "cb": func() -> void: _active_trial_id = ""; _trial_forbidden_vehicle = &""; start_match(true)},
		{"label": "SOLO TRIALS", "disabled": false, "cb": func() -> void: _barracks_menu.open_barracks(2)},
		{"label": "SETTINGS", "disabled": false, "cb": func() -> void: _settings_menu.open_settings(&"CONTROLS")},
		{"label": "QUIT", "disabled": false, "cb": func() -> void: get_tree().quit()},
	]:
		var spec: Dictionary = spec_v as Dictionary
		var btn := Button.new()
		btn.text = str(spec["label"])
		btn.disabled = bool(spec["disabled"])
		btn.custom_minimum_size = Vector2(185.0, 44.0)
		var cb: Variant = spec["cb"]
		if cb is Callable and (cb as Callable).is_valid():
			btn.pressed.connect(cb)
		bar.add_child(btn)

	# Bottom-right version tag
	var ver := Label.new()
	ver.text = APP_VERSION_TAG
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.offset_left = -100.0
	ver.offset_top = -30.0
	ver.offset_right = -16.0
	ver.offset_bottom = -10.0
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.add_theme_font_size_override("font_size", 12)
	ver.add_theme_color_override("font_color", Color(0.55, 0.62, 0.70, 0.90))
	root.add_child(ver)

	_launch_overlay = root
	_refresh_launch_subtitle()
	_refresh_profile_badge()


func _refresh_profile_badge() -> void:
	if _profile_badge_label == null:
		return
	var pm: Node = get_node_or_null("/root/ProfileManager") if is_inside_tree() else null
	if pm != null and pm.has_method("get_rank_insignia"):
		_profile_badge_label.text = "%s  %s  |  %d XP" % [
			str(pm.call("get_rank_insignia")),
			str(pm.call("get_rank_title")).to_upper(),
			int(pm.call("get_total_xp")),
		]
	else:
		_profile_badge_label.text = "PVT [^]  PRIVATE  |  0 XP"


func _refresh_launch_subtitle() -> void:
	if _launch_subtitle_label != null:
		_launch_subtitle_label.text = "THEATER: %s  //  FIRST TO %d  //  %d MIN  //  LOADOUTS: %s" % [
			str(_selected_map_id).to_upper(),
			_score_limit,
			int(_time_limit_sec / 60.0),
			"CUSTOM" if _custom_loadouts_enabled else "STANDARD",
		]


func _build_shared_split_screen_header_and_minimap() -> void:
	var top_center := CenterContainer.new()
	top_center.name = &"SharedSplitTopContainer"
	top_center.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_center.offset_top = 8.0
	top_center.offset_bottom = 50.0
	top_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _tactical_theme != null:
		top_center.theme = _tactical_theme
	hud_layer.add_child(top_center)

	_shared_top_bar = PanelContainer.new()
	_shared_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_center.add_child(_shared_top_bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 20)
	_shared_top_bar.add_child(hbox)

	_shared_score_label = Label.new()
	hbox.add_child(_shared_score_label)
	_shared_timer_label = Label.new()
	_shared_timer_label.add_theme_color_override("font_color", Color(0.96, 0.78, 0.28, 1.0))
	hbox.add_child(_shared_timer_label)
	_shared_flag_label = Label.new()
	hbox.add_child(_shared_flag_label)

	# Centered bottom shared minimap in 2P Split-Screen
	minimap.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	minimap.offset_left = -120.0
	minimap.offset_right = 120.0
	minimap.offset_top = -172.0
	minimap.offset_bottom = -12.0
	hud_layer.add_child(minimap)


func _create_centered_menu(
	overlay_name: StringName,
	title_text: String,
	subtitle_text: String,
	buttons: Array
) -> Control:
	var root := ColorRect.new()
	root.name = overlay_name
	root.color = Color(0.03, 0.05, 0.08, 0.82)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _tactical_theme != null:
		root.theme = _tactical_theme

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(420.0, 0.0)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = subtitle_text
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color(0.68, 0.76, 0.84, 1.0))
	vbox.add_child(subtitle)

	for spec: Dictionary in buttons:
		var btn := Button.new()
		btn.text = str(spec.get("label", "BUTTON"))
		btn.custom_minimum_size = Vector2(260.0, 42.0)
		var cb: Variant = spec.get("callback", null)
		if cb is Callable:
			btn.pressed.connect(cb)
		vbox.add_child(btn)

	return root


func _build_post_match_overlay() -> void:
	var root := ColorRect.new()
	root.name = &"PostMatchOverlay"
	root.color = Color(0.03, 0.05, 0.09, 0.86)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _tactical_theme != null:
		root.theme = _tactical_theme

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460.0, 0.0)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	_post_match_title_label = Label.new()
	_post_match_title_label.text = "MATCH COMPLETE"
	_post_match_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_post_match_title_label.add_theme_font_size_override("font_size", 32)
	vbox.add_child(_post_match_title_label)

	_post_match_score_label = Label.new()
	_post_match_score_label.text = "CAPTURES: BLUE 0 - 0 RED"
	_post_match_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_post_match_score_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(_post_match_score_label)

	_post_match_reason_label = Label.new()
	_post_match_reason_label.text = ""
	_post_match_reason_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_post_match_reason_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(_post_match_reason_label)

	var rematch_btn := Button.new()
	rematch_btn.text = "REMATCH"
	rematch_btn.custom_minimum_size = Vector2(260.0, 42.0)
	rematch_btn.pressed.connect(func() -> void: start_match(_is_split_screen))
	vbox.add_child(rematch_btn)

	var menu_btn := Button.new()
	menu_btn.text = "MAIN MENU"
	menu_btn.custom_minimum_size = Vector2(260.0, 42.0)
	menu_btn.pressed.connect(func() -> void: return_to_main_menu())
	vbox.add_child(menu_btn)

	_post_match_overlay = root


func _show_launch_menu() -> void:
	_match_active = false
	_is_paused = false
	_set_tree_paused(false)
	_set_overlay_visible(_launch_overlay, true)
	_set_overlay_visible(_pause_overlay, false)
	_set_overlay_visible(_post_match_overlay, false)
	if _post_match_ui != null:
		_post_match_ui.hide_results()
	if _scoreboard_overlay != null:
		_scoreboard_overlay.set_scoreboard_visible(false)
	if _barracks_menu != null and _barracks_menu.visible:
		_barracks_menu.close_barracks()
	if _map_setup_menu != null and _map_setup_menu.visible:
		_map_setup_menu.close_setup()
	if _settings_menu != null and _settings_menu.visible:
		_settings_menu.close_settings()
	_refresh_profile_badge()
	_play_music_track(&"music_menu")


func _teardown_match() -> void:
	_match_active = false
	_is_paused = false
	_set_tree_paused(false)
	if _scoreboard_overlay != null:
		_scoreboard_overlay.set_scoreboard_visible(false)
	if _post_match_ui != null:
		_post_match_ui.hide_results()

	_respawn_timers.clear()
	for p_idx: Variant in _player_huds.keys():
		var h: Variant = _player_huds[p_idx]
		if h is Node and is_instance_valid(h):
			h.queue_free()
	_player_huds.clear()
	for p_idx: Variant in _player_bays.keys():
		var b: Variant = _player_bays[p_idx]
		if b is Node and is_instance_valid(b):
			b.queue_free()
	_player_bays.clear()
	_player_lost_overlays.clear()

	if _shared_top_bar != null and is_instance_valid(_shared_top_bar):
		var parent := _shared_top_bar.get_parent()
		if parent != null:
			parent.queue_free()
	_shared_top_bar = null
	_shared_score_label = null
	_shared_timer_label = null
	_shared_flag_label = null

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

	if fog_of_war != null and is_instance_valid(fog_of_war):
		fog_of_war.queue_free()
	fog_of_war = null

	for tid: Variant in _active_drivers.keys():
		var drv: Variant = _active_drivers[tid]
		if drv is Node and is_instance_valid(drv):
			(drv as Node).queue_free()
	_active_drivers.clear()

	if _rain_droplet_overlay != null and is_instance_valid(_rain_droplet_overlay):
		_rain_droplet_overlay.queue_free()
	_rain_droplet_overlay = null

	if weather_manager != null and is_instance_valid(weather_manager):
		weather_manager.queue_free()
	weather_manager = null

	if lighting_manager != null and is_instance_valid(lighting_manager):
		lighting_manager.queue_free()
	lighting_manager = null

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

	if announcer != null and is_instance_valid(announcer):
		announcer.queue_free()
	announcer = null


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
