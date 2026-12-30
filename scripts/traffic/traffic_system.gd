class_name DriveTraffic
extends Node3D
## Ambient traffic for OPEN DRIVE: AI cars that follow the analytic infinite
## road in the right-hand lane by road distance z, keep clear spacing behind the
## car ahead, yield when the player parks in their lane and recycle back behind
## the player once they are far out of view. Each car is a frozen kinematic
## RigidBody3D so the player's car collides with it cleanly, and its look is a
## vertex-coloured bake of CarModel (one body draw plus four shared wheel
## meshes per car).
##
## Wiring (two lines plus the add_child):
##   traffic = DriveTraffic.new()
##   add_child(traffic)
##   traffic.setup(world, car)

signal collided(car_index: int, strength: float, position: Vector3)

const LANE_OFFSET: float = 1.7
const CRUISE_SPEED: float = 10.5
const SPEED_TRIM: Array[float] = [0.93, 1.0, 1.05]
const MIN_GAP: float = 7.4
const FOLLOW_GAIN: float = 0.85
const ACCELERATION: float = 2.2
const BRAKING: float = 5.5
const HARD_BRAKING: float = 8.5
const PLAYER_LANE_REACH: float = 2.2
const START_GAP: float = 42.0
const SPAWN_SPACING: float = 26.0
## A car this far behind the player is out of the chase view and re-enters far
## ahead, keeping a steady stream of traffic in front.
const RECYCLE_BEHIND: float = 60.0
const RECYCLE_AHEAD: float = 1500.0
## Recycled cars re-enter far ahead (well into the fog) and fade in over
## FADE_TIME so nothing ever pops into view.
const SPAWN_AHEAD: float = 430.0
const FADE_TIME: float = 1.1
const SPAWN_BEHIND: float = 300.0
## A car this far behind the player speeds up to catch up instead of being
## popped in ahead of the camera.
const CATCH_UP_GAP: float = 45.0
## Cruise share of the player's speed while driving, so traffic is always in
## sight instead of freezing in the mirror.
const PACE_FACTOR: float = 0.82
const CATCH_UP_SPEED: float = 31.0
const MAX_CARS: int = 16
const RIDE_HEIGHT: float = 0.645
const WHEEL_RADIUS: float = 0.34
const WHEEL_REST: float = 0.30
const WHEEL_MOUNTS: Array[Vector3] = [
	Vector3(0.80, 0.0, -1.34),
	Vector3(-0.80, 0.0, -1.34),
	Vector3(0.80, 0.0, 1.36),
	Vector3(-0.80, 0.0, 1.36),
]
const BODY_SIZE: Vector3 = Vector3(1.74, 0.62, 3.86)
const BODY_CENTER: Vector3 = Vector3(0.0, 0.12, 0.0)
const STYLES: Array[Dictionary] = [
	{"style": CarModel.BodyStyle.COUPE, "paint": Color("e0653f"), "roof": Color("f2e5cb")},
	{"style": CarModel.BodyStyle.PICKUP, "paint": Color("4b8a8f"), "roof": Color("efe3c8")},
	{"style": CarModel.BodyStyle.COUPE, "paint": Color("e2b04a"), "roof": Color("f4ecd8")},
]

var car_count: int:
	get:
		return _cars.size()
var collision_count: int = 0

var _cars: Array[TrafficCar] = []
var _player: DriveCar = null
var _world: DriveWorld = null
var _body_shape: BoxShape3D = null
var _cruise_scale: float = 1.0
var _lanes: int = 1
var _lane_width: float = 3.4
var _paint: StandardMaterial3D = null
var _style_meshes: Dictionary = {}
var _wheel_mesh: ArrayMesh = null


class TrafficCar:
	var index: int = 0
	var body: RigidBody3D
	var wheels: Array[MeshInstance3D] = []
	var progress: float = 0.0
	var start_progress: float = 0.0
	var speed: float = 0.0
	var cruise: float = 0.0
	var wheel_roll: float = 0.0
	var lane: float = LANE_OFFSET
	var fade: float = 0.0


