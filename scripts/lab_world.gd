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
const MeshKit = preload("res://scripts/art/mesh_kit.gd")
const ImpactDirector = preload("res://scripts/fx/impact_director.gd")
const CameraDirector = preload("res://scripts/camera/camera_director.gd")

## One test chamber, its physics assemblies, cameras, effects and replay snapshot.
## All simulation decisions that move bodies happen in _physics_process or in
## rigid-body callbacks; _process is reserved for presentation and replay scrub.

signal impact_happened(info: Dictionary)

@export var damage_coefficient: float = 0.8
@export var intrusion_threshold: float = 0.22
@export var body_budget: int = 70
const PLAYER_OBSTACLE_CAP: int = 8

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
var impact_director: ImpactDirector
var recorder: ReplayRecorder
var obstacles: Array[Obstacle] = []
var obstacles_by_id: Dictionary = {}
var body_cache: Dictionary = {}
var prop_cache: Dictionary = {}
var replay_visible_ids: Dictionary = {}
var replay_previous_ids: Dictionary = {}
var next_obstacle_id: int = 1
var next_config_uid: int = 1
var next_replay_id: int = 1
var replay_event_cursor: int = 0
var placeable_count: int = 0
var selection_gizmo: MeshInstance3D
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
var camera_director: CameraDirector
var shake_amount: float = 0.0
var quality: String = "high"
var launch_angle: float = 0.0
var launch_offset: float = 0.0
var snapshot: Dictionary = {}
var snapshot_valid: bool = false
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var run_seed: int = 202603
var budget_accumulator: float = 0.0


func setup(p_controller: Node) -> void:
	controller = p_controller
	process_mode = Node.PROCESS_MODE_PAUSABLE
	rng.seed = run_seed
	_build_environment()
	_build_track()
	_build_cameras()
	camera_director = CameraDirector.new()
	add_child(camera_director)
	camera_director.setup(self)
	impact_director = ImpactDirector.new()
	add_child(impact_director)
	impact_director.setup(self)
	impact_director.set_reduced_motion(bool(GameState.get_setting("reduced_motion")))
	impact_director.set_letterbox(bool(GameState.get_setting("letterbox")))
	_reset_dynamic()
	_reset_metrics()
	apply_quality(str(GameState.get_setting("quality")))
	set_launch_config(0.0, 0.0)
	built = true


func _build_environment() -> void:
	world_environment = WorldEnvironment.new()
	world_environment.name = "CalmLabEnvironment"
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = MeshKit.gradient_sky()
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
	# One procedural floor texture replaces dozens of grid/tick draw calls.
	var floor_visual: MeshInstance3D = floor_body.get_node("Mesh") as MeshInstance3D
	if floor_visual != null:
		floor_visual.visible = false
	var floor_material: StandardMaterial3D = ThemeFactory.material(Color.WHITE, 0.04)
	floor_material.albedo_texture = MeshKit.floor_markings_texture()
	floor_material.roughness = 0.82
	var floor_mesh: BoxMesh = BoxMesh.new()
	floor_mesh.size = Vector3(11.9, 0.018, 47.8)
	MeshKit.mesh_instance(static_root, "FloorMarkings", floor_mesh, Vector3(0.0, 0.012, -2.0), floor_material)
	# Wall panels, roof structure and observation booth are static procedural art.
	for z: int in range(-20, 21, 8):
		for side: float in [-1.0, 1.0]:
			var panel_mesh: ArrayMesh = MeshKit.bevel_box(Vector3(0.08, 2.7, 5.4), 0.035, ThemeFactory.material(ThemeFactory.STEEL.darkened(0.35), 0.25))
			MeshKit.mesh_instance(static_root, "WallPanel", panel_mesh, Vector3(side * 5.86, 2.0, float(z)))
	MeshKit.truss(static_root, "RoofTruss")
	MeshKit.booth(static_root, "ObservationBooth")
	MeshKit.cable_run(static_root, "CableRun")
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
	var launch_deck: ArrayMesh = MeshKit.bevel_box(Vector3(3.0, 0.25, 4.0), 0.04, ThemeFactory.material(ThemeFactory.AMBER, 0.25))
	MeshKit.mesh_instance(launch_ramp, "RampDeck", launch_deck, Vector3(0.0, 0.15, 0.0))
	for side: float in [-1.0, 1.0]:
		var rail: BoxMesh = BoxMesh.new()
		rail.size = Vector3(0.08, 0.22, 4.0)
		MeshKit.mesh_instance(launch_ramp, "RampGuardRail", rail, Vector3(side * 1.48, 0.34, 0.0), ThemeFactory.material(ThemeFactory.STEEL, 0.65))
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
	orbit_camera.current = true
	close_camera.current = false
	chase_camera.current = false


