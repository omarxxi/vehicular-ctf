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
@export var homing_turn_rate_deg: float = 185.0

var owner_node: Node = null
var homing_target: Node3D = null
var velocity: Vector3 = Vector3.ZERO
var _elapsed: float = 0.0
var _has_impacted: bool = false
var _configured: bool = false


func _ready() -> void:
	add_to_group("projectiles")
	_ensure_nodes()
	_configure_collision()
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)
	monitoring = _configured
	monitorable = false


func configure(params: Dictionary) -> void:
	speed = float(params.get("speed", speed))
	damage = float(params.get("damage", damage))
	weapon_class = StringName(str(params.get("weapon_class", String(weapon_class))))
	structure_damage_multiplier = float(params.get("structure_damage_multiplier", structure_damage_multiplier))
	owner_team_id = int(params.get("owner_team_id", owner_team_id))
	owner_player_id = int(params.get("owner_player_id", owner_player_id))
	owner_node_id = int(params.get("owner_node_id", owner_node_id))
	var raw_owner: Variant = params.get("owner_node", null)
	if raw_owner is Node:
		owner_node = raw_owner as Node
		if owner_node_id == 0:
			owner_node_id = owner_node.get_instance_id()
	var raw_homing: Variant = params.get("homing_target", null)
	if raw_homing is Node3D and is_instance_valid(raw_homing):
		homing_target = raw_homing as Node3D
	else:
		homing_target = null
	homing_turn_rate_deg = float(params.get("homing_turn_rate_deg", homing_turn_rate_deg))
	can_clear_mines = bool(params.get("can_clear_mines", can_clear_mines))
	max_lifetime = clampf(float(params.get("max_lifetime", max_lifetime)), 0.1, 3.0)
	gravity_scale = float(params.get("gravity_scale", gravity_scale))
	impact_sfx_key = StringName(str(params.get("impact_sfx_key", String(impact_sfx_key))))

	var direction: Vector3 = params.get("direction", -Vector3.FORWARD)
	if direction.length_squared() < 0.0001:
		direction = Vector3.FORWARD
	velocity = direction.normalized() * speed
	_configured = true
	_configure_collision()
	monitoring = true
	monitorable = false
	_rebuild_visuals()
	_align_to_velocity()


func _physics_process(delta: float) -> void:
	# Hard failsafe: increment lifetime UNCONDITIONALLY before any early return so no bullet can ever persist
	_elapsed += delta
	if _elapsed >= clampf(max_lifetime, 0.1, 3.0):
		queue_free()
		return
	if _has_impacted or not _configured:
		return

	# Optional homing steering for Tier-2 AA missiles (smoothly curves toward airborne target)
	if homing_target != null:
		if not is_instance_valid(homing_target) or bool(homing_target.get("is_destroyed")):
			homing_target = null
		else:
			var to_target: Vector3 = (homing_target.global_position + Vector3(0.0, 0.4, 0.0)) - global_position
			if to_target.length_squared() > 0.001 and velocity.length_squared() > 0.001:
				var cur_dir: Vector3 = velocity.normalized()
				var desired_dir: Vector3 = to_target.normalized()
				var angle: float = cur_dir.angle_to(desired_dir)
				var max_turn: float = deg_to_rad(homing_turn_rate_deg) * delta
				if angle <= max_turn or angle < 0.0001:
					velocity = desired_dir * speed
				else:
					var axis: Vector3 = cur_dir.cross(desired_dir)
					if axis.length_squared() > 0.00001:
						velocity = cur_dir.rotated(axis.normalized(), max_turn).normalized() * speed
		if fmod(_elapsed, 0.05) < delta and get_parent() != null:
			_spawn_missile_smoke_puff(global_position)

	if gravity_scale > 0.0:
		velocity.y -= 9.8 * gravity_scale * delta
	var prev_pos: Vector3 = global_position
	var next_pos: Vector3 = prev_pos + velocity * delta

	# Swept raycast step prevents high-speed rounds from tunneling through thin walls or fast vehicles
	if is_inside_tree() and get_world_3d() != null and prev_pos.distance_squared_to(next_pos) > 0.0001:
		var dss: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		if dss != null:
			var query := PhysicsRayQueryParameters3D.create(prev_pos, next_pos, collision_mask)
			query.collide_with_areas = can_clear_mines
			query.collide_with_bodies = true
			var exclude_rids: Array[RID] = [get_rid()]
			if owner_node is CollisionObject3D and is_instance_valid(owner_node):
				exclude_rids.append((owner_node as CollisionObject3D).get_rid())
			query.exclude = exclude_rids
			var hit: Dictionary = dss.intersect_ray(query)
			if not hit.is_empty():
				var collider: Variant = hit.get("collider", null)
				if collider is Node and is_valid_target(collider as Node):
					global_position = hit.get("position", next_pos)
					_handle_hit(collider as Node)
					return

	global_position = next_pos
	_align_to_velocity()


