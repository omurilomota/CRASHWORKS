class_name LabWorld
extends Node3D

const ThemeFactory = preload("res://scripts/theme_factory.gd")
const VehicleAssembly = preload("res://scripts/vehicle_assembly.gd")
const DummyRagdoll = preload("res://scripts/dummy_ragdoll.gd")
const DebrisPool = preload("res://scripts/debris_pool.gd")
const ReplayRecorder = preload("res://scripts/replay_recorder.gd")
const Obstacle = preload("res://scripts/obstacle.gd")
const CrashMetrics = preload("res://scripts/crash_metrics.gd")
const ContractBook = preload("res://scripts/contract_book.gd")

## One test chamber, its physics assemblies, cameras, effects and replay snapshot.
## All simulation decisions that move bodies happen in _physics_process or in
## rigid-body callbacks; _process is reserved for presentation and replay scrub.

signal impact_happened(info: Dictionary)

@export var damage_coefficient: float = 0.8
@export var intrusion_threshold: float = 0.22
@export var body_budget: int = 70

var controller: Node
var built: bool = false
var static_root: Node3D
var dynamic_root: Node3D
var world_environment: WorldEnvironment
var environment: Environment
var directional: DirectionalLight3D
var dust: CPUParticles3D
var launch_ramp: Node3D
var blob_shadow: MeshInstance3D
var vehicle: VehicleAssembly
var dummy: DummyRagdoll
var debris: DebrisPool
var recorder: ReplayRecorder
var obstacles: Array[Obstacle] = []
var obstacles_by_id: Dictionary = {}
var next_obstacle_id: int = 1
var placeable_count: int = 0
var metrics: Dictionary = {}
var impact_count: int = 0
var current_impact_point: Vector3 = Vector3(0.0, 1.0, -5.0)
var orbit_target: Vector3 = Vector3(0.0, 1.0, -5.0)
var orbit_yaw: float = 0.52
var orbit_pitch: float = 0.36
var orbit_distance: float = 22.0
var camera_mode: String = "orbit"
var orbit_camera: Camera3D
var close_camera: Camera3D
var chase_camera: Camera3D
var shake_amount: float = 0.0
var quality: String = "high"
var launch_angle: float = 0.0
var launch_offset: float = 0.0
var effect_nodes: Array[Node] = []
var snapshot: Dictionary = {}
var snapshot_valid: bool = false
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func setup(p_controller: Node) -> void:
	controller = p_controller
	process_mode = Node.PROCESS_MODE_PAUSABLE
	rng.seed = 202603
	_build_environment()
	_build_track()
	_build_cameras()
	_reset_dynamic()
	_reset_metrics()
	apply_quality(str(GameState.get_setting("quality")))
	set_launch_config(0.0, 0.0)
	built = true


func _build_environment() -> void:
	world_environment = WorldEnvironment.new()
	world_environment.name = "CalmLabEnvironment"
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = ThemeFactory.GRAPHITE
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = ThemeFactory.STEEL
	environment.ambient_light_energy = 0.48
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = ThemeFactory.STEEL.darkened(0.25)
	environment.fog_density = 0.012
	world_environment.environment = environment
	add_child(world_environment)
	directional = DirectionalLight3D.new()
	directional.name = "WarmKey"
	directional.rotation = Vector3(deg_to_rad(-48.0), deg_to_rad(-32.0), 0.0)
	directional.light_color = Color("ffd8a0")
	directional.light_energy = 1.15
	directional.shadow_enabled = true
	directional.directional_shadow_max_distance = 48.0
	add_child(directional)
	_add_omni("CyanRim", Vector3(-4.5, 4.5, -5.0), ThemeFactory.CYAN, 2.2, 18.0)
	_add_omni("AmberFill", Vector3(4.5, 4.0, 7.0), ThemeFactory.AMBER, 1.8, 17.0)
	dust = CPUParticles3D.new()
	dust.name = "FloatingDust"
	dust.position = Vector3(0.0, 3.0, -2.0)
	dust.amount = 32
	dust.lifetime = 8.0
	dust.preprocess = 4.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(5.0, 3.0, 20.0)
	dust.direction = Vector3.UP
	dust.spread = 180.0
	dust.gravity = Vector3(0.0, -0.02, 0.0)
	dust.initial_velocity_min = 0.04
	dust.initial_velocity_max = 0.18
	dust.scale_amount_min = 0.018
	dust.scale_amount_max = 0.055
	dust.color = Color(0.75, 0.86, 1.0, 0.32)
	var dust_mesh: SphereMesh = SphereMesh.new()
	dust_mesh.radius = 0.025
	dust_mesh.height = 0.05
	dust_mesh.radial_segments = 6
	dust_mesh.rings = 3
	dust.mesh = dust_mesh
	add_child(dust)