func _reset_dynamic() -> void:
	rng.seed = run_seed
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
	if impact_director != null and is_instance_valid(impact_director):
		impact_director.reset()
	recorder = ReplayRecorder.new()
	recorder.name = "ReplayRecorder"
	recorder.world_ref = self
	dynamic_root.add_child(recorder)
	obstacles.clear()
	obstacles_by_id.clear()
	next_obstacle_id = 1
	next_config_uid = 1
	next_replay_id = 1
	replay_event_cursor = 0
	placeable_count = 0
	_spawn_vehicle()
	_add_obstacle("bricks", Vector3(0.0, 0.0, -5.0), true)
	_add_obstacle("boxes", Vector3(0.0, 0.0, -10.0), true)
	_add_obstacle("barrel", Vector3(0.0, 0.0, -14.0), true)
	_add_obstacle("target", Vector3(0.0, 0.0, -21.0), false)
	_rebuild_replay_cache()


func _compare_replay_paths(first: Node, second: Node) -> bool:
	return String(first.get_path()) < String(second.get_path())


func _assign_replay_ids() -> void:
	# Node instance IDs change when a run is rebuilt. Sorted node paths provide
	# stable IDs for the same procedural chamber and configuration.
	var nodes: Array[Node] = []
	for group_name: String in ["replay_body", "replay_prop"]:
		for node: Node in get_tree().get_nodes_in_group(group_name):
			if is_instance_valid(node) and not nodes.has(node):
				nodes.append(node)
	nodes.sort_custom(Callable(self, "_compare_replay_paths"))
	var used: Dictionary = {}
	for node: Node in nodes:
		if node.has_meta("replay_id"):
			var existing: int = int(node.get_meta("replay_id"))
			if not used.has(existing):
				used[existing] = true
	var candidate: int = 1
	for node: Node in nodes:
		if node.has_meta("replay_id"):
			continue
		while used.has(candidate):
			candidate += 1
		node.set_meta("replay_id", candidate)
		used[candidate] = true
		next_replay_id = maxi(next_replay_id, candidate + 1)
		candidate += 1


func replay_id_for(node: Node) -> int:
	if node == null or not is_instance_valid(node):
		return 0
	if not node.has_meta("replay_id"):
		_assign_replay_ids()
	return int(node.get_meta("replay_id", node.get_instance_id()))


func _rebuild_replay_cache() -> void:
	body_cache.clear()
	prop_cache.clear()
	replay_visible_ids.clear()
	replay_previous_ids.clear()
	_assign_replay_ids()
	for node: Node in get_tree().get_nodes_in_group("replay_body"):
		if node is RigidBody3D:
			body_cache[replay_id_for(node)] = node
	for node: Node in get_tree().get_nodes_in_group("replay_prop"):
		if node is Node3D:
			prop_cache[replay_id_for(node)] = node


func _spawn_vehicle() -> void:
	var specs: Array[Dictionary] = vehicle_specs()
	var index: int = clampi(GameState.selected_vehicle, 0, specs.size() - 1)
	var spec: Dictionary = specs[index]
	vehicle = VehicleAssembly.new()
	vehicle.name = "VehicleAssembly"
	dynamic_root.add_child(vehicle)
	vehicle.setup(spec, self, GameState.paint_color(), Vector3(launch_offset, 0.0, 11.0), launch_angle, float(GameState.get_upgrade_level("mass")) * 80.0, 1.0 + float(GameState.get_upgrade_level("rigidity")) * 0.18, run_seed)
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


func _add_obstacle(kind: String, at: Vector3, placeable: bool, player_owned: bool = false, config_uid: int = -1) -> Obstacle:
	var obstacle: Obstacle = Obstacle.new()
	obstacle.name = "Obstacle_%s_%d" % [kind, next_obstacle_id]
	dynamic_root.add_child(obstacle)
	obstacle.setup(kind, at, self, next_obstacle_id)
	obstacle.set_meta("placeable", placeable)
	obstacle.set_meta("player_owned", player_owned)
	obstacle.add_to_group("replay_prop")
	obstacle.set_frozen(true)
	obstacles.append(obstacle)
	obstacles_by_id[obstacle.obstacle_id] = obstacle
	next_obstacle_id += 1
	if player_owned:
		if config_uid >= 0:
			obstacle.set_meta("config_uid", config_uid)
			next_config_uid = maxi(next_config_uid, config_uid + 1)
		elif not obstacle.has_meta("config_uid"):
			obstacle.set_meta("config_uid", next_config_uid)
			next_config_uid += 1
		placeable_count += 1
	return obstacle


