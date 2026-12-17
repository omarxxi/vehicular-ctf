class_name ArcadeSuspensionRig
extends Node3D
## Clean-room MIT 4-wheel RayCast3D arcade suspension rig inspired by
## HaileNegash/godot4-vehicle-framework.
## Computes spring-damper compression, ground normal, traction ratio, and
## suspension lift/tilt without referencing any visual meshes or audio.

@export var wheelbase_half_length: float = 1.25
@export var track_half_width: float = 0.95
@export var mount_height: float = 0.35
@export var rest_length: float = 0.75
@export var wheel_radius: float = 0.35
@export var spring_stiffness: float = 42.0
@export var spring_damping: float = 6.5
@export var lateral_grip: float = 0.85
@export var ray_collision_mask: int = 1

var wheels: Array[ArcadeWheelRay] = []
var grounded_wheels: int = 0
var ground_normal: Vector3 = Vector3.UP
var avg_compression: float = 0.0
var total_suspension_force: float = 0.0
var traction_ratio: float = 0.0
var suspension_pitch_rad: float = 0.0
var suspension_roll_rad: float = 0.0


func _ready() -> void:
	if wheels.is_empty():
		setup_default_wheels()


func setup_default_wheels() -> void:
	for w: ArcadeWheelRay in wheels:
		if is_instance_valid(w):
			w.queue_free()
	wheels.clear()

	var specs: Array[Dictionary] = [
		{
			"name": "WheelFL",
			"pos": Vector3(-track_half_width, mount_height, -wheelbase_half_length),
			"steerable": true,
			"driven": true,
		},
		{
			"name": "WheelFR",
			"pos": Vector3(track_half_width, mount_height, -wheelbase_half_length),
			"steerable": true,
			"driven": true,
		},
		{
			"name": "WheelRL",
			"pos": Vector3(-track_half_width, mount_height, wheelbase_half_length),
			"steerable": false,
			"driven": true,
		},
		{
			"name": "WheelRR",
			"pos": Vector3(track_half_width, mount_height, wheelbase_half_length),
			"steerable": false,
			"driven": true,
		},
	]

	for spec: Dictionary in specs:
		var wheel := ArcadeWheelRay.new()
		wheel.name = str(spec["name"])
		wheel.position = spec["pos"]
		wheel.rest_length = rest_length
		wheel.wheel_radius = wheel_radius
		wheel.spring_stiffness = spring_stiffness
		wheel.spring_damping = spring_damping
		wheel.lateral_grip = lateral_grip
		wheel.is_steerable = bool(spec["steerable"])
		wheel.is_driven = bool(spec["driven"])
		wheel.collision_mask = ray_collision_mask
		add_child(wheel)
		wheels.append(wheel)


func set_ray_collision_mask(mask: int) -> void:
	ray_collision_mask = mask
	for wheel: ArcadeWheelRay in wheels:
		if is_instance_valid(wheel):
			wheel.collision_mask = mask


func add_ray_exception(node: CollisionObject3D) -> void:
	if node == null:
		return
	for wheel: ArcadeWheelRay in wheels:
		if is_instance_valid(wheel):
			wheel.add_exception(node)


func step_suspension(delta: float, forward_accel_input: float = 0.0, steer_input: float = 0.0) -> Dictionary:
	if wheels.is_empty():
		setup_default_wheels()

	grounded_wheels = 0
	total_suspension_force = 0.0
	var normal_sum := Vector3.ZERO
	var comp_sum: float = 0.0

	var front_comp: float = 0.0
	var rear_comp: float = 0.0
	var left_comp: float = 0.0
	var right_comp: float = 0.0

	for i: int in range(wheels.size()):
		var wheel: ArcadeWheelRay = wheels[i]
		if not is_instance_valid(wheel):
			continue
		var force: float = wheel.sample_suspension(delta)
		total_suspension_force += force
		if wheel.is_grounded:
			grounded_wheels += 1
			normal_sum += wheel.contact_normal
			var norm_c: float = wheel.get_normalized_compression()
			comp_sum += norm_c
			if i == 0 or i == 1:
				front_comp += norm_c
			else:
				rear_comp += norm_c
			if i == 0 or i == 2:
				left_comp += norm_c
			else:
				right_comp += norm_c

	if grounded_wheels > 0:
		ground_normal = normal_sum.normalized()
		avg_compression = comp_sum / float(grounded_wheels)
		traction_ratio = clampf(float(grounded_wheels) / float(maxi(1, wheels.size())), 0.25, 1.0)
	else:
		ground_normal = Vector3.UP
		avg_compression = 0.0
		traction_ratio = 0.0

	# Compute smooth arcade body pitch/roll from differential wheel compression + input weight transfer.
	var target_pitch: float = ((rear_comp - front_comp) * 0.06) - (forward_accel_input * 0.04)
	var target_roll: float = ((left_comp - right_comp) * 0.06) + (steer_input * 0.05)
	var blend: float = clampf(delta * 10.0, 0.0, 1.0)
	suspension_pitch_rad = lerpf(suspension_pitch_rad, clampf(target_pitch, -0.18, 0.18), blend)
	suspension_roll_rad = lerpf(suspension_roll_rad, clampf(target_roll, -0.22, 0.22), blend)

	return {
		"grounded_wheels": grounded_wheels,
		"ground_normal": ground_normal,
		"avg_compression": avg_compression,
		"total_suspension_force": total_suspension_force,
		"traction_ratio": traction_ratio,
		"pitch_rad": suspension_pitch_rad,
		"roll_rad": suspension_roll_rad,
	}


func get_grounded_count() -> int:
	return grounded_wheels
