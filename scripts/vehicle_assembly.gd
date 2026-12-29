class_name VehicleAssembly
extends Node3D

const ThemeFactory = preload("res://scripts/theme_factory.gd")
const DummyRagdoll = preload("res://scripts/dummy_ragdoll.gd")
const CrashMetrics = preload("res://scripts/crash_metrics.gd")
const MeshKit = preload("res://scripts/art/mesh_kit.gd")

## A chassis rigid body plus eight jointed panels/wheels. The assembly root is
## a fixed staging transform; physics bodies are siblings under that root.

signal impact_occurred(speed: float, point: Vector3, other: Node)

enum PanelState { INTACT, DENTED, DESTROYED }

@export var joint_break_speed: float = 13.0

var chassis: RigidBody3D
var chassis_visual: MeshInstance3D
var cabin_visual: MeshInstance3D
var roof_decal: MeshInstance3D
var parts: Array[RigidBody3D] = []
var part_visuals: Dictionary = {}
var part_joints: Dictionary = {}
var part_base_meshes: Dictionary = {}
var damage_decals: Dictionary = {}
var panel_damage: Dictionary = {}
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
var run_seed: int = 991
var impact_index: int = 0


func setup(p_spec: Dictionary, p_world: Node, p_paint: Color, p_start: Vector3, p_angle: float, p_mass_bonus: float, p_rigidity: float, p_run_seed: int = 991) -> void:
	spec = p_spec.duplicate(true)
	world_ref = p_world
	paint_color = p_paint
	mass_bonus = p_mass_bonus
	rigidity = p_rigidity
	run_seed = p_run_seed
	position = p_start
	rotation = Vector3(deg_to_rad(p_angle), 0.0, 0.0)
	rng.seed = run_seed
	_build_chassis()
	_build_parts()
	set_frozen(true)
	apply_cosmetics()


func _paint_material(color_value: Color, metallic: float = 0.35) -> StandardMaterial3D:
	return ThemeFactory.material(color_value, metallic)