func reserve_config_uid() -> int:
	var uid: int = next_config_uid
	next_config_uid += 1
	return uid


func place_obstacle(kind: String) -> Obstacle:
	var index: int = next_obstacle_id
	var at: Vector3 = Vector3(-2.5 + float(index % 3) * 2.5, 0.0, -2.0 - float(index) * 2.7)
	return place_obstacle_at(kind, at)


func place_obstacle_at(kind: String, at: Vector3, rotation_degrees: float = 0.0, uid: int = -1) -> Obstacle:
	if placeable_count >= PLAYER_OBSTACLE_CAP:
		return null
	var obstacle: Obstacle = _add_obstacle(kind, at, true, true, uid)
	if obstacle == null:
		return null
	obstacle.rotation.y = deg_to_rad(rotation_degrees)
	if uid >= 0:
		obstacle.set_meta("config_uid", uid)
	_rebuild_replay_cache()
	return obstacle


func clear_placeable_obstacles() -> void:
	for i: int in range(obstacles.size() - 1, -1, -1):
		var obstacle: Obstacle = obstacles[i]
		if not bool(obstacle.get_meta("player_owned", false)):
			continue
		obstacles_by_id.erase(obstacle.obstacle_id)
		obstacles.remove_at(i)
		_clear_render_meshes(obstacle)
		dynamic_root.remove_child(obstacle)
		obstacle.free()
	_rebuild_replay_cache()
	placeable_count = 0


func get_player_obstacles() -> Array[Obstacle]:
	var result: Array[Obstacle] = []
	for obstacle: Obstacle in obstacles:
		if is_instance_valid(obstacle) and bool(obstacle.get_meta("player_owned", false)):
			result.append(obstacle)
	return result


func obstacle_snapshot(obstacle: Obstacle) -> Dictionary:
	if obstacle == null or not is_instance_valid(obstacle):
		return {}
	return {
		"kind": obstacle.kind,
		"x": obstacle.position.x,
		"z": obstacle.position.z,
		"rot": rad_to_deg(obstacle.rotation.y),
		"uid": int(obstacle.get_meta("config_uid", -1)),
	}


func find_config_obstacle(uid: int) -> Obstacle:
	for obstacle: Obstacle in obstacles:
		if is_instance_valid(obstacle) and int(obstacle.get_meta("config_uid", -1)) == uid:
			return obstacle
	return null


func delete_obstacle_by_uid(uid: int) -> bool:
	for i: int in range(obstacles.size() - 1, -1, -1):
		var obstacle: Obstacle = obstacles[i]
		if not is_instance_valid(obstacle) or int(obstacle.get_meta("config_uid", -1)) != uid:
			continue
		obstacles_by_id.erase(obstacle.obstacle_id)
		obstacles.remove_at(i)
		_clear_render_meshes(obstacle)
		dynamic_root.remove_child(obstacle)
		obstacle.free()
		placeable_count = maxi(0, placeable_count - 1)
		_rebuild_replay_cache()
		if selection_gizmo != null:
			selection_gizmo.visible = false
		return true
	return false


func restore_obstacle_snapshot(data: Dictionary, uid: int = -1) -> Obstacle:
	var obstacle_uid: int = uid if uid >= 0 else int(data.get("uid", -1))
	return place_obstacle_at(str(data.get("kind", "bricks")), Vector3(float(data.get("x", 0.0)), 0.0, float(data.get("z", -2.0))), float(data.get("rot", 0.0)), obstacle_uid)


func move_obstacle_by_uid(uid: int, at: Vector3) -> void:
	var obstacle: Obstacle = find_config_obstacle(uid)
	if obstacle != null:
		move_obstacle(obstacle, at)


func rotate_obstacle_by_uid(uid: int, degrees: float) -> void:
	var obstacle: Obstacle = find_config_obstacle(uid)
	if obstacle != null:
		obstacle.rotation.y = deg_to_rad(degrees)


