class_name DriveCar
extends RigidBody3D

signal collided(strength: float, world_position: Vector3, kind: String)

const SURFACE_GRIP: Dictionary = {
	"asphalt": 1.0,
	"asphalt_wet": 0.78,
	"dirt": 0.84,
	"grass": 0.68,
	"mud": 0.56,
	"puddle": 0.74,
	"snow": 0.46,
}
const SURFACE_ROLL: Dictionary = {
	"asphalt": 0.0,
	"asphalt_wet": 0.25,
	"dirt": 0.5,
	"grass": 1.5,
	"mud": 2.4,
	"puddle": 0.3,
	"snow": 2.2,
}
const GEAR_SPEEDS: Array[float] = [0.0, 7.0, 13.0, 20.0, 28.0, 37.0, 60.0]

@export var body_mass: float = 1150.0
@export var wheel_radius: float = 0.34
@export var wheel_mounts: Array[Vector3] = [
	Vector3(0.80, 0.0, -1.34),
	Vector3(-0.80, 0.0, -1.34),
	Vector3(0.80, 0.0, 1.36),
	Vector3(-0.80, 0.0, 1.36),
]
@export var front_wheels: Array[int] = [0, 1]
@export var driven_wheels: Array[int] = [2, 3]

@export_group("Suspension")
@export var rest_length: float = 0.30
@export var spring_stiffness: float = 36000.0
@export var suspension_damping: float = 3400.0
@export var max_suspension_force: float = 16000.0

@export_group("Tires and engine")
@export var tire_grip: float = 1.12
@export var cornering_stiffness: float = 9.0
@export var handbrake_grip: float = 0.42
@export var drive_force: float = 6600.0
@export var reverse_force: float = 2800.0
@export var brake_force: float = 11000.0
@export var top_speed: float = 46.0
@export var drag_coefficient: float = 0.40
@export var steer_low_speed: float = 0.55
@export var steer_high_speed: float = 0.10
@export var steer_rate: float = 2.8

## Positive drives forward; negative engages reverse when the car is slow.
var drive_input: float = 0.0
var brake_input: float = 0.0
## Positive steers right.
var steer_input: float = 0.0
var handbrake: bool = false
var controls_enabled: bool = true
## Optional World hook: (world_position, base_surface) -> surface name.
var surface_provider: Callable = Callable()

var steer_angle: float = 0.0
var wheel_grounded: Array[bool] = [false, false, false, false]
var wheel_compression: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var wheel_surface: Array[String] = ["asphalt", "asphalt", "asphalt", "asphalt"]
var wheel_roll: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var grounded_count: int = 0
var engine_load: float = 0.0
var rpm_ratio: float = 0.12
var skid_level: float = 0.0
var slip_angle: float = 0.0
var airborne_time: float = 0.0
var body_roll: float = 0.0
var body_pitch: float = 0.0

var _model: Node = null
var _last_contact_ms: int = -1000
var _was_airborne: bool = false
var _air_impact_speed: float = 0.0


func _ready() -> void:
	mass = body_mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.16, 0.06)
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.55
	contact_monitor = true
	max_contacts_reported = 6
	can_sleep = false
	_model = get_node_or_null("Model")


func forward_speed() -> float:
	return (-global_transform.basis.z).dot(linear_velocity)


func speed_kmh() -> float:
	return linear_velocity.length() * 3.6


func reset_to(target: Transform3D) -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = target
	steer_angle = 0.0
	drive_input = 0.0
	brake_input = 0.0
	steer_input = 0.0
	handbrake = false
	engine_load = 0.0
	skid_level = 0.0
	airborne_time = 0.0
	sleeping = false
	reset_physics_interpolation()


func _is_front(index: int) -> bool:
	return front_wheels.has(index)


func _is_driven(index: int) -> bool:
	return driven_wheels.has(index)


func _surface_of(collider: Object) -> String:
	if collider != null and collider.has_meta("surface"):
		return str(collider.get_meta("surface"))
	return "grass"


func _physics_process(delta: float) -> void:
	if not controls_enabled:
		drive_input = 0.0
		brake_input = 0.0
		steer_input = 0.0
		handbrake = false
	_drive_step(delta)
	_update_model(delta)


