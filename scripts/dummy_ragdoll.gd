class_name DummyRagdoll
extends Node3D

const ThemeFactory = preload("res://scripts/theme_factory.gd")
const MeshKit = preload("res://scripts/art/mesh_kit.gd")

## Abstract crash-test robot made only from capsules, spheres and 6DOF joints.
## It contains no human model, face, blood, or gore assets.

var bodies: Array[RigidBody3D] = []
var joints: Array[Generic6DOFJoint3D] = []
var joint_pairs: Array[Dictionary] = []
var torso: RigidBody3D
var chassis: RigidBody3D
var world_ref: Node
var ejected: bool = false
var eject_enabled: bool = false
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func setup(p_chassis: RigidBody3D, p_world: Node) -> void:
	chassis = p_chassis
	world_ref = p_world
	rng.seed = 4401
	torso = _make_capsule("Torso", Vector3(0.0, 1.85, 0.12), 0.34, 1.0, 24.0, true)
	var head: RigidBody3D = _make_sphere("Head", Vector3(0.0, 2.62, 0.12), 0.29, 8.0)
	_make_capsule("ArmL", Vector3(-0.58, 1.82, 0.12), 0.16, 0.72, 7.0, false)
	_make_capsule("ArmR", Vector3(0.58, 1.82, 0.12), 0.16, 0.72, 7.0, false)
	_make_capsule("LegL", Vector3(-0.22, 0.88, 0.12), 0.18, 0.78, 10.0, false)
	_make_capsule("LegR", Vector3(0.22, 0.88, 0.12), 0.18, 0.78, 10.0, false)
	# The arm and leg references are recovered by name for a compact joint graph.
	var arm_l: RigidBody3D = _body_named("ArmL")
	var arm_r: RigidBody3D = _body_named("ArmR")
	var leg_l: RigidBody3D = _body_named("LegL")
	var leg_r: RigidBody3D = _body_named("LegR")
	_add_joint(torso, head, 28.0, false)
	_add_joint(torso, arm_l, 25.0, false)
	_add_joint(torso, arm_r, 25.0, false)
	_add_joint(torso, leg_l, 25.0, false)
	_add_joint(torso, leg_r, 25.0, false)
	_add_joint(torso, chassis, 40.0, true)
	set_frozen(true)




func _body_named(body_name: String) -> RigidBody3D:
	for body: RigidBody3D in bodies:
		if String(body.name) == body_name:
			return body
	return torso


func _make_capsule(body_name: String, body_position: Vector3, radius: float, height: float, mass_value: float, quadrant: bool) -> RigidBody3D:
	var body: RigidBody3D = _new_body(body_name, body_position, mass_value)
	var shape: CapsuleShape3D = CapsuleShape3D.new()
	shape.radius = radius
	shape.height = maxf(height, radius * 2.01)
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	MeshKit.bot_capsule(body, "DummyShell", radius, shape.height, Vector3.ZERO, ThemeFactory.material(ThemeFactory.BONE, 0.05))
	# Exposed mechanical ball joints keep the abstract robot silhouette.
	MeshKit.bot_joint(body, "ShoulderJoint", radius * 0.42, Vector3(0.0, shape.height * 0.34, 0.0))
	MeshKit.bot_joint(body, "HipJoint", radius * 0.42, Vector3(0.0, -shape.height * 0.34, 0.0))
	if quadrant:
		# Black/bone quadrants are the crash-test dummy language, not a face.
		ThemeFactory.box(body, "QuadrantBlack", Vector3(radius * 0.82, radius * 0.82, 0.035), Vector3(-radius * 0.42, 0.08, -radius * 0.92), ThemeFactory.material(ThemeFactory.BLACK, 0.0))
		ThemeFactory.box(body, "QuadrantBone", Vector3(radius * 0.82, radius * 0.82, 0.037), Vector3(radius * 0.42, 0.08, -radius * 0.93), ThemeFactory.material(ThemeFactory.BONE, 0.0))
		ThemeFactory.box(body, "ChestStripe", Vector3(radius * 1.65, 0.07, 0.04), Vector3(0.0, -radius * 0.55, -radius * 0.94), ThemeFactory.unshaded_material(ThemeFactory.AMBER, 0.3))
		MeshKit.serial_label(body, "ROBOT-%02d" % bodies.size(), Vector3(0.0, -radius * 0.15, -radius * 0.98), 0.004)
	return body


