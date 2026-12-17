extends RefCounted
## Dynamic integration tests for CTF FlagController and Landmine asymmetry rules.
## Loads res://src/objectives/flag_controller.gd and res://src/objectives/landmine.gd
## dynamically via ResourceLoader.exists() + load() (zero static class_name references)
## so this suite parses cleanly and skips gracefully before @map-objectives merges.

const FLAG_CONTROLLER_PATH: String = "res://src/objectives/flag_controller.gd"
const LANDMINE_PATH: String = "res://src/objectives/landmine.gd"

var _passed: int = 0
var _failed: int = 0
var _skipped: int = 0


class MockVehicle extends RefCounted:
	var unit_id: int = 1
	var player_id: int = 1
	var team_id: int = DataTypes.TEAM_RED
	var vehicle_id: StringName = &""
	var can_carry_flag: bool = false
	var can_clear_mines: bool = false
	var global_position: Vector3 = Vector3.ZERO

	func _init(p_id: StringName, p_team: int, p_carry: bool, p_clear: bool, p_uid: int = 1) -> void:
		vehicle_id = p_id
		team_id = p_team
		can_carry_flag = p_carry
		can_clear_mines = p_clear
		unit_id = p_uid
		player_id = p_uid


func run() -> Dictionary:
	_passed = 0
	_failed = 0
	_skipped = 0

	print("--- [Suite] test_ctf_and_mines ---")
	_test_flag_controller()
	_test_landmine()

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


func _skip(msg: String) -> void:
	_skipped += 1
	print("  SKIP (pending merge): %s" % msg)


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_pass(msg)
	else:
		_fail(msg)


func _get_flag_state(flag: Object) -> StringName:
	if flag.has_method("get_state"):
		return StringName(str(flag.call("get_state")))
	var st: Variant = flag.get("state")
	if st != null:
		return StringName(str(st))
	var cst: Variant = flag.get("current_state")
	if cst != null:
		return StringName(str(cst))
	return &""


func _unlock_vault(flag: Object) -> void:
	if flag.has_method("unlock_vault"):
		flag.call("unlock_vault")
	elif flag.has_method("set_vault_unlocked"):
		flag.call("set_vault_unlocked", true)
	elif "vault_unlocked" in flag:
		flag.set("vault_unlocked", true)
	elif "vault_door_intact" in flag:
		flag.set("vault_door_intact", false)