## Spawns `count` cars on the loop, the first START_GAP ahead of the player.
func setup(world: DriveWorld, player: DriveCar, count: int = 4) -> void:
	_clear()
	if world == null:
		return
	_world = world
	_player = player
	if _player != null and not _player.collided.is_connected(_on_player_collided):
		_player.collided.connect(_on_player_collided)
	var profile: Dictionary = {}
	var infinite: Variant = world.get("infinite")
	if infinite == null:
		infinite = world
	if infinite != null and infinite.get("map_profile") != null:
		profile = infinite.get("map_profile") as Dictionary
	count = int(profile.get("traffic", count))
	_cruise_scale = float(profile.get("cruise", CRUISE_SPEED)) / CRUISE_SPEED
	_lanes = maxi(1, int(profile.get("lanes", 1)))
	_lane_width = float(profile.get("lane_width", 3.4))
	var origin: float = 0.0
	if _player != null:
		var coord: Dictionary = _project(_player.global_position)
		if bool(coord["valid"]):
			origin = float(coord["s"])
	_body_shape = BoxShape3D.new()
	_body_shape.size = BODY_SIZE
	_paint = _make_paint_material()
	var total: int = clampi(count, 0, MAX_CARS)
	for i: int in range(total):
		var car: TrafficCar = TrafficCar.new()
		car.index = i
		car.start_progress = origin + START_GAP + float(i) * SPAWN_SPACING
		car.progress = car.start_progress
		car.cruise = CRUISE_SPEED * _cruise_scale * SPEED_TRIM[i % SPEED_TRIM.size()]
		car.lane = LANE_OFFSET + float(i % _lanes) * _lane_width
		_build_car(i, car)
		_cars.append(car)


## Returns every car to its spawn point, stopped, and clears the counters.
func reset() -> void:
	collision_count = 0
	for car: TrafficCar in _cars:
		car.progress = car.start_progress
		car.speed = 0.0
		car.wheel_roll = 0.0
		for wheel: MeshInstance3D in car.wheels:
			wheel.rotation.x = 0.0
		car.body.global_transform = _sample(car.progress, car.lane)
		car.body.reset_physics_interpolation()


func body_of(index: int) -> RigidBody3D:
	return _cars[index].body if index >= 0 and index < _cars.size() else null


## Road distance z of the car along the infinite road.
func progress_of(index: int) -> float:
	return _cars[index].progress if index >= 0 and index < _cars.size() else 0.0


func speed_of(index: int) -> float:
	return _cars[index].speed if index >= 0 and index < _cars.size() else 0.0


## Pose of a car in the traffic lane at the given road distance z.
func lane_transform(progress: float) -> Transform3D:
	if _world == null or _world.infinite == null:
		return Transform3D.IDENTITY
	return _sample(progress)


func _physics_process(delta: float) -> void:
	if _cars.is_empty():
		return
	var player_s: float = 0.0
	var player_z: float = 0.0
	var player_in_lane: bool = false
	var player_speed: float = 0.0
	if _player != null and is_instance_valid(_player):
		player_speed = maxf(0.0, _player.forward_speed())
		var coord: Dictionary = _project(_player.global_position)
		if bool(coord["valid"]):
			player_z = float(coord["s"])
			if absf(float(coord["lateral"]) - LANE_OFFSET) <= PLAYER_LANE_REACH:
				player_s = player_z
				player_in_lane = true
	for i: int in range(_cars.size()):
		var car: TrafficCar = _cars[i]
		# Cars ahead cruise at their own speed so the player catches up to them;
		# cars behind keep pace and get a boost to rejoin.
		var target: float = car.cruise
		var gap_ahead: float = car.progress - player_z
		if gap_ahead < 20.0 and player_speed > 1.0:
			target = clampf(maxf(car.cruise, player_speed * PACE_FACTOR), car.cruise, CATCH_UP_SPEED)
		if player_z - car.progress > CATCH_UP_GAP:
			target = clampf(maxf(target, player_speed + 2.5), car.cruise, CATCH_UP_SPEED)
		var ahead: float = _next_gap(i)
		if ahead < INF:
			target = minf(target, _approach_speed(ahead, target))
		if player_in_lane:
			var player_gap: float = player_s - car.progress
			if player_gap > 0.0:
				target = minf(target, _approach_speed(player_gap, target))
		if target > car.speed:
			car.speed = minf(target, car.speed + ACCELERATION * delta)
		else:
			var decel: float = HARD_BRAKING if target <= 0.0001 else BRAKING
			car.speed = maxf(target, car.speed - decel * delta)
		car.progress += car.speed * delta
		_recycle(car, player_z)
		if car.fade > 0.0:
			car.fade = maxf(0.0, car.fade - delta / FADE_TIME)
			_apply_fade(car, car.fade)
		car.wheel_roll = fposmod(car.wheel_roll + car.speed * delta / WHEEL_RADIUS, TAU)
		for wheel: MeshInstance3D in car.wheels:
			wheel.rotation.x = car.wheel_roll
		car.body.global_transform = _sample(car.progress, car.lane)


