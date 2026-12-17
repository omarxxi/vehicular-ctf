extends RefCounted
## Standalone unit tests for src/autoload/audio_manager.gd.
## Verifies missing-key safety, missing-file safety, and has_key behavior with zero crashes.

const AUDIO_MANAGER_SCRIPT: String = "res://src/autoload/audio_manager.gd"
const REAL_MANIFEST_PATH: String = "res://data/audio_manifest.json"
const TEMP_MANIFEST_PATH: String = "user://__test_audio_manifest_missing__.json"

var _passed: int = 0
var _failed: int = 0
var _skipped: int = 0


func run() -> Dictionary:
	_passed = 0
	_failed = 0
	_skipped = 0

	print("--- [Suite] test_audio_manager ---")
	_run_tests()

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


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_pass(msg)
	else:
		_fail(msg)


func _run_tests() -> void:
	if not ResourceLoader.exists(AUDIO_MANAGER_SCRIPT):
		_fail("AudioManager script not found at %s" % AUDIO_MANAGER_SCRIPT)
		return

	var script: Script = load(AUDIO_MANAGER_SCRIPT)
	if script == null:
		_fail("Failed to load AudioManager script")
		return

	var mgr: Node = script.new()
	if mgr == null:
		_fail("Failed to instantiate AudioManager")
		return

	# 1. Load real manifest
	var loaded_real: bool = bool(mgr.call("load_manifest", REAL_MANIFEST_PATH))
	_assert_true(loaded_real, "load_manifest(res://data/audio_manifest.json) returns true")

	# 2. Nonexistent key safety
	var missing_key := &"__nonexistent_key__"
	_assert_true(not bool(mgr.call("has_key", missing_key)), "has_key(&'__nonexistent_key__') returns false")
	var played_missing: bool = bool(mgr.call("play_sfx", missing_key))
	_assert_true(not played_missing, "play_sfx(&'__nonexistent_key__') returns false without crashing")
	var played_music_missing: bool = bool(mgr.call("play_music", missing_key))
	_assert_true(not played_music_missing, "play_music(&'__nonexistent_key__') returns false without crashing")

	# 3. Missing-file key safety using a temporary manifest
	var temp_manifest := {
		"schema_version": "0.1.0",
		"buses": ["Master", "Music", "SFX", "UI", "Voice"],
		"entries": {
			"test_missing_sfx": {
				"path": "res://assets/audio/sfx/__missing_test_clip__.wav",
				"bus": "SFX",
				"volume_db": 0.0,
				"max_distance": 50.0,
				"loop": false,
			},
			"test_missing_music": {
				"path": "res://assets/audio/music/__missing_test_track__.ogg",
				"bus": "Music",
				"volume_db": -6.0,
				"max_distance": 0.0,
				"loop": true,
			},
		},
	}

	var f := FileAccess.open(TEMP_MANIFEST_PATH, FileAccess.WRITE)
	if f == null:
		_fail("Could not write temporary manifest to %s" % TEMP_MANIFEST_PATH)
	else:
		f.store_string(JSON.stringify(temp_manifest, "  "))
		f.close()

		var loaded_temp: bool = bool(mgr.call("load_manifest", TEMP_MANIFEST_PATH))
		_assert_true(loaded_temp, "load_manifest(temp manifest) returns true")
		_assert_true(bool(mgr.call("has_key", &"test_missing_sfx")), "has_key(&'test_missing_sfx') returns true after loading manifest")
		_assert_true(bool(mgr.call("has_key", &"test_missing_music")), "has_key(&'test_missing_music') returns true after loading manifest")
		_assert_true(not bool(mgr.call("has_key", &"still_absent")), "has_key(&'still_absent') returns false")

		var sfx_ok: bool = bool(mgr.call("play_sfx", &"test_missing_sfx", Vector3.ZERO, true))
		_assert_true(not sfx_ok, "play_sfx on missing-file key returns false safely")

		var music_ok: bool = bool(mgr.call("play_music", &"test_missing_music"))
		_assert_true(not music_ok, "play_music on missing-file key returns false safely")

		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_MANIFEST_PATH))

	mgr.free()
