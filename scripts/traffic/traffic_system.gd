class_name DriveTraffic
extends Node3D
## Ambient traffic for OPEN DRIVE: AI cars that follow the asphalt loop in the
## right-hand lane by arc length, keep clear spacing behind the car ahead and
## yield when the player parks in their lane. Each car is a frozen kinematic
## RigidBody3D so the player's car collides with it cleanly, and its look is a
## vertex-coloured bake of CarModel (one body draw plus four shared wheel
## meshes per car).
##
## Wiring (two lines plus the add_child):
##   traffic = DriveTraffic.new()
##   add_child(traffic)
##   traffic.setup(world, car)

signal collided(car_index: int, strength: float, position: Vector3)

const LOOP_ROAD: int = 0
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
const MAX_CARS: int = 8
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
var _centers: Array[Vector3] = []
var _rights: Array[Vector3] = []
var _arcs: PackedFloat32Array = PackedFloat32Array()
var _loop_length: float = 0.0
var _wrap_length: float = 0.0
var _body_shape: BoxShape3D = null
var _paint: StandardMaterial3D = null
var _style_meshes: Dictionary = {}
var _wheel_mesh: ArrayMesh = null


class TrafficCar:
	var body: RigidBody3D
	var wheels: Array[MeshInstance3D] = []
	var progress: float = 0.0
	var start_progress: float = 0.0
	var speed: float = 0.0
	var cruise: float = 0.0
	var wheel_roll: float = 0.0


## Spawns `count` cars on the loop, the first START_GAP ahead of the player.
func setup(world: DriveWorld, player: DriveCar, count: int = 4) -> void:
	_clear()
	if world == null or world.network == null or world.network.roads.size() <= LOOP_ROAD:
		return
	var loop: Dictionary = world.network.roads[LOOP_ROAD]
	_centers = loop["centers"]
	_rights = loop["rights"]
	_arcs = loop["arcs"]
	if _centers.size() < 3:
		return
	_wrap_length = _centers[0].distance_to(_centers[_centers.size() - 1])
	_loop_length = float(_arcs[_arcs.size() - 1]) + _wrap_length
	_player = player
	if _player != null and not _player.collided.is_connected(_on_player_collided):
		_player.collided.connect(_on_player_collided)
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
		car.start_progress = fposmod(origin + START_GAP + float(i) * _loop_length / float(total), _loop_length)
		car.progress = car.start_progress
		car.cruise = CRUISE_SPEED * SPEED_TRIM[i % SPEED_TRIM.size()]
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
		car.body.global_transform = _sample(car.progress)
		car.body.reset_physics_interpolation()


func body_of(index: int) -> RigidBody3D:
	return _cars[index].body if index >= 0 and index < _cars.size() else null


## Arc length along the loop, in metres from the loop's first sample.
func progress_of(index: int) -> float:
	return _cars[index].progress if index >= 0 and index < _cars.size() else 0.0


func speed_of(index: int) -> float:
	return _cars[index].speed if index >= 0 and index < _cars.size() else 0.0


## Pose of a car in the traffic lane at the given arc progress.
func lane_transform(progress: float) -> Transform3D:
	if _centers.size() < 3:
		return Transform3D.IDENTITY
	return _sample(progress)


func _physics_process(delta: float) -> void:
	if _cars.is_empty():
		return
	var player_s: float = -1.0
	if _player != null and is_instance_valid(_player):
		var coord: Dictionary = _project(_player.global_position)
		if bool(coord["valid"]) and absf(float(coord["lateral"]) - LANE_OFFSET) <= PLAYER_LANE_REACH:
			player_s = float(coord["s"])
	for i: int in range(_cars.size()):
		var car: TrafficCar = _cars[i]
		var target: float = car.cruise
		var ahead: float = _next_gap(i)
		if ahead < INF:
			target = minf(target, _approach_speed(ahead, target))
		if player_s >= 0.0:
			target = minf(target, _approach_speed(_ahead_distance(car.progress, player_s), target))
		if target > car.speed:
			car.speed = minf(target, car.speed + ACCELERATION * delta)
		else:
			var decel: float = HARD_BRAKING if target <= 0.0001 else BRAKING
			car.speed = maxf(target, car.speed - decel * delta)
		car.progress = fposmod(car.progress + car.speed * delta, _loop_length)
		car.wheel_roll = fposmod(car.wheel_roll + car.speed * delta / WHEEL_RADIUS, TAU)
		for wheel: MeshInstance3D in car.wheels:
			wheel.rotation.x = car.wheel_roll
		car.body.global_transform = _sample(car.progress)