func _decal_material(texture: Texture2D, color: Color = Color.WHITE) -> StandardMaterial3D:
	var material: StandardMaterial3D = ThemeFactory.unshaded_material(color, 0.15)
	material.albedo_texture = texture
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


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
	var kind: String = str(spec.get("name_key", "buggy"))
	var chassis_material: StandardMaterial3D = _paint_material(paint_color)
	var chassis_mesh: ArrayMesh = MeshKit.bevel_box(size_value, 0.075, chassis_material)
	chassis_visual = MeshKit.mesh_instance(chassis, "PaintedChassis", chassis_mesh)
	chassis_visual.material_override = chassis_material
	part_base_meshes[chassis.get_instance_id()] = chassis_mesh
	var cabin_size: Vector3 = Vector3(1.45, 0.62, 1.35)
	var cabin_at: Vector3 = Vector3(0.0, 0.58, 0.12)
	if kind == "van":
		cabin_size = Vector3(1.72, 1.02, 1.72)
		cabin_at = Vector3(0.0, 0.72, 0.18)
	elif kind == "truck":
		cabin_size = Vector3(1.82, 0.92, 1.32)
		cabin_at = Vector3(0.0, 0.68, -0.72)
	elif kind == "buggy":
		cabin_size = Vector3(1.28, 0.32, 1.12)
		cabin_at = Vector3(0.0, 0.43, 0.18)
	var cabin_material: StandardMaterial3D = _paint_material(paint_color.darkened(0.12), 0.25)
	var cabin_mesh: ArrayMesh = MeshKit.bevel_box(cabin_size, 0.055, cabin_material)
	cabin_visual = MeshKit.mesh_instance(chassis, "Cabin", cabin_mesh, cabin_at)
	cabin_visual.material_override = cabin_material
	part_base_meshes[chassis.get_instance_id()] = chassis_mesh
	_build_silhouette_details(kind, size_value, cabin_size, cabin_at)
	# Front/rear hazard bumpers remain separate from the eight breakable parts.
	for z_sign: float in [-1.0, 1.0]:
		var bumper: BoxMesh = BoxMesh.new()
		bumper.size = Vector3(size_value.x * 1.08, 0.16, 0.18)
		var bumper_mesh: MeshInstance3D = MeshKit.mesh_instance(chassis, "HazardBumper", bumper, Vector3(0.0, -0.18, z_sign * (size_value.z * 0.5 + 0.03)), ThemeFactory.material(ThemeFactory.HAZARD if z_sign < 0.0 else ThemeFactory.STEEL, 0.65))
		bumper_mesh.rotation.z = 0.0
	# Grille, lights, mirrors, exhaust, antenna and wheel arches.
	var front_z: float = -size_value.z * 0.5 - 0.035
	for x: float in [-0.48, -0.24, 0.0, 0.24, 0.48]:
		var grille: BoxMesh = BoxMesh.new()
		grille.size = Vector3(0.055, 0.24, 0.045)
		MeshKit.mesh_instance(chassis, "Grille", grille, Vector3(x * size_value.x * 0.5, 0.02, front_z), ThemeFactory.material(ThemeFactory.BLACK, 0.4))
	for x_sign: float in [-1.0, 1.0]:
		var lamp: BoxMesh = BoxMesh.new()
		lamp.size = Vector3(0.28, 0.16, 0.055)
		MeshKit.mesh_instance(chassis, "Headlamp", lamp, Vector3(x_sign * size_value.x * 0.32, 0.12, front_z - 0.02), ThemeFactory.unshaded_material(ThemeFactory.BONE, 1.1))
		var mirror: BoxMesh = BoxMesh.new()
		mirror.size = Vector3(0.22, 0.14, 0.08)
		MeshKit.mesh_instance(chassis, "Mirror", mirror, Vector3(x_sign * (size_value.x * 0.5 + 0.16), 0.55, -0.35), ThemeFactory.material(ThemeFactory.STEEL, 0.65))
		var arch: CylinderMesh = CylinderMesh.new()
		arch.top_radius = 0.43
		arch.bottom_radius = 0.43
		arch.height = 0.12
		arch.radial_segments = 12
		var arch_mesh: MeshInstance3D = MeshKit.mesh_instance(chassis, "WheelArch", arch, Vector3(x_sign * size_value.x * 0.5, 0.12, -size_value.z * 0.32), ThemeFactory.material(ThemeFactory.BLACK, 0.2))
		arch_mesh.rotation.z = PI * 0.5
	var exhaust: CylinderMesh = CylinderMesh.new()
	exhaust.top_radius = 0.055
	exhaust.bottom_radius = 0.055
	exhaust.height = 0.65
	exhaust.radial_segments = 8
	var exhaust_mesh: MeshInstance3D = MeshKit.mesh_instance(chassis, "Exhaust", exhaust, Vector3(-size_value.x * 0.38, -0.28, size_value.z * 0.42), ThemeFactory.material(ThemeFactory.STEEL, 0.8))
	exhaust_mesh.rotation.x = PI * 0.5
	var antenna: CylinderMesh = CylinderMesh.new()
	antenna.top_radius = 0.012
	antenna.bottom_radius = 0.018
	antenna.height = 0.85
	antenna.radial_segments = 6
	MeshKit.mesh_instance(chassis, "Antenna", antenna, Vector3(size_value.x * 0.38, 1.05, size_value.z * 0.25), ThemeFactory.material(ThemeFactory.STEEL, 0.7))
	var checker: QuadMesh = QuadMesh.new()
	checker.size = Vector2(size_value.x * 0.55, size_value.z * 0.32)
	var checker_mesh: MeshInstance3D = MeshKit.mesh_instance(chassis, "CheckerDecal", checker, Vector3(0.0, size_value.y * 0.5 + 0.012, 0.0), _decal_material(MeshKit.checker_texture()))
	checker_mesh.rotation.x = -PI * 0.5
	MeshKit.serial_label(chassis, "CW-%03d" % (absi(run_seed) % 1000), Vector3(0.0, 0.18, size_value.z * 0.5 + 0.045), 0.005)
	var roof_quad: QuadMesh = QuadMesh.new()
	roof_quad.size = Vector2(size_value.x * 0.42, size_value.z * 0.28)
	roof_decal = MeshKit.mesh_instance(chassis, "RoofNumber", roof_quad, Vector3(0.0, size_value.y * 0.5 + 0.025, 0.0), _decal_material(MeshKit.number_decal(7)))
	roof_decal.rotation.x = -PI * 0.5
	roof_decal.visible = false
	chassis.body_entered.connect(Callable(self, "_on_chassis_body_entered"))