func _add_omni(node_name: String, at: Vector3, color: Color, energy: float, range_value: float) -> void:
	var light: OmniLight3D = OmniLight3D.new()
	light.name = node_name
	light.position = at
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_value
	light.shadow_enabled = false
	add_child(light)


func _build_track() -> void:
	static_root = Node3D.new()
	static_root.name = "Chamber"
	add_child(static_root)
	var floor_body: StaticBody3D = _static_box(static_root, "MeasurementFloor", Vector3(12.0, 0.2, 48.0), Vector3(0.0, -0.1, -2.0), ThemeFactory.GRAPHITE.lightened(0.055))
	floor_body.set_meta("floor", true)
	_static_box(static_root, "LeftWall", Vector3(0.2, 4.0, 48.0), Vector3(-6.0, 2.0, -2.0), ThemeFactory.GRAPHITE.lightened(0.09))
	_static_box(static_root, "RightWall", Vector3(0.2, 4.0, 48.0), Vector3(6.0, 2.0, -2.0), ThemeFactory.GRAPHITE.lightened(0.09))
	_static_box(static_root, "BackStop", Vector3(12.0, 5.0, 0.35), Vector3(0.0, 2.5, -23.0), ThemeFactory.GRAPHITE.lightened(0.08))
	# Lane lines and a restrained laboratory grid.
	ThemeFactory.box(static_root, "LeftLane", Vector3(0.07, 0.025, 44.0), Vector3(-2.8, 0.025, -2.0), ThemeFactory.unshaded_material(ThemeFactory.AMBER, 0.45))
	ThemeFactory.box(static_root, "RightLane", Vector3(0.07, 0.025, 44.0), Vector3(2.8, 0.025, -2.0), ThemeFactory.unshaded_material(ThemeFactory.CYAN, 0.45))
	for z: int in range(-20, 21, 4):
		ThemeFactory.box(static_root, "GridZ", Vector3(11.5, 0.018, 0.025), Vector3(0.0, 0.018, float(z)), ThemeFactory.material(ThemeFactory.STEEL.darkened(0.45), 0.0))
	for x: int in range(-4, 5, 2):
		ThemeFactory.box(static_root, "GridX", Vector3(0.025, 0.018, 44.0), Vector3(float(x), 0.02, -2.0), ThemeFactory.material(ThemeFactory.STEEL.darkened(0.45), 0.0))
	for z: int in [10, 5, 0, -5, -10, -15, -20]:
		ThemeFactory.box(static_root, "DistanceTick", Vector3(5.8, 0.025, 0.045), Vector3(0.0, 0.035, float(z)), ThemeFactory.unshaded_material(ThemeFactory.BONE, 0.15))
		var label_node: Label3D = ThemeFactory.label_3d(static_root, "%d m" % int(11 - z), Vector3(4.7, 0.75, float(z)), ThemeFactory.CYAN)
		label_node.rotation = Vector3(0.0, PI, 0.0)
	# Emissive wall strips are fake lights: no extra shadow-casting lights.
	for z: int in range(-20, 21, 5):
		ThemeFactory.box(static_root, "LeftStrip", Vector3(0.08, 0.12, 3.6), Vector3(-5.86, 2.8, float(z)), ThemeFactory.unshaded_material(ThemeFactory.CYAN, 1.2))
		ThemeFactory.box(static_root, "RightStrip", Vector3(0.08, 0.12, 3.6), Vector3(5.86, 2.8, float(z)), ThemeFactory.unshaded_material(ThemeFactory.AMBER, 1.2))
	# Circular target marking on the floor.
	for ring: int in range(3):
		var ring_mesh: MeshInstance3D = ThemeFactory.cylinder(static_root, "FloorTarget", 1.7 - float(ring) * 0.5, 0.025, Vector3(0.0, 0.035, -20.0), ThemeFactory.unshaded_material(ThemeFactory.AMBER if ring % 2 == 0 else ThemeFactory.CYAN, 0.35))
		ring_mesh.rotation = Vector3.ZERO
	var shadow_material: StandardMaterial3D = ThemeFactory.unshaded_material(ThemeFactory.BLACK, 0.0)
	shadow_material.albedo_color = Color(0.02, 0.025, 0.035, 0.38)
	shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blob_shadow = ThemeFactory.cylinder(static_root, "VehicleBlobShadow", 1.25, 0.018, Vector3(0.0, 0.045, 11.0), shadow_material)
	blob_shadow.visible = false
	launch_ramp = Node3D.new()
	launch_ramp.name = "LaunchRampVisual"
	static_root.add_child(launch_ramp)
	ThemeFactory.box(launch_ramp, "RampDeck", Vector3(3.0, 0.25, 4.0), Vector3(0.0, 0.15, 0.0), ThemeFactory.material(ThemeFactory.AMBER, 0.25))
	for i: int in range(5):
		ThemeFactory.box(launch_ramp, "RampHazard", Vector3(2.8, 0.035, 0.22), Vector3(0.0, 0.3, -1.5 + float(i) * 0.75), ThemeFactory.unshaded_material(ThemeFactory.GRAPHITE, 0.0))


