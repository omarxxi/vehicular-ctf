class_name Projectile
extends Area3D
## Clean-room weapon projectile supporting direct-fire rounds, ballistic shells,
## anti-air lead shots, micro-missiles, and Helicopter mine-clearing rounds.
## Strictly decoupled: visual primitive lives under VisualRoot child only.

@export var speed: float = 48.0
@export var damage: float = 15.0
@export var weapon_class: StringName = &"default"
@export var structure_damage_multiplier: float = 1.0
@export var owner_team_id: int = DataTypes.TEAM_NEUTRAL
@export var owner_player_id: int = -1
@export var owner_node_id: int = 0
@export var can_clear_mines: bool = false
@export var max_lifetime: float = 3.0
@export var gravity_scale: float = 0.0
@export var impact_sfx_key: StringName = &"impact_light"

var velocity: Vector3 = Vector3.ZERO
var _elapsed: float = 0.0
var _has_impacted: bool = false


func _ready() -> void:
	_ensure_nodes()
	_configure_collision()
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)


func configure(params: Dictionary) -> void:
	speed = float(params.get("speed", speed))
	damage = float(params.get("damage", damage))
	weapon_class = StringName(str(params.get("weapon_class", String(weapon_class))))
	structure_damage_multiplier = float(params.get("structure_damage_multiplier", structure_damage_multiplier))
	owner_team_id = int(params.get("owner_team_id", owner_team_id))
	owner_player_id = int(params.get("owner_player_id", owner_player_id))
	owner_node_id = int(params.get("owner_node_id", owner_node_id))
	can_clear_mines = bool(params.get("can_clear_mines", can_clear_mines))
	max_lifetime = float(params.get("max_lifetime", max_lifetime))
	gravity_scale = float(params.get("gravity_scale", gravity_scale))
	impact_sfx_key = StringName(str(params.get("impact_sfx_key", String(impact_sfx_key))))

	var direction: Vector3 = params.get("direction", -Vector3.FORWARD)
	if direction.length_squared() < 0.0001:
		direction = Vector3.FORWARD
	velocity = direction.normalized() * speed
	_configure_collision()


func _physics_process(delta: float) -> void:
	if _has_impacted:
		return
	_elapsed += delta
	if _elapsed >= max_lifetime:
		queue_free()
		return
	if gravity_scale > 0.0:
		velocity.y -= 9.8 * gravity_scale * delta
	global_position += velocity * delta


func _ensure_nodes() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var sphere := SphereShape3D.new()
		sphere.radius = 0.25
		col.shape = sphere
		add_child(col)

	if get_node_or_null("VisualRoot") == null:
		var visual_root := Node3D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)
		var mesh_inst := MeshInstance3D.new()
		mesh_inst.name = "ProjectileMesh"
		var mesh := SphereMesh.new()
		mesh.radius = 0.16
		mesh.height = 0.32
		mesh_inst.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = _get_team_color(owner_team_id)
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mesh_inst.material_override = mat
		visual_root.add_child(mesh_inst)


func _configure_collision() -> void:
	collision_layer = 0
	collision_mask = 0
	set_collision_layer_value(DataTypes.LAYER_PROJECTILES, true)
	set_collision_mask_value(DataTypes.LAYER_TERRAIN_GROUND, true)
	set_collision_mask_value(DataTypes.LAYER_WALLS_STRUCTURES, true)
	set_collision_mask_value(DataTypes.LAYER_GROUND_VEHICLES, true)
	set_collision_mask_value(DataTypes.LAYER_AIR_VEHICLES, true)
	set_collision_mask_value(DataTypes.LAYER_WATER_VEHICLES, true)
	if can_clear_mines:
		set_collision_mask_value(DataTypes.LAYER_MINES, true)


func _on_body_entered(body: Node3D) -> void:
	_handle_hit(body)


func _on_area_entered(area: Area3D) -> void:
	_handle_hit(area)


func _handle_hit(target: Node) -> void:
	if _has_impacted or target == null:
		return
	if target.get_instance_id() == owner_node_id:
		return

	# Ignore friendly vehicles/units to prevent self/team-kill in MVP.
	if target.has_method("take_damage") and target.get("team_id") != null and not _is_structure_node(target) and not _is_mine_node(target):
		var target_team: int = int(target.get("team_id"))
		if target_team == owner_team_id and owner_team_id != DataTypes.TEAM_NEUTRAL:
			return
		target.call("take_damage", damage, weapon_class, owner_player_id)
		_impact_and_free()
		return

	# Landmine clearing (restricted to Helicopter rounds where can_clear_mines == true).
	if _is_mine_node(target):
		if not can_clear_mines:
			return
		if target.has_method("try_clear"):
			target.call("try_clear", self)
		elif target.has_method("clear_mine"):
			target.call("clear_mine", owner_player_id)
		elif target.has_method("take_damage"):
			target.call("take_damage", damage, weapon_class, owner_player_id)
		else:
			target.queue_free()
		_impact_and_free()
		return

	# Destructible structures (walls, bridges, turrets, vault doors, command core).
	if target.has_method("take_damage"):
		var effective_damage: float = damage
		if _is_structure_node(target):
			effective_damage = damage * structure_damage_multiplier
		target.call("take_damage", effective_damage, weapon_class, owner_player_id)
		_impact_and_free()
		return

	# Solid terrain or indestructible wall impact.
	_impact_and_free()


func _is_mine_node(target: Node) -> bool:
	if target.is_in_group("landmines"):
		return true
	if target is CollisionObject3D:
		return (target as CollisionObject3D).get_collision_layer_value(DataTypes.LAYER_MINES)
	return false


func _is_structure_node(target: Node) -> bool:
	if target.is_in_group("destructible_structures"):
		return true
	if target is CollisionObject3D:
		return (target as CollisionObject3D).get_collision_layer_value(DataTypes.LAYER_WALLS_STRUCTURES)
	return false


func _impact_and_free() -> void:
	_has_impacted = true
	if is_inside_tree():
		var events: Node = get_node_or_null("/root/GameEvents")
		if events != null and events.has_signal("sfx_requested"):
			events.emit_signal("sfx_requested", impact_sfx_key, global_position, true)
	queue_free()


static func _get_team_color(tid: int) -> Color:
	if tid == DataTypes.TEAM_BLUE:
		return Color(0.25, 0.72, 1.0)
	if tid == DataTypes.TEAM_RED:
		return Color(1.0, 0.35, 0.25)
	return Color(1.0, 0.88, 0.3)
