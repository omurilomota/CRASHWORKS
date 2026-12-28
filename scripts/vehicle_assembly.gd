class_name VehicleAssembly
extends Node3D

const ThemeFactory = preload("res://scripts/theme_factory.gd")
const DummyRagdoll = preload("res://scripts/dummy_ragdoll.gd")
const CrashMetrics = preload("res://scripts/crash_metrics.gd")

## A chassis rigid body plus jointed panels and wheels. The assembly root is a
## fixed staging transform; physics bodies are siblings under that root.

signal impact_occurred(speed: float, point: Vector3, other: Node)

@export var joint_break_speed: float = 13.0

var chassis: RigidBody3D
var chassis_visual: MeshInstance3D
var cabin_visual: MeshInstance3D
var parts: Array[RigidBody3D] = []
var part_visuals: Dictionary = {}
var part_joints: Dictionary = {}
var spec: Dictionary = {}
var world_ref: Node
var dummy: DummyRagdoll
var previous_velocity: Vector3 = Vector3.ZERO
var launch_velocity: Vector3 = Vector3.ZERO
var peak_g: float = 0.0
var damage_accum: float = 0.0
var last_impact_frame: int = -100
var paint_color: Color = ThemeFactory.AMBER
var rigidity: float = 1.0
var mass_bonus: float = 0.0
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func setup(p_spec: Dictionary, p_world: Node, p_paint: Color, p_start: Vector3, p_angle: float, p_mass_bonus: float, p_rigidity: float) -> void:
	spec = p_spec.duplicate(true)
	world_ref = p_world
	paint_color = p_paint
	mass_bonus = p_mass_bonus
	rigidity = p_rigidity
	position = p_start
	rotation = Vector3(deg_to_rad(p_angle), 0.0, 0.0)
	rng.seed = 991
	_build_chassis()
	_build_parts()
	set_frozen(true)


func _build_chassis() -> void:
	chassis = RigidBody3D.new()
	chassis.name = "Chassis"
	chassis.position = Vector3(0.0, 1.0, 0.0)
	chassis.mass = maxf(1.0, float(spec.get("mass", 1000.0)) + mass_bonus)
	chassis.collision_layer = 2
	chassis.collision_mask = 1
	chassis.contact_monitor = true
	chassis.max_contacts_reported = 12
	chassis.can_sleep = true
	chassis.add_to_group("crash_body")
	chassis.add_to_group("replay_body")
	add_child(chassis)
	var size_value: Vector3 = spec.get("size", Vector3(1.9, 0.65, 3.4))
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size_value
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	chassis.add_child(collision)
	chassis_visual = ThemeFactory.box(chassis, "PaintedChassis", size_value, Vector3.ZERO, ThemeFactory.material(paint_color, 0.35))
	cabin_visual = ThemeFactory.box(chassis, "Cabin", Vector3(1.45, 0.62, 1.35), Vector3(0.0, 0.58, 0.12), ThemeFactory.material(paint_color.darkened(0.12), 0.25))
	ThemeFactory.box(chassis, "Windshield", Vector3(1.18, 0.34, 0.055), Vector3(0.0, 0.65, -0.58), ThemeFactory.unshaded_material(ThemeFactory.CYAN, 0.35))
	ThemeFactory.box(chassis, "FrontBumper", Vector3(2.02, 0.18, 0.18), Vector3(0.0, -0.18, -1.72), ThemeFactory.material(ThemeFactory.STEEL, 0.65))
	ThemeFactory.box(chassis, "RearBumper", Vector3(2.02, 0.18, 0.18), Vector3(0.0, -0.18, 1.72), ThemeFactory.material(ThemeFactory.STEEL, 0.65))
	chassis.body_entered.connect(Callable(self, "_on_chassis_body_entered"))


