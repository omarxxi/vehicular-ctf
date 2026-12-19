class_name HudSkinManager
extends RefCounted
## Dota 2-Style Swappable HUD Skin Architecture (Milestone 5 — v0.5.0).
## Loads res://data/hud_skins.json, generates crisp 9-slice StyleBoxTexture panel
## assets (zero blurry stretched edges at 1080p/1440p), and dynamically restyles
## the single canonical MatchHUD without duplicating HUD scenes.

const HUD_SKINS_MANIFEST_PATH: String = "res://data/hud_skins.json"
const MASTER_THEME_PATH: String = "res://ui/themes/master_tactical_theme.tres"

static var _cached_manifest: Dictionary = {}
static var _cached_panel_boxes: Dictionary = {}


static func get_manifest(force_reload: bool = false) -> Dictionary:
	if not force_reload and not _cached_manifest.is_empty():
		return _cached_manifest
	if not FileAccess.file_exists(HUD_SKINS_MANIFEST_PATH):
		return {"schema_version": 1, "skins": []}
	var fh: FileAccess = FileAccess.open(HUD_SKINS_MANIFEST_PATH, FileAccess.READ)
	if fh == null:
		return {"schema_version": 1, "skins": []}
	var parsed: Variant = JSON.parse_string(fh.get_as_text())
	fh.close()
	_cached_manifest = parsed as Dictionary if parsed is Dictionary else {"schema_version": 1, "skins": []}
	return _cached_manifest


static func get_all_skins() -> Array:
	var m: Dictionary = get_manifest()
	var arr: Variant = m.get("skins", [])
	return arr as Array if arr is Array else []


static func get_skin_definition(skin_id: String) -> Dictionary:
	for s_v: Variant in get_all_skins():
		if s_v is Dictionary and str((s_v as Dictionary).get("id", "")) == skin_id:
			return s_v as Dictionary
	var all_s: Array = get_all_skins()
	return all_s[0] as Dictionary if not all_s.is_empty() and all_s[0] is Dictionary else {}


## Builds a crisp 48x48 9-slice ImageTexture + StyleBoxTexture for the requested skin.
## Margins (10px) keep corner brackets and 2px borders razor-sharp at 1080p and 1440p.
static func build_9slice_stylebox(skin_id: String) -> StyleBoxTexture:
	if _cached_panel_boxes.has(skin_id):
		var cached: Variant = _cached_panel_boxes[skin_id]
		if cached is StyleBoxTexture:
			return cached as StyleBoxTexture

	var def: Dictionary = get_skin_definition(skin_id)
	var pal: Dictionary = def.get("palette", {})
	var bg_col: Color = _arr_to_color(pal.get("bg", [0.045, 0.06, 0.08, 0.92]))
	var border_col: Color = _arr_to_color(pal.get("border", [0.34, 0.86, 0.56, 0.85]))
	var corner_col: Color = _arr_to_color(pal.get("corner", [0.95, 0.72, 0.22, 0.95]))

	var sz: int = 48
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(bg_col)

	# 1px crisp outer border + subtle 1px inner bevel
	var inner_col: Color = bg_col.lightened(0.10)
	for x: int in range(sz):
		img.set_pixel(x, 0, border_col)
		img.set_pixel(x, sz - 1, border_col)
		if x > 1 and x < sz - 2:
			img.set_pixel(x, 1, inner_col)
			img.set_pixel(x, sz - 2, inner_col)
	for y: int in range(sz):
		img.set_pixel(0, y, border_col)
		img.set_pixel(sz - 1, y, border_col)
		if y > 1 and y < sz - 2:
			img.set_pixel(1, y, inner_col)
			img.set_pixel(sz - 2, y, inner_col)

	# Crisp tactical corner L-brackets (8px arms, 2px thick)
	var arm: int = 8
	for i: int in range(arm):
		# Top-left
		img.set_pixel(i, 0, corner_col)
		img.set_pixel(i, 1, corner_col)
		img.set_pixel(0, i, corner_col)
		img.set_pixel(1, i, corner_col)
		# Top-right
		img.set_pixel(sz - 1 - i, 0, corner_col)
		img.set_pixel(sz - 1 - i, 1, corner_col)
		img.set_pixel(sz - 1, i, corner_col)
		img.set_pixel(sz - 2, i, corner_col)
		# Bottom-left
		img.set_pixel(i, sz - 1, corner_col)
		img.set_pixel(i, sz - 2, corner_col)
		img.set_pixel(0, sz - 1 - i, corner_col)
		img.set_pixel(1, sz - 1 - i, corner_col)
		# Bottom-right
		img.set_pixel(sz - 1 - i, sz - 1, corner_col)
		img.set_pixel(sz - 1 - i, sz - 2, corner_col)
		img.set_pixel(sz - 1, sz - 1 - i, corner_col)
		img.set_pixel(sz - 2, sz - 1 - i, corner_col)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = 10.0
	sb.texture_margin_top = 10.0
	sb.texture_margin_right = 10.0
	sb.texture_margin_bottom = 10.0
	sb.content_margin_left = 12.0
	sb.content_margin_top = 10.0
	sb.content_margin_right = 12.0
	sb.content_margin_bottom = 10.0
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT

	_cached_panel_boxes[skin_id] = sb
	return sb


static func build_theme_for_skin(skin_id: String) -> Theme:
	var def: Dictionary = get_skin_definition(skin_id)
	var theme_path: String = str(def.get("theme_path", MASTER_THEME_PATH))
	var base_theme: Theme = load(theme_path) as Theme if ResourceLoader.exists(theme_path) else Theme.new()
	var skin_theme: Theme = base_theme.duplicate() as Theme
	var sb: StyleBoxTexture = build_9slice_stylebox(skin_id)
	skin_theme.set_stylebox("panel", "PanelContainer", sb)

	var pal: Dictionary = def.get("palette", {})
	var text_col: Color = _arr_to_color(pal.get("text", [0.88, 0.94, 0.92, 1.0]))
	skin_theme.set_color("font_color", "Label", text_col)
	return skin_theme


static func get_accent_color(skin_id: String) -> Color:
	var def: Dictionary = get_skin_definition(skin_id)
	var pal: Dictionary = def.get("palette", {})
	if pal.has("accent"):
		return _arr_to_color(pal["accent"])
	return Color.from_string(str(def.get("accent_color", "#61E694")), Color(0.38, 0.90, 0.58, 1.0))


## Post-v1.0 cosmetic .pck loader hook (non-gacha, strictly cosmetic).
static func load_cosmetic_skin_pck(pck_path: String) -> bool:
	if pck_path.is_empty() or not FileAccess.file_exists(pck_path):
		return false
	var ok: bool = ProjectSettings.load_resource_pack(pck_path, false)
	if ok:
		_cached_manifest.clear()
		_cached_panel_boxes.clear()
		get_manifest(true)
	return ok


static func _arr_to_color(arr: Variant) -> Color:
	if arr is Array and (arr as Array).size() >= 3:
		var a: Array = arr as Array
		var alpha: float = float(a[3]) if a.size() >= 4 else 1.0
		return Color(float(a[0]), float(a[1]), float(a[2]), alpha)
	return Color.WHITE