func _static_box(parent: Node3D, node_name: String, size_value: Vector3, at: Vector3, color: Color) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = node_name
	body.position = at
	body.collision_layer = 1
	body.collision_mask = 7
	parent.add_child(body)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size_value
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	ThemeFactory.box(body, "Mesh", size_value, Vector3.ZERO, ThemeFactory.material(color, 0.08))
	return body


func _build_cameras() -> void:
	orbit_camera = Camera3D.new()
	orbit_camera.name = "OrbitCamera"
	orbit_camera.fov = 55.0
	orbit_camera.near = 0.05
	orbit_camera.far = 160.0
	add_child(orbit_camera)
	close_camera = Camera3D.new()
	close_camera.name = "ImpactCamera"
	close_camera.fov = 48.0
	close_camera.near = 0.05
	close_camera.far = 160.0
	add_child(close_camera)
	chase_camera = Camera3D.new()
	chase_camera.name = "ChaseCamera"
	chase_camera.fov = 58.0
	chase_camera.near = 0.05
	chase_camera.far = 160.0
	add_child(chase_camera)
	set_camera_mode("orbit")


func _reset_dynamic() -> void:
	if dynamic_root != null and is_instance_valid(dynamic_root):
		_clear_render_meshes(dynamic_root)
		remove_child(dynamic_root)
		dynamic_root.free()
	dynamic_root = Node3D.new()
	dynamic_root.name = "RunBodies"
	dynamic_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(dynamic_root)
	debris = DebrisPool.new()
	dynamic_root.add_child(debris)
	debris.setup(36)
	recorder = ReplayRecorder.new()
	recorder.name = "ReplayRecorder"
	dynamic_root.add_child(recorder)
	obstacles.clear()
	obstacles_by_id.clear()
	next_obstacle_id = 1
	placeable_count = 0
	effect_nodes.clear()
	_spawn_vehicle()
	_add_obstacle("bricks", Vector3(0.0, 0.0, -5.0), true)
	_add_obstacle("boxes", Vector3(0.0, 0.0, -10.0), true)
	_add_obstacle("barrel", Vector3(0.0, 0.0, -14.0), true)
	_add_obstacle("target", Vector3(0.0, 0.0, -21.0), false)


