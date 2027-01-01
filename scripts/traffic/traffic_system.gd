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
## Fired shortly before a random event starts so the HUD can announce it.
signal event_announced(event_id: String, title: String, seconds: float)
## Fired when an event becomes active (duration = active time) and when it
## ends (event_id and title empty, duration 0).
signal event_changed(event_id: String, title: String, duration: float)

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
## F1 event livery: the coupe shell repainted with bright racing colours plus a
## rear wing, front splitter and exhaust trail, a lowered/widened stance and a
## fast convoy speed.
const F1_STYLES: Array[Dictionary] = [
	{"style": CarModel.BodyStyle.COUPE, "paint": Color("e21d2b"), "roof": Color("f5f1e6")},
	{"style": CarModel.BodyStyle.COUPE, "paint": Color("f2c81c"), "roof": Color("17181d")},
	{"style": CarModel.BodyStyle.COUPE, "paint": Color("1f7ae0"), "roof": Color("f5f1e6")},
]
const F1_SPEED_SCALE: float = 1.7
const F1_ACCEL_SCALE: float = 1.6
const F1_GAP_SCALE: float = 0.7
const F1_SHELL_SCALE: Vector3 = Vector3(1.12, 0.84, 1.08)
const F1_SHELL_OFFSET: Vector3 = Vector3(0.0, -0.09, 0.0)
const DRIFT_MAX_ANGLE: float = 0.42
## Highway vehicle mix: 0 car, 1 van, 2 truck.
const KIND_CAR: int = 0
const KIND_VAN: int = 1
const KIND_TRUCK: int = 2
const KIND_SPEED: Array[float] = [1.0, 0.9, 0.76]
const TRUCK_MOUNTS: Array[Vector3] = [
	Vector3(0.95, 0.0, -2.3),
	Vector3(-0.95, 0.0, -2.3),
	Vector3(0.95, 0.0, 2.0),
	Vector3(-0.95, 0.0, 2.0),
]
const VAN_MOUNTS: Array[Vector3] = [
	Vector3(0.90, 0.0, -1.7),
	Vector3(-0.90, 0.0, -1.7),
	Vector3(0.90, 0.0, 1.7),
	Vector3(-0.90, 0.0, 1.7),
]
const ONCOMING_COUNT: int = 5
## Police cruiser livery used while the player is on the highway stretch.
const POLICE_STYLE: Dictionary = {"style": CarModel.BodyStyle.COUPE, "paint": Color("f4f6f9"), "roof": Color("171b23")}
const DRIFT_WOBBLE: float = 0.17
const DRIFT_SWAY: float = 0.45
const DRIFT_STEER: float = 0.7

var car_count: int:
	get:
		return _cars.size()
var collision_count: int = 0
var events_enabled: bool = true:
	set(value):
		events_enabled = value
		if _director != null:
			_director.enabled = value
var event_phase: String:
	get:
		return _director.phase if _director != null else "idle"
var current_event: String:
	get:
		return _director.event_id if _director != null and _director.phase == "active" else ""
var event_title: String:
	get:
		return _director.title() if _director != null and _director.phase != "idle" else ""
var event_time_left: float:
	get:
		return _director.time_left if _director != null and _director.phase != "idle" else 0.0
var event_warning: bool:
	get:
		return _director != null and _director.phase == "warning"

var _cars: Array[TrafficCar] = []
var _player: DriveCar = null
var _world: DriveWorld = null
var _body_shape: BoxShape3D = null
var _cruise_scale: float = 1.0
var _lanes: int = 1
var _lane_width: float = 3.4
var _paint: StandardMaterial3D = null
var _police_mesh_res: ArrayMesh = null
var _blink: float = 0.0
var _police_profile: bool = false
var _kind_meshes: Dictionary = {}
var _shape_car: BoxShape3D = null
var _shape_van: BoxShape3D = null
var _shape_truck: BoxShape3D = null
var _oncoming: Array[Dictionary] = []
var _style_meshes: Dictionary = {}
var _f1_meshes: Dictionary = {}
var _wheel_mesh: ArrayMesh = null
var _director: TrafficEventDirector = null
var _fx_mesh_res: SphereMesh = null
var _fx_material: StandardMaterial3D = null
var _fx_ramp_res: Gradient = null
var _wing_mesh: BoxMesh = null
var _splitter_mesh: BoxMesh = null
var _wing_material: StandardMaterial3D = null


