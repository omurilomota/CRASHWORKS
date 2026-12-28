class_name Obstacle
extends Node3D

const ThemeFactory = preload("res://scripts/theme_factory.gd")

## Five placeable obstacle archetypes plus the fixed target wall. Static props
## break into pooled chunks; dynamic props receive real impulses.

var kind: String = "bricks"
var obstacle_id: int = 0
var world_ref: Node
var destroyed: bool = false
var visual_root: Node3D
var static_collider: StaticBody3D
var dynamic_collider: RigidBody3D
var dynamic_bodies: Array[RigidBody3D] = []
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func setup(p_kind: String, p_position: Vector3, p_world: Node, p_id: int) -> void:
	kind = p_kind
	world_ref = p_world
	obstacle_id = p_id
	position = p_position
	rng.seed = 1200 + p_id * 37
	add_to_group("obstacles")
	add_to_group("replay_prop")
	visual_root = Node3D.new()
	visual_root.name = "Visual"
	add_child(visual_root)
	match kind:
		"bricks":
			_build_bricks()
		"ramp":
			_build_ramp()
		"concrete":
			_build_concrete()
		"boxes":
			_build_boxes()
		"barrel":
			_build_barrel()
		"target":
			_build_target()
		_:
			_build_concrete()


func _make_static_box(size_value: Vector3, box_position: Vector3, color: Color, rotation_value: Vector3 = Vector3.ZERO, with_mesh: bool = true) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Collider_" + kind
	body.position = box_position
	body.rotation = rotation_value
	body.collision_layer = 1
	body.collision_mask = 7
	body.set_meta("obstacle_id", obstacle_id)
	add_child(body)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size_value
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	if with_mesh:
		ThemeFactory.box(body, "SolidMesh", size_value, Vector3.ZERO, ThemeFactory.material(color, 0.1))
	static_collider = body
	return body


func _build_bricks() -> void:
	_make_static_box(Vector3(3.0, 2.4, 0.52), Vector3(0.0, 1.2, 0.0), ThemeFactory.HAZARD, Vector3.ZERO, false)
	for row: int in range(4):
		for column: int in range(4):
			var offset_x: float = (float(column) - 1.5) * 0.74 + (0.36 if row % 2 == 1 else 0.0)
			var color: Color = ThemeFactory.HAZARD if (row + column) % 3 == 0 else ThemeFactory.STEEL.darkened(0.15)
			ThemeFactory.box(visual_root, "Brick", Vector3(0.7, 0.52, 0.5), Vector3(offset_x, 0.32 + float(row) * 0.56, 0.0), ThemeFactory.material(color, 0.05))


func _build_ramp() -> void:
	var angle: float = deg_to_rad(18.0)
	_make_static_box(Vector3(3.0, 0.25, 3.2), Vector3(0.0, 0.48, 0.0), ThemeFactory.AMBER, Vector3(angle, 0.0, 0.0), true)
	for i: int in range(5):
		ThemeFactory.box(visual_root, "RampStripe", Vector3(2.7, 0.035, 0.18), Vector3(0.0, 0.64 + float(i) * 0.17, -1.2 + float(i) * 0.55), ThemeFactory.unshaded_material(ThemeFactory.GRAPHITE, 0.0))


func _build_concrete() -> void:
	_make_static_box(Vector3(3.0, 1.35, 0.65), Vector3(0.0, 0.68, 0.0), ThemeFactory.STEEL.darkened(0.2), Vector3.ZERO, true)
	ThemeFactory.box(visual_root, "ConcreteStripe", Vector3(2.7, 0.16, 0.68), Vector3(0.0, 0.85, 0.0), ThemeFactory.unshaded_material(ThemeFactory.AMBER, 0.15))


func _build_boxes() -> void:
	for i: int in range(3):
		var body: RigidBody3D = _make_dynamic_box(Vector3((float(i % 2) - 0.5) * 0.18, 0.62 + float(i) * 1.18, 0.0), Vector3(1.18, 1.12, 1.18), ThemeFactory.AMBER.darkened(0.08 + float(i) * 0.05))
		ThemeFactory.box(body, "BoxTape", Vector3(1.2, 0.12, 1.2), Vector3(0.0, 0.0, 0.0), ThemeFactory.unshaded_material(ThemeFactory.BONE, 0.0))


func _make_dynamic_box(body_position: Vector3, size_value: Vector3, color: Color) -> RigidBody3D:
	var body: RigidBody3D = RigidBody3D.new()
	body.name = "BoxBody"
	body.position = body_position
	body.mass = 9.0
	body.collision_layer = 1
	body.collision_mask = 7
	body.can_sleep = true
	body.set_meta("obstacle_id", obstacle_id)
	body.add_to_group("crash_body")
	body.add_to_group("replay_body")
	add_child(body)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size_value
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	ThemeFactory.box(body, "BoxMesh", size_value, Vector3.ZERO, ThemeFactory.material(color, 0.05))
	dynamic_bodies.append(body)
	return body


func _build_barrel() -> void:
	var body: RigidBody3D = RigidBody3D.new()
	body.name = "BarrelBody"
	body.position = Vector3(0.0, 0.75, 0.0)
	body.mass = 18.0
	body.collision_layer = 1
	body.collision_mask = 7
	body.can_sleep = true
	body.set_meta("obstacle_id", obstacle_id)
	body.add_to_group("crash_body")
	body.add_to_group("replay_body")
	add_child(body)
	var shape: CylinderShape3D = CylinderShape3D.new()
	shape.radius = 0.46
	shape.height = 1.45
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	ThemeFactory.cylinder(body, "BarrelMesh", 0.46, 1.45, Vector3.ZERO, ThemeFactory.material(ThemeFactory.HAZARD, 0.35))
	ThemeFactory.cylinder(body, "BarrelBand", 0.48, 0.12, Vector3(0.0, 0.35, 0.0), ThemeFactory.unshaded_material(ThemeFactory.AMBER, 0.3))
	dynamic_bodies.append(body)
	dynamic_collider = body