func _spawn_vehicle() -> void:
	var specs: Array[Dictionary] = vehicle_specs()
	var index: int = clampi(GameState.selected_vehicle, 0, specs.size() - 1)
	var spec: Dictionary = specs[index]
	vehicle = VehicleAssembly.new()
	vehicle.name = "VehicleAssembly"
	dynamic_root.add_child(vehicle)
	vehicle.setup(spec, self, GameState.paint_color(), Vector3(launch_offset, 0.0, 11.0), launch_angle, float(GameState.get_upgrade_level("mass")) * 80.0, 1.0 + float(GameState.get_upgrade_level("rigidity")) * 0.18)
	dummy = DummyRagdoll.new()
	dummy.name = "TestRobot"
	vehicle.add_child(dummy)
	dummy.setup(vehicle.chassis, self)
	dummy.eject_enabled = GameState.ejector_enabled
	vehicle.dummy = dummy
	vehicle.impact_occurred.connect(Callable(self, "_on_vehicle_impact"))


func vehicle_specs() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	result.append({"name_key": "buggy", "mass": 700.0, "rigidity": 0.85, "power": 1.15, "size": Vector3(1.75, 0.55, 3.0)})
	result.append({"name_key": "van", "mass": 1200.0, "rigidity": 1.0, "power": 1.0, "size": Vector3(2.0, 0.75, 3.6)})
	result.append({"name_key": "truck", "mass": 2200.0, "rigidity": 1.25, "power": 0.85, "size": Vector3(2.25, 0.85, 4.0)})
	return result


func _add_obstacle(kind: String, at: Vector3, placeable: bool) -> Obstacle:
	var obstacle: Obstacle = Obstacle.new()
	obstacle.name = "Obstacle_%s_%d" % [kind, next_obstacle_id]
	dynamic_root.add_child(obstacle)
	obstacle.setup(kind, at, self, next_obstacle_id)
	obstacle.set_meta("placeable", placeable)
	obstacle.add_to_group("replay_prop")
	obstacle.set_frozen(true)
	obstacles.append(obstacle)
	obstacles_by_id[obstacle.obstacle_id] = obstacle
	next_obstacle_id += 1
	if placeable:
		placeable_count += 1
	return obstacle


func place_obstacle(kind: String) -> Obstacle:
	if placeable_count >= 5:
		return null
	var index: int = placeable_count
	var at: Vector3 = Vector3(-2.5 + float(index % 3) * 2.5, 0.0, -2.0 - float(index) * 2.7)
	return _add_obstacle(kind, at, true)


func clear_placeable_obstacles() -> void:
	for i: int in range(obstacles.size() - 1, -1, -1):
		var obstacle: Obstacle = obstacles[i]
		if not bool(obstacle.get_meta("placeable", false)):
			continue
		obstacles_by_id.erase(obstacle.obstacle_id)
		obstacles.remove_at(i)
		_clear_render_meshes(obstacle)
		dynamic_root.remove_child(obstacle)
		obstacle.free()
	placeable_count = 0


func obstacle_near(point: Vector3, radius: float) -> Obstacle:
	var best: Obstacle = null
	var best_distance: float = radius
	for obstacle: Obstacle in obstacles:
		if not is_instance_valid(obstacle) or not bool(obstacle.get_meta("placeable", false)):
			continue
		var flat_center: Vector3 = obstacle.get_center()
		var distance: float = Vector2(point.x - flat_center.x, point.z - flat_center.z).length()
		if distance < best_distance:
			best_distance = distance
			best = obstacle
	return best


func move_obstacle(obstacle: Obstacle, at: Vector3) -> void:
	if obstacle == null or not is_instance_valid(obstacle):
		return
	obstacle.move_to(Vector3(clampf(at.x, -4.5, 4.5), 0.0, clampf(at.z, -18.0, 8.0)))


func set_launch_config(angle: float, offset: float) -> void:
	launch_angle = clampf(angle, -10.0, 35.0)
	launch_offset = clampf(offset, -4.0, 4.0)
	if vehicle != null and is_instance_valid(vehicle):
		vehicle.position = Vector3(launch_offset, 0.0, 11.0)
		vehicle.rotation = Vector3(deg_to_rad(launch_angle), 0.0, 0.0)
	if launch_ramp != null:
		launch_ramp.position = Vector3(launch_offset, 0.0, 11.0)
		launch_ramp.rotation = Vector3(deg_to_rad(launch_angle), 0.0, 0.0)


