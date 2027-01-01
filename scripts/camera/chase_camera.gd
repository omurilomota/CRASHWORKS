class_name ChaseCamera
extends Node3D
## Third-person chase camera with a wide and a hood view. Smooth, stable and
## collision-aware, with a gentle speed FOV and impact shake.

const MODES: Array[Dictionary] = [
	{"id": "chase", "distance": 7.6, "height": 2.65, "look_height": 1.3, "fov": 60.0, "lag": 4.6},
	{"id": "wide", "distance": 12.4, "height": 4.7, "look_height": 1.2, "fov": 56.0, "lag": 3.4},
	{"id": "hood", "distance": 0.3, "height": 1.02, "look_height": 0.9, "fov": 69.0, "lag": 24.0},
	{"id": "cine", "distance": 9.8, "height": 1.45, "look_height": 1.05, "fov": 50.0, "lag": 2.4},
]

const MAX_TRAUMA: float = 0.8
const TRAUMA_DECAY: float = 2.9
const TRAUMA_FLOOR: float = 0.02

var camera: Camera3D
var target: DriveCar
var mode_index: int = 0
var yaw: float = 0.0
var smooth_pos: Vector3 = Vector3.ZERO
var smooth_look: Vector3 = Vector3.ZERO
var current_fov: float = 60.0
var trauma: float = 0.0
## Mouse orbit offsets: yaw around the car, pitch raises/lowers the eye and
## zoom scales the distance. They hold for a moment after the last mouse input
## and then ease back behind the car.
var orbit_yaw: float = 0.0
var orbit_pitch: float = 0.0
var zoom: float = 1.0
var orbit_hold: float = 0.0
var _clock: float = 0.0
var _initialized: bool = false


func _ready() -> void:
	camera = get_node_or_null("Camera3D") as Camera3D
	if camera == null:
		camera = Camera3D.new()
		camera.name = "Camera3D"
		add_child(camera)
	camera.near = 0.15
	camera.far = 820.0
	camera.fov = float(MODES[0]["fov"])
	camera.current = true


func setup(car: DriveCar, initial_mode: int = 0) -> void:
	target = car
	mode_index = clampi(initial_mode, 0, MODES.size() - 1)
	snap()


func snap() -> void:
	if target == null:
		return
	orbit_yaw = 0.0
	orbit_pitch = 0.0
	zoom = 1.0
	orbit_hold = 0.0
	yaw = _target_yaw()
	var origin: Vector3 = _car_pose().origin
	smooth_pos = _desired_position(yaw, 0.0, origin)
	smooth_look = origin + Vector3(0.0, float(MODES[mode_index]["look_height"]), 0.0)
	current_fov = float(MODES[mode_index]["fov"])
	_initialized = true
	_apply_transform()


func cycle() -> String:
	mode_index = (mode_index + 1) % MODES.size()
	snap()
	return str(MODES[mode_index]["id"])


func mode_id() -> String:
	return str(MODES[mode_index]["id"])


## Impacts replace the shake instead of stacking, so scraping or a string of
## hits cannot keep the camera rattling after the car has settled.
func add_trauma(amount: float) -> void:
	trauma = clampf(maxf(trauma, amount), 0.0, MAX_TRAUMA)


## Mouse drag: orbit the camera around the car (pixels of mouse motion).
func orbit_by(delta_x: float, delta_y: float) -> void:
	if mode_id() == "hood":
		return
	orbit_yaw = clampf(orbit_yaw - delta_x * 0.0055, -PI, PI)
	orbit_pitch = clampf(orbit_pitch + delta_y * 0.0035, -0.30, 0.85)
	orbit_hold = 1.6


## Mouse wheel: zoom steps, clamped so the car never disappears.
func zoom_by(steps: float) -> void:
	if mode_id() == "hood":
		return
	zoom = clampf(zoom + steps * 0.09, 0.55, 1.7)
	orbit_hold = maxf(orbit_hold, 1.2)


## True while the player is orbiting or zooming away from the chase view.
func is_orbiting() -> bool:
	return orbit_hold > 0.0


## Render-time pose of the car: the physics tick would step in 60 Hz chunks and
## make the camera jitter at higher frame rates, so the interpolated transform
## (physics interpolation is on) is the one the camera follows.
func _car_pose() -> Transform3D:
	if target.has_method("get_global_transform_interpolated"):
		return target.get_global_transform_interpolated()
	return target.global_transform


func _target_yaw() -> float:
	var fwd: Vector3 = -_car_pose().basis.z
	return atan2(-fwd.x, -fwd.z)


func _desired_position(for_yaw: float, speed_extra: float, origin: Vector3) -> Vector3:
	var mode: Dictionary = MODES[mode_index]
	var distance: float = (float(mode["distance"]) + speed_extra) * zoom
	var height: float = float(mode["height"]) + orbit_pitch * 4.2
	var offset: Vector3 = Vector3(0.0, height, distance)
	var rotated: Vector3 = Basis(Vector3.UP, for_yaw) * offset
	return origin + rotated