## Brings a car that fell far behind the player back well ahead of them (or one
## that drifted far ahead back behind), always outside the visible range, so
## traffic stays around without popping in front of the camera.
func _recycle(car: TrafficCar, player_z: float) -> void:
	if car.progress < player_z - RECYCLE_BEHIND:
		car.progress = player_z + SPAWN_AHEAD + float(car.index) * SPAWN_SPACING
		car.speed = car.cruise
		car.fade = 1.0
		_apply_fade(car, 1.0)
	elif car.progress > player_z + RECYCLE_AHEAD:
		car.progress = player_z - SPAWN_BEHIND - float(car.index) * SPAWN_SPACING
		car.speed = car.cruise
	car.body.global_transform = _sample(car.progress, car.lane)


## Translucent re-entry: 1 = fully faded out, 0 = solid.
func _apply_fade(car: TrafficCar, amount: float) -> void:
	if car.body == null:
		return
	for child: Node in car.body.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).transparency = clampf(amount, 0.0, 1.0)


## Speed that still allows stopping MIN_GAP behind an obstacle `gap` metres ahead.
func _approach_speed(gap: float, cruise: float) -> float:
	var room: float = gap - MIN_GAP
	if room <= 0.0:
		return 0.0
	return minf(cruise, minf(room * FOLLOW_GAIN, sqrt(room * 2.0 * BRAKING)))


func _next_gap(index: int) -> float:
	var best: float = INF
	for j: int in range(_cars.size()):
		if j == index:
			continue
		var gap: float = _ahead_distance(_cars[index].progress, _cars[j].progress)
		if gap > 0.0:
			best = minf(best, gap)
	return best


func _ahead_distance(from: float, to: float) -> float:
	return to - from


func _sample(progress: float, lane: float = LANE_OFFSET) -> Transform3D:
	if _world == null or _world.infinite == null:
		return Transform3D.IDENTITY
	var point: Dictionary = _world.infinite.road_point(progress)
	var center: Vector3 = point["pos"] as Vector3
	var right: Vector3 = point["right"] as Vector3
	var tangent: Vector3 = point["tangent"] as Vector3
	var position: Vector3 = center + right * lane + Vector3(0.0, RIDE_HEIGHT, 0.0)
	var yaw: float = atan2(-tangent.x, -tangent.z)
	return Transform3D(Basis(Vector3.UP, yaw), position)


## Projects a world point onto the road: road distance z and signed lateral
## offset from the centreline (positive to the right of the road's right).
func _project(point: Vector3) -> Dictionary:
	var invalid: Dictionary = {"valid": false, "s": 0.0, "lateral": 0.0}
	if _world == null or _world.infinite == null:
		return invalid
	var near: Dictionary = _world.infinite.nearest_road(point)
	var pos: Vector3 = near["pos"] as Vector3
	var right: Vector3 = near["right"] as Vector3
	var rel: Vector3 = point - pos
	var lateral: float = rel.x * right.x + rel.z * right.z
	return {"valid": bool(near["valid"]), "s": float(near["z"]), "lateral": lateral}


func _on_player_collided(strength: float, at: Vector3, kind: String) -> void:
	if kind != "traffic":
		return
	collision_count += 1
	var nearest: int = -1
	var nearest_d: float = INF
	for i: int in range(_cars.size()):
		var d: float = _cars[i].body.global_position.distance_squared_to(at)
		if d < nearest_d:
			nearest_d = d
			nearest = i
	collided.emit(nearest, strength, at)