func begin_run(power: float) -> float:
	_reset_metrics()
	var spec: Dictionary = vehicle.spec
	var speed: float = lerpf(12.0, 42.0, clampf(power, 0.0, 1.0)) * float(spec.get("power", 1.0)) * (1.0 + float(GameState.get_upgrade_level("power")) * 0.08)
	recorder.start()
	for obstacle: Obstacle in obstacles:
		obstacle.release()
	vehicle.launch(speed)
	return speed


func _reset_metrics() -> void:
	metrics = {
		"impact_speed_kmh": 0.0,
		"peak_g": 0.0,
		"damage": 0.0,
		"pieces_lost": 0,
		"robot_ejected": false,
		"obstacles_destroyed": 0,
		"impact_point": Vector3.ZERO,
		"intrusion": 0.0,
		"frontal": 0.0,
		"crush_depth": 0.0,
	}
	impact_count = 0
	current_impact_point = Vector3(0.0, 1.0, -5.0)


func _on_vehicle_impact(speed: float, point: Vector3, other: Node) -> void:
	if vehicle == null or not is_instance_valid(vehicle) or speed < 3.0:
		return
	var direction: Vector3 = vehicle.launch_velocity.normalized()
	var frontal: float = clampf(-direction.z, 0.0, 1.0)
	metrics["frontal"] = maxf(float(metrics.get("frontal", 0.0)), frontal)
	var damage_value: float = CrashMetrics.damage(speed, vehicle.chassis.mass, frontal, vehicle.rigidity, damage_coefficient)
	metrics["damage"] = float(metrics["damage"]) + damage_value
	metrics["impact_speed_kmh"] = maxf(float(metrics["impact_speed_kmh"]), speed * 3.6)
	metrics["peak_g"] = maxf(float(metrics["peak_g"]), vehicle.peak_g)
	metrics["impact_point"] = point
	metrics["intrusion"] = maxf(float(metrics["intrusion"]), CrashMetrics.intrusion(float(metrics["damage"]), vehicle.chassis.mass))
	metrics["crush_depth"] = CrashMetrics.crush_depth(float(metrics["damage"]), vehicle.chassis.mass)
	current_impact_point = point
	vehicle.crumple(damage_value)
	vehicle.break_parts(speed, damage_value)
	metrics["pieces_lost"] = vehicle.get_pieces_lost()
	if dummy != null and is_instance_valid(dummy):
		if dummy.maybe_eject(speed, direction):
			metrics["robot_ejected"] = true
	var destroyed_obstacle: bool = _handle_obstacle_hit(other, speed, point, direction)
	if destroyed_obstacle:
		metrics["obstacles_destroyed"] = int(metrics["obstacles_destroyed"]) + 1
	_spawn_impact_effects(point, speed)
	shake_amount = minf(1.0, shake_amount + clampf(speed / 35.0, 0.15, 0.8))
	impact_count += 1
	var info: Dictionary = metrics.duplicate(true)
	info["speed_mps"] = speed
	impact_happened.emit(info)


func _handle_obstacle_hit(other: Node, speed: float, point: Vector3, direction: Vector3) -> bool:
	var obstacle: Obstacle = null
	if other != null and is_instance_valid(other) and other.has_meta("obstacle_id"):
		obstacle = obstacles_by_id.get(int(other.get_meta("obstacle_id")), null)
	if obstacle == null:
		var best_distance: float = 3.5
		for candidate: Obstacle in obstacles:
			if not is_instance_valid(candidate) or candidate.is_destroyed():
				continue
			var distance: float = candidate.get_center().distance_to(point)
			if distance < best_distance:
				best_distance = distance
				obstacle = candidate
	if obstacle == null:
		return false
	var was_destroyed: bool = obstacle.receive_impact(speed, point, direction)
	return was_destroyed and bool(obstacle.get_meta("placeable", true))


func spawn_debris(at: Vector3, velocity: Vector3, color: Color, large: bool = false) -> void:
	if debris == null or not is_instance_valid(debris):
		return
	debris.spawn(at, velocity, color, large)
	_enforce_body_budget()