## Speed that still allows stopping MIN_GAP behind an obstacle `gap` metres ahead.
func _approach_speed(gap: float, cruise: float) -> float:
	var room: float = gap - MIN_GAP
	if room <= 0.0:
		return 0.0
	return minf(cruise, minf(room * FOLLOW_GAIN, sqrt(room * 2.0 * BRAKING)))


func _next_gap(index: int) -> float:
	var best: float = INF
	for j: int in range(_cars.size()):
		if j != index:
			best = minf(best, _ahead_distance(_cars[index].progress, _cars[j].progress))
	return best


func _ahead_distance(from: float, to: float) -> float:
	return fposmod(to - from, _loop_length)


func _sample(progress: float) -> Transform3D:
	var s: float = fposmod(progress, _loop_length)
	var n: int = _centers.size()
	var lo: int = 0
	var hi: int = n - 1
	while lo < hi:
		var mid: int = (lo + hi + 1) >> 1
		if _arcs[mid] <= s:
			lo = mid
		else:
			hi = mid - 1
	var next: int = (lo + 1) % n
	var seg_len: float = (_arcs[next] - _arcs[lo]) if next > lo else _wrap_length
	var t: float = clampf((s - _arcs[lo]) / maxf(seg_len, 0.0001), 0.0, 1.0)
	var center: Vector3 = _centers[lo].lerp(_centers[next], t)
	var right: Vector3 = _rights[lo].lerp(_rights[next], t).normalized()
	var position: Vector3 = center + right * LANE_OFFSET + Vector3(0.0, RoadNetwork.DECK_Y + RIDE_HEIGHT, 0.0)
	var yaw: float = atan2(-right.z, right.x)
	return Transform3D(Basis(Vector3.UP, yaw), position)


## Projects a world point onto the loop: arc progress and signed lateral offset
## from the centreline (positive to the right of the driving direction).
func _project(point: Vector3) -> Dictionary:
	var invalid: Dictionary = {"valid": false, "s": 0.0, "lateral": 0.0}
	var n: int = _centers.size()
	if n < 3:
		return invalid
	var best: int = 0
	var best_d2: float = INF
	for i: int in range(n):
		var center: Vector3 = _centers[i]
		var dx: float = center.x - point.x
		var dz: float = center.z - point.z
		var d2: float = dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best = i
	var found: bool = false
	var best_dist: float = INF
	var out_s: float = 0.0
	var out_lateral: float = 0.0
	for offset: int in range(-1, 1):
		var a_index: int = posmod(best + offset, n)
		var b_index: int = (a_index + 1) % n
		var a: Vector3 = _centers[a_index]
		var b: Vector3 = _centers[b_index]
		var abx: float = b.x - a.x
		var abz: float = b.z - a.z
		var len2: float = abx * abx + abz * abz
		if len2 < 0.0001:
			continue
		var t: float = clampf(((point.x - a.x) * abx + (point.z - a.z) * abz) / len2, 0.0, 1.0)
		var q: Vector3 = a.lerp(b, t)
		var dist: float = Vector2(point.x - q.x, point.z - q.z).length()
		if found and dist >= best_dist:
			continue
		var right: Vector3 = _rights[a_index].lerp(_rights[b_index], t)
		if right.length_squared() < 0.0001:
			continue
		right = right.normalized()
		found = true
		best_dist = dist
		out_lateral = Vector2(point.x - q.x, point.z - q.z).dot(Vector2(right.x, right.z))
		var seg_len: float = (_arcs[b_index] - _arcs[a_index]) if b_index > a_index else _wrap_length
		out_s = fposmod(float(_arcs[a_index]) + seg_len * t, _loop_length)
	return {"valid": found, "s": out_s, "lateral": out_lateral}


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
	body.global_transform = _sample(car.progress)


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
