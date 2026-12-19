class_name SettingsManager
extends RefCounted
## Persists and applies Video, Sound, and Match Settings to user://settings.cfg.
## Headless-safe: guards DisplayServer / AudioServer calls cleanly.

const SETTINGS_PATH: String = "user://settings.cfg"

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]

const DISPLAY_MODES: Array[String] = ["Windowed", "Borderless", "Fullscreen"]
const QUALITY_PRESETS: Array[String] = ["Low", "Medium", "High"]
const PORTRAIT_MODES: Array[String] = ["AUTO", "3D LIVE", "2D PAPERDOLL"]
const MUSIC_MODES: Array[String] = ["TACTICAL CUES", "CLASSIC FULL", "OFF"]
const AUDIO_BUSES: Array[String] = ["Master", "Music", "SFX", "UI", "Voice"]

static var resolution_index: int = 1
static var display_mode_index: int = 0
static var vsync_enabled: bool = true
static var quality_index: int = 1
static var ssr_enabled: bool = false
static var portrait_mode_index: int = 0
static var music_mode_index: int = 0
static var on_video_quality_changed: Callable = Callable()
static var on_portrait_mode_changed: Callable = Callable()
static var bus_volumes_linear: Dictionary = {
	"Master": 1.0,
	"Music": 0.75,
	"SFX": 0.90,
	"UI": 0.85,
	"Voice": 0.95,
}


static func get_music_mode() -> String:
	return MUSIC_MODES[clampi(music_mode_index, 0, MUSIC_MODES.size() - 1)]


static func get_quality_preset() -> String:
	return QUALITY_PRESETS[clampi(quality_index, 0, QUALITY_PRESETS.size() - 1)]


static func get_portrait_mode() -> String:
	return PORTRAIT_MODES[clampi(portrait_mode_index, 0, PORTRAIT_MODES.size() - 1)]


static func load_settings(path: String = SETTINGS_PATH) -> Error:
	var cfg := ConfigFile.new()
	var err := cfg.load(path)
	if err != OK:
		apply_all()
		return err

	resolution_index = clampi(int(cfg.get_value("video", "resolution_index", 1)), 0, RESOLUTIONS.size() - 1)
	display_mode_index = clampi(int(cfg.get_value("video", "display_mode_index", 0)), 0, DISPLAY_MODES.size() - 1)
	vsync_enabled = bool(cfg.get_value("video", "vsync_enabled", true))
	quality_index = clampi(int(cfg.get_value("video", "quality_index", 1)), 0, QUALITY_PRESETS.size() - 1)
	ssr_enabled = bool(cfg.get_value("video", "ssr_enabled", false))
	portrait_mode_index = clampi(int(cfg.get_value("video", "portrait_mode_index", 0)), 0, PORTRAIT_MODES.size() - 1)
	music_mode_index = clampi(int(cfg.get_value("sound", "music_mode_index", 0)), 0, MUSIC_MODES.size() - 1)

	for bus_name: String in AUDIO_BUSES:
		bus_volumes_linear[bus_name] = clampf(float(cfg.get_value("sound", bus_name, bus_volumes_linear.get(bus_name, 1.0))), 0.0, 1.0)

	apply_all()
	return OK


static func save_settings(path: String = SETTINGS_PATH) -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "resolution_index", resolution_index)
	cfg.set_value("video", "display_mode_index", display_mode_index)
	cfg.set_value("video", "vsync_enabled", vsync_enabled)
	cfg.set_value("video", "quality_index", quality_index)
	cfg.set_value("video", "ssr_enabled", ssr_enabled)
	cfg.set_value("video", "portrait_mode_index", portrait_mode_index)
	cfg.set_value("sound", "music_mode_index", music_mode_index)

	for bus_name: String in AUDIO_BUSES:
		cfg.set_value("sound", bus_name, float(bus_volumes_linear.get(bus_name, 1.0)))

	return cfg.save(path)


static func notify_quality_changed() -> void:
	if on_video_quality_changed.is_valid():
		on_video_quality_changed.call(quality_index, ssr_enabled)


static func notify_portrait_mode_changed() -> void:
	if on_portrait_mode_changed.is_valid():
		on_portrait_mode_changed.call(get_portrait_mode())


static func apply_all() -> void:
	apply_audio()
	apply_video()


static func apply_audio() -> void:
	for bus_name: String in AUDIO_BUSES:
		var idx: int = AudioServer.get_bus_index(bus_name)
		if idx < 0:
			continue
		var lin: float = clampf(float(bus_volumes_linear.get(bus_name, 1.0)), 0.0, 1.0)
		var force_mute: bool = (bus_name == "Music" and get_music_mode() == "OFF")
		AudioServer.set_bus_mute(idx, force_mute or lin <= 0.001)
		if not force_mute and lin > 0.001:
			AudioServer.set_bus_volume_db(idx, linear_to_db(lin))


static func set_bus_volume_linear(bus_name: String, value: float) -> void:
	bus_volumes_linear[bus_name] = clampf(value, 0.0, 1.0)
	apply_audio()


static func apply_video() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)
	var mode_str: String = DISPLAY_MODES[clampi(display_mode_index, 0, DISPLAY_MODES.size() - 1)]
	match mode_str:
		"Fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		"Borderless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			DisplayServer.window_set_size(RESOLUTIONS[clampi(resolution_index, 0, RESOLUTIONS.size() - 1)])
		_:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(RESOLUTIONS[clampi(resolution_index, 0, RESOLUTIONS.size() - 1)])