func _spawn_impact_effects(point: Vector3, speed: float) -> void:
	var count: int = clampi(int(speed / 5.0) + 3, 4, 12)
	for i: int in range(count):
		var angle: float = rng.randf_range(0.0, TAU)
		var velocity: Vector3 = Vector3(cos(angle) * rng.randf_range(1.5, 5.0), rng.randf_range(2.0, 6.0), sin(angle) * rng.randf_range(1.5, 5.0))
		spawn_debris(point + Vector3(0.0, 0.3, 0.0), velocity, ThemeFactory.AMBER if i % 3 == 0 else ThemeFactory.STEEL, false)
	_make_spark_burst(point, speed)
	AudioManager.play_sfx("thud", -2.0, clampf(1.25 - speed / 70.0, 0.65, 1.2))
	AudioManager.play_sfx("metal", -5.0, rng.randf_range(0.85, 1.2))


func _make_spark_burst(point: Vector3, speed: float) -> void:
	var particles: CPUParticles3D = CPUParticles3D.new()
	particles.name = "ImpactSparks"
	particles.position = point
	particles.amount = 10 if quality == "low" else 22
	particles.lifetime = 0.48
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.direction = Vector3.UP
	particles.spread = 180.0
	particles.gravity = Vector3(0.0, -9.81, 0.0)
	particles.initial_velocity_min = 2.0 + speed * 0.08
	particles.initial_velocity_max = 5.0 + speed * 0.16
	particles.scale_amount_min = 0.035
	particles.scale_amount_max = 0.09
	particles.color = ThemeFactory.AMBER
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 0.045
	mesh.height = 0.09
	mesh.radial_segments = 6
	mesh.rings = 3
	particles.mesh = mesh
	particles.material_override = ThemeFactory.unshaded_material(ThemeFactory.AMBER, 1.5)
	dynamic_root.add_child(particles)
	particles.emitting = true
	particles.set_meta("expires_ms", Time.get_ticks_msec() + 750)
	effect_nodes.append(particles)


func explode_barrel(at: Vector3, source: Node) -> void:
	for node: Node in get_tree().get_nodes_in_group("crash_body"):
		if not (node is RigidBody3D) or node == source:
			continue
		var body: RigidBody3D = node
		var offset: Vector3 = body.global_position - at
		var distance: float = offset.length()
		if distance > 5.5 or distance < 0.01:
			continue
		var falloff: float = 1.0 - distance / 5.5
		body.apply_central_impulse(offset.normalized() * body.mass * (10.0 * falloff) + Vector3.UP * body.mass * 3.0 * falloff)
	for obstacle: Obstacle in obstacles:
		if not is_instance_valid(obstacle) or obstacle.is_destroyed() or obstacle.kind == "ramp":
			continue
		if obstacle.dynamic_collider == source:
			continue
		var chain_offset: Vector3 = obstacle.global_position - at
		if chain_offset.length() > 5.5:
			continue
		var chain_direction: Vector3 = chain_offset.normalized() if chain_offset.length_squared() > 0.01 else Vector3.UP
		if obstacle.receive_impact(18.0, at, chain_direction) and bool(obstacle.get_meta("placeable", true)):
			metrics["obstacles_destroyed"] = int(metrics.get("obstacles_destroyed", 0)) + 1
	for i: int in range(8):
		var velocity: Vector3 = Vector3(rng.randf_range(-6.0, 6.0), rng.randf_range(2.0, 8.0), rng.randf_range(-6.0, 6.0))
		spawn_debris(at + Vector3(0.0, 0.6, 0.0), velocity, ThemeFactory.HAZARD, true)
	var flash: OmniLight3D = OmniLight3D.new()
	flash.name = "BarrelFlash"
	flash.position = at + Vector3(0.0, 1.0, 0.0)
	flash.light_color = ThemeFactory.HAZARD
	flash.light_energy = 5.0
	flash.omni_range = 7.0
	flash.shadow_enabled = false
	dynamic_root.add_child(flash)
	flash.set_meta("expires_ms", Time.get_ticks_msec() + 180)
	effect_nodes.append(flash)


func _enforce_body_budget() -> void:
	if debris == null or not is_instance_valid(debris):
		return
	var active: int = 0
	for node: Node in get_tree().get_nodes_in_group("crash_body"):
		if node is RigidBody3D:
			var body: RigidBody3D = node
			if body.visible and not body.freeze:
				active += 1
	if active > body_budget:
		debris.deactivate_oldest(active - body_budget)