class TrafficCar:
	var index: int = 0
	var variant: int = 0
	var body: RigidBody3D
	var shell: MeshInstance3D
	var wing: MeshInstance3D
	var splitter: MeshInstance3D
	var fx: CPUParticles3D
	var wheels: Array[MeshInstance3D] = []
	var progress: float = 0.0
	var start_progress: float = 0.0
	var speed: float = 0.0
	var cruise: float = 0.0
	var wheel_roll: float = 0.0
	var lane: float = LANE_OFFSET
	var fade: float = 0.0
	var drift_phase: float = 0.0
	var drift_angle: float = 0.0
	var drift_side: float = 0.0
	var police: bool = false
	var light_bar: Node3D
	var kind: int = 0


## Spawns `count` cars on the loop, the first START_GAP ahead of the player.
func setup(world: DriveWorld, player: DriveCar, count: int = 4) -> void:
	_clear()
	if world == null:
		return
	_world = world
	_player = player
	if _player != null and not _player.collided.is_connected(_on_player_collided):
		_player.collided.connect(_on_player_collided)
	if _director == null:
		_director = TrafficEventDirector.new()
		_director.event_warning.connect(_on_director_warning)
		_director.event_started.connect(_on_director_started)
		_director.event_ended.connect(_on_director_ended)
	_director.enabled = events_enabled
	_director.reset()
	var profile: Dictionary = {}
	var infinite: Variant = world.get("infinite")
	if infinite == null:
		infinite = world
	if infinite != null and infinite.get("map_profile") != null:
		profile = infinite.get("map_profile") as Dictionary
	count = int(profile.get("traffic", count))
	_cruise_scale = float(profile.get("cruise", CRUISE_SPEED)) / CRUISE_SPEED
	_police_profile = bool(profile.get("police_traffic", false))
	_lanes = maxi(1, int(profile.get("lanes", 1)))
	_lane_width = float(profile.get("lane_width", 3.4))
	var origin: float = 0.0
	if _player != null:
		var coord: Dictionary = _project(_player.global_position)
		if bool(coord["valid"]):
			origin = float(coord["s"])
	_body_shape = BoxShape3D.new()
	_body_shape.size = BODY_SIZE
	if _shape_car == null:
		_shape_car = _body_shape
		_shape_van = BoxShape3D.new()
		_shape_van.size = Vector3(2.05, 1.95, 5.1)
		_shape_truck = BoxShape3D.new()
		_shape_truck.size = Vector3(2.3, 2.6, 7.4)
	_paint = _make_paint_material()
	var total: int = clampi(count, 0, MAX_CARS)
	for i: int in range(total):
		var car: TrafficCar = TrafficCar.new()
		car.index = i
		car.start_progress = origin + START_GAP + float(i) * SPAWN_SPACING
		car.progress = car.start_progress
		car.kind = _kind_for(i)
		car.cruise = CRUISE_SPEED * _cruise_scale * SPEED_TRIM[i % SPEED_TRIM.size()] * float(KIND_SPEED[car.kind])
		car.lane = LANE_OFFSET + float(i % _lanes) * _lane_width
		_build_car(i, car)
		_cars.append(car)
	_build_oncoming(origin)