func show_obstacle_selection(obstacle: Obstacle) -> void:
	if obstacle == null or not is_instance_valid(obstacle):
		return
	if selection_gizmo == null or not is_instance_valid(selection_gizmo):
		var gizmo_mesh: BoxMesh = BoxMesh.new()
		gizmo_mesh.size = Vector3(3.2, 0.045, 3.2)
		var gizmo_material: StandardMaterial3D = ThemeFactory.unshaded_material(ThemeFactory.CYAN, 0.5)
		gizmo_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		selection_gizmo = ThemeFactory.box(static_root, "SelectionGizmo", gizmo_mesh.size, Vector3.ZERO, gizmo_material)
	selection_gizmo.visible = true
	selection_gizmo.global_position = obstacle.get_center() + Vector3(0.0, -0.85, 0.0)


func hide_obstacle_selection() -> void:
	if selection_gizmo != null and is_instance_valid(selection_gizmo):
		selection_gizmo.visible = false


func obstacle_near(point: Vector3, radius: float) -> Obstacle:
	var best: Obstacle = null
	var best_distance: float = radius
	for obstacle: Obstacle in obstacles:
		if not is_instance_valid(obstacle) or not bool(obstacle.get_meta("player_owned", false)):
			continue
		var flat_center: Vector3 = obstacle.get_center()
		var distance: float = Vector2(point.x - flat_center.x, point.z - flat_center.z).length()
		if distance < best_distance:
			best_distance = distance
			best = obstacle
	return best


func move_obstacle(obstacle: Obstacle, at: Vector3) -> void:
	if obstacle == null or not is_instance_valid(obstacle) or not bool(obstacle.get_meta("player_owned", false)):
		return
	obstacle.move_to(Vector3(clampf(at.x, -4.5, 4.5), 0.0, clampf(at.z, -18.0, 8.0)))


func set_run_seed(value: int) -> void:
	run_seed = value
	rng.seed = value
	if vehicle != null and is_instance_valid(vehicle):
		vehicle.run_seed = value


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
	vehicle.prepare_run(run_seed)
	var spec: Dictionary = vehicle.spec
	var speed: float = lerpf(12.0, 42.0, clampf(power, 0.0, 1.0)) * float(spec.get("power", 1.0)) * (1.0 + float(GameState.get_upgrade_level("power")) * 0.08)
	recorder.start()
	for obstacle: Obstacle in obstacles:
		obstacle.release()
	vehicle.launch(speed)
	if recorder != null:
		recorder.record_event("launch", vehicle.global_position, speed * 35.0)
	if impact_director != null and is_instance_valid(impact_director):
		impact_director.on_launch(speed)
	camera_event("launch", vehicle.global_position, speed * 35.0)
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
	var pieces_before: int = vehicle.get_pieces_lost()
	vehicle.crumple(damage_value, point)
	vehicle.break_parts(speed, damage_value)
	metrics["pieces_lost"] = vehicle.get_pieces_lost()
	if int(metrics["pieces_lost"]) > pieces_before and impact_director != null:
		impact_director.on_part_break(vehicle, point)
		camera_event("part_break", point, 220.0)
		if recorder != null:
			recorder.record_event("part_break", point, 220.0)
	if dummy != null and is_instance_valid(dummy):
		if dummy.maybe_eject(speed, direction):
			metrics["robot_ejected"] = true
			if impact_director != null and dummy.torso != null:
				impact_director.on_eject(dummy.torso.global_position)
			camera_event("eject", dummy.torso.global_position if dummy.torso != null else point, speed * 35.0)
			if recorder != null:
				recorder.record_event("eject", dummy.torso.global_position if dummy.torso != null else point, speed * 35.0)
	var destroyed_obstacle: bool = _handle_obstacle_hit(other, speed, point, direction)
	if destroyed_obstacle:
		metrics["obstacles_destroyed"] = int(metrics["obstacles_destroyed"]) + 1
	var impact_kind: String = "metal"
	if other != null and is_instance_valid(other) and other.has_meta("obstacle_id"):
		var hit_obstacle: Obstacle = obstacles_by_id.get(int(other.get_meta("obstacle_id")), null)
		if hit_obstacle != null:
			impact_kind = hit_obstacle.kind
	_spawn_impact_effects(point, speed, impact_kind)
	if recorder != null:
		recorder.record_event("impact", point, speed * 35.0)
	camera_event("impact", point, speed * 35.0)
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