func _process(_delta: float) -> void:
	for i: int in range(effect_nodes.size() - 1, -1, -1):
		var effect: Node = effect_nodes[i]
		if not is_instance_valid(effect):
			effect_nodes.remove_at(i)
			continue
		if Time.get_ticks_msec() >= int(effect.get_meta("expires_ms", 0)):
			effect.queue_free()
			effect_nodes.remove_at(i)


func set_camera_mode(mode: String) -> void:
	if mode not in ["orbit", "close", "chase"]:
		return
	camera_mode = mode
	if orbit_camera != null:
		orbit_camera.current = mode == "orbit"
	if close_camera != null:
		close_camera.current = mode == "close"
	if chase_camera != null:
		chase_camera.current = mode == "chase"
	update_camera(0.0)


func cycle_camera() -> String:
	var modes: Array[String] = ["orbit", "close", "chase"]
	var index: int = modes.find(camera_mode)
	set_camera_mode(modes[(index + 1) % modes.size()])
	return camera_mode


func orbit_by(yaw_delta: float, pitch_delta: float) -> void:
	orbit_yaw += yaw_delta
	orbit_pitch = clampf(orbit_pitch + pitch_delta, 0.08, 1.18)
	_update_orbit_camera()


func set_orbit_target(target: Vector3) -> void:
	orbit_target = target
	_update_orbit_camera()


func _update_orbit_camera() -> void:
	if orbit_camera == null:
		return
	var horizontal: float = cos(orbit_pitch) * orbit_distance
	var desired: Vector3 = orbit_target + Vector3(sin(orbit_yaw) * horizontal, sin(orbit_pitch) * orbit_distance, cos(orbit_yaw) * horizontal)
	orbit_camera.position = desired
	orbit_camera.look_at(orbit_target, Vector3.UP)


func update_camera(delta: float) -> void:
	if not built and orbit_camera == null:
		return
	if blob_shadow != null and vehicle != null and is_instance_valid(vehicle) and vehicle.chassis != null:
		blob_shadow.visible = quality == "low"
		blob_shadow.global_position = Vector3(vehicle.chassis.global_position.x, 0.045, vehicle.chassis.global_position.z)
		var height_scale: float = 1.0 + clampf(vehicle.chassis.global_position.y * 0.08, 0.0, 0.5)
		blob_shadow.scale = Vector3(height_scale, 1.0, height_scale)
	shake_amount = maxf(0.0, shake_amount - delta * 2.8)
	match camera_mode:
		"chase":
			if vehicle != null and is_instance_valid(vehicle) and vehicle.chassis != null:
				var target: Vector3 = vehicle.chassis.global_position
				var desired: Vector3 = target + Vector3(5.0, 3.4, 7.0)
				chase_camera.position = chase_camera.position.lerp(desired, clampf(delta * 5.0, 0.0, 1.0)) if chase_camera.position.length_squared() > 0.0 else desired
				chase_camera.look_at(target, Vector3.UP)
		"close":
			var desired_close: Vector3 = current_impact_point + Vector3(3.2, 2.0, 4.0)
			close_camera.position = desired_close
			close_camera.look_at(current_impact_point, Vector3.UP)
		_:
			_update_orbit_camera()
	if shake_amount > 0.01 and bool(GameState.get_setting("shake")):
		var camera: Camera3D = orbit_camera if camera_mode == "orbit" else (close_camera if camera_mode == "close" else chase_camera)
		if camera != null:
			camera.position += Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * shake_amount * 0.12


func apply_quality(value: String) -> void:
	quality = value if value in ["low", "medium", "high"] else "high"
	if directional != null:
		directional.shadow_enabled = quality != "low"
	if dust != null:
		dust.amount = 32 if quality == "high" else (16 if quality == "medium" else 8)
	if environment != null:
		environment.fog_density = 0.012 if quality == "high" else (0.009 if quality == "medium" else 0.006)
	if debris != null and is_instance_valid(debris):
		debris.max_active = 36 if quality == "high" else (24 if quality == "medium" else 14)
		debris.trim_to_limit()