func _align_to_velocity() -> void:
	if velocity.length_squared() > 0.01 and is_inside_tree():
		var target_pt: Vector3 = global_position + velocity.normalized()
		if absf(velocity.normalized().dot(Vector3.UP)) < 0.99:
			look_at(target_pt, Vector3.UP)


func _ensure_nodes() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var sphere := SphereShape3D.new()
		sphere.radius = 0.35
		col.shape = sphere
		add_child(col)

	if get_node_or_null("VisualRoot") == null:
		var visual_root := Node3D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)
		_populate_tracer_visuals(visual_root)


func _rebuild_visuals() -> void:
	var visual_root: Node3D = get_node_or_null("VisualRoot") as Node3D
	if visual_root == null:
		return
	for child: Node in visual_root.get_children():
		child.queue_free()
	_populate_tracer_visuals(visual_root)


func _populate_tracer_visuals(visual_root: Node3D) -> void:
	var core_radius: float = 0.24
	var trail_len: float = 2.4
	var trail_width: float = 0.16
	var core_color: Color = Color(1.0, 0.95, 0.65, 1.0)
	var trail_color: Color = _get_weapon_tracer_color(weapon_class, owner_team_id)

	match weapon_class:
		&"tank_cannon", &"turret_ap":
			core_radius = 0.36
			trail_len = 3.8
			trail_width = 0.28
		&"asv_mortar", &"breacher":
			core_radius = 0.44
			trail_len = 4.2
			trail_width = 0.34
		&"micro_missile", &"turret_aa_missile":
			core_radius = 0.34
			trail_len = 3.8
			trail_width = 0.26
		&"autocannon":
			core_radius = 0.22
			trail_len = 2.6
			trail_width = 0.16
		_:
			core_radius = 0.20
			trail_len = 2.2
			trail_width = 0.14

	var core_inst := MeshInstance3D.new()
	core_inst.name = "ProjectileCore"
	var core_mesh := SphereMesh.new()
	core_mesh.radius = core_radius
	core_mesh.height = core_radius * 2.0
	core_inst.mesh = core_mesh
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = core_color
	core_mat.emission_enabled = true
	core_mat.emission = core_color
	core_mat.emission_energy_multiplier = 3.5
	core_inst.material_override = core_mat
	visual_root.add_child(core_inst)

	# Elongated glowing tracer ribbon overlapping the core so it reads as one continuous round
	var trail_inst := MeshInstance3D.new()
	trail_inst.name = "TracerRibbon"
	var trail_mesh := BoxMesh.new()
	trail_mesh.size = Vector3(trail_width, trail_width, trail_len)
	trail_inst.mesh = trail_mesh
	trail_inst.position = Vector3(0.0, 0.0, trail_len * 0.40)
	var trail_mat := StandardMaterial3D.new()
	trail_mat.albedo_color = Color(trail_color.r, trail_color.g, trail_color.b, 0.85)
	trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat.emission_enabled = true
	trail_mat.emission = trail_color
	trail_mat.emission_energy_multiplier = 2.8
	trail_inst.material_override = trail_mat
	visual_root.add_child(trail_inst)