func _process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	_clock += delta
	if not _initialized:
		snap()
	var mode: Dictionary = MODES[mode_index]
	var speed: float = target.linear_velocity.length()
	var speed_kmh: float = speed * 3.6

	if str(mode["id"]) == "hood":
		_update_hood(delta, mode)
	else:
		_update_chase(delta, mode, speed, speed_kmh)

	trauma = maxf(0.0, trauma - delta * TRAUMA_DECAY)
	if trauma < TRAUMA_FLOOR:
		trauma = 0.0
	var boost_push: float = 5.5 if target.boost_active else 0.0
	current_fov = lerpf(current_fov, float(mode["fov"]) + clampf(speed_kmh / 130.0, 0.0, 1.0) * 8.5 + boost_push, 1.0 - exp(-3.5 * delta))
	camera.fov = current_fov
	_apply_transform()


func _update_hood(delta: float, mode: Dictionary) -> void:
	var pose: Transform3D = _car_pose()
	var basis: Basis = pose.basis
	var pos: Vector3 = pose.origin + basis * Vector3(0.0, float(mode["height"]), -float(mode["distance"]))
	var look: Vector3 = pose.origin + basis * Vector3(0.0, float(mode["look_height"]), -12.0)
	var blend: float = 1.0 - exp(-float(mode["lag"]) * delta)
	smooth_pos = smooth_pos.lerp(pos, blend)
	smooth_look = smooth_look.lerp(look, blend)
	_apply_transform()


func _update_chase(delta: float, mode: Dictionary, speed: float, speed_kmh: float) -> void:
	var pose: Transform3D = _car_pose()
	var origin: Vector3 = pose.origin
	var target_yaw: float = _target_yaw() + orbit_yaw
	var follow: float = float(mode["lag"])
	if orbit_hold > 0.0:
		orbit_hold = maxf(0.0, orbit_hold - delta)
	elif absf(orbit_yaw) > 0.001 or absf(orbit_pitch) > 0.001:
		# Ease back behind the car once the mouse has rested for a moment.
		var recentre: float = 1.0 - exp(-2.2 * delta)
		orbit_yaw = lerp_angle(orbit_yaw, 0.0, recentre)
		orbit_pitch = lerpf(orbit_pitch, 0.0, recentre)
		if absf(orbit_yaw) < 0.002:
			orbit_yaw = 0.0
		if absf(orbit_pitch) < 0.002:
			orbit_pitch = 0.0
	yaw = lerp_angle(yaw, target_yaw, 1.0 - exp(-follow * delta))
	var speed_extra: float = clampf(speed * 0.05, 0.0, 1.8)
	var desired: Vector3 = _desired_position(yaw, speed_extra, origin)
	# Keep the camera out of terrain and buildings.
	var pivot: Vector3 = origin + Vector3(0.0, float(mode["look_height"]), 0.0)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space != null:
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(pivot, desired, 1)
		query.exclude = [target.get_rid()]
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty():
			var hit_pos: Vector3 = hit["position"] as Vector3
			var dist: float = pivot.distance_to(hit_pos)
			var allowed: float = maxf(dist - 0.45, 0.9)
			var keep: float = minf(allowed, float(mode["distance"]) + speed_extra)
			desired = pivot + (desired - pivot).normalized() * keep
			desired.y = maxf(desired.y, pivot.y - 0.4)
	# Smooth position and look point with a speed-aware response.
	var response: float = 1.0 - exp(-(5.2 + clampf(speed_kmh / 60.0, 0.0, 3.0)) * delta)
	var previous_y: float = smooth_pos.y
	smooth_pos = smooth_pos.lerp(desired, response)
	# Vertical follow is damped slower so terrain bumps and suspension travel do
	# not shake the whole frame.
	smooth_pos.y = lerpf(previous_y, desired.y, 1.0 - exp(-3.0 * delta))
	var look_target: Vector3 = pivot + target.linear_velocity * 0.22
	smooth_look = smooth_look.lerp(look_target, 1.0 - exp(-7.0 * delta))
	# Body motion feedback: subtle roll matching lateral grip.
	if camera != null:
		var lateral: float = target.slip_angle
		camera.rotation.z = lerp_angle(camera.rotation.z, clampf(lateral * 0.12, -0.05, 0.05), 1.0 - exp(-4.0 * delta))


func _apply_transform() -> void:
	if camera == null:
		return
	var shake_amount: float = trauma * trauma
	var offset: Vector3 = Vector3.ZERO
	if shake_amount > 0.0005:
		offset = Vector3(
			sin(_clock * 53.0) * 0.12,
			cos(_clock * 47.0) * 0.09,
			sin(_clock * 31.0) * 0.05
		) * shake_amount
	camera.global_position = smooth_pos + offset
	if camera.global_position.distance_squared_to(smooth_look) > 0.01:
		camera.look_at(smooth_look, Vector3.UP)
	if str(MODES[mode_index]["id"]) != "chase":
		camera.rotation.z = 0.0