## Returns every car to its spawn point, stopped, and clears the counters.
func reset() -> void:
	collision_count = 0
	for car: TrafficCar in _cars:
		car.progress = car.start_progress
		car.speed = 0.0
		car.wheel_roll = 0.0
		car.drift_phase = 0.0
		car.drift_angle = 0.0
		car.drift_side = 0.0
		for wheel: MeshInstance3D in car.wheels:
			wheel.rotation = Vector3.ZERO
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
	if _director != null:
		_director.advance(delta)
	if _cars.is_empty():
		return
	var event: String = current_event
	var f1: bool = event == TrafficEventDirector.F1
	var drifting: bool = event == TrafficEventDirector.DRIFT
	var speed_scale: float = F1_SPEED_SCALE if f1 else 1.0
	var accel_scale: float = F1_ACCEL_SCALE if f1 else 1.0
	var gap_scale: float = F1_GAP_SCALE if f1 else 1.0
	var player_s: float = 0.0
	var player_z: float = 0.0
	var player_in_lane: bool = false
	var player_speed: float = 0.0
	if _player != null and is_instance_valid(_player):
		player_speed = maxf(0.0, _player.forward_speed())
		var coord: Dictionary = _project(_player.global_position)
		if bool(coord["valid"]):
			player_z = float(coord["s"])
			if absf(float(coord["lateral"]) - _lane_lateral(player_z, LANE_OFFSET)) <= PLAYER_LANE_REACH:
				player_s = player_z
				player_in_lane = true
	_blink += delta
	_update_oncoming(delta, player_z)
	var police_here: bool = _police_wanted(player_z)
	for i: int in range(_cars.size()):
		var car: TrafficCar = _cars[i]
		if i == 0:
			_set_police(car, police_here)
		if car.police and car.light_bar != null:
			var flash: bool = int(_blink * 5.0) % 2 == 0
			(car.light_bar.get_child(0) as Node3D).visible = flash
			(car.light_bar.get_child(1) as Node3D).visible = not flash
		# Cars ahead cruise at their own speed so the player catches up to them;
		# cars behind keep pace and get a boost to rejoin.
		var cruise: float = car.cruise * speed_scale
		var top_speed: float = CATCH_UP_SPEED * speed_scale
		var target: float = cruise
		var gap_ahead: float = car.progress - player_z
		if gap_ahead < 20.0 and player_speed > 1.0:
			target = clampf(maxf(cruise, player_speed * PACE_FACTOR * speed_scale), cruise, top_speed)
		if player_z - car.progress > CATCH_UP_GAP:
			target = clampf(maxf(target, (player_speed + 2.5) * speed_scale), cruise, top_speed)
		var ahead: float = _next_gap(i)
		if ahead < INF:
			target = minf(target, _approach_speed(ahead, target, MIN_GAP * gap_scale))
		if player_in_lane:
			var player_gap: float = player_s - car.progress
			if player_gap > 0.0:
				target = minf(target, _approach_speed(player_gap, target))
		if target > car.speed:
			car.speed = minf(target, car.speed + ACCELERATION * accel_scale * delta)
		else:
			var decel: float = HARD_BRAKING if target <= 0.0001 else BRAKING
			car.speed = maxf(target, car.speed - decel * delta)
		car.progress += car.speed * delta
		_recycle(car, player_z)
		if car.fade > 0.0:
			car.fade = maxf(0.0, car.fade - delta / FADE_TIME)
			_apply_fade(car, car.fade)
		car.wheel_roll = fposmod(car.wheel_roll + car.speed * delta / WHEEL_RADIUS, TAU)
		if drifting:
			car.drift_phase = fposmod(car.drift_phase + delta * (1.3 + car.speed * 0.09), TAU)
			var bend: float = _bend(car.progress)
			car.drift_angle = clampf(bend * 1.8, -DRIFT_MAX_ANGLE, DRIFT_MAX_ANGLE) + sin(car.drift_phase) * DRIFT_WOBBLE
			car.drift_side = sin(car.drift_phase * 0.65) * DRIFT_SWAY
		else:
			car.drift_angle = move_toward(car.drift_angle, 0.0, delta * 2.8)
			car.drift_side = move_toward(car.drift_side, 0.0, delta * 2.2)
		var steer: float = clampf(-car.drift_angle * DRIFT_STEER, -0.5, 0.5)
		for w: int in range(car.wheels.size()):
			car.wheels[w].rotation = Vector3(car.wheel_roll, steer if w < 2 else 0.0, 0.0)
		car.body.global_transform = _sample(car.progress, car.lane, car.drift_angle, car.drift_side)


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


## Speed that still allows stopping `min_gap` behind an obstacle `gap` metres ahead.
func _approach_speed(gap: float, cruise: float, min_gap: float = MIN_GAP) -> float:
	var room: float = gap - min_gap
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


func _sample(progress: float, lane: float = LANE_OFFSET, yaw_offset: float = 0.0, lateral: float = 0.0) -> Transform3D:
	if _world == null or _world.infinite == null:
		return Transform3D.IDENTITY
	var point: Dictionary = _world.infinite.road_point(progress)
	var center: Vector3 = point["pos"] as Vector3
	var right: Vector3 = point["right"] as Vector3
	var tangent: Vector3 = point["tangent"] as Vector3
	var position: Vector3 = center + right * (_lane_lateral(progress, lane) + lateral) + Vector3(0.0, RIDE_HEIGHT, 0.0)
	var yaw: float = atan2(-tangent.x, -tangent.z) + yaw_offset
	return Transform3D(Basis(Vector3.UP, yaw), position)