func _configure_collision() -> void:
	collision_layer = 0
	collision_mask = 0
	set_collision_layer_value(DataTypes.LAYER_PROJECTILES, true)
	# Flat-plane projectiles ignore terrain ground / water surface so firing across bridges never clips seams.
	# Only downward-angled air-to-ground or ballistic rounds collide with ground/water.
	var hits_ground: bool = gravity_scale > 0.0 or (velocity.length_squared() > 0.01 and velocity.normalized().y < -0.12)
	set_collision_mask_value(DataTypes.LAYER_TERRAIN_GROUND, hits_ground)
	set_collision_mask_value(DataTypes.LAYER_WATER_SURFACE, hits_ground)
	set_collision_mask_value(DataTypes.LAYER_WALLS_STRUCTURES, true)
	set_collision_mask_value(DataTypes.LAYER_GROUND_VEHICLES, true)
	set_collision_mask_value(DataTypes.LAYER_AIR_VEHICLES, true)
	set_collision_mask_value(DataTypes.LAYER_WATER_VEHICLES, true)
	if can_clear_mines:
		set_collision_mask_value(DataTypes.LAYER_MINES, true)


## Returns true only if target is a valid physical hit (never shooter, shooter children,
## non-solid trigger Area3Ds such as ResupplyBay/CaptureNode/MineScannerArea, or allied units/structures).
func is_valid_target(target: Node) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if target == self:
		return false
	if owner_node_id != 0 and target.get_instance_id() == owner_node_id:
		return false
	if owner_node != null and is_instance_valid(owner_node):
		if target == owner_node or owner_node.is_ancestor_of(target):
			return false

	# Ignore other projectiles
	if target is Projectile:
		return false

	# Ignore elevation ramp colliders so cross-elevation shots never clip ramp surfaces
	if target.is_in_group("elevation_ramps"):
		return false

	# Non-solid trigger Area3Ds (ResupplyBay, CaptureNode, FlagController, MineScannerArea, InteractionArea, DetectionArea)
	# must NEVER detonate projectiles; only Landmine Area3Ds can be hit (and only when can_clear_mines == true).
	if target is Area3D:
		if not _is_mine_node(target):
			return false
		return can_clear_mines

	# Ignore friendly vehicles AND friendly destructible structures (Flag Building, Command Core, allied turrets/towers)
	var receiver: Node = _resolve_damage_receiver(target)
	if _is_friendly_target(receiver):
		return false

	return true


func _is_friendly_target(receiver: Node) -> bool:
	if receiver == null or not is_instance_valid(receiver):
		return false
	if owner_team_id == DataTypes.TEAM_NEUTRAL:
		return false
	var team_val: Variant = receiver.get("team_id")
	if team_val == null:
		team_val = receiver.get("owner_team_id")
	if team_val is int and int(team_val) == owner_team_id:
		return true
	return false


func _resolve_damage_receiver(target: Node) -> Node:
	if target != null and not target.has_method("take_damage") and target.has_meta("damage_target"):
		var fwd: Variant = target.get_meta("damage_target")
		if fwd is Node and is_instance_valid(fwd):
			return fwd as Node
	return target


func _on_body_entered(body: Node3D) -> void:
	_handle_hit(body)


func _on_area_entered(area: Area3D) -> void:
	_handle_hit(area)


func _handle_hit(target: Node) -> void:
	if _has_impacted or not _configured:
		return
	if not is_valid_target(target):
		return

	# Landmine clearing (restricted to Helicopter rounds where can_clear_mines == true).
	if _is_mine_node(target):
		if target.has_method("try_clear"):
			target.call("try_clear", self)
		elif target.has_method("clear_mine"):
			target.call("clear_mine", owner_player_id)
		elif target.has_method("take_damage"):
			target.call("take_damage", damage, weapon_class, owner_player_id)
		else:
			target.queue_free()
		_impact_and_free(false)
		return

	var receiver: Node = _resolve_damage_receiver(target)
	# Explicit secondary friendly-fire guard right before take_damage()
	if _is_friendly_target(receiver):
		return

	# Enemy vehicles/units (applies weapon-vs-target damage matrix inside VehicleBase.take_damage)
	if receiver.has_method("take_damage") and not _is_structure_node(target):
		receiver.call("take_damage", damage, weapon_class, owner_player_id)
		_impact_and_free(false)
		return

	# Destructible structures (Flag Buildings, walls, bridges, turrets, Tier 1 towers, command core).
	if receiver.has_method("take_damage"):
		var effective_damage: float = damage * structure_damage_multiplier
		receiver.call("take_damage", effective_damage, weapon_class, owner_player_id)
		_impact_and_free(false)
		return

	# Water splash vs solid terrain impact
	var hit_water: bool = false
	if target is CollisionObject3D:
		hit_water = (target as CollisionObject3D).get_collision_layer_value(DataTypes.LAYER_WATER_SURFACE)
	_impact_and_free(hit_water)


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


