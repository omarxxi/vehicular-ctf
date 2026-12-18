class_name ResupplyBay
extends Area3D
## Home-base Resupply & Vehicle Bay zone.
## Passively refills friendly vehicles at +40% max/sec and emits GameEvents.vehicle_bay_requested.

const VALID_ACTIONS: Array[StringName] = [&"enter", &"exit", &"swap"]

signal vehicle_resupplied(vehicle: Object)

@export var team_id: int = DataTypes.TEAM_BLUE
@export var exit_facing_deg: float = 90.0
@export var resupply_rate_per_sec: float = 0.4
@export var bay_size: Vector3 = Vector3(10.0, 12.0, 10.0)

var _occupants: Array[Node3D] = []
var _sfx_cooldown: float = 0.0


func _ready() -> void:
	collision_layer = 0
	set_collision_layer_value(DataTypes.LAYER_TRIGGERS, true)
	collision_mask = 0
	set_collision_mask_value(DataTypes.LAYER_GROUND_VEHICLES, true)
	set_collision_mask_value(DataTypes.LAYER_AIR_VEHICLES, true)
	monitoring = true
	monitorable = true

	if get_node_or_null("BayTriggerShape") == null:
		var shape_node := CollisionShape3D.new()
		shape_node.name = "BayTriggerShape"
		var box := BoxShape3D.new()
		box.size = bay_size
		shape_node.shape = box
		shape_node.position = Vector3(0.0, bay_size.y * 0.5, 0.0)
		add_child(shape_node)

	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)


func configure(p_team_id: int, p_exit_facing_deg: float = 90.0) -> void:
	team_id = p_team_id
	exit_facing_deg = p_exit_facing_deg


func is_friendly_vehicle(vehicle: Object) -> bool:
	if vehicle == null or not is_instance_valid(vehicle):
		return false
	var v_team: Variant = vehicle.get("team_id")
	return v_team is int and int(v_team) == team_id


func is_vehicle_in_pad_volume(vehicle: Node3D) -> bool:
	if vehicle == null or not is_instance_valid(vehicle):
		return false
	var pos: Vector3 = vehicle.global_position if (is_inside_tree() and vehicle.is_inside_tree()) else vehicle.position
	var bay_pos: Vector3 = global_position if is_inside_tree() else position
	var dx: float = absf(pos.x - bay_pos.x)
	var dz: float = absf(pos.z - bay_pos.z)
	var dy: float = pos.y - bay_pos.y
	return dx <= bay_size.x * 0.5 and dz <= bay_size.z * 0.5 and dy >= -1.0 and dy <= bay_size.y


func resupply_vehicle(vehicle: Object, delta: float) -> bool:
	if not is_friendly_vehicle(vehicle) or delta <= 0.0:
		return false

	var fraction: float = clampf(resupply_rate_per_sec * delta, 0.0, 1.0)
	if vehicle.has_method("resupply"):
		var changed: Variant = vehicle.call("resupply", fraction)
		if changed is bool:
			if changed:
				vehicle_resupplied.emit(vehicle)
			return changed
		vehicle_resupplied.emit(vehicle)
		return true

	# Use VehicleBase.refill() when available so fuel-depleted/low-fuel flags reset cleanly too
	if vehicle.has_method("refill"):
		var hp_max_v: float = float(vehicle.get("hp_max")) if vehicle.get("hp_max") != null else 0.0
		var fuel_max_v: float = float(vehicle.get("fuel_max")) if vehicle.get("fuel_max") != null else 0.0
		var ap_max_v: int = int(vehicle.get("ammo_primary_max")) if vehicle.get("ammo_primary_max") != null else 0
		var as_max_v: int = int(vehicle.get("ammo_secondary_max")) if vehicle.get("ammo_secondary_max") != null else 0
		var hp_delta: float = hp_max_v * fraction
		var fuel_delta: float = fuel_max_v * fraction
		var ap_delta: int = maxi(1, int(ceili(float(ap_max_v) * fraction))) if ap_max_v > 0 else 0
		var as_delta: int = maxi(1, int(ceili(float(as_max_v) * fraction))) if as_max_v > 0 else 0
		var refilled: bool = bool(vehicle.call("refill", hp_delta, fuel_delta, ap_delta, as_delta))
		if refilled:
			vehicle_resupplied.emit(vehicle)
		return refilled

	var did_refill: bool = false
	did_refill = _refill_float_stat(vehicle, &"hp", &"hp_max", fraction) or did_refill
	did_refill = _refill_float_stat(vehicle, &"fuel", &"fuel_max", fraction) or did_refill
	did_refill = _refill_int_stat(vehicle, &"ammo_primary", &"ammo_primary_max", fraction) or did_refill
	did_refill = _refill_int_stat(vehicle, &"ammo_secondary", &"ammo_secondary_max", fraction) or did_refill

	if did_refill:
		vehicle_resupplied.emit(vehicle)
	return did_refill


