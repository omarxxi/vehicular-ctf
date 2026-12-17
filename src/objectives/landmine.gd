class_name Landmine
extends Area3D
## Ground landmine deployed by ASV.
## Detonates on enemy ground vehicles; clearable ONLY by units with can_clear_mines == true (Helicopter).

signal detonated(mine: Landmine, victim: Object, damage_dealt: float)
signal cleared(mine: Landmine, clearer: Object)

@export var team_id: int = DataTypes.TEAM_NEUTRAL
@export var owner_unit_id: int = -1
@export var trigger_radius_m: float = 2.5
@export var base_damage: float = 65.0

var is_armed: bool = true
var is_cleared: bool = false
var is_detonated: bool = false


func _ready() -> void:
	collision_layer = 0
	set_collision_layer_value(DataTypes.LAYER_MINES, true)
	collision_mask = 0
	set_collision_mask_value(DataTypes.LAYER_GROUND_VEHICLES, true)
	monitoring = true
	monitorable = true

	if get_node_or_null("TriggerShape") == null:
		var shape_node := CollisionShape3D.new()
		shape_node.name = "TriggerShape"
		var cylinder := CylinderShape3D.new()
		cylinder.radius = trigger_radius_m
		cylinder.height = 1.5
		shape_node.shape = cylinder
		add_child(shape_node)

	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func configure(p_team_id: int, p_owner_unit_id: int = -1) -> void:
	team_id = p_team_id
	owner_unit_id = p_owner_unit_id
	is_armed = true
	is_cleared = false
	is_detonated = false


func can_be_cleared_by(attacker: Object) -> bool:
	if attacker == null or not is_instance_valid(attacker):
		return false
	var flag_val: Variant = attacker.get("can_clear_mines")
	return flag_val is bool and bool(flag_val) == true


func try_clear(attacker: Object) -> bool:
	if is_cleared or is_detonated:
		return false
	if not can_be_cleared_by(attacker):
		return false

	is_cleared = true
	is_armed = false
	_disable_mine()
	cleared.emit(self, attacker)

	var events: Node = _get_game_events()
	if events != null:
		events.sfx_requested.emit(&"mine_cleared", global_position, true)

	if is_inside_tree():
		queue_free()
	return true


func can_detonate_on(target: Object) -> bool:
	if not is_armed or is_cleared or is_detonated:
		return false
	if target == null or not is_instance_valid(target):
		return false

	var target_team: Variant = target.get("team_id")
	if target_team is int and team_id != DataTypes.TEAM_NEUTRAL and int(target_team) == team_id:
		return false

	var raw_domain: Variant = target.get("domain")
	if raw_domain != null and str(raw_domain) != "":
		if StringName(str(raw_domain)) != DataTypes.DOMAIN_GROUND:
			return false

	var target_hp: Variant = target.get("hp")
	if (target_hp is int or target_hp is float) and float(target_hp) <= 0.0:
		return false

	return true


func try_detonate_on(target: Object) -> bool:
	if not can_detonate_on(target):
		return false

	var damage: float = _compute_damage_for(target)
	is_detonated = true
	is_armed = false
	_disable_mine()

	if damage > 0.0:
		if target.has_method("take_damage"):
			target.call("take_damage", damage, self)
		elif target.has_method("apply_damage"):
			target.call("apply_damage", damage, self)

	detonated.emit(self, target, damage)

	var events: Node = _get_game_events()
	if events != null:
		events.sfx_requested.emit(&"explosion_small", global_position, true)

	if is_inside_tree():
		queue_free()
	return true


func _compute_damage_for(target: Object) -> float:
	var raw_armor: Variant = target.get("armor_class")
	var armor: StringName = DataTypes.ARMOR_MEDIUM
	if raw_armor != null and str(raw_armor) != "":
		armor = StringName(str(raw_armor))

	match armor:
		DataTypes.ARMOR_FRAGILE:
			var target_hp: Variant = target.get("hp")
			var hp_f: float = float(target_hp) if (target_hp is int or target_hp is float) else base_damage
			return maxf(base_damage, hp_f)
		DataTypes.ARMOR_HEAVY:
			return 50.0
		DataTypes.ARMOR_LIGHT:
			return 0.0
		_:
			return base_damage


func _on_body_entered(body: Node3D) -> void:
	try_detonate_on(body)


func _disable_mine() -> void:
	collision_layer = 0
	collision_mask = 0
	if is_inside_tree():
		set_deferred("monitoring", false)
		set_deferred("monitorable", false)
	else:
		monitoring = false
		monitorable = false
	var visual_root: Node = get_node_or_null("VisualRoot")
	if visual_root is Node3D:
		(visual_root as Node3D).visible = false


func _get_game_events() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameEvents")