func _impact_and_free(is_water: bool = false) -> void:
	_has_impacted = true
	if is_inside_tree():
		_spawn_impact_burst(is_water)
		var events: Node = get_node_or_null("/root/GameEvents")
		if events != null and events.has_signal("sfx_requested"):
			events.emit_signal("sfx_requested", impact_sfx_key, global_position, true)
	queue_free()


func _spawn_impact_burst(is_water: bool) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null or not is_inside_tree():
		return
	var burst := AutoFreeVFX.new()
	burst.name = &"ImpactBurstVFX"
	burst.lifetime_sec = 0.26
	burst.position = global_position

	var scale_mult: float = 1.6 if weapon_class in [&"tank_cannon", &"asv_mortar", &"micro_missile", &"turret_ap", &"turret_aa_missile"] else 0.9
	var flash_col: Color = Color(0.75, 0.92, 1.0, 0.9) if is_water else Color(1.0, 0.62, 0.16, 0.92)
	var puff_col: Color = Color(0.86, 0.95, 1.0, 0.65) if is_water else Color(0.28, 0.26, 0.24, 0.68)

	var ring := MeshInstance3D.new()
	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 1.35 * scale_mult
	ring_mesh.bottom_radius = 1.55 * scale_mult
	ring_mesh.height = 0.14
	ring.mesh = ring_mesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = flash_col
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.emission_enabled = true
	ring_mat.emission = flash_col
	ring_mat.emission_energy_multiplier = 2.8
	ring.material_override = ring_mat
	burst.add_child(ring)

	var core_flash := MeshInstance3D.new()
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.65 * scale_mult
	core_mesh.height = 1.30 * scale_mult
	core_mesh.radial_segments = 8
	core_mesh.rings = 4
	core_flash.mesh = core_mesh
	core_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(1.0, 0.94, 0.72, 0.95)
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.85, 0.45, 1.0)
	core_mat.emission_energy_multiplier = 4.2
	core_flash.material_override = core_mat
	burst.add_child(core_flash)

	var puff := MeshInstance3D.new()
	var puff_mesh := SphereMesh.new()
	puff_mesh.radius = 1.05 * scale_mult
	puff_mesh.height = 2.10 * scale_mult
	puff_mesh.radial_segments = 8
	puff_mesh.rings = 4
	puff.mesh = puff_mesh
	puff.position = Vector3(0.0, 0.55 * scale_mult, 0.0)
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var puff_mat := StandardMaterial3D.new()
	puff_mat.albedo_color = puff_col
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.emission_enabled = not is_water
	puff_mat.emission = Color(0.95, 0.42, 0.10, 1.0)
	puff_mat.emission_energy_multiplier = 1.0
	puff.material_override = puff_mat
	burst.add_child(puff)

	parent_node.add_child(burst)


func _spawn_missile_smoke_puff(world_pos: Vector3) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null or not is_inside_tree():
		return
	var puff_host := AutoFreeVFX.new()
	puff_host.lifetime_sec = 0.28
	puff_host.position = world_pos
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.34
	sph.height = 0.68
	sph.radial_segments = 6
	sph.rings = 3
	mi.mesh = sph
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.76, 0.74, 0.70, 0.48)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	puff_host.add_child(mi)
	parent_node.add_child(puff_host)


static func _get_weapon_tracer_color(w_class: StringName, tid: int) -> Color:
	match w_class:
		&"tank_cannon", &"turret_ap":
			return Color(1.0, 0.72, 0.18, 1.0)
		&"asv_mortar", &"breacher":
			return Color(1.0, 0.36, 0.10, 1.0)
		&"micro_missile", &"turret_aa_missile":
			return Color(1.0, 0.42, 0.14, 1.0)
		_:
			return _get_team_color(tid)


static func _get_team_color(tid: int) -> Color:
	if tid == DataTypes.TEAM_BLUE:
		return Color(0.25, 0.78, 1.0)
	if tid == DataTypes.TEAM_RED:
		return Color(1.0, 0.35, 0.25)
	return Color(1.0, 0.88, 0.3)
