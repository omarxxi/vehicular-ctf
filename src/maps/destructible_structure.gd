class_name DestructibleStructure
extends StaticBody3D
## Destructible map structure (walls, bridges, vault doors, command cores, turrets).
## Applies structure_damage_multiplier, disables collision at 0 HP, and emits GameEvents.

signal damaged(structure: DestructibleStructure, amount: float, remaining_hp: int)
signal destroyed(structure: DestructibleStructure)

@export var structure_id: StringName = &""
@export var structure_type: StringName = &"wall_destructible"
@export var team_id: int = DataTypes.TEAM_NEUTRAL
@export var hp_max: int = 200
@export var repairable: bool = false
@export var is_invulnerable: bool = false

var hp: int = 200
var is_destroyed: bool = false
var _hp_exact: float = 200.0


func _ready() -> void:
	if hp_max <= 0:
		hp_max = 1
	if not is_destroyed and _hp_exact == 200.0 and hp_max != 200:
		hp = hp_max
		_hp_exact = float(hp_max)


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


func take_damage(base_damage: float, attacker: Object = null) -> float:
	var multiplier: float = 1.0
	if attacker != null:
		var mult_val: Variant = attacker.get("structure_damage_multiplier")
		if mult_val is float or mult_val is int:
			multiplier = float(mult_val)
	return apply_damage(base_damage, multiplier, attacker)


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
	damaged.emit(self, effective_damage, hp)

	var events: Node = _get_game_events()
	if hp <= 0:
		_destroy()
	elif events != null:
		events.sfx_requested.emit(&"impact_heavy", global_position, true)

	return effective_damage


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

	destroyed.emit(self)

	var events: Node = _get_game_events()
	if events != null:
		events.structure_destroyed.emit(structure_id, structure_type, team_id, global_position)
		events.sfx_requested.emit(&"explosion_large", global_position, true)


func _get_game_events() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameEvents")