func _drive_step(delta: float) -> void:
	var basis: Basis = global_transform.basis
	var up_car: Vector3 = basis.y
	var fwd_car: Vector3 = -basis.z
	var v_full: Vector3 = linear_velocity
	var v_fwd: float = fwd_car.dot(v_full)
	var speed: float = v_full.length()

	var steer_limit: float = lerpf(steer_low_speed, steer_high_speed, clampf(absf(v_fwd) / 38.0, 0.0, 1.0))
	var steer_target: float = -clampf(steer_input, -1.0, 1.0) * steer_limit
	var rate: float = steer_rate if absf(steer_input) > 0.01 or absf(steer_target) < absf(steer_angle) else steer_rate * 1.7
	steer_angle = move_toward(steer_angle, steer_target, rate * delta)

	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var grounded: int = 0
	var skid: float = 0.0
	var total_slip: float = 0.0
	var slip_count: int = 0

	for i: int in range(wheel_mounts.size()):
		var mount: Vector3 = global_transform * wheel_mounts[i]
		var ray_len: float = rest_length + wheel_radius
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(mount, mount - up_car * ray_len, collision_mask)
		query.exclude = [get_rid()]
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			wheel_grounded[i] = false
			wheel_compression[i] = 0.0
			continue
		var normal: Vector3 = hit.normal
		var contact: Vector3 = hit.position
		var dist: float = mount.distance_to(contact)
		var compression: float = rest_length - (dist - wheel_radius)
		if compression <= 0.0:
			wheel_grounded[i] = false
			wheel_compression[i] = 0.0
			continue
		compression = minf(compression, rest_length)
		wheel_grounded[i] = true
		wheel_compression[i] = compression / rest_length
		grounded += 1

		var surface: String = _surface_of(hit.collider)
		if surface_provider.is_valid():
			surface = str(surface_provider.call(contact, surface))
		wheel_surface[i] = surface
		var surface_grip: float = float(SURFACE_GRIP.get(surface, 0.85))

		var arm: Vector3 = contact - global_position
		var point_vel: Vector3 = v_full + angular_velocity.cross(arm)
		var vn: float = point_vel.dot(normal)
		var load: float = clampf(compression * spring_stiffness - vn * suspension_damping, 0.0, max_suspension_force)
		if load <= 0.0:
			continue
		apply_force(normal * load, arm)

		var fwd: Vector3 = fwd_car
		if _is_front(i):
			fwd = fwd.rotated(up_car, steer_angle)
		fwd = (fwd - normal * fwd.dot(normal)).normalized()
		var right: Vector3 = fwd.cross(normal).normalized()
		var vlong: float = point_vel.dot(fwd)
		var vlat: float = point_vel.dot(right)

		var grip: float = surface_grip
		if handbrake and not _is_front(i):
			grip *= handbrake_grip
		var max_tire: float = tire_grip * load * grip
		var slip: float = atan2(vlat, maxf(absf(vlong), 2.4))
		var lat_force: float = clampf(-slip * cornering_stiffness * load * grip, -max_tire, max_tire)

		var long_force: float = 0.0
		if _is_driven(i):
			if drive_input > 0.01 and not handbrake:
				var speed_ratio: float = clampf(vlong / top_speed, 0.0, 1.0)
				long_force += drive_input * drive_force * 0.5 * clampf(1.0 - speed_ratio * 0.86, 0.10, 1.0)
			elif drive_input < -0.01 and vlong > -13.0:
				long_force += drive_input * reverse_force * 0.5
		if brake_input > 0.01 and absf(vlong) > 0.3:
			long_force += -signf(vlong) * brake_input * brake_force * (0.30 if _is_front(i) else 0.22)
		if handbrake and not _is_front(i) and absf(vlong) > 0.3:
			long_force += -signf(vlong) * brake_force * 0.24
		if absf(drive_input) < 0.01 and brake_input < 0.01:
			var roll: float = float(SURFACE_ROLL.get(surface, 0.0))
			long_force += -vlong * (18.0 + roll * 22.0)
			# Parking hold: a released car settles instead of creeping downhill.
			if absf(v_fwd) < 0.8:
				long_force += -signf(vlong) * minf(950.0, absf(vlong) * 4200.0)

		var room: float = sqrt(maxf(0.0, max_tire * max_tire - lat_force * lat_force))
		long_force = clampf(long_force, -room, room)
		apply_force(fwd * long_force + right * lat_force, arm)

		var lateral_slip: float = absf(vlat)
		if lateral_slip > 1.6:
			skid = maxf(skid, clampf((lateral_slip - 1.6) / 4.5, 0.0, 1.0))
		if surface == "puddle" and absf(vlong) > 3.0:
			skid = maxf(skid, 0.35)
		elif surface == "asphalt_wet" and absf(vlong) > 4.0:
			skid = maxf(skid, 0.3)
		elif surface == "snow" and absf(vlong) > 3.0:
			skid = maxf(skid, 0.45)
		total_slip += slip
		slip_count += 1

	apply_central_force(-v_full * (drag_coefficient * speed))

	grounded_count = grounded
	if handbrake and absf(v_fwd) > 2.0:
		skid = maxf(skid, 0.55)
	skid_level = skid
	slip_angle = total_slip / float(maxi(1, slip_count)) if slip_count > 0 else 0.0

	var vertical_speed: float = v_full.dot(up_car)
	if grounded == 0:
		airborne_time += delta
		_air_impact_speed = maxf(_air_impact_speed, absf(vertical_speed))
	else:
		if _was_airborne and airborne_time > 0.22 and _air_impact_speed > 2.4:
			collided.emit(clampf(_air_impact_speed * 140.0, 150.0, 900.0), global_position, "landing")
		airborne_time = 0.0
		_air_impact_speed = 0.0
	_was_airborne = grounded == 0

	engine_load = clampf(absf(drive_input), 0.0, 1.0)
	_update_rpm(v_fwd, delta)
	body_roll = asin(clampf(basis.x.dot(Vector3.UP), -1.0, 1.0))
	body_pitch = asin(clampf(basis.z.dot(Vector3.UP), -1.0, 1.0))


