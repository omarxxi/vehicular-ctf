class_name RainDropletOverlay
extends Control
## Lightweight screen-margin translucent rain droplet overlay (Milestone 3.1).
## Keeps the central tactical viewport crisp and unobstructed while rendering
## subtle fading droplets and ripple rings strictly along the outer screen margins.

var rain_active: bool = false
var quality_tier: String = "Medium"
var _time: float = 0.0
var _drops: Array[Dictionary] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seed_margin_drops()
	visible = rain_active


func set_rain_state(active: bool, tier: String = "Medium") -> void:
	rain_active = active
	quality_tier = tier
	visible = rain_active and (quality_tier != "Low")
	queue_redraw()


func is_active() -> bool:
	return rain_active


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	queue_redraw()


func _seed_margin_drops() -> void:
	_drops.clear()
	# Deterministic perimeter-only droplets (outer 16% margin band, center 68% completely clear)
	var rng := RandomNumberGenerator.new()
	rng.seed = 314159
	for i: int in range(28):
		var edge: int = i % 4
		var nx: float = 0.0
		var ny: float = 0.0
		match edge:
			0: # Top margin
				nx = rng.randf_range(0.03, 0.97)
				ny = rng.randf_range(0.03, 0.15)
			1: # Bottom margin
				nx = rng.randf_range(0.03, 0.97)
				ny = rng.randf_range(0.85, 0.97)
			2: # Left margin
				nx = rng.randf_range(0.02, 0.14)
				ny = rng.randf_range(0.15, 0.85)
			_: # Right margin
				nx = rng.randf_range(0.86, 0.98)
				ny = rng.randf_range(0.15, 0.85)
		_drops.append({
			"nx": nx,
			"ny": ny,
			"phase": rng.randf_range(0.0, 2.4),
			"period": rng.randf_range(1.4, 2.6),
			"radius": rng.randf_range(3.0, 7.5),
		})


func _draw() -> void:
	if not visible:
		return
	var sz: Vector2 = size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return
	var max_drops: int = 16 if quality_tier == "Medium" else _drops.size()
	for idx: int in range(mini(max_drops, _drops.size())):
		var d: Dictionary = _drops[idx]
		var period: float = float(d["period"])
		var t: float = fmod(_time + float(d["phase"]), period) / period
		var alpha: float = sin(t * PI) * 0.24
		if alpha <= 0.01:
			continue
		var center := Vector2(float(d["nx"]) * sz.x, float(d["ny"]) * sz.y + t * 14.0)
		var r: float = float(d["radius"]) * (0.75 + 0.55 * t)
		var col := Color(0.76, 0.88, 0.98, alpha)
		draw_circle(center, r * 0.45, col)
		draw_arc(center, r, 0.0, TAU, 16, Color(0.84, 0.94, 1.0, alpha * 0.75), 1.0, true)