func _build_parts() -> void:
	_make_part("Hood", Vector3(0.0, 1.25, -1.28), Vector3(1.72, 0.24, 0.82), false, true)
	_make_part("Trunk", Vector3(0.0, 1.25, 1.28), Vector3(1.72, 0.24, 0.82), false, true)
	_make_part("LeftDoor", Vector3(-1.0, 1.0, 0.0), Vector3(0.18, 0.68, 1.42), false, true)
	_make_part("RightDoor", Vector3(1.0, 1.0, 0.0), Vector3(0.18, 0.68, 1.42), false, true)
	_make_part("WheelFL", Vector3(-1.03, 0.46, -1.08), Vector3(0.76, 0.26, 0.76), true, false)
	_make_part("WheelFR", Vector3(1.03, 0.46, -1.08), Vector3(0.76, 0.26, 0.76), true, false)
	_make_part("WheelRL", Vector3(-1.03, 0.46, 1.08), Vector3(0.76, 0.26, 0.76), true, false)
	_make_part("WheelRR", Vector3(1.03, 0.46, 1.08), Vector3(0.76, 0.26, 0.76), true, false)


func _make_part(part_name: String, part_position: Vector3, size_value: Vector3, wheel: bool, painted: bool) -> void:
	var part: RigidBody3D = RigidBody3D.new()
	part.name = part_name
	part.position = part_position
	part.mass = maxf(8.0, float(spec.get("mass", 1000.0)) * (0.055 if wheel else 0.035))
	part.collision_layer = 2
	part.collision_mask = 1
	part.can_sleep = true
	part.add_to_group("crash_body")
	part.add_to_group("replay_body")
	part.set_meta("broken", false)
	part.set_meta("painted", painted)
	add_child(part)
	var mesh_instance: MeshInstance3D
	if wheel:
		var cylinder_shape: CylinderShape3D = CylinderShape3D.new()
		cylinder_shape.radius = size_value.x * 0.5
		cylinder_shape.height = size_value.y
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = cylinder_shape
		part.add_child(collision)
		part.rotation = Vector3(0.0, 0.0, PI * 0.5)
		mesh_instance = ThemeFactory.cylinder(part, "WheelMesh", size_value.x * 0.5, size_value.y, Vector3.ZERO, ThemeFactory.material(ThemeFactory.BLACK, 0.45))
	else:
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = size_value
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = shape
		part.add_child(collision)
		mesh_instance = ThemeFactory.box(part, "PanelMesh", size_value, Vector3.ZERO, ThemeFactory.material(paint_color if painted else ThemeFactory.STEEL, 0.35))
	part_visuals[part.get_instance_id()] = mesh_instance
	parts.append(part)
	var joint: Generic6DOFJoint3D = ThemeFactory.make_joint(self, chassis, part)
	part_joints[part.get_instance_id()] = joint


func set_frozen(value: bool) -> void:
	if chassis != null:
		chassis.freeze = value
	for part: RigidBody3D in parts:
		part.freeze = value
	if dummy != null and is_instance_valid(dummy):
		dummy.set_frozen(value)


func launch(speed: float) -> void:
	set_frozen(false)
	var direction: Vector3 = (global_transform.basis * Vector3(0.0, 0.0, -1.0)).normalized()
	launch_velocity = direction * speed
	chassis.linear_velocity = launch_velocity
	previous_velocity = launch_velocity
	for part: RigidBody3D in parts:
		part.linear_velocity = launch_velocity
		part.angular_velocity = Vector3(0.0, 0.0, -speed * 0.35 if String(part.name).begins_with("Wheel") else 0.0)
	if dummy != null and is_instance_valid(dummy):
		dummy.set_velocity(launch_velocity)


func _physics_process(_delta: float) -> void:
	if chassis == null or not is_instance_valid(chassis):
		return
	var current_velocity: Vector3 = chassis.linear_velocity
	var delta_v: float = (previous_velocity - current_velocity).length()
	var dt: float = get_physics_process_delta_time()
	if dt > 0.0 and delta_v > 0.25:
		peak_g = maxf(peak_g, CrashMetrics.peak_g(delta_v, dt))
	previous_velocity = current_velocity


func _on_chassis_body_entered(other: Node) -> void:
	if other == null or other == chassis or not is_instance_valid(other):
		return
	if other.has_meta("floor"):
		return
	var speed: float = previous_velocity.length()
	if speed < 3.0:
		return
	if Engine.get_physics_frames() - last_impact_frame < 4:
		return
	last_impact_frame = Engine.get_physics_frames()
	var collision_delta_v: float = (previous_velocity - chassis.linear_velocity).length()
	peak_g = maxf(peak_g, CrashMetrics.peak_g(collision_delta_v, get_physics_process_delta_time()))
	impact_occurred.emit(speed, chassis.global_position, other)


