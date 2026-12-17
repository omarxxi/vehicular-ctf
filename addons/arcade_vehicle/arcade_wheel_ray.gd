class_name ArcadeWheelRay
extends RayCast3D
## Clean-room MIT RayCast3D wheel suspension probe inspired by
## HaileNegash/godot4-vehicle-framework spring-damper raycast patterns.
## Strictly physics-only: zero references to visual meshes or audio.

@export var rest_length: float = 0.75
@export var wheel_radius: float = 0.35
@export var spring_stiffness: float = 42.0
@export var spring_damping: float = 6.5
@export var lateral_grip: float = 0.85
@export var is_steerable: bool = false
@export var is_driven: bool = true

var is_grounded: bool = false
var compression: float = 0.0
var previous_compression: float = 0.0
var spring_velocity: float = 0.0
var suspension_force: float = 0.0
var contact_point: Vector3 = Vector3.ZERO
var contact_normal: Vector3 = Vector3.UP


func _ready() -> void:
	enabled = true
	exclude_parent = true
	sync_target_length()


func sync_target_length() -> void:
	target_position = Vector3(0.0, -(rest_length + wheel_radius), 0.0)


func sample_suspension(delta: float) -> float:
	sync_target_length()
	force_raycast_update()

	previous_compression = compression
	if not is_colliding():
		is_grounded = false
		compression = 0.0
		spring_velocity = 0.0
		suspension_force = 0.0
		contact_point = global_position + global_transform.basis * target_position
		contact_normal = Vector3.UP
		return 0.0

	is_grounded = true
	contact_point = get_collision_point()
	contact_normal = get_collision_normal().normalized()

	var hit_distance: float = global_position.distance_to(contact_point)
	var spring_len: float = maxf(0.0, hit_distance - wheel_radius)
	compression = clampf(rest_length - spring_len, 0.0, rest_length)

	if delta > 0.0001:
		spring_velocity = (compression - previous_compression) / delta
	else:
		spring_velocity = 0.0

	var spring_f: float = compression * spring_stiffness
	var damper_f: float = spring_velocity * spring_damping
	suspension_force = maxf(0.0, spring_f + damper_f)
	return suspension_force


func get_normalized_compression() -> float:
	if rest_length <= 0.0001:
		return 0.0
	return clampf(compression / rest_length, 0.0, 1.0)