## Lateral offset of a traffic lane: on the normal road the lane sits right of
## the centreline; on the divided highway it mirrors across the median so the
## median stays on the driver's left. Blends across the widening ramp.
func _lane_lateral(progress: float, lane: float) -> float:
	var f: float = _highway_at(progress)
	return lerpf(lane, -(lane + 0.6), f)


func _highway_at(progress: float) -> float:
	var infinite: Variant = _world.get("infinite") if _world != null else null
	if infinite == null or not infinite.has_method("highway_factor"):
		return 0.0
	return clampf(float(infinite.call("highway_factor", progress)), 0.0, 1.0)


## Road curvature ahead of `progress` (radians over the next 6 m); drives how
## hard a drifting car angles into the corner.
func _bend(progress: float) -> float:
	if _world == null or _world.infinite == null:
		return 0.0
	var here: Vector3 = _world.infinite.road_point(progress)["tangent"] as Vector3
	var ahead: Vector3 = _world.infinite.road_point(progress + 6.0)["tangent"] as Vector3
	return wrapf(atan2(-ahead.x, -ahead.z) - atan2(-here.x, -here.z), -PI, PI)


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
	if _director != null:
		var was_active: bool = _director.phase == "active"
		_director.reset()
		if was_active:
			event_changed.emit("", "", 0.0)
	for car: TrafficCar in _cars:
		if is_instance_valid(car.body):
			car.body.queue_free()
	_cars.clear()
	for entry: Dictionary in _oncoming:
		var node: Variant = entry.get("node")
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	_oncoming.clear()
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
	car.variant = index % STYLES.size()
	var shell: MeshInstance3D = MeshInstance3D.new()
	shell.name = "Body"
	shell.mesh = _style_mesh(car.variant)
	if car.kind != KIND_CAR:
		shell.mesh = _kind_mesh(car.kind, car.variant)
		shape.shape = _shape_van if car.kind == KIND_VAN else _shape_truck
		shape.position = Vector3(0.0, 1.35, 0.0) if car.kind == KIND_VAN else Vector3(0.0, 1.6, -0.3)
	body.add_child(shell)
	car.shell = shell
	var mounts: Array[Vector3] = WHEEL_MOUNTS
	if car.kind == KIND_VAN:
		mounts = VAN_MOUNTS
	elif car.kind == KIND_TRUCK:
		mounts = TRUCK_MOUNTS
	for i: int in range(mounts.size()):
		var wheel: MeshInstance3D = MeshInstance3D.new()
		wheel.name = "Wheel%d" % i
		wheel.mesh = _wheel_mesh
		wheel.position = mounts[i] - Vector3(0.0, WHEEL_REST, 0.0)
		# The body already casts the car shadow; skipping the wheels keeps the
		# shadow-pass draw calls of four cars inside the traffic budget.
		wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(wheel)
		car.wheels.append(wheel)
	_build_fast_kit(body, car)
	_build_light_bar(body, car)
	_build_event_fx(body, car)
	car.body = body
	add_child(body)
	body.global_transform = _sample(car.progress, car.lane)


# --- Random events ---------------------------------------------------------

## Starts an event immediately (no warning) for tests and dev triggers.
func force_event(event_id: String, duration: float = 0.0) -> void:
	if _director == null:
		return
	_director.force(event_id, duration)


func cancel_event() -> void:
	if _director == null:
		return
	_director.cancel()


func _on_director_warning(event_id: String, title: String, seconds: float) -> void:
	event_announced.emit(event_id, title, seconds)


func _on_director_started(event_id: String, title: String, duration: float) -> void:
	_apply_event(event_id)
	event_changed.emit(event_id, title, duration)


func _on_director_ended(_event_id: String) -> void:
	_apply_event("")
	event_changed.emit("", "", 0.0)


func _apply_event(event_id: String) -> void:
	var f1: bool = event_id == TrafficEventDirector.F1
	var drift: bool = event_id == TrafficEventDirector.DRIFT
	for car: TrafficCar in _cars:
		if car.shell != null:
			car.shell.mesh = _f1_mesh(car.variant) if f1 else (_police_mesh() if car.police else _style_mesh(car.variant))
			car.shell.scale = F1_SHELL_SCALE if f1 else Vector3.ONE
			car.shell.position = F1_SHELL_OFFSET if f1 else Vector3.ZERO
		if car.wing != null:
			car.wing.visible = f1
		if car.splitter != null:
			car.splitter.visible = f1
		if car.light_bar != null:
			car.light_bar.visible = car.police and not f1
		_configure_event_fx(car, event_id if f1 or drift else "")
		if not drift:
			car.drift_angle = 0.0
			car.drift_side = 0.0