func crumple(amount: float) -> void:
	damage_accum += maxf(amount, 0.0)
	var depth: float = CrashMetrics.crush_depth(damage_accum, chassis.mass)
	chassis_visual.scale = Vector3(1.0 + depth * 0.22, maxf(0.42, 1.0 - depth * 0.55), maxf(0.32, 1.0 - depth))
	chassis_visual.position = Vector3(0.0, -depth * 0.12, depth * 0.22)
	cabin_visual.scale = Vector3(1.0 - depth * 0.12, maxf(0.55, 1.0 - depth * 0.25), 1.0 - depth * 0.18)
	for part: RigidBody3D in parts:
		var id: int = part.get_instance_id()
		if not part_visuals.has(id):
			continue
		var visual: MeshInstance3D = part_visuals[id]
		visual.scale = Vector3(1.0, maxf(0.55, 1.0 - depth * 0.4), maxf(0.42, 1.0 - depth * 0.65))


func break_parts(speed: float, amount: float) -> int:
	if speed < joint_break_speed:
		return 0
	rng.seed = int(speed * 100.0) + parts.size() * 17 + int(amount)
	var broken: int = 0
	for i: int in range(parts.size()):
		var part: RigidBody3D = parts[i]
		if bool(part.get_meta("broken", false)):
			continue
		var chance: float = clampf((speed - joint_break_speed) / 28.0 + amount / 2400.0, 0.04, 0.88)
		if rng.randf() > chance:
			continue
		_break_one_part(part)
		broken += 1
	if broken == 0 and speed > 22.0:
		for part: RigidBody3D in parts:
			if not bool(part.get_meta("broken", false)):
				_break_one_part(part)
				broken = 1
				break
	return broken


func _break_one_part(part: RigidBody3D) -> void:
	var id: int = part.get_instance_id()
	part.set_meta("broken", true)
	if part_joints.has(id):
		var joint: Generic6DOFJoint3D = part_joints[id]
		if is_instance_valid(joint):
			joint.queue_free()
		part_joints.erase(id)
	var direction: Vector3 = (part.global_position - chassis.global_position).normalized()
	if direction.length_squared() < 0.01:
		direction = Vector3.UP
	part.apply_central_impulse(direction * part.mass * previous_velocity.length() * 0.18 + Vector3.UP * part.mass * 2.0)
	if part_visuals.has(id):
		var visual: MeshInstance3D = part_visuals[id]
		var mat: StandardMaterial3D = visual.material_override as StandardMaterial3D
		if mat != null:
			mat.albedo_color = mat.albedo_color.darkened(0.28)


func set_paint_color(value: Color) -> void:
	paint_color = value
	if chassis_visual != null:
		var chassis_mat: StandardMaterial3D = chassis_visual.material_override as StandardMaterial3D
		if chassis_mat != null:
			chassis_mat.albedo_color = value
	if cabin_visual != null:
		var cabin_mat: StandardMaterial3D = cabin_visual.material_override as StandardMaterial3D
		if cabin_mat != null:
			cabin_mat.albedo_color = value.darkened(0.12)
	for part: RigidBody3D in parts:
		if not bool(part.get_meta("painted", false)) or not part_visuals.has(part.get_instance_id()):
			continue
		var visual: MeshInstance3D = part_visuals[part.get_instance_id()]
		var mat: StandardMaterial3D = visual.material_override as StandardMaterial3D
		if mat != null:
			mat.albedo_color = value


func set_upgrade_values(p_mass_bonus: float, p_rigidity: float) -> void:
	mass_bonus = p_mass_bonus
	rigidity = p_rigidity
	if chassis != null:
		chassis.mass = maxf(1.0, float(spec.get("mass", 1000.0)) + mass_bonus)


func set_ejector_enabled(value: bool) -> void:
	if dummy != null and is_instance_valid(dummy):
		dummy.eject_enabled = value


func get_speed_kmh() -> float:
	return chassis.linear_velocity.length() * 3.6 if chassis != null else 0.0


func get_pieces_lost() -> int:
	var count: int = 0
	for part: RigidBody3D in parts:
		if bool(part.get_meta("broken", false)):
			count += 1
	return count


func get_forward() -> Vector3:
	return (global_transform.basis * Vector3(0.0, 0.0, -1.0)).normalized()
