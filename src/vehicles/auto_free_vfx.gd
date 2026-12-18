class_name AutoFreeVFX
extends Node3D
## Self-contained timed VFX container that always frees cleanly even if paused or detached.

@export var lifetime_sec: float = 0.25
var _elapsed: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= lifetime_sec:
		queue_free()