func _make_sphere(body_name: String, body_position: Vector3, radius: float, mass_value: float) -> RigidBody3D:
	var body: RigidBody3D = _new_body(body_name, body_position, mass_value)
	var shape: SphereShape3D = SphereShape3D.new()
	shape.radius = radius
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	MeshKit.bot_sphere(body, "HeadShell", radius, Vector3.ZERO, ThemeFactory.material(ThemeFactory.BONE, 0.05))
	ThemeFactory.box(body, "HeadBand", Vector3(radius * 1.7, radius * 0.34, 0.035), Vector3(0.0, 0.02, -radius * 0.94), ThemeFactory.material(ThemeFactory.BLACK, 0.0))
	MeshKit.robot_faceplate(body, "RobotFaceplate", radius, Vector3(0.0, 0.0, -radius * 0.94))
	MeshKit.bot_joint(body, "NeckJoint", radius * 0.38, Vector3(0.0, -radius * 0.92, 0.0))
	MeshKit.serial_label(body, "UNIT-%02d" % bodies.size(), Vector3(0.0, radius * 0.48, -radius * 0.96), 0.004)
	return body


func _new_body(body_name: String, body_position: Vector3, mass_value: float) -> RigidBody3D:
	var body: RigidBody3D = RigidBody3D.new()
	body.name = body_name
	body.position = body_position
	body.mass = mass_value
	body.collision_layer = 4
	body.collision_mask = 1
	body.can_sleep = true
	body.add_to_group("crash_body")
	body.add_to_group("replay_body")
	add_child(body)
	bodies.append(body)
	if body_name == "Torso":
		torso = body
	return body


func _add_joint(body_a: RigidBody3D, body_b: RigidBody3D, threshold: float, anchor: bool) -> void:
	var joint: Generic6DOFJoint3D = ThemeFactory.make_joint(self, body_a, body_b)
	joints.append(joint)
	joint_pairs.append({"joint": joint, "a": body_a, "b": body_b, "threshold": threshold, "anchor": anchor})


func set_frozen(value: bool) -> void:
	for body: RigidBody3D in bodies:
		body.freeze = value


func set_velocity(value: Vector3) -> void:
	for body: RigidBody3D in bodies:
		body.linear_velocity = value


func maybe_eject(speed: float, direction: Vector3) -> bool:
	if not eject_enabled or ejected or speed < 10.0:
		return false
	eject(direction, clampf(speed * 1.1 + 3.0, 8.0, 45.0))
	return true


func eject(direction: Vector3, strength: float) -> void:
	if ejected:
		return
	ejected = true
	for joint: Generic6DOFJoint3D in joints:
		if is_instance_valid(joint):
			joint.queue_free()
	joints.clear()
	joint_pairs.clear()
	for body: RigidBody3D in bodies:
		body.set_deferred("collision_mask", 7)
		var side: Vector3 = Vector3(rng.randf_range(-0.25, 0.25), 0.0, rng.randf_range(-0.25, 0.25))
		var impulse_direction: Vector3 = (direction + side + Vector3.UP * 0.35).normalized()
		body.apply_central_impulse(impulse_direction * body.mass * strength)
	for node: Node in get_tree().get_nodes_in_group("crash_body"):
		if node is RigidBody3D:
			var other_body: RigidBody3D = node
			if other_body.collision_layer == 2:
				other_body.set_deferred("collision_mask", 7)
	if torso != null:
		torso.apply_central_impulse(direction * torso.mass * strength * 0.35)


func _physics_process(_delta: float) -> void:
	if ejected or chassis == null or not is_instance_valid(chassis):
		return
	# Monitor relative velocity at every physics tick; joints have no native
	# break threshold, so detached capsules become free rigid bodies here.
	for i: int in range(joint_pairs.size() - 1, -1, -1):
		var pair: Dictionary = joint_pairs[i]
		var joint: Generic6DOFJoint3D = pair["joint"]
		var body_a: RigidBody3D = pair["a"]
		var body_b: RigidBody3D = pair["b"]
		if not is_instance_valid(joint) or not is_instance_valid(body_a) or not is_instance_valid(body_b):
			joint_pairs.remove_at(i)
			continue
		if bool(pair["anchor"]):
			continue
		var relative_speed: float = (body_a.linear_velocity - body_b.linear_velocity).length()
		if relative_speed > float(pair["threshold"]):
			joint.queue_free()
			joints.erase(joint)
			joint_pairs.remove_at(i)


func is_ejected() -> bool:
	return ejected