func request_bay_action(player_id: int, action: StringName) -> bool:
	if not VALID_ACTIONS.has(action):
		return false
	var events: Node = _get_game_events()
	if events != null:
		events.vehicle_bay_requested.emit(player_id, team_id, action)
		events.sfx_requested.emit(&"ui_bay_select", global_position, false)
	return true


func _physics_process(delta: float) -> void:
	_sfx_cooldown = maxf(0.0, _sfx_cooldown - delta)
	var any_refilled: bool = false

	# Sync with live overlapping bodies so vehicles already inside volume (including hovering Helicopters) never miss ticks
	if is_inside_tree() and monitoring:
		for body: Node3D in get_overlapping_bodies():
			if is_friendly_vehicle(body) and not _occupants.has(body):
				_occupants.append(body)
				if body.get("is_on_resupply_bay") != null:
					body.set("is_on_resupply_bay", true)

	for i: int in range(_occupants.size() - 1, -1, -1):
		var body: Node3D = _occupants[i]
		if not is_instance_valid(body):
			_occupants.remove_at(i)
			continue
		if not is_vehicle_in_pad_volume(body):
			_occupants.remove_at(i)
			if body.get("is_on_resupply_bay") != null:
				body.set("is_on_resupply_bay", false)
			continue
		if resupply_vehicle(body, delta):
			any_refilled = true

	if any_refilled and _sfx_cooldown <= 0.0:
		_sfx_cooldown = 0.5
		var events: Node = _get_game_events()
		if events != null:
			events.sfx_requested.emit(&"bay_resupply_tick", global_position, true)


func _on_body_entered(body: Node3D) -> void:
	if is_friendly_vehicle(body) and not _occupants.has(body):
		_occupants.append(body)
		if body.get("is_on_resupply_bay") != null:
			body.set("is_on_resupply_bay", true)


func _on_body_exited(body: Node3D) -> void:
	_occupants.erase(body)
	if is_instance_valid(body) and body.get("is_on_resupply_bay") != null:
		body.set("is_on_resupply_bay", false)


func _refill_float_stat(vehicle: Object, current_prop: StringName, max_prop: StringName, fraction: float) -> bool:
	var cur_val: Variant = vehicle.get(current_prop)
	var max_val: Variant = vehicle.get(max_prop)
	if not (cur_val is float or cur_val is int) or not (max_val is float or max_val is int):
		return false
	var cur_f: float = float(cur_val)
	var max_f: float = float(max_val)
	if cur_f >= max_f or max_f <= 0.0:
		return false
	var next_f: float = minf(max_f, cur_f + max_f * fraction)
	vehicle.set(current_prop, next_f)
	return true


func _refill_int_stat(vehicle: Object, current_prop: StringName, max_prop: StringName, fraction: float) -> bool:
	var cur_val: Variant = vehicle.get(current_prop)
	var max_val: Variant = vehicle.get(max_prop)
	if not (cur_val is int) or not (max_val is int):
		return false
	var cur_i: int = int(cur_val)
	var max_i: int = int(max_val)
	if cur_i >= max_i or max_i <= 0:
		return false
	var step: int = maxi(1, int(ceili(float(max_i) * fraction)))
	vehicle.set(current_prop, mini(max_i, cur_i + step))
	return true


func _get_game_events() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameEvents")