func capture_snapshot() -> void:
	var entries: Array[Dictionary] = []
	for node: Node in get_tree().get_nodes_in_group("replay_body"):
		if not (node is RigidBody3D):
			continue
		var body: RigidBody3D = node
		entries.append({
			"id": body.get_instance_id(),
			"transform": body.global_transform,
			"visible": body.visible,
			"freeze": body.freeze,
			"layer": body.collision_layer,
			"mask": body.collision_mask,
			"linear": body.linear_velocity,
			"angular": body.angular_velocity,
			"active": bool(body.get_meta("active", false)),
		})
	var props: Array[Dictionary] = []
	for node: Node in get_tree().get_nodes_in_group("replay_prop"):
		if node is Node3D:
			var prop: Node3D = node
			props.append({"id": prop.get_instance_id(), "visible": prop.visible, "transform": prop.transform})
	snapshot = {"bodies": entries, "props": props}
	snapshot_valid = true


func restore_snapshot() -> void:
	if not snapshot_valid:
		return
	var entries: Array = snapshot.get("bodies", [])
	for entry_value: Variant in entries:
		if typeof(entry_value) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_value
		var body: RigidBody3D = _body_by_id(int(entry["id"]))
		if body == null:
			continue
		body.global_transform = entry["transform"]
		body.visible = bool(entry["visible"])
		body.freeze = bool(entry["freeze"])
		body.collision_layer = int(entry["layer"])
		body.collision_mask = int(entry["mask"])
		body.linear_velocity = entry["linear"]
		body.angular_velocity = entry["angular"]
		body.set_meta("active", bool(entry["active"]))
	var props: Array = snapshot.get("props", [])
	for prop_value: Variant in props:
		if typeof(prop_value) != TYPE_DICTIONARY:
			continue
		var prop_entry: Dictionary = prop_value
		for node: Node in get_tree().get_nodes_in_group("replay_prop"):
			if node is Node3D and node.get_instance_id() == int(prop_entry["id"]):
				(node as Node3D).visible = bool(prop_entry["visible"])
				(node as Node3D).transform = prop_entry["transform"]
	snapshot_valid = false


func begin_replay() -> void:
	if recorder != null:
		recorder.stop()
	capture_snapshot()
	get_tree().paused = true
	apply_replay_frame(recorder.sample(0.0) if recorder != null else {})


func begin_report_pause() -> void:
	if recorder != null:
		recorder.stop()
	if not snapshot_valid:
		capture_snapshot()
	get_tree().paused = true


func apply_replay_frame(frame: Dictionary) -> void:
	if frame.is_empty():
		return
	for node: Node in get_tree().get_nodes_in_group("replay_body"):
		if node is RigidBody3D:
			var body: RigidBody3D = node
			body.visible = false
	var props: Array = frame.get("props", [])
	for prop_value: Variant in props:
		if typeof(prop_value) != TYPE_DICTIONARY:
			continue
		var prop_entry: Dictionary = prop_value
		for node: Node in get_tree().get_nodes_in_group("replay_prop"):
			if node is Node3D and node.get_instance_id() == int(prop_entry["id"]):
				(node as Node3D).visible = bool(prop_entry["visible"])
				(node as Node3D).transform = prop_entry["transform"]
	var entries: Array = frame.get("entries", [])
	for entry_value: Variant in entries:
		if typeof(entry_value) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_value
		var entry_body: RigidBody3D = _body_by_id(int(entry["id"]))
		if entry_body != null:
			entry_body.global_transform = entry["transform"]
			entry_body.visible = true


func _body_by_id(id: int) -> RigidBody3D:
	for node: Node in get_tree().get_nodes_in_group("replay_body"):
		if node is RigidBody3D and node.get_instance_id() == id:
			return node
	return null


func _clear_render_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).mesh = null
	elif node is CPUParticles3D:
		(node as CPUParticles3D).mesh = null
	for child: Node in node.get_children():
		_clear_render_meshes(child)


func _exit_tree() -> void:
	_clear_render_meshes(self)


func reset_run() -> void:
	if recorder != null:
		recorder.clear()
	snapshot_valid = false
	snapshot.clear()
	_reset_dynamic()
	_reset_metrics()
	set_launch_config(launch_angle, launch_offset)
	apply_quality(quality)