func _clear() -> void:
	if _player != null and is_instance_valid(_player) and _player.collided.is_connected(_on_player_collided):
		_player.collided.disconnect(_on_player_collided)
	_player = null
	for car: TrafficCar in _cars:
		if is_instance_valid(car.body):
			car.body.queue_free()
	_cars.clear()
	collision_count = 0


func _build_car(index: int, car: TrafficCar) -> void:
	var body: RigidBody3D = RigidBody3D.new()
	body.name = "TrafficCar%d" % index
	body.freeze = true
	body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	body.collision_layer = 1
	body.collision_mask = 1
	body.set_meta("kind", "traffic")
	body.set_meta("surface", "asphalt")
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	shape.position = BODY_CENTER
	shape.shape = _body_shape
	body.add_child(shape)
	var shell: MeshInstance3D = MeshInstance3D.new()
	shell.name = "Body"
	shell.mesh = _style_mesh(index % STYLES.size())
	body.add_child(shell)
	for i: int in range(WHEEL_MOUNTS.size()):
		var wheel: MeshInstance3D = MeshInstance3D.new()
		wheel.name = "Wheel%d" % i
		wheel.mesh = _wheel_mesh
		wheel.position = WHEEL_MOUNTS[i] - Vector3(0.0, WHEEL_REST, 0.0)
		# The body already casts the car shadow; skipping the wheels keeps the
		# shadow-pass draw calls of four cars inside the traffic budget.
		wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(wheel)
		car.wheels.append(wheel)
	car.body = body
	add_child(body)
	body.global_transform = _sample(car.progress, car.lane)


# --- Baked CarModel visuals ------------------------------------------------

func _make_paint_material() -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.resource_name = "traffic_paint"
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.48
	material.metallic = 0.16
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


## Collapses a CarModel style into one vertex-coloured surface; the wheel mesh
## is captured from the same model so both share the paint material.
func _style_mesh(variant: int) -> ArrayMesh:
	if _style_meshes.has(variant):
		return _style_meshes[variant] as ArrayMesh
	var spec: Dictionary = STYLES[variant]
	var model: CarModel = CarModel.new()
	model.body_style = int(spec["style"])
	model.paint_color = spec["paint"] as Color
	model.roof_color = spec["roof"] as Color
	model.build()
	if _wheel_mesh == null:
		var source: MeshInstance3D = model.get_node_or_null("Wheel0/Spin/Wheel") as MeshInstance3D
		if source != null:
			_wheel_mesh = _baked_mesh(source.mesh)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for child: Node in model.get_children():
		if child is MeshInstance3D:
			var part: MeshInstance3D = child as MeshInstance3D
			_append_surfaces(st, part.mesh, part.transform)
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, _paint)
	model.free()
	_style_meshes[variant] = mesh
	return mesh


func _baked_mesh(source: Mesh) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_surfaces(st, source, Transform3D.IDENTITY)
	var mesh: ArrayMesh = st.commit()
	if mesh != null and mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, _paint)
	return mesh


func _append_surfaces(st: SurfaceTool, mesh: Mesh, xform: Transform3D) -> void:
	if mesh == null:
		return
	var normal_basis: Basis = xform.basis.inverse().transposed()
	for surface: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var color: Color = _surface_color(mesh.surface_get_material(surface))
		var count: int = indices.size() if indices.size() > 0 else vertices.size()
		for k: int in range(count):
			var index: int = indices[k] if indices.size() > 0 else k
			var normal: Vector3 = normals[index] if index < normals.size() else Vector3.UP
			st.set_normal((normal_basis * normal).normalized())
			st.set_uv(uvs[index] if index < uvs.size() else Vector2.ZERO)
			st.set_color(color)
			st.add_vertex(xform * vertices[index])


func _surface_color(material: Material) -> Color:
	var standard: StandardMaterial3D = material as StandardMaterial3D
	if standard == null:
		return Color.WHITE
	var color: Color = standard.albedo_color
	return Color(color.r, color.g, color.b, 1.0)