func _build_fast_kit(body: RigidBody3D, car: TrafficCar) -> void:
	if _wing_mesh == null:
		_wing_material = StandardMaterial3D.new()
		_wing_material.albedo_color = Color("16181d")
		_wing_material.roughness = 0.4
		_wing_material.metallic = 0.35
		_wing_mesh = BoxMesh.new()
		_wing_mesh.size = Vector3(2.1, 0.07, 0.38)
		_wing_mesh.material = _wing_material
		_splitter_mesh = BoxMesh.new()
		_splitter_mesh.size = Vector3(2.36, 0.05, 0.32)
		_splitter_mesh.material = _wing_material
	var wing: MeshInstance3D = MeshInstance3D.new()
	wing.name = "F1Wing"
	wing.mesh = _wing_mesh
	wing.position = Vector3(0.0, 0.52, 1.98)
	wing.visible = false
	wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(wing)
	car.wing = wing
	var splitter: MeshInstance3D = MeshInstance3D.new()
	splitter.name = "F1Splitter"
	splitter.mesh = _splitter_mesh
	splitter.position = Vector3(0.0, -0.5, -2.06)
	splitter.visible = false
	splitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(splitter)
	car.splitter = splitter


## Roof light bar for the police cruiser (red/blue pair, unlit so it reads at night).
func _build_light_bar(body: RigidBody3D, car: TrafficCar) -> void:
	var bar: Node3D = Node3D.new()
	bar.name = "LightBar"
	bar.visible = false
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(0.3, 0.09, 0.16)
	var red: StandardMaterial3D = StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color("ff2a2a")
	var blue: StandardMaterial3D = StandardMaterial3D.new()
	blue.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blue.albedo_color = Color("2f6bff")
	var roof: float = 1.42
	if car.shell != null and car.shell.mesh != null:
		var aabb: AABB = car.shell.mesh.get_aabb()
		roof = aabb.position.y + aabb.size.y + 0.05
		bar.position = Vector3(0.0, roof, aabb.get_center().z - 0.1)
	for k: int in range(2):
		var mesh: MeshInstance3D = MeshInstance3D.new()
		mesh.name = "Blue" if k == 1 else "Red"
		mesh.mesh = box
		mesh.material_override = blue if k == 1 else red
		mesh.position = Vector3(0.17 if k == 1 else -0.17, 0.0, 0.0)
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar.add_child(mesh)
	body.add_child(bar)
	car.light_bar = bar


func _police_mesh() -> ArrayMesh:
	if _police_mesh_res == null:
		_police_mesh_res = _bake_style(POLICE_STYLE)
	return _police_mesh_res


## True when the map asks for police traffic or the player is inside the highway stretch.
func _police_wanted(player_z: float) -> bool:
	if _police_profile:
		return true
	var infinite: Variant = _world.get("infinite") if _world != null else null
	if infinite == null or not infinite.has_method("highway_factor"):
		return false
	return float(infinite.call("highway_factor", player_z)) > 0.5


func _set_police(car: TrafficCar, on: bool) -> void:
	if car.police == on:
		return
	car.police = on
	if car.shell != null and current_event != TrafficEventDirector.F1:
		car.shell.mesh = _police_mesh() if on else _style_mesh(car.variant)
	if car.light_bar != null:
		car.light_bar.visible = on and current_event != TrafficEventDirector.F1
	if on:
		car.cruise = CRUISE_SPEED * _cruise_scale * SPEED_TRIM[car.index % SPEED_TRIM.size()] * 1.12
	else:
		car.cruise = CRUISE_SPEED * _cruise_scale * SPEED_TRIM[car.index % SPEED_TRIM.size()]



## Shared meshes for the standalone patrol cruiser (see PoliceUnit).
func police_cruiser_mesh() -> Mesh:
	return _police_mesh()


func cruiser_wheel_mesh() -> Mesh:
	return _wheel_mesh


