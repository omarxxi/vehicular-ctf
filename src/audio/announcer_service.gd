class_name AnnouncerService
extends Control
## Tactical Announcer System routing voice callouts through AudioManager (Voice bus)
## with a non-overlapping FIFO queue, per-event cooldowns, and a crisp radio subtitle toast.

signal callout_displayed(callout_key: StringName, subtitle_text: String)

const DEFAULT_COOLDOWN_SEC: float = 4.0
const CALLOUT_DISPLAY_SEC: float = 2.6

var _queue: Array[Dictionary] = []
var _cooldowns: Dictionary = {}
var _active_timer: float = 0.0
var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _viewer_team_id: int = DataTypes.TEAM_BLUE
var _flair_prefix: String = "[COMMAND]"
var _flair_signoff: String = ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_toast_ui()
	_connect_game_events()


func set_viewer_team(team_id: int) -> void:
	_viewer_team_id = team_id


func set_radio_flair(prefix: String, signoff: String = "") -> void:
	_flair_prefix = prefix if prefix != "" else "[COMMAND]"
	_flair_signoff = signoff


func _process(delta: float) -> void:
	for k: Variant in _cooldowns.keys().duplicate():
		var rem: float = float(_cooldowns[k]) - delta
		if rem <= 0.0:
			_cooldowns.erase(k)
		else:
			_cooldowns[k] = rem

	if _active_timer > 0.0:
		_active_timer = maxf(0.0, _active_timer - delta)
		if _active_timer <= 0.0:
			if _toast_panel != null:
				_toast_panel.visible = false
			_dequeue_next()
	elif not _queue.is_empty():
		_dequeue_next()


## Enqueues a non-overlapping voice callout with per-event cooldown protection.
func enqueue_callout(
	callout_key: StringName,
	subtitle_text: String,
	cooldown_sec: float = DEFAULT_COOLDOWN_SEC
) -> bool:
	if _cooldowns.has(callout_key):
		return false
	_cooldowns[callout_key] = maxf(0.1, cooldown_sec)
	_queue.append({"key": callout_key, "subtitle": subtitle_text})
	if _active_timer <= 0.0:
		_dequeue_next()
	return true


func get_queue_size() -> int:
	return _queue.size()


func is_callout_active() -> bool:
	return _active_timer > 0.0


func announce_match_start() -> void:
	enqueue_callout(&"voice_match_start", "[COMMAND] BATTLEFIELD ONLINE — CAPTURE ENEMY FLAG")


func announce_low_fuel() -> void:
	enqueue_callout(&"voice_low_fuel", "[COMMAND] WARNING — FUEL RESERVES CRITICAL", 10.0)


func announce_overtime() -> void:
	enqueue_callout(&"voice_overtime", "[COMMAND] SUDDEN DEATH OVERTIME — NEXT CAPTURE WINS")


func announce_victory() -> void:
	enqueue_callout(&"voice_victory", "[COMMAND] MISSION ACCOMPLISHED — VICTORY SECURED")


func announce_defeat() -> void:
	enqueue_callout(&"voice_defeat", "[COMMAND] BASE COMPROMISED — DEFEAT")


func _dequeue_next() -> void:
	if _queue.is_empty():
		return
	var next_item: Dictionary = _queue.pop_front()
	var key: StringName = next_item["key"]
	var text: String = str(next_item["subtitle"])
	if text.begins_with("[COMMAND]"):
		text = _flair_prefix + text.substr(9)
	if _flair_signoff != "":
		text += _flair_signoff
	_active_timer = CALLOUT_DISPLAY_SEC

	if _toast_label != null:
		_toast_label.text = text
	if _toast_panel != null:
		_toast_panel.visible = true

	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", key, Vector3.ZERO, false)

	callout_displayed.emit(key, text)


func _build_toast_ui() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	center.offset_top = 56.0
	center.offset_bottom = 96.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_toast_panel = PanelContainer.new()
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.07, 0.10, 0.88)
	style.border_color = Color(0.95, 0.68, 0.18, 0.92)
	style.set_border_width_all(1)
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	_toast_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 14)
	_toast_label.add_theme_color_override("font_color", Color(0.98, 0.85, 0.42, 1.0))
	_toast_panel.add_child(_toast_label)


func _connect_game_events() -> void:
	var events := get_node_or_null("/root/GameEvents")
	if events == null:
		return
	if events.has_signal(&"flag_state_changed") and not events.is_connected(&"flag_state_changed", _on_flag_state_changed):
		events.connect(&"flag_state_changed", _on_flag_state_changed)
	if events.has_signal(&"capture_node_changed") and not events.is_connected(&"capture_node_changed", _on_capture_node_changed):
		events.connect(&"capture_node_changed", _on_capture_node_changed)
	if events.has_signal(&"structure_destroyed") and not events.is_connected(&"structure_destroyed", _on_structure_destroyed):
		events.connect(&"structure_destroyed", _on_structure_destroyed)
	if events.has_signal(&"announcer_callout") and not events.is_connected(&"announcer_callout", _on_announcer_callout):
		events.connect(&"announcer_callout", _on_announcer_callout)


func _on_structure_destroyed(_structure_id: StringName, structure_type: StringName, _team_id: int, _world_pos: Vector3) -> void:
	if structure_type == &"vault_door" or structure_type == &"flag_building":
		enqueue_callout(&"voice_flag_building_destroyed", "[COMMAND] FLAG BUILDING DESTROYED — FLAG EXPOSED")


func _on_flag_state_changed(_team_id: int, new_state: StringName, _carrier_id: int, _world_pos: Vector3) -> void:
	match new_state:
		DataTypes.FLAG_CARRIED:
			enqueue_callout(&"voice_flag_stolen", "[COMMAND] FLAG STOLEN — INTERCEPT CARRIER")
		DataTypes.FLAG_DROPPED:
			enqueue_callout(&"voice_flag_dropped", "[COMMAND] FLAG DROPPED ON FIELD")
		DataTypes.FLAG_RETURNED:
			enqueue_callout(&"voice_flag_returned", "[COMMAND] FLAG RETURNED TO VAULT")
		DataTypes.FLAG_SCORED:
			enqueue_callout(&"voice_flag_scored", "[COMMAND] FLAG CAPTURED — SCORE UPDATED")


func _on_capture_node_changed(_node_id: StringName, node_type: StringName, owner_team_id: int, _world_pos: Vector3) -> void:
	var friendly: bool = owner_team_id == _viewer_team_id
	if node_type == CaptureNode.NODE_TYPE_RADAR:
		if friendly:
			enqueue_callout(&"voice_radar_captured", "[COMMAND] CENTRAL RADAR SECURED — 48M VISION ONLINE")
		else:
			enqueue_callout(&"voice_radar_lost", "[COMMAND] CENTRAL RADAR LOST TO ENEMY")
	else:
		if friendly:
			enqueue_callout(&"voice_tower_captured", "[COMMAND] FIRING TOWER SECURED — AUTO-DEFENSE ONLINE")
		else:
			enqueue_callout(&"voice_tower_lost", "[COMMAND] FIRING TOWER CAPTURED BY ENEMY")


func _on_announcer_callout(callout_key: StringName, subtitle_text: String) -> void:
	enqueue_callout(callout_key, subtitle_text)