func _build_silhouette_details(kind: String, size_value: Vector3, cabin_size: Vector3, cabin_at: Vector3) -> void:
	if kind == "buggy":
		# Open roll cage: no closed roof, making the light silhouette readable.
		for x_sign: float in [-1.0, 1.0]:
			for z_sign: float in [-1.0, 1.0]:
				var post: BoxMesh = BoxMesh.new()
				post.size = Vector3(0.075, 0.95, 0.075)
				MeshKit.mesh_instance(chassis, "RollCagePost", post, Vector3(x_sign * 0.62, 0.72, z_sign * 0.52 + cabin_at.z), ThemeFactory.material(ThemeFactory.STEEL, 0.7))
		for z_sign: float in [-1.0, 1.0]:
			var rail: BoxMesh = BoxMesh.new()
			rail.size = Vector3(1.32, 0.075, 0.075)
			MeshKit.mesh_instance(chassis, "RollCageRail", rail, Vector3(0.0, 1.18, z_sign * 0.52 + cabin_at.z), ThemeFactory.material(ThemeFactory.STEEL, 0.7))
	elif kind == "van":
		for side: float in [-1.0, 1.0]:
			var line: BoxMesh = BoxMesh.new()
			line.size = Vector3(0.025, 0.055, 1.5)
			MeshKit.mesh_instance(chassis, "DoorLine", line, Vector3(side * (cabin_size.x * 0.5 + 0.015), cabin_at.y, cabin_at.z), ThemeFactory.material(ThemeFactory.BLACK, 0.2))
	elif kind == "truck":
		var bed: BoxMesh = BoxMesh.new()
		bed.size = Vector3(size_value.x * 0.92, 0.42, size_value.z * 0.42)
		MeshKit.mesh_instance(chassis, "CargoBed", bed, Vector3(0.0, 0.42, size_value.z * 0.28), ThemeFactory.material(ThemeFactory.STEEL.darkened(0.2), 0.45))
		for side: float in [-1.0, 1.0]:
			var bed_side: BoxMesh = BoxMesh.new()
			bed_side.size = Vector3(0.09, 0.5, size_value.z * 0.44)
			MeshKit.mesh_instance(chassis, "BedSide", bed_side, Vector3(side * size_value.x * 0.46, 0.55, size_value.z * 0.28), ThemeFactory.material(ThemeFactory.AMBER.darkened(0.15), 0.4))


func _build_parts() -> void:
	var wheel_radius: float = 0.46 if str(spec.get("name_key", "")) == "truck" else 0.38
	_make_part("Hood", Vector3(0.0, 1.25, -1.28), Vector3(1.72, 0.24, 0.82), false, true)
	_make_part("Trunk", Vector3(0.0, 1.25, 1.28), Vector3(1.72, 0.24, 0.82), false, true)
	_make_part("LeftDoor", Vector3(-1.0, 1.0, 0.0), Vector3(0.18, 0.68, 1.42), false, true)
	_make_part("RightDoor", Vector3(1.0, 1.0, 0.0), Vector3(0.18, 0.68, 1.42), false, true)
	_make_part("WheelFL", Vector3(-1.03, wheel_radius, -1.08), Vector3(wheel_radius * 2.0, 0.26, wheel_radius * 2.0), true, false)
	_make_part("WheelFR", Vector3(1.03, wheel_radius, -1.08), Vector3(wheel_radius * 2.0, 0.26, wheel_radius * 2.0), true, false)
	_make_part("WheelRL", Vector3(-1.03, wheel_radius, 1.08), Vector3(wheel_radius * 2.0, 0.26, wheel_radius * 2.0), true, false)
	_make_part("WheelRR", Vector3(1.03, wheel_radius, 1.08), Vector3(wheel_radius * 2.0, 0.26, wheel_radius * 2.0), true, false)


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
	if wheel:
		var cylinder_shape: CylinderShape3D = CylinderShape3D.new()
		cylinder_shape.radius = size_value.x * 0.5
		cylinder_shape.height = size_value.y
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = cylinder_shape
		part.add_child(collision)
		part.rotation = Vector3(0.0, 0.0, PI * 0.5)
		var wheel_root: Node3D = MeshKit.wheel(part, "WheelDetail", size_value.x * 0.5, size_value.y, "glow" if str(spec.get("name_key", "")) == "buggy" else "steel")
		part_visuals[part.get_instance_id()] = wheel_root
	else:
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = size_value
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = shape
		part.add_child(collision)
		var panel_material: StandardMaterial3D = _paint_material(paint_color if painted else ThemeFactory.STEEL, 0.35)
		var panel_mesh: ArrayMesh = MeshKit.chamfered_panel(size_value, 0, panel_material)
		var visual: MeshInstance3D = MeshKit.mesh_instance(part, "PanelMesh", panel_mesh)
		visual.material_override = panel_material
		part_visuals[part.get_instance_id()] = visual
		part_base_meshes[part.get_instance_id()] = panel_mesh
		_make_damage_decal(part)
	parts.append(part)
	var joint: Generic6DOFJoint3D = ThemeFactory.make_joint(self, chassis, part)
	part_joints[part.get_instance_id()] = joint