func _build_target() -> void:
	_make_static_box(Vector3(10.0, 5.0, 0.6), Vector3(0.0, 2.5, 0.0), ThemeFactory.GRAPHITE.lightened(0.08), Vector3.ZERO, true)
	for ring: int in range(3):
		var radius: float = 1.65 - float(ring) * 0.48
		var ring_mesh: MeshInstance3D = ThemeFactory.cylinder(visual_root, "TargetRing", radius, 0.035, Vector3(0.0, 2.5, 0.34), ThemeFactory.unshaded_material(ThemeFactory.AMBER if ring % 2 == 0 else ThemeFactory.CYAN, 0.5))
		ring_mesh.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	ThemeFactory.box(visual_root, "TargetCrossV", Vector3(0.09, 3.4, 0.04), Vector3(0.0, 2.5, 0.38), ThemeFactory.unshaded_material(ThemeFactory.BONE, 0.2))
	ThemeFactory.box(visual_root, "TargetCrossH", Vector3(3.4, 0.09, 0.04), Vector3(0.0, 2.5, 0.38), ThemeFactory.unshaded_material(ThemeFactory.BONE, 0.2))


func receive_impact(speed: float, point: Vector3, direction: Vector3) -> bool:
	if destroyed:
		return false
	var normalized_direction: Vector3 = direction.normalized()
	match kind:
		"bricks", "target":
			if speed >= 8.0:
				_destroy_with_chunks(12 if kind == "target" else 9, point)
				return true
		"concrete":
			if speed >= 13.0:
				_destroy_with_chunks(5, point)
				return true
			if visual_root != null:
				visual_root.rotation.z = deg_to_rad(4.0)
		"boxes":
			for body: RigidBody3D in dynamic_bodies:
				body.apply_central_impulse(normalized_direction * body.mass * speed * 0.16 + Vector3.UP * body.mass * speed * 0.045)
			if speed >= 10.0:
				destroyed = true
				visible = false
				if visual_root != null:
					visual_root.visible = false
				for crate_body: RigidBody3D in dynamic_bodies:
					crate_body.visible = false
					crate_body.set_deferred("freeze", true)
					crate_body.set_deferred("collision_layer", 0)
					crate_body.set_deferred("collision_mask", 0)
				for i: int in range(6):
					var offset: Vector3 = Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(0.3, 1.8), rng.randf_range(-0.8, 0.8))
					var velocity: Vector3 = normalized_direction * speed * 0.12 + Vector3(rng.randf_range(-2.0, 2.0), rng.randf_range(2.0, 5.0), rng.randf_range(-2.0, 2.0))
					world_ref.call("spawn_debris", global_position + offset, velocity, ThemeFactory.AMBER, true)
				return true
		"barrel":
			_explode(point)
			return true
		"ramp":
			return false
	return false


func _destroy_with_chunks(count: int, point: Vector3) -> void:
	destroyed = true
	visible = false
	if visual_root != null:
		visual_root.visible = false
	if static_collider != null and is_instance_valid(static_collider):
		static_collider.visible = false
		static_collider.set_deferred("collision_layer", 0)
		static_collider.set_deferred("collision_mask", 0)
	for i: int in range(count):
		var offset: Vector3 = Vector3(rng.randf_range(-1.4, 1.4), rng.randf_range(0.3, 2.2), rng.randf_range(-0.5, 0.5))
		var velocity: Vector3 = Vector3(rng.randf_range(-4.0, 4.0), rng.randf_range(2.0, 7.0), rng.randf_range(-5.0, 3.0))
		world_ref.call("spawn_debris", global_position + offset, velocity, ThemeFactory.STEEL if i % 3 else ThemeFactory.HAZARD, true)
	if point.distance_to(global_position) < 8.0:
		AudioManager.play_sfx("metal", -3.0, rng.randf_range(0.85, 1.15))


func _explode(point: Vector3) -> void:
	destroyed = true
	visible = false
	if dynamic_collider != null:
		dynamic_collider.visible = false
		dynamic_collider.set_deferred("freeze", true)
		dynamic_collider.set_deferred("collision_layer", 0)
		dynamic_collider.set_deferred("collision_mask", 0)
	world_ref.call("explode_barrel", global_position, dynamic_collider)
	for i: int in range(8):
		var velocity: Vector3 = Vector3(rng.randf_range(-7.0, 7.0), rng.randf_range(3.0, 9.0), rng.randf_range(-7.0, 7.0))
		world_ref.call("spawn_debris", global_position + Vector3(0.0, 0.7, 0.0), velocity, ThemeFactory.HAZARD, true)
	AudioManager.play_sfx("thud", -1.0, 0.72)
	if point.distance_to(global_position) < 10.0:
		AudioManager.play_sfx("metal", -4.0, 1.25)


func release() -> void:
	for body: RigidBody3D in dynamic_bodies:
		if not destroyed or kind == "boxes":
			body.freeze = false


func set_frozen(value: bool) -> void:
	for body: RigidBody3D in dynamic_bodies:
		body.freeze = value


func move_to(new_position: Vector3) -> void:
	position = new_position


func get_center() -> Vector3:
	if not dynamic_bodies.is_empty() and is_instance_valid(dynamic_bodies[0]):
		return dynamic_bodies[0].global_position
	return global_position + Vector3(0.0, 1.0, 0.0)


func is_destroyed() -> bool:
	return destroyed