## Vehicle mix: cars everywhere, vans and trucks only on the four-lane highway.
func _kind_for(index: int) -> int:
	if _lanes < 2:
		return KIND_CAR
	var slot: int = index % 6
	if slot == 3:
		return KIND_TRUCK
	if slot == 5:
		return KIND_VAN
	return KIND_CAR


func _kind_mesh(kind: int, variant: int) -> ArrayMesh:
	var key: int = kind * 8 + variant
	if _kind_meshes.has(key):
		return _kind_meshes[key] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paint: Color = (STYLES[variant] as Dictionary)["paint"] as Color
	if kind == KIND_VAN:
		# Tall box body with a windscreen and a belt line.
		_kbox(st, Vector3(0.0, 1.32, 0.25), Vector3(2.0, 1.86, 4.6), paint)
		_kbox(st, Vector3(0.0, 0.52, 0.25), Vector3(2.04, 0.34, 4.66), paint.darkened(0.35))
		_kbox(st, Vector3(0.0, 1.62, -2.06), Vector3(1.84, 0.72, 0.12), Color("1e2a35"))
		_kbox(st, Vector3(0.0, 1.6, -2.1), Vector3(1.92, 0.86, 0.1), paint.darkened(0.18))
		_kbox(st, Vector3(1.02, 1.66, 0.55), Vector3(0.06, 0.62, 1.5), Color("1e2a35"))
		_kbox(st, Vector3(-1.02, 1.66, 0.55), Vector3(0.06, 0.62, 1.5), Color("1e2a35"))
		_kbox(st, Vector3(0.0, 1.05, 2.57), Vector3(1.9, 0.5, 0.1), paint.darkened(0.2))
	else:
		# Truck: cab in front, tall cargo box behind, dark chassis under both.
		_kbox(st, Vector3(0.0, 0.78, -0.3), Vector3(2.0, 0.34, 6.4), Color("2a2c30"))
		_kbox(st, Vector3(0.0, 1.62, -2.25), Vector3(2.2, 1.9, 1.7), paint)
		_kbox(st, Vector3(0.0, 2.02, -3.08), Vector3(1.94, 0.74, 0.08), Color("1e2a35"))
		_kbox(st, Vector3(0.0, 2.96, -2.25), Vector3(2.16, 0.2, 1.74), paint.darkened(0.16))
		_kbox(st, Vector3(0.0, 2.25, 1.35), Vector3(2.36, 2.46, 4.4), Color("e9e7e0"))
		_kbox(st, Vector3(0.0, 2.25, 1.35), Vector3(2.4, 0.18, 4.44), paint.darkened(0.1))
		_kbox(st, Vector3(0.0, 3.5, 1.35), Vector3(2.38, 0.12, 4.42), Color("b9b7b0"))
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, _paint)
	_kind_meshes[key] = mesh
	return mesh


## Plain vertex-coloured box used by the truck/van bodies.
func _kbox(st: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h: Vector3 = size * 0.5
	var corners: Array[Vector3] = [
		center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z),
		center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z),
		center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z),
	]
	var faces: Array = [
		[0, 1, 2, 3, Vector3(0, 0, -1)], [5, 4, 7, 6, Vector3(0, 0, 1)],
		[4, 0, 3, 7, Vector3(-1, 0, 0)], [1, 5, 6, 2, Vector3(1, 0, 0)],
		[3, 2, 6, 7, Vector3(0, 1, 0)], [4, 5, 1, 0, Vector3(0, -1, 0)],
	]
	for face: Array in faces:
		var normal: Vector3 = face[4] as Vector3
		for idx: int in [0, 1, 2, 0, 2, 3]:
			var v: Vector3 = corners[int(face[idx])]
			st.set_normal(normal)
			st.set_color(color)
			st.add_vertex(v)


## Oncoming traffic on the far carriageway: purely visual, no physics.
func _build_oncoming(origin: float) -> void:
	for i: int in range(ONCOMING_COUNT):
		var node: MeshInstance3D = MeshInstance3D.new()
		node.name = "Oncoming%d" % i
		node.mesh = _style_mesh(i % STYLES.size())
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		var progress: float = origin + 260.0 + float(i) * 190.0
		_oncoming.append({"node": node, "progress": progress, "speed": 21.0 + 2.0 * float(i % 3), "lane": float(i % 2)})