func _make_damage_decal(part: RigidBody3D) -> void:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.42, 0.42)
	var material: StandardMaterial3D = ThemeFactory.unshaded_material(Color(0.025, 0.02, 0.018, 0.72), 0.0)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var decal: MeshInstance3D = MeshKit.mesh_instance(part, "ScratchSoot", quad, Vector3.ZERO, material)
	decal.visible = false
	damage_decals[part.get_instance_id()] = decal


func set_frozen(value: bool) -> void:
	if chassis != null:
		chassis.freeze = value
	for part: RigidBody3D in parts:
		part.freeze = value
	if dummy != null and is_instance_valid(dummy):
		dummy.set_frozen(value)


func prepare_run(p_run_seed: int = 991) -> void:
	run_seed = p_run_seed
	impact_index = 0
	last_impact_frame = -100
	damage_accum = 0.0
	peak_g = 0.0
	panel_damage.clear()
	for part: RigidBody3D in parts:
		part.set_meta("broken", false)
		if part_base_meshes.has(part.get_instance_id()) and part_visuals.has(part.get_instance_id()):
			var visual: MeshInstance3D = part_visuals[part.get_instance_id()] as MeshInstance3D
			if visual != null:
				visual.mesh = part_base_meshes[part.get_instance_id()] as ArrayMesh
		if damage_decals.has(part.get_instance_id()):
			(damage_decals[part.get_instance_id()] as MeshInstance3D).visible = false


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


func _nearest_part(point: Vector3) -> RigidBody3D:
	var best: RigidBody3D = null
	var best_distance: float = INF
	for part: RigidBody3D in parts:
		if not is_instance_valid(part):
			continue
		var distance: float = part.global_position.distance_squared_to(point)
		if distance < best_distance:
			best_distance = distance
			best = part
	return best


func crumple(amount: float, point: Vector3 = Vector3.ZERO) -> void:
	damage_accum += maxf(amount, 0.0)
	impact_index += 1
	var target: RigidBody3D = _nearest_part(point)
	if target == null:
		return
	var local_point: Vector3 = target.to_local(point)
	var world_normal: Vector3 = (point - target.global_position).normalized()
	if world_normal.length_squared() < 0.01:
		world_normal = Vector3.FORWARD
	var local_normal: Vector3 = (target.global_transform.basis.inverse() * world_normal).normalized()
	var depth: float = clampf(CrashMetrics.crush_depth(amount, target.mass) * 0.16, 0.012, 0.14)
	_apply_panel_damage(target, local_point, local_normal, depth)