func _test_flag_controller() -> void:
	if not ResourceLoader.exists(FLAG_CONTROLLER_PATH):
		_skip("FlagController not yet present at %s" % FLAG_CONTROLLER_PATH)
		return

	var script: Script = load(FLAG_CONTROLLER_PATH)
	if script == null:
		_fail("Failed to load %s" % FLAG_CONTROLLER_PATH)
		return

	var flag: Object = script.new()
	if flag == null:
		_fail("Failed to instantiate FlagController")
		return

	if "team_id" in flag:
		flag.set("team_id", DataTypes.TEAM_BLUE)

	var enemy_tank := MockVehicle.new(&"tank", DataTypes.TEAM_RED, false, false, 10)
	var enemy_asv := MockVehicle.new(&"asv", DataTypes.TEAM_RED, false, false, 11)
	var enemy_heli := MockVehicle.new(&"helicopter", DataTypes.TEAM_RED, false, true, 12)
	var enemy_jeep := MockVehicle.new(&"jeep", DataTypes.TEAM_RED, true, false, 13)
	var friendly_tank := MockVehicle.new(&"tank", DataTypes.TEAM_BLUE, false, false, 20)

	# Initial state must be VAULT
	_assert_true(_get_flag_state(flag) == DataTypes.FLAG_VAULT, "Flag starts in VAULT state")

	# Unlock vault so pickup rejections test carrier asymmetry (not vault lock)
	_unlock_vault(flag)

	# Non-Jeep carriers must be rejected
	_assert_true(not bool(flag.call("try_pickup", enemy_tank)), "Flag rejects Tank pickup (can_carry_flag == false)")
	_assert_true(not bool(flag.call("try_pickup", enemy_asv)), "Flag rejects ASV pickup (can_carry_flag == false)")
	_assert_true(not bool(flag.call("try_pickup", enemy_heli)), "Flag rejects Helicopter pickup (can_carry_flag == false)")
	_assert_true(_get_flag_state(flag) == DataTypes.FLAG_VAULT, "Flag remains in VAULT after non-Jeep pickup attempts")

	# Enemy Jeep must be accepted -> CARRIED
	_assert_true(bool(flag.call("try_pickup", enemy_jeep)), "Flag accepts Jeep pickup (can_carry_flag == true)")
	_assert_true(_get_flag_state(flag) == DataTypes.FLAG_CARRIED, "Flag transitions VAULT -> CARRIED")

	# CARRIED -> DROPPED
	if flag.has_method("drop"):
		flag.call("drop", Vector3(10.0, 0.0, 10.0))
	elif flag.has_method("drop_flag"):
		flag.call("drop_flag", Vector3(10.0, 0.0, 10.0))
	elif flag.has_method("on_carrier_destroyed"):
		flag.call("on_carrier_destroyed", Vector3(10.0, 0.0, 10.0))
	_assert_true(_get_flag_state(flag) == DataTypes.FLAG_DROPPED, "Flag transitions CARRIED -> DROPPED")

	# DROPPED -> RETURNED (or immediate reset to VAULT after RETURNED)
	if flag.has_method("try_return"):
		flag.call("try_return", friendly_tank)
	elif flag.has_method("return_flag"):
		flag.call("return_flag")
	elif flag.has_method("return_to_vault"):
		flag.call("return_to_vault")
	var post_return_state := _get_flag_state(flag)
	_assert_true(
		post_return_state == DataTypes.FLAG_RETURNED or post_return_state == DataTypes.FLAG_VAULT,
		"Flag transitions DROPPED -> RETURNED/VAULT (got %s)" % str(post_return_state)
	)

	# Reset to VAULT if still in RETURNED, then pick up again and score
	if post_return_state == DataTypes.FLAG_RETURNED:
		if flag.has_method("reset_to_vault"):
			flag.call("reset_to_vault")
		elif "state" in flag:
			flag.set("state", DataTypes.FLAG_VAULT)

	_assert_true(bool(flag.call("try_pickup", enemy_jeep)), "Flag picked up again by Jeep for score test")
	_assert_true(_get_flag_state(flag) == DataTypes.FLAG_CARRIED, "Flag in CARRIED state before scoring")

	if flag.has_method("try_score"):
		flag.call("try_score", enemy_jeep)
	elif flag.has_method("score"):
		flag.call("score")
	elif flag.has_method("score_flag"):
		flag.call("score_flag")
	elif flag.has_method("capture"):
		flag.call("capture")
	var post_score_state := _get_flag_state(flag)
	_assert_true(
		post_score_state == DataTypes.FLAG_SCORED or post_score_state == DataTypes.FLAG_VAULT,
		"Flag transitions CARRIED -> SCORED (got %s)" % str(post_score_state)
	)

	if flag is Node:
		(flag as Node).free()


func _test_landmine() -> void:
	if not ResourceLoader.exists(LANDMINE_PATH):
		_skip("Landmine not yet present at %s" % LANDMINE_PATH)
		return

	var script: Script = load(LANDMINE_PATH)
	if script == null:
		_fail("Failed to load %s" % LANDMINE_PATH)
		return

	var mine: Object = script.new()
	if mine == null:
		_fail("Failed to instantiate Landmine")
		return

	if "team_id" in mine:
		mine.set("team_id", DataTypes.TEAM_BLUE)

	var enemy_jeep := MockVehicle.new(&"jeep", DataTypes.TEAM_RED, true, false, 30)
	var enemy_tank := MockVehicle.new(&"tank", DataTypes.TEAM_RED, false, false, 31)
	var enemy_asv := MockVehicle.new(&"asv", DataTypes.TEAM_RED, false, false, 32)
	var enemy_heli := MockVehicle.new(&"helicopter", DataTypes.TEAM_RED, false, true, 33)

	# Non-Helicopter attackers must be rejected
	_assert_true(not bool(mine.call("try_clear", enemy_jeep)), "Landmine rejects Jeep clear (can_clear_mines == false)")
	_assert_true(not bool(mine.call("try_clear", enemy_tank)), "Landmine rejects Tank clear (can_clear_mines == false)")
	_assert_true(not bool(mine.call("try_clear", enemy_asv)), "Landmine rejects ASV clear (can_clear_mines == false)")

	# Helicopter attacker must succeed
	_assert_true(bool(mine.call("try_clear", enemy_heli)), "Landmine accepts Helicopter clear (can_clear_mines == true)")

	if mine is Node and is_instance_valid(mine):
		(mine as Node).free()
