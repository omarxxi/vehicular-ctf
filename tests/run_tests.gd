extends SceneTree
## Headless test runner for Vehicular CTF (Godot 4.8-stable).
## Usage: godot --headless --path . -s res://tests/run_tests.gd

const TEST_SUITES: Array[String] = [
	"res://tests/unit/test_json_schemas.gd",
	"res://tests/unit/test_audio_manager.gd",
	"res://tests/unit/test_capture_node_and_fow.gd",
	"res://tests/unit/test_m26_controls_and_lighting.gd",
	"res://tests/integration/test_ctf_and_mines.gd",
	"res://tests/integration/test_vertical_slice_smoke.gd",
	"res://tests/integration/test_m261_hotfix_regressions.gd",
	"res://tests/integration/test_m262_playtest_fixes.gd",
	"res://tests/test_m2_6_3_combat_resupply.gd",
	"res://tests/integration/test_m264_physics_combat_ai.gd",
	"res://tests/integration/test_m265_combat_flatplane_water.gd",
	"res://tests/integration/test_m3_living_battlefield.gd",
	"res://tests/integration/test_m27_maps_elevation_ai.gd",
	"res://tests/integration/test_m31_weather_night_jeep_perf.gd",
	"res://tests/integration/test_m4_progression_suite.gd",
	"res://tests/integration/test_m41_bay_input_pause_ui.gd",
	"res://tests/integration/test_m42_mgs_menu_and_timer.gd",
	"res://tests/integration/test_m5_art_audio_ui_skins.gd",
	"res://tests/integration/test_m6_family_polish.gd",
]


var _has_run: bool = false


func _process(_delta: float) -> bool:
	if _has_run:
		return true
	_has_run = true
	_run_all_suites()
	return true


func _run_all_suites() -> void:
	var total_passed: int = 0
	var total_failed: int = 0
	var total_skipped: int = 0

	print("========================================")
	print("Vehicular CTF Headless Test Runner")
	print("========================================")

	for suite_path: String in TEST_SUITES:
		if not ResourceLoader.exists(suite_path):
			print("FAIL: Test suite not found: %s" % suite_path)
			total_failed += 1
			continue

		var suite_script: Script = load(suite_path)
		if suite_script == null:
			print("FAIL: Could not load test suite: %s" % suite_path)
			total_failed += 1
			continue

		var suite: RefCounted = suite_script.new()
		if suite == null or not suite.has_method("run"):
			print("FAIL: Test suite missing run() method: %s" % suite_path)
			total_failed += 1
			continue

		var result: Dictionary = suite.call("run")
		total_passed += int(result.get("passed", 0))
		total_failed += int(result.get("failed", 0))
		total_skipped += int(result.get("skipped", 0))

	print("========================================")
	print("SUMMARY: %d PASSED | %d FAILED | %d SKIPPED" % [total_passed, total_failed, total_skipped])
	print("========================================")

	if total_failed > 0:
		quit(1)
	else:
		quit(0)
