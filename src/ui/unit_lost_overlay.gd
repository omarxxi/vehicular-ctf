class_name UnitLostOverlay
extends Control
## Original dark-tactical vector skull & glitch flash shown (~1.8s) inside a player's
## viewport when their active vehicle is destroyed, paired with unit_lost_laugh SFX.

const FLASH_DURATION_SEC: float = 1.8

var _timer: float = 0.0
var _active: bool = false
var _subtitle: String = "UNIT DESTROYED — RETURNING TO BAY"
var _emblem_primary: Color = Color(0.92, 0.94, 0.96, 1.0)
var _emblem_accent: Color = Color(0.94, 0.20, 0.20, 1.0)
var _emblem_style: String = "reticle"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func set_emblem_definition(emblem_def: Dictionary) -> void:
	var p: Variant = emblem_def.get("primary", [0.92, 0.94, 0.96])
	if p is Array and (p as Array).size() >= 3:
		_emblem_primary = Color(float(p[0]), float(p[1]), float(p[2]), 1.0)
	var a: Variant = emblem_def.get("accent", [0.94, 0.20, 0.20])
	if a is Array and (a as Array).size() >= 3:
		_emblem_accent = Color(float(a[0]), float(a[1]), float(a[2]), 1.0)
	_emblem_style = str(emblem_def.get("style", "reticle"))
	queue_redraw()


func trigger(vehicle_label: String = "") -> void:
	_timer = FLASH_DURATION_SEC
	_active = true
	visible = true
	if vehicle_label != "":
		_subtitle = "%s DESTROYED — RETURNING TO BAY" % vehicle_label.to_upper()
	else:
		_subtitle = "UNIT DESTROYED — RETURNING TO BAY"

	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", &"unit_lost_laugh", Vector3.ZERO, false)
	queue_redraw()


func is_flashing() -> bool:
	return _active


func _process(delta: float) -> void:
	if not _active:
		return
	_timer = maxf(0.0, _timer - delta)
	if _timer <= 0.0:
		_active = false
		visible = false
	queue_redraw()


func _draw() -> void:
	if not _active:
		return
	var ratio: float = clampf(_timer / FLASH_DURATION_SEC, 0.0, 1.0)
	var alpha: float = minf(1.0, ratio * 1.45)
	var glitch_x: float = sin(_timer * 58.0) * (6.0 * ratio)

	# Dark vignette wash tinted by emblem accent
	draw_rect(Rect2(Vector2.ZERO, size), Color(_emblem_accent.r * 0.12, _emblem_accent.g * 0.04, _emblem_accent.b * 0.06, 0.56 * alpha), true)

	var center := size * 0.5 + Vector2(glitch_x, -12.0)
	var s: float = clampf(minf(size.x, size.y) * 0.0022, 0.65, 1.35)

	var bone := Color(_emblem_primary.r, _emblem_primary.g, _emblem_primary.b, 0.92 * alpha)
	var crimson := Color(_emblem_accent.r, _emblem_accent.g, _emblem_accent.b, 0.92 * alpha)
	var dark := Color(0.05, 0.06, 0.08, 0.96 * alpha)

	# Tactical emblem ring behind skull
	draw_arc(center, 66.0 * s, 0.0, TAU, 32, crimson, 2.2)
	if _emblem_style == "crosshair":
		draw_line(center + Vector2(-82.0 * s, 0.0), center + Vector2(-56.0 * s, 0.0), crimson, 2.2)
		draw_line(center + Vector2(56.0 * s, 0.0), center + Vector2(82.0 * s, 0.0), crimson, 2.2)
		draw_line(center + Vector2(0.0, -82.0 * s), center + Vector2(0.0, -56.0 * s), crimson, 2.2)
		draw_line(center + Vector2(0.0, 56.0 * s), center + Vector2(0.0, 82.0 * s), crimson, 2.2)
	elif _emblem_style == "crown":
		var crown := PackedVector2Array([
			center + Vector2(-24.0 * s, -44.0 * s),
			center + Vector2(-16.0 * s, -62.0 * s),
			center + Vector2(0.0, -50.0 * s),
			center + Vector2(16.0 * s, -62.0 * s),
			center + Vector2(24.0 * s, -44.0 * s),
		])
		draw_colored_polygon(crown, crimson)
	else:
		draw_arc(center, 74.0 * s, 0.2, PI - 0.2, 16, Color(bone.r, bone.g, bone.b, 0.4 * alpha), 1.0)
		draw_arc(center, 74.0 * s, PI + 0.2, TAU - 0.2, 16, Color(bone.r, bone.g, bone.b, 0.4 * alpha), 1.0)

	# Cranium (geometric dark-tactical vector skull)
	draw_circle(center + Vector2(0.0, -10.0 * s), 34.0 * s, bone)
	# Jaw block
	draw_rect(Rect2(center + Vector2(-20.0 * s, 10.0 * s), Vector2(40.0 * s, 26.0 * s)), bone, true)
	# Eye sockets
	draw_circle(center + Vector2(-13.0 * s, -6.0 * s), 9.0 * s, dark)
	draw_circle(center + Vector2(13.0 * s, -6.0 * s), 9.0 * s, dark)
	# Crimson tactical eye glints
	draw_circle(center + Vector2(-13.0 * s, -6.0 * s), 3.0 * s, crimson)
	draw_circle(center + Vector2(13.0 * s, -6.0 * s), 3.0 * s, crimson)
	# Nasal triangle
	var nose := PackedVector2Array([
		center + Vector2(0.0, 2.0 * s),
		center + Vector2(-5.0 * s, 12.0 * s),
		center + Vector2(5.0 * s, 12.0 * s),
	])
	draw_colored_polygon(nose, dark)
	# Teeth bars
	for tx: float in [-12.0, -4.0, 4.0, 12.0]:
		draw_line(center + Vector2(tx * s, 22.0 * s), center + Vector2(tx * s, 36.0 * s), dark, 2.5 * s)

	# Subtitle text
	var font := ThemeDB.fallback_font
	if font != null:
		var text_size := font.get_string_size(_subtitle, HORIZONTAL_ALIGNMENT_CENTER, -1, 16)
		draw_string(font, Vector2((size.x - text_size.x) * 0.5, center.y + 104.0 * s), _subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, crimson)