func _apply_panel_damage(part: RigidBody3D, local_point: Vector3, local_normal: Vector3, depth: float) -> void:
	var id: int = part.get_instance_id()
	var previous: Dictionary = panel_damage.get(id, {})
	var accumulated: float = float(previous.get("depth", 0.0)) + depth
	var state: int = PanelState.DENTED
	if bool(part.get_meta("broken", false)) or accumulated >= 0.24:
		state = PanelState.DESTROYED
	panel_damage[id] = {"state": state, "depth": minf(accumulated, 0.85), "point": local_point, "normal": local_normal}
	if not part_base_meshes.has(id) or not part_visuals.has(id):
		return
	var visual: MeshInstance3D = part_visuals[id] as MeshInstance3D
	if visual == null:
		return
	var source: ArrayMesh = part_base_meshes[id] as ArrayMesh
	visual.mesh = MeshKit.dent_mesh(source, local_point, local_normal, minf(0.12, accumulated * 0.22))
	if damage_decals.has(id):
		var decal: MeshInstance3D = damage_decals[id] as MeshInstance3D
		decal.visible = true
		decal.position = local_point + local_normal * 0.025
		var world_normal: Vector3 = (part.global_transform.basis * local_normal).normalized()
		var up_axis: Vector3 = Vector3.UP if absf(world_normal.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
		decal.look_at(decal.global_position + world_normal, up_axis)


func break_parts(speed: float, amount: float) -> int:
	if speed < joint_break_speed:
		return 0
	var broken: int = 0
	for i: int in range(parts.size()):
		var part: RigidBody3D = parts[i]
		if bool(part.get_meta("broken", false)):
			continue
		var part_seed: int = int(hash([run_seed, impact_index, i]))
		var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
		local_rng.seed = part_seed
		var chance: float = clampf((speed - joint_break_speed) / 28.0 + amount / 2400.0, 0.04, 0.88)
		if local_rng.randf() > chance:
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
	panel_damage[id] = {"state": PanelState.DESTROYED, "depth": 0.85, "point": part.to_local(part.global_position), "normal": Vector3.FORWARD}
	if part_joints.has(id):
		var joint: Generic6DOFJoint3D = part_joints[id]
		if is_instance_valid(joint):
			joint.queue_free()
		part_joints.erase(id)
	var direction: Vector3 = (part.global_position - chassis.global_position).normalized()
	if direction.length_squared() < 0.01:
		direction = Vector3.UP
	part.apply_central_impulse(direction * part.mass * previous_velocity.length() * 0.18 + Vector3.UP * part.mass * 2.0)
	_darken_visual(part_visuals.get(id, null))


func _darken_visual(value: Variant) -> void:
	if value is MeshInstance3D:
		var visual: MeshInstance3D = value as MeshInstance3D
		var mat: StandardMaterial3D = visual.material_override as StandardMaterial3D
		if mat != null:
			mat.albedo_color = mat.albedo_color.darkened(0.28)
		return
	if not (value is Node3D):
		return
	var root: Node3D = value as Node3D
	for node: Node in root.get_children():
		_darken_visual(node)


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
		var visual: MeshInstance3D = part_visuals[part.get_instance_id()] as MeshInstance3D
		if visual == null:
			continue
		var mat: StandardMaterial3D = visual.material_override as StandardMaterial3D
		if mat != null:
			mat.albedo_color = value


func apply_cosmetics() -> void:
	var roof_enabled: bool = GameState.owned_cosmetics.has("roof_decal") and int(GameState.cosmetic_indices.get("roof_decal", 0)) == 1
	if roof_decal != null:
		roof_decal.visible = roof_enabled
	var wheels_enabled: bool = GameState.owned_cosmetics.has("wheel_style") and int(GameState.cosmetic_indices.get("wheel_style", 0)) == 1
	for part: RigidBody3D in parts:
		if not String(part.name).begins_with("Wheel") or not part_visuals.has(part.get_instance_id()):
			continue
		var root: Node3D = part_visuals[part.get_instance_id()] as Node3D
		if root == null:
			continue
		var hub: MeshInstance3D = root.get_node_or_null("Hubcap") as MeshInstance3D
		if hub == null:
			continue
		var color_value: Color = ThemeFactory.CYAN if wheels_enabled or str(spec.get("name_key", "")) == "buggy" else ThemeFactory.STEEL
		hub.material_override = ThemeFactory.material(color_value, 0.65, 0.35 if wheels_enabled else 0.0)


func get_cosmetic_state() -> Dictionary:
	return {
		"roof_decal": roof_decal != null and roof_decal.visible,
		"wheel_style": GameState.owned_cosmetics.has("wheel_style") and int(GameState.cosmetic_indices.get("wheel_style", 0)) == 1,
	}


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


func get_panel_states() -> Dictionary:
	return panel_damage.duplicate(true)


func get_forward() -> Vector3:
	return (global_transform.basis * Vector3(0.0, 0.0, -1.0)).normalized()