func _update_oncoming(delta: float, player_z: float) -> void:
	for i: int in range(_oncoming.size()):
		var entry: Dictionary = _oncoming[i]
		var node: MeshInstance3D = entry["node"] as MeshInstance3D
		var progress: float = float(entry["progress"]) - float(entry["speed"]) * delta
		if progress < player_z - 90.0:
			progress = player_z + 560.0 + float(i) * 150.0
		elif progress > player_z + 900.0:
			progress = player_z + 560.0 + float(i) * 150.0
		entry["progress"] = progress
		var on: bool = _highway_at(progress) > 0.6
		node.visible = on
		if on:
			node.global_transform = _oncoming_transform(progress, float(entry["lane"]))


func _oncoming_transform(progress: float, lane: float) -> Transform3D:
	var point: Dictionary = _world.infinite.road_point(progress)
	var center: Vector3 = point["pos"] as Vector3
	var right: Vector3 = point["right"] as Vector3
	var tangent: Vector3 = point["tangent"] as Vector3
	var lateral: float = InfiniteRoadField.LANE_CENTER + lane * InfiniteRoadField.LANE_WIDTH
	var position: Vector3 = center + right * lateral + Vector3(0.0, RIDE_HEIGHT, 0.0)
	var yaw: float = atan2(tangent.x, tangent.z)
	return Transform3D(Basis(Vector3.UP, yaw), position)


func _build_event_fx(body: RigidBody3D, car: TrafficCar) -> void:
	if _fx_mesh_res == null:
		_fx_material = StandardMaterial3D.new()
		_fx_material.vertex_color_use_as_albedo = true
		_fx_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_fx_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_fx_mesh_res = SphereMesh.new()
		_fx_mesh_res.radius = 0.18
		_fx_mesh_res.height = 0.36
		_fx_mesh_res.radial_segments = 5
		_fx_mesh_res.rings = 3
		_fx_mesh_res.material = _fx_material
		_fx_ramp_res = Gradient.new()
		_fx_ramp_res.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
		_fx_ramp_res.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var fx: CPUParticles3D = CPUParticles3D.new()
	fx.name = "EventFX"
	fx.emitting = false
	fx.visible = false
	fx.local_coords = false
	fx.mesh = _fx_mesh_res
	fx.color_ramp = _fx_ramp_res
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(fx)
	car.fx = fx


func _configure_event_fx(car: TrafficCar, event_id: String) -> void:
	var fx: CPUParticles3D = car.fx
	if fx == null:
		return
	if event_id == TrafficEventDirector.F1:
		fx.position = Vector3(0.0, 0.22, 2.0)
		fx.amount = 10
		fx.lifetime = 0.38
		fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		fx.emission_box_extents = Vector3(0.42, 0.04, 0.04)
		fx.direction = Vector3(0.0, 0.0, 1.0)
		fx.spread = 10.0
		fx.initial_velocity_min = 2.0
		fx.initial_velocity_max = 4.5
		fx.gravity = Vector3(0.0, 0.2, 0.0)
		fx.scale_amount_min = 0.5
		fx.scale_amount_max = 1.0
		fx.color = Color(1.0, 0.58, 0.16, 0.9)
		fx.restart()
		fx.emitting = true
		fx.visible = true
	elif event_id == TrafficEventDirector.DRIFT:
		fx.position = Vector3(0.0, 0.16, 1.32)
		fx.amount = 12
		fx.lifetime = 0.65
		fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		fx.emission_box_extents = Vector3(0.72, 0.04, 0.08)
		fx.direction = Vector3(0.0, 1.0, 0.0)
		fx.spread = 55.0
		fx.initial_velocity_min = 0.4
		fx.initial_velocity_max = 1.5
		fx.gravity = Vector3(0.0, 0.9, 0.0)
		fx.scale_amount_min = 0.8
		fx.scale_amount_max = 1.7
		fx.color = Color(0.84, 0.86, 0.9, 0.55)
		fx.restart()
		fx.emitting = true
		fx.visible = true
	else:
		fx.emitting = false
		fx.visible = false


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
	var mesh: ArrayMesh = _bake_style(STYLES[variant])
	_style_meshes[variant] = mesh
	return mesh


func _f1_mesh(variant: int) -> ArrayMesh:
	if _f1_meshes.has(variant):
		return _f1_meshes[variant] as ArrayMesh
	var mesh: ArrayMesh = _bake_style(F1_STYLES[variant])
	_f1_meshes[variant] = mesh
	return mesh


func _bake_style(spec: Dictionary) -> ArrayMesh:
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