func _spawn_impact_effects(point: Vector3, speed: float, kind: String = "metal") -> void:
	var count: int = clampi(int(speed / 5.0) + 3, 4, 12)
	for i: int in range(count):
		var angle: float = rng.randf_range(0.0, TAU)
		var velocity: Vector3 = Vector3(cos(angle) * rng.randf_range(1.5, 5.0), rng.randf_range(2.0, 6.0), sin(angle) * rng.randf_range(1.5, 5.0))
		spawn_debris(point + Vector3(0.0, 0.3, 0.0), velocity, ThemeFactory.AMBER if i % 3 == 0 else ThemeFactory.STEEL, false)
	if impact_director != null and is_instance_valid(impact_director):
		var normal: Vector3 = -vehicle.launch_velocity.normalized() if vehicle != null else Vector3.UP
		impact_director.on_impact(point, normal, speed * 35.0, speed, kind)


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
	if impact_director != null and is_instance_valid(impact_director):
		impact_director.on_explosion(at, 5.5)
	if recorder != null:
		recorder.record_event("explosion", at, 1200.0)
	camera_event("explosion", at, 1200.0)


func active_body_count() -> int:
	var active: int = 0
	for node: Node in get_tree().get_nodes_in_group("crash_body"):
		if node is RigidBody3D:
			var body: RigidBody3D = node
			if body.visible and not body.freeze:
				active += 1
	return active


func _enforce_body_budget() -> void:
	if debris == null or not is_instance_valid(debris):
		return
	var active: int = active_body_count()
	if active > body_budget:
		debris.deactivate_oldest(active - body_budget)


func _physics_process(delta: float) -> void:
	budget_accumulator += delta
	if budget_accumulator < 0.25:
		return
	budget_accumulator = 0.0
	_enforce_body_budget()
	if debris != null and is_instance_valid(debris):
		debris.trim_to_limit()


func _process(delta: float) -> void:
	if impact_director != null and is_instance_valid(impact_director):
		impact_director.update_vehicle(vehicle, delta)


func set_camera_mode(mode: String) -> void:
	if camera_director != null and is_instance_valid(camera_director):
		camera_director.set_camera_mode(mode)
		return
	if mode not in ["orbit", "close", "chase"]:
		return
	camera_mode = mode
	if orbit_camera != null:
		orbit_camera.current = mode == "orbit"
	if close_camera != null:
		close_camera.current = mode == "close"
	if chase_camera != null:
		chase_camera.current = mode == "chase"


func cycle_camera() -> String:
	if camera_director != null and is_instance_valid(camera_director):
		return camera_director.cycle_camera()
	var modes: Array[String] = ["orbit", "close", "chase"]
	var index: int = modes.find(camera_mode)
	set_camera_mode(modes[(index + 1) % modes.size()])
	return camera_mode


func orbit_by(yaw_delta: float, pitch_delta: float) -> void:
	if camera_director != null and is_instance_valid(camera_director):
		camera_director.orbit_by(yaw_delta, pitch_delta)
		return
	orbit_yaw += yaw_delta
	orbit_pitch = clampf(orbit_pitch + pitch_delta, 0.08, 1.18)
	_update_orbit_camera()


func set_orbit_target(target: Vector3) -> void:
	if camera_director != null and is_instance_valid(camera_director):
		camera_director.set_orbit_target(target)
		return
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
	if impact_director != null and is_instance_valid(impact_director):
		shake_amount = maxf(shake_amount, impact_director.trauma)
	if camera_director != null and is_instance_valid(camera_director):
		camera_director.update_camera(delta)
		var directed_camera: Camera3D = get_active_camera()
		if directed_camera != null and shake_amount > 0.01 and bool(GameState.get_setting("shake")):
			directed_camera.position += impact_director.get_shake_offset()
		return
	# Safe fallback for a world constructed without the director in a test.
	match camera_mode:
		"chase":
			if vehicle != null and vehicle.chassis != null:
				var target: Vector3 = vehicle.chassis.global_position
				chase_camera.position = target + Vector3(5.0, 3.4, 7.0)
				chase_camera.look_at(target, Vector3.UP)
		"close":
			close_camera.position = current_impact_point + Vector3(3.2, 2.0, 4.0)
			close_camera.look_at(current_impact_point, Vector3.UP)
		_:
			_update_orbit_camera()


func get_active_camera() -> Camera3D:
	if camera_director != null and is_instance_valid(camera_director):
		return camera_director.active_camera()
	if camera_mode == "close":
		return close_camera
	if camera_mode == "chase":
		return chase_camera
	return orbit_camera


