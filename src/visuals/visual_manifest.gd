class_name VisualManifest
extends RefCounted
## Resolves stylized low-poly .tscn visual scenes with automatic .glb override priority
## from res://data/visual_manifest.json and applies PBR faction armor/stripe finishes.

const MANIFEST_PATH: String = "res://data/visual_manifest.json"

static var _cache: Dictionary = {}


static func get_entries() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	if not FileAccess.file_exists(MANIFEST_PATH):
		return {}
	var fh: FileAccess = FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if fh == null:
		return {}
	var parsed: Variant = JSON.parse_string(fh.get_as_text())
	fh.close()
	if parsed is Dictionary:
		var entries: Variant = (parsed as Dictionary).get("entries", {})
		if entries is Dictionary:
			_cache = entries as Dictionary
	return _cache


static func resolve_scene_path(key: StringName) -> String:
	var entries: Dictionary = get_entries()
	var k: String = String(key)
	if not entries.has(k):
		return ""
	var entry: Dictionary = entries[k]
	var glb_path: String = str(entry.get("glb_override", ""))
	if glb_path != "" and ResourceLoader.exists(glb_path):
		return glb_path
	var tscn_path: String = str(entry.get("scene_path", ""))
	if tscn_path != "" and ResourceLoader.exists(tscn_path):
		return tscn_path
	return ""


static func instantiate_visual(key: StringName, team_id: int = DataTypes.TEAM_NEUTRAL) -> Node3D:
	var path: String = resolve_scene_path(key)
	if path == "":
		return null
	var res: Resource = ResourceLoader.load(path)
	if not (res is PackedScene):
		return null
	var inst: Node = (res as PackedScene).instantiate()
	if not (inst is Node3D):
		if inst != null:
			inst.queue_free()
		return null
	apply_team_colors(inst, team_id)
	return inst as Node3D


static func apply_team_colors(root: Node, team_id: int) -> void:
	if root == null:
		return
	var armor_col := Color(0.48, 0.52, 0.56, 1.0)
	var stripe_col := Color(0.88, 0.72, 0.24, 1.0)
	if team_id == DataTypes.TEAM_BLUE:
		armor_col = Color(0.18, 0.42, 0.78, 1.0)
		stripe_col = Color(0.45, 0.80, 1.0, 1.0)
	elif team_id == DataTypes.TEAM_RED:
		armor_col = Color(0.76, 0.20, 0.18, 1.0)
		stripe_col = Color(1.0, 0.56, 0.28, 1.0)

	var armor_mat := StandardMaterial3D.new()
	armor_mat.albedo_color = armor_col
	armor_mat.roughness = 0.72
	armor_mat.metallic = 0.18

	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = stripe_col
	stripe_mat.roughness = 0.45
	stripe_mat.metallic = 0.25

	_apply_recursive(root, armor_mat, stripe_mat)


static func _apply_recursive(node: Node, armor_mat: StandardMaterial3D, stripe_mat: StandardMaterial3D) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if node.is_in_group("team_armor"):
			mi.material_override = armor_mat.duplicate()
		elif node.is_in_group("team_stripe"):
			mi.material_override = stripe_mat.duplicate()
	for child: Node in node.get_children():
		_apply_recursive(child, armor_mat, stripe_mat)
