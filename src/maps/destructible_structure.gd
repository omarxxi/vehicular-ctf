class_name DestructibleStructure
extends StaticBody3D
## Destructible map structure (walls, bridges, vault doors, command cores, turrets).
## Applies structure_damage_multiplier, disables collision at 0 HP, and emits GameEvents.

signal damaged(structure: DestructibleStructure, amount: float, remaining_hp: int)
signal hit_feedback_triggered(structure: DestructibleStructure, remaining_hp: int, hp_ratio: float)
signal destroyed(structure: DestructibleStructure)

@export var structure_id: StringName = &""
@export var structure_type: StringName = &"wall_destructible"
@export var team_id: int = DataTypes.TEAM_NEUTRAL
@export var hp_max: int = 200
@export var repairable: bool = false
@export var is_invulnerable: bool = false

var hp: int = 200
var is_destroyed: bool = false
var last_hit_flash_active: bool = false
var spawned_rubble_mound: Area3D = null
var _hp_exact: float = 200.0
var _hit_flash_timer: float = 0.0


func _ready() -> void:
	if hp_max <= 0:
		hp_max = 1
	if not is_destroyed and _hp_exact == 200.0 and hp_max != 200:
		hp = hp_max
		_hp_exact = float(hp_max)


func _process(delta: float) -> void:
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
		if _hit_flash_timer <= 0.0:
			last_hit_flash_active = false
			_set_hit_flash_visual(false)


func configure(
	p_structure_id: StringName,
	p_structure_type: StringName,
	p_team_id: int,
	p_hp_max: int,
	p_repairable: bool = false
) -> void:
	structure_id = p_structure_id
	structure_type = p_structure_type
	team_id = p_team_id
	hp_max = maxi(1, p_hp_max)
	hp = hp_max
	_hp_exact = float(hp_max)
	repairable = p_repairable
	is_destroyed = false


func get_hp_ratio() -> float:
	if hp_max <= 0:
		return 0.0
	return clampf(float(hp) / float(hp_max), 0.0, 1.0)


func take_damage(base_damage: float, attacker_or_weapon: Variant = null, _killer_id: int = -1) -> float:
	var multiplier: float = 1.0
	var attacker_obj: Object = null
	if attacker_or_weapon is Object:
		attacker_obj = attacker_or_weapon as Object
		var mult_val: Variant = attacker_obj.get("structure_damage_multiplier")
		if mult_val is float or mult_val is int:
			multiplier = float(mult_val)
	return apply_damage(base_damage, multiplier, attacker_obj)


func apply_damage(
	base_damage: float,
	structure_damage_multiplier: float = 1.0,
	_attacker: Object = null
) -> float:
	if is_destroyed or is_invulnerable or base_damage <= 0.0:
		return 0.0

	var effective_damage: float = base_damage * maxf(0.0, structure_damage_multiplier)
	if effective_damage <= 0.0:
		return 0.0

	_hp_exact = maxf(0.0, _hp_exact - effective_damage)
	hp = 0 if _hp_exact <= 0.0 else int(ceili(_hp_exact))
	last_hit_flash_active = true
	_hit_flash_timer = 0.14
	_set_hit_flash_visual(true)
	damaged.emit(self, effective_damage, hp)
	hit_feedback_triggered.emit(self, hp, get_hp_ratio())

	var events: Node = _get_game_events()
	if hp <= 0:
		_destroy()
	elif events != null:
		events.sfx_requested.emit(&"impact_heavy", global_position, true)

	return effective_damage


func _set_hit_flash_visual(flashing: bool) -> void:
	var vr: Node = get_node_or_null("VisualRoot")
	if vr == null:
		return
	for child: Node in vr.get_children():
		if child is CSGBox3D and child.name != "HPBarBG" and child.name != "HPBarFill":
			var csg := child as CSGBox3D
			if csg.material is StandardMaterial3D:
				var mat := csg.material as StandardMaterial3D
				mat.emission_enabled = flashing
				if flashing:
					mat.emission = Color(1.0, 0.86, 0.48, 1.0)
					mat.emission_energy_multiplier = 2.2


func _destroy() -> void:
	if is_destroyed:
		return

	is_destroyed = true
	hp = 0
	_hp_exact = 0.0

	collision_layer = 0
	collision_mask = 0
	for child: Node in get_children():
		if child is CollisionShape3D:
			var shape_node: CollisionShape3D = child as CollisionShape3D
			if is_inside_tree():
				shape_node.set_deferred("disabled", true)
			else:
				shape_node.disabled = true

	var visual_root: Node = get_node_or_null("VisualRoot")
	if visual_root is Node3D:
		(visual_root as Node3D).visible = false

	if structure_type in [&"vault_door", &"wall_destructible", &"turret"]:
		_spawn_rubble_mound()

	destroyed.emit(self)

	var events: Node = _get_game_events()
	if events != null:
		events.structure_destroyed.emit(structure_id, structure_type, team_id, global_position)
		events.sfx_requested.emit(&"explosion_large", global_position, true)


## Spawns a low-profile, fully traversable rubble mound (zero solid collision, 0.75x ground speed trim).
func _spawn_rubble_mound() -> void:
	if spawned_rubble_mound != null and is_instance_valid(spawned_rubble_mound):
		return
	var parent_node: Node = get_parent() if get_parent() != null else self
	var mound := Area3D.new()
	mound.name = StringName("RubbleMound_%s" % String(structure_id))
	mound.collision_layer = 0
	mound.set_collision_layer_value(DataTypes.LAYER_TRIGGERS, true)
	mound.collision_mask = 0
	mound.set_collision_mask_value(DataTypes.LAYER_GROUND_VEHICLES, true)
	mound.monitoring = true
	mound.monitorable = false
	mound.add_to_group("rubble_mounds")

	var col := CollisionShape3D.new()
	col.name = "RubbleTriggerShape"
	var cyl := CylinderShape3D.new()
	cyl.radius = 4.2
	cyl.height = 1.6
	col.shape = cyl
	col.position = Vector3(0.0, 0.8, 0.0)
	mound.add_child(col)

	var vr := Node3D.new()
	vr.name = "VisualRoot"
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.30, 0.28, 1.0)
	mat.roughness = 0.92
	var chunk_offsets: Array[Vector3] = [
		Vector3(0.0, 0.22, 0.0),
		Vector3(-1.4, 0.16, 1.1),
		Vector3(1.5, 0.18, -0.9),
		Vector3(0.6, 0.14, 1.4),
	]
	for idx: int in range(chunk_offsets.size()):
		var chunk := CSGBox3D.new()
		chunk.name = "RubbleChunk_%d" % idx
		chunk.size = Vector3(2.8 - idx * 0.35, 0.44 - idx * 0.06, 2.4 - idx * 0.3)
		chunk.position = chunk_offsets[idx]
		chunk.rotation_degrees = Vector3(0.0, float(idx) * 28.0, 0.0)
		chunk.use_collision = false
		chunk.material = mat
		vr.add_child(chunk)
	mound.add_child(vr)

	mound.body_entered.connect(func(body: Node3D) -> void:
		if body is VehicleBase and body.domain == DataTypes.DOMAIN_GROUND:
			body.set("rubble_speed_multiplier", 0.75)
	)
	mound.body_exited.connect(func(body: Node3D) -> void:
		if body is VehicleBase:
			body.set("rubble_speed_multiplier", 1.0)
	)

	parent_node.add_child(mound)
	var base_pos: Vector3 = global_position if is_inside_tree() else position
	mound.global_position = Vector3(base_pos.x, 0.0, base_pos.z)
	spawned_rubble_mound = mound


func _get_game_events() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameEvents")