func camera_event(event_name: String, point: Vector3, impulse: float = 0.0) -> void:
	if camera_director != null and is_instance_valid(camera_director):
		camera_director.on_event(event_name, point, impulse)


func reset_replay_events(time_value: float = -1.0) -> void:
	replay_event_cursor = 0
	if recorder == null or time_value < 0.0:
		return
	for marker: Dictionary in recorder.markers():
		if float(marker.get("time", 0.0)) <= time_value:
			replay_event_cursor += 1
		else:
			break


func dispatch_replay_events(from_time: float, to_time: float, include_from: bool = false) -> Array[Dictionary]:
	var dispatched: Array[Dictionary] = []
	if recorder == null:
		return dispatched
	var markers: Array[Dictionary] = recorder.markers()
	while replay_event_cursor < markers.size():
		var marker: Dictionary = markers[replay_event_cursor]
		var event_time: float = float(marker.get("time", 0.0))
		if event_time > to_time:
			break
		var in_interval: bool = event_time >= from_time if include_from else event_time > from_time
		if from_time < 0.0 or in_interval:
			_play_replay_event(marker)
			dispatched.append(marker)
		replay_event_cursor += 1
	return dispatched


func _play_replay_event(marker: Dictionary) -> void:
	var event_name: String = str(marker.get("kind", "impact"))
	var point: Vector3 = marker.get("point", Vector3.ZERO)
	var impulse: float = float(marker.get("impulse", 0.0))
	if impact_director != null and is_instance_valid(impact_director):
		match event_name:
			"launch":
				impact_director.on_launch(maxf(1.0, impulse / 35.0))
			"impact":
				impact_director.on_impact(point, Vector3.UP, impulse, maxf(1.0, impulse / 35.0), "metal")
			"part_break":
				impact_director.on_part_break(vehicle, point)
			"eject":
				impact_director.on_eject(point)
			"explosion":
				impact_director.on_explosion(point, 5.5)
			"rest":
				impact_director.on_rest()
	camera_event(event_name, point, impulse)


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
			"id": replay_id_for(body),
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
			props.append({"id": replay_id_for(prop), "visible": prop.visible, "transform": prop.transform})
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
		var prop: Node3D = _prop_by_id(int(prop_entry["id"]))
		if prop != null:
			prop.visible = bool(prop_entry["visible"])
			prop.transform = prop_entry["transform"]
	snapshot_valid = false


func begin_replay() -> void:
	replay_event_cursor = 0
	if recorder != null and recorder.recording:
		recorder.record_event("rest", current_impact_point, 0.0)
	if impact_director != null and is_instance_valid(impact_director):
		impact_director.on_rest()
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
	if body_cache.is_empty() or prop_cache.is_empty():
		_rebuild_replay_cache()
	replay_visible_ids.clear()
	var props: Array = frame.get("props", [])
	var visible_props: Dictionary = {}
	for prop_value: Variant in props:
		if typeof(prop_value) != TYPE_DICTIONARY:
			continue
		var prop_entry: Dictionary = prop_value
		var prop_id: int = int(prop_entry.get("id", 0))
		visible_props[prop_id] = true
		var prop: Node3D = _prop_by_id(prop_id)
		if prop != null:
			prop.visible = bool(prop_entry.get("visible", true))
			prop.transform = prop_entry.get("transform", prop.transform)
	for prop_id: int in prop_cache.keys():
		var cached_prop: Node3D = prop_cache[prop_id] as Node3D
		if cached_prop != null and not visible_props.has(prop_id):
			cached_prop.visible = false
	var entries: Array = frame.get("entries", [])
	for entry_value: Variant in entries:
		if typeof(entry_value) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_value
		var entry_id: int = int(entry.get("id", 0))
		var entry_body: RigidBody3D = _body_by_id(entry_id)
		if entry_body != null:
			entry_body.global_transform = entry.get("transform", entry_body.global_transform)
			entry_body.visible = true
			replay_visible_ids[entry_id] = true
	for body_id: int in body_cache.keys():
		var cached_body: RigidBody3D = body_cache[body_id] as RigidBody3D
		if cached_body != null and not replay_visible_ids.has(body_id):
			cached_body.visible = false
	if impact_director != null and is_instance_valid(impact_director):
		impact_director.trauma = float(frame.get("trauma", 0.0))


func _body_by_id(id: int) -> RigidBody3D:
	return body_cache.get(id, null) as RigidBody3D


func _prop_by_id(id: int) -> Node3D:
	return prop_cache.get(id, null) as Node3D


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
