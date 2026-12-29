class_name DebrisPool
extends Node3D

const ThemeFactory = preload("res://scripts/theme_factory.gd")

## Fixed allocation pool: no runtime body allocation during a crash and no
## queue_free churn during repeated restarts. Inactive bodies stay hidden.

var bodies: Array[RigidBody3D] = []
var meshes: Array[MeshInstance3D] = []
var shapes: Array[BoxShape3D] = []
var materials: Array[StandardMaterial3D] = []
var max_active: int = 36
var simulation_time: float = 0.0
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func setup(pool_size: int = 36) -> void:
	name = "DebrisPool"
	rng.seed = 7319
	max_active = mini(pool_size, 60)
	for i: int in range(max_active):
		var body: RigidBody3D = RigidBody3D.new()
		body.name = "Debris_%02d" % i
		body.mass = 2.0 + float(i % 4)
		body.can_sleep = true
		body.freeze = true
		body.visible = false
		body.collision_layer = 0
		body.collision_mask = 0
		body.add_to_group("crash_body")
		body.add_to_group("replay_body")
		body.set_meta("active", false)
		body.set_meta("spawn_time", 0.0)
		add_child(body)
		var shape: BoxShape3D = BoxShape3D.new()
		var side: float = rng.randf_range(0.22, 0.52)
		shape.size = Vector3(side, side * 0.7, side * 1.2)
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)
		var mesh_instance: MeshInstance3D = ThemeFactory.box(body, "Chunk", shape.size, Vector3.ZERO, ThemeFactory.material(ThemeFactory.STEEL))
		var mat: StandardMaterial3D = mesh_instance.material_override as StandardMaterial3D
		materials.append(mat)
		bodies.append(body)
		meshes.append(mesh_instance)
		shapes.append(shape)


func spawn(at: Vector3, velocity: Vector3, color: Color, large: bool = false) -> RigidBody3D:
	if active_count() >= max_active:
		return null
	for i: int in range(bodies.size()):
		var body: RigidBody3D = bodies[i]
		if bool(body.get_meta("active", false)):
			continue
		var side: float = rng.randf_range(0.28, 0.62) * (1.35 if large else 1.0)
		var size_value: Vector3 = Vector3(side, side * 0.65, side * 1.15)
		shapes[i].size = size_value
		# Reuse the pooled mesh instead of allocating a new resource on every
		# impact. The renderer keeps references to replaced meshes until a
		# later frame, which is especially noticeable during restarts/shutdown.
		var mesh: BoxMesh = meshes[i].mesh as BoxMesh
		if mesh == null:
			mesh = _box_mesh(size_value)
			meshes[i].mesh = mesh
		else:
			mesh.size = size_value
		materials[i].albedo_color = color
		materials[i].emission_enabled = large
		materials[i].emission = color
		materials[i].emission_energy_multiplier = 0.25 if large else 0.0
		body.global_transform = Transform3D(Basis.from_euler(Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))), at)
		body.linear_velocity = velocity
		body.angular_velocity = Vector3(rng.randf_range(-5.0, 5.0), rng.randf_range(-5.0, 5.0), rng.randf_range(-5.0, 5.0))
		body.visible = true
		body.set_meta("active", true)
		body.set_meta("spawn_time", simulation_time)
		# Deferred state changes are safe from body_entered/physics callbacks.
		body.set_deferred("freeze", false)
		body.set_deferred("collision_layer", 1)
		body.set_deferred("collision_mask", 7)
		return body
	return null


func _box_mesh(size_value: Vector3) -> BoxMesh:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size_value
	return mesh


func _physics_process(delta: float) -> void:
	simulation_time += delta
	for body: RigidBody3D in bodies:
		if not bool(body.get_meta("active", false)):
			continue
		var spawn_time: float = float(body.get_meta("spawn_time", simulation_time))
		if simulation_time - spawn_time > 6.0 or body.global_position.y < -4.0:
			deactivate(body)


func deactivate(body: RigidBody3D) -> void:
	body.set_meta("active", false)
	body.visible = false
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.set_deferred("freeze", true)
	body.set_deferred("collision_layer", 0)
	body.set_deferred("collision_mask", 0)


func active_count() -> int:
	var count: int = 0
	for body: RigidBody3D in bodies:
		if bool(body.get_meta("active", false)) and body.visible:
			count += 1
	return count


func deactivate_oldest(amount: int) -> void:
	var remaining: int = amount
	for body: RigidBody3D in bodies:
		if remaining <= 0:
			return
		if bool(body.get_meta("active", false)):
			deactivate(body)
			remaining -= 1


func trim_to_limit() -> void:
	deactivate_oldest(maxi(0, active_count() - max_active))


func reset_pool() -> void:
	for body: RigidBody3D in bodies:
		deactivate(body)