func _update_rpm(v_fwd: float, delta: float) -> void:
	var abs_speed: float = absf(v_fwd)
	var gear: int = 0
	for g: int in range(GEAR_SPEEDS.size() - 1):
		if abs_speed >= GEAR_SPEEDS[g]:
			gear = g
	var low: float = GEAR_SPEEDS[gear]
	var high: float = GEAR_SPEEDS[gear + 1]
	var frac: float = clampf((abs_speed - low) / maxf(high - low, 0.1), 0.0, 1.0)
	var target: float = lerpf(0.2, 0.92, frac)
	if abs_speed < 0.4:
		target = 0.12 + engine_load * 0.38
	elif grounded_count == 0:
		target = maxf(target, 0.45 + engine_load * 0.35)
	rpm_ratio = lerpf(rpm_ratio, target, clampf(delta * 6.0, 0.02, 1.0))


func _update_model(delta: float) -> void:
	var v_fwd: float = forward_speed()
	for i: int in range(wheel_mounts.size()):
		if wheel_grounded[i]:
			wheel_roll[i] = fposmod(wheel_roll[i] + (v_fwd / wheel_radius) * delta, TAU)
	if _model != null and _model.has_method("apply_wheels"):
		_model.call("apply_wheels", steer_angle, wheel_roll, wheel_grounded, wheel_compression)


func set_body_style_id(id: String) -> void:
	if _model != null and _model.has_method("set_body_style_id"):
		_model.call("set_body_style_id", id)


func set_lights(enabled: bool) -> void:
	if _model != null and _model.has_method("set_lights"):
		_model.call("set_lights", enabled)


func set_brake_lights(enabled: bool) -> void:
	if _model != null and _model.has_method("set_brake_lights"):
		_model.call("set_brake_lights", enabled)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var count: int = state.get_contact_count()
	if count == 0:
		return
	var now: int = Time.get_ticks_msec()
	if now - _last_contact_ms < 160:
		return
	var strongest: float = 0.0
	var point: Vector3 = Vector3.ZERO
	var kind: String = "solid"
	for i: int in range(count):
		var impulse: float = state.get_contact_impulse(i).length()
		if impulse > strongest:
			strongest = impulse
			point = state.get_contact_collider_position(i)
			var collider: Object = state.get_contact_collider_object(i)
			if collider != null and collider.has_meta("kind"):
				kind = str(collider.get_meta("kind"))
	if strongest > 130.0:
		_last_contact_ms = now
		collided.emit(strongest, point, kind)
