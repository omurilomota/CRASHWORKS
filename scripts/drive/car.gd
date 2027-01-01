class_name DriveCar
extends RigidBody3D

signal collided(strength: float, world_position: Vector3, kind: String)

const SURFACE_GRIP: Dictionary = {
	"asphalt": 1.0,
	"asphalt_wet": 0.72,
	"dirt": 0.84,
	"grass": 0.68,
	"mud": 0.56,
	"puddle": 0.70,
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
## Lateral force peaks at the slip angle where the linear cornering response
## meets the friction limit, then fades gently so slides stay catchable.
const PEAK_SLIP_MIN: float = 0.08
const PEAK_SLIP_MAX: float = 0.22
const SLIDE_GRIP_FALLOFF: float = 0.28
const SLIDE_GRIP_SPAN: float = 0.55
const SLIP_SPEED_FLOOR: float = 2.4
const LOAD_SENSITIVITY: float = 0.06
const CONTACT_NORMAL_RATE: float = 24.0
const BRAKE_HOLD_RATE: float = 9000.0
const HANDBRAKE_BRAKE: float = 0.10
const PARK_HOLD_RATE: float = 3800.0
## Relaxed-realistic feel: shaped steering, pedals with ramps, engine braking,
## a soft self-centre and a light countersteer assist while sliding.
const STEER_INPUT_CURVE: float = 1.5
const STEER_RETURN_FACTOR: float = 1.12
const THROTTLE_RISE: float = 2.6
const THROTTLE_FALL: float = 3.4
const BRAKE_RISE: float = 4.6
const BRAKE_FALL: float = 5.6
const ENGINE_BRAKE_FORCE: float = 14.0
const ASSIST_SLIDE_START: float = 1.2
const ASSIST_STEER_MAX: float = 0.34
## Gear changes ease the torque back in instead of cutting it.
const SHIFT_BLEND_TIME: float = 0.34
const SHIFT_TORQUE_FLOOR: float = 0.72
## Speed margin before dropping a gear, so coasting at a threshold never hunts.
const GEAR_HYSTERESIS: float = 1.4
## Boost: short bursts of rear torque, rear grip and top speed, refilled when idle.
const BOOST_TORQUE: float = 0.88
const BOOST_REAR_GRIP: float = 0.34
## Garage tuning multipliers (1.0 = stock); set with set_tuning().
const ENGINE_POWER: Array[float] = [0.88, 1.0, 1.14]
const ENGINE_TOP: Array[float] = [0.86, 1.0, 1.08]
const TURBO_BOOST: Array[float] = [0.75, 1.0, 1.35]
const BOOST_TOP_SPEED: float = 1.14
const BOOST_DRAIN: float = 0.30
const BOOST_REFILL: float = 0.16
const BOOST_REFILL_DELAY: float = 0.9
const BOOST_MIN_AMOUNT: float = 0.05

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
@export var anti_roll_stiffness: float = 12000.0

@export_group("Tires and engine")
@export var tire_grip: float = 1.26
@export var cornering_stiffness: float = 10.0
@export var handbrake_grip: float = 0.84
@export var drive_force: float = 6600.0
@export var reverse_force: float = 2800.0
@export var brake_force: float = 11000.0
@export var top_speed: float = 46.0
@export var drag_coefficient: float = 0.40
@export var steer_low_speed: float = 0.55
@export var steer_high_speed: float = 0.10
@export var steer_rate: float = 2.1

## Positive drives forward; negative engages reverse when the car is slow.
var drive_input: float = 0.0
var brake_input: float = 0.0
## Positive steers right.
var steer_input: float = 0.0
var handbrake: bool = false
var boost_input: bool = false
var boost_active: bool = false
var boost_amount: float = 1.0
var throttle_pedal: float = 0.0
var brake_pedal: float = 0.0
var current_gear: int = 1
var shift_blend: float = 1.0
var boost_grip: float = 1.0
var _shift_timer: float = 0.0
var _boost_cooldown: float = 0.0
var controls_enabled: bool = true
## Optional World hook: (world_position, base_surface) -> surface name.
var surface_provider: Callable = Callable()
## Damage penalties; the neutral values leave the handling untouched.
var damage_power_scale: float = 1.0
var damage_grip_scale: float = 1.0
var damage_front_grip: float = 1.0
var damage_steer_pull: float = 0.0
var damage_speed_cap: float = 1.0
var tuning_power: float = 1.0
var tuning_top: float = 1.0
var tuning_boost: float = 1.0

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
var damage_smoke: float = 0.0
var lights_broken: bool = false
var _lights_wanted: bool = false
var _vis_pitch: float = 0.0
var _vis_roll: float = 0.0
var _last_v_fwd: float = 0.0
var fx: CarFX = null
var _wheel_normal: PackedVector3Array = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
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
	fx = CarFX.new()
	fx.name = "CarFX"
	add_child(fx)
	fx.setup(self)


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
	_vis_pitch = 0.0
	_vis_roll = 0.0
	_last_v_fwd = 0.0
	boost_input = false
	boost_active = false
	boost_amount = 1.0
	throttle_pedal = 0.0
	brake_pedal = 0.0
	current_gear = 1
	shift_blend = 1.0
	boost_grip = 1.0
	_shift_timer = 0.0
	_boost_cooldown = 0.0
	engine_load = 0.0
	skid_level = 0.0
	airborne_time = 0.0
	for i: int in range(wheel_grounded.size()):
		wheel_grounded[i] = false
		wheel_compression[i] = 0.0
		_wheel_normal[i] = Vector3.UP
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
	var wheel_count: int = wheel_mounts.size()

	var speed_scale: float = clampf(absf(v_fwd) / 38.0, 0.0, 1.0)
	var steer_limit: float = lerpf(steer_low_speed, steer_high_speed, smoothstep(0.0, 1.0, speed_scale))
	var steer_raw: float = clampf(steer_input, -1.0, 1.0)
	var steer_shaped: float = signf(steer_raw) * pow(absf(steer_raw), STEER_INPUT_CURVE)
	var assist: float = 0.0
	var lateral_speed: float = basis.x.dot(v_full)
	if absf(v_fwd) > 5.0 and absf(lateral_speed) > ASSIST_SLIDE_START:
		assist = -clampf(lateral_speed * 0.07, -ASSIST_STEER_MAX, ASSIST_STEER_MAX) * steer_limit
	var steer_target: float = clampf(-steer_shaped * steer_limit + assist + damage_steer_pull * steer_limit, -steer_limit * 1.12, steer_limit * 1.12)
	var rate: float = steer_rate * lerpf(1.0, 0.66, speed_scale)
	if absf(steer_raw) <= 0.02 and absf(steer_target) < absf(steer_angle):
		# Self-centre eases back with the same weight as turning in.
		rate *= lerpf(STEER_RETURN_FACTOR, 1.0, speed_scale)
	steer_angle = move_toward(steer_angle, steer_target, rate * delta)

	# Pedal ramps: the throttle and brakes spool in and out instead of snapping.
	var throttle_target: float = clampf(drive_input, 0.0, 1.0)
	if throttle_target > throttle_pedal:
		throttle_pedal = minf(throttle_target, throttle_pedal + THROTTLE_RISE * delta)
	else:
		throttle_pedal = maxf(throttle_target, throttle_pedal - THROTTLE_FALL * delta)
	var brake_target: float = clampf(brake_input, 0.0, 1.0)
	if brake_target > brake_pedal:
		brake_pedal = minf(brake_target, brake_pedal + BRAKE_RISE * delta)
	else:
		brake_pedal = maxf(brake_target, brake_pedal - BRAKE_FALL * delta)
	if _shift_timer > 0.0:
		_shift_timer = maxf(0.0, _shift_timer - delta)
	var shift_wave: float = sin(clampf(1.0 - _shift_timer / SHIFT_BLEND_TIME, 0.0, 1.0) * PI)
	shift_blend = 1.0 - (1.0 - SHIFT_TORQUE_FLOOR) * shift_wave

	# Boost: drains while held, refills after a short cooldown once released.
	var wants_boost: bool = boost_input and boost_amount > BOOST_MIN_AMOUNT and throttle_pedal > 0.15 and grounded_count > 0
	boost_active = wants_boost
	boost_grip = (1.0 + BOOST_REAR_GRIP * tuning_boost) if boost_active else 1.0
	if boost_active:
		boost_amount = maxf(0.0, boost_amount - BOOST_DRAIN * delta)
		_boost_cooldown = BOOST_REFILL_DELAY
	else:
		_boost_cooldown = maxf(0.0, _boost_cooldown - delta)
		if _boost_cooldown <= 0.0:
			boost_amount = minf(1.0, boost_amount + BOOST_REFILL * delta)

	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var grounded: int = 0
	var skid: float = 0.0
	var total_slip: float = 0.0
	var slip_count: int = 0
	var normal_blend: float = clampf(delta * CONTACT_NORMAL_RATE, 0.0, 1.0)
	var contact_normals: Array[Vector3] = [Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]
	var contact_arms: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var spring_loads: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	var raw_compression: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])

	for i: int in range(wheel_count):
		var mount: Vector3 = global_transform * wheel_mounts[i]
		var ray_len: float = rest_length + wheel_radius
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(mount, mount - up_car * ray_len, collision_mask)
		query.exclude = [get_rid()]
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			wheel_grounded[i] = false
			wheel_compression[i] = 0.0
			continue
		var hit_normal: Vector3 = hit.normal
		var contact: Vector3 = hit.position
		var dist: float = mount.distance_to(contact)
		var compression: float = rest_length - (dist - wheel_radius)
		if compression <= 0.0:
			wheel_grounded[i] = false
			wheel_compression[i] = 0.0
			continue
		compression = minf(compression, rest_length)
		var normal: Vector3 = hit_normal
		if wheel_grounded[i]:
			# Faceted terrain flips hit normals from one triangle to the next;
			# blending them keeps suspension loads from chattering.
			normal = _wheel_normal[i].lerp(hit_normal, normal_blend).normalized()
		_wheel_normal[i] = normal
		wheel_grounded[i] = true
		wheel_compression[i] = compression / rest_length
		raw_compression[i] = compression
		grounded += 1

		var surface: String = _surface_of(hit.collider)
		if surface_provider.is_valid():
			surface = str(surface_provider.call(contact, surface))
		wheel_surface[i] = surface

		var arm: Vector3 = contact - global_position
		var point_vel: Vector3 = v_full + angular_velocity.cross(arm)
		var vn: float = point_vel.dot(normal)
		var load: float = clampf(compression * spring_stiffness - vn * suspension_damping, 0.0, max_suspension_force)
		contact_normals[i] = normal
		contact_arms[i] = arm
		spring_loads[i] = load

	var arb_loads: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	for axle: int in range(0, wheel_count - 1, 2):
		if wheel_grounded[axle] and wheel_grounded[axle + 1]:
			var twist: float = raw_compression[axle] - raw_compression[axle + 1]
			var transfer: float = clampf(anti_roll_stiffness * twist, -max_suspension_force, max_suspension_force)
			arb_loads[axle] = transfer
			arb_loads[axle + 1] = -transfer

	var peak_slip: float = clampf(tire_grip * PI * 0.5 / maxf(cornering_stiffness, 1.0), PEAK_SLIP_MIN, PEAK_SLIP_MAX)
	var static_load: float = maxf(body_mass * 9.81 * 0.25, 1.0)

	for i: int in range(wheel_count):
		if not wheel_grounded[i]:
			continue
		var normal: Vector3 = contact_normals[i]
		var arm: Vector3 = contact_arms[i]
		var spring_load: float = spring_loads[i]
		if spring_load > 0.0:
			apply_force(normal * spring_load, arm)
		if arb_loads[i] != 0.0:
			apply_force(normal * arb_loads[i], arm)
		var load: float = clampf(spring_load + arb_loads[i], 0.0, max_suspension_force)
		if load <= 0.0:
			continue

		var surface: String = wheel_surface[i]
		var surface_grip: float = float(SURFACE_GRIP.get(surface, 0.85))
		var point_vel: Vector3 = v_full + angular_velocity.cross(arm)

		var fwd: Vector3 = fwd_car
		if _is_front(i):
			fwd = fwd.rotated(up_car, steer_angle)
		fwd = (fwd - normal * fwd.dot(normal)).normalized()
		var right: Vector3 = fwd.cross(normal).normalized()
		var vlong: float = point_vel.dot(fwd)
		var vlat: float = point_vel.dot(right)

		var grip: float = surface_grip * damage_grip_scale
		if i == front_wheels[0]:
			grip *= damage_front_grip
		if handbrake and not _is_front(i):
			grip *= handbrake_grip
		var load_factor: float = clampf(1.0 - LOAD_SENSITIVITY * (load / static_load - 1.0), 0.78, 1.12)
		if boost_active and _is_driven(i):
			# The nitro pushes the rear tyres into the road, so the extra
			# torque turns into traction instead of wheelspin.
			grip *= boost_grip
		var max_tire: float = tire_grip * load * grip * load_factor

		var speed_floor: float = sqrt(vlong * vlong + SLIP_SPEED_FLOOR * SLIP_SPEED_FLOOR)
		var slip: float = atan2(vlat, speed_floor)
		var abs_slip: float = absf(slip)
		var rise: float = sin(clampf(abs_slip / peak_slip, 0.0, 1.0) * PI * 0.5)
		var slide: float = smoothstep(peak_slip, peak_slip + SLIDE_GRIP_SPAN, abs_slip)
		var lat_force: float = -signf(slip) * max_tire * rise * (1.0 - SLIDE_GRIP_FALLOFF * slide)

		var long_force: float = 0.0
		if _is_driven(i):
			if throttle_pedal > 0.01 and not handbrake:
				var boost_scale: float = (1.0 + BOOST_TORQUE * tuning_boost) if boost_active else 1.0
				var top: float = top_speed * damage_speed_cap * tuning_top * (BOOST_TOP_SPEED if boost_active else 1.0)
				var speed_ratio: float = clampf(vlong / maxf(top, 1.0), 0.0, 1.0)
				long_force += throttle_pedal * drive_force * damage_power_scale * tuning_power * boost_scale * shift_blend * 0.5 * clampf(1.0 - speed_ratio * 0.94, 0.10, 1.0)
			elif drive_input < -0.01 and vlong > -13.0:
				long_force += drive_input * reverse_force * damage_power_scale * tuning_power * 0.5
		var brake_hold: float = clampf(vlong * BRAKE_HOLD_RATE, -1.0, 1.0)
		if brake_pedal > 0.01:
			var brake_share: float = 0.28 if _is_front(i) else 0.22
			long_force += -brake_hold * minf(brake_pedal * brake_force * brake_share, max_tire * 0.95)
		if handbrake and not _is_front(i):
			long_force += -brake_hold * minf(brake_force * HANDBRAKE_BRAKE, max_tire)
		if absf(drive_input) < 0.01 and brake_pedal < 0.01:
			var roll: float = float(SURFACE_ROLL.get(surface, 0.0))
			long_force += -vlong * (18.0 + roll * 22.0 + ENGINE_BRAKE_FORCE)
			# Parking hold: a released car settles instead of creeping downhill.
			var hold_blend: float = clampf(1.0 - absf(v_fwd) / 1.2, 0.0, 1.0)
			long_force += -vlong * PARK_HOLD_RATE * hold_blend

		var demand: float = sqrt(long_force * long_force + lat_force * lat_force) / maxf(max_tire, 1.0)
		if demand > 1.0:
			long_force /= demand
			lat_force /= demand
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

	engine_load = clampf(maxf(throttle_pedal, absf(drive_input)), 0.0, 1.0)
	_update_rpm(v_fwd, delta)
	body_roll = asin(clampf(basis.x.dot(Vector3.UP), -1.0, 1.0))
	body_pitch = asin(clampf(basis.z.dot(Vector3.UP), -1.0, 1.0))
	# Visual weight: nose dives under braking, squats under throttle, leans on turns.
	var accel: float = (v_fwd - _last_v_fwd) / maxf(delta, 0.0001)
	_last_v_fwd = v_fwd
	var pitch_target: float = clampf(accel * 0.0022, -0.055, 0.055)
	_vis_pitch = lerpf(_vis_pitch, pitch_target, clampf(delta * 7.0, 0.0, 1.0))
	var roll_target: float = clampf(-steer_angle * clampf(absf(v_fwd) / 22.0, 0.0, 1.0) * 0.14, -0.05, 0.05)
	_vis_roll = lerpf(_vis_roll, roll_target, clampf(delta * 5.0, 0.0, 1.0))


func _update_rpm(v_fwd: float, delta: float) -> void:
	var abs_speed: float = absf(v_fwd)
	var gear: int = clampi(current_gear - 1, 0, GEAR_SPEEDS.size() - 2)
	if gear < GEAR_SPEEDS.size() - 2 and abs_speed >= GEAR_SPEEDS[gear + 1]:
		gear += 1
	elif gear > 0 and abs_speed < GEAR_SPEEDS[gear] - GEAR_HYSTERESIS:
		gear -= 1
	if gear != current_gear - 1 and abs_speed > 0.4:
		_shift_timer = SHIFT_BLEND_TIME
	current_gear = gear + 1
	var low: float = GEAR_SPEEDS[gear]
	var high: float = GEAR_SPEEDS[gear + 1]
	var frac: float = clampf((abs_speed - low) / maxf(high - low, 0.1), 0.0, 1.0)
	var target: float = lerpf(0.2, 0.92, frac)
	if abs_speed < 0.4:
		target = 0.12 + engine_load * 0.38
	elif grounded_count == 0:
		target = maxf(target, 0.45 + engine_load * 0.35)
	var rpm_gain: float = 3.4 if _shift_timer > 0.0 else 6.0
	rpm_ratio = lerpf(rpm_ratio, target, clampf(delta * rpm_gain, 0.02, 1.0))


func _update_model(delta: float) -> void:
	var v_fwd: float = forward_speed()
	for i: int in range(wheel_mounts.size()):
		if wheel_grounded[i]:
			wheel_roll[i] = fposmod(wheel_roll[i] + (v_fwd / wheel_radius) * delta, TAU)
	if _model != null and _model.has_method("apply_wheels"):
		_model.call("apply_wheels", steer_angle, wheel_roll, wheel_grounded, wheel_compression)
	if _model != null and _model.has_method("apply_body_pose"):
		_model.call("apply_body_pose", _vis_pitch, _vis_roll)


## Applies the garage tuning: engine map and turbo level (0..2 each).
func set_tuning(engine_level: int, turbo_level: int) -> void:
	var e: int = clampi(engine_level, 0, ENGINE_POWER.size() - 1)
	var t: int = clampi(turbo_level, 0, TURBO_BOOST.size() - 1)
	tuning_power = float(ENGINE_POWER[e])
	tuning_top = float(ENGINE_TOP[e])
	tuning_boost = float(TURBO_BOOST[t])


func set_damage_state(power_scale: float, grip_scale: float, steer_pull: float, speed_cap: float, front_grip: float = 1.0) -> void:
	damage_power_scale = clampf(power_scale, 0.05, 1.0)
	damage_grip_scale = clampf(grip_scale, 0.05, 1.0)
	damage_steer_pull = clampf(steer_pull, -0.9, 0.9)
	damage_speed_cap = clampf(speed_cap, 0.1, 1.0)
	damage_front_grip = clampf(front_grip, 0.05, 1.0)


func set_body_style_id(id: String) -> void:
	if _model != null and _model.has_method("set_body_style_id"):
		_model.call("set_body_style_id", id)


func set_lights(enabled: bool) -> void:
	_lights_wanted = enabled
	if _model != null and _model.has_method("set_lights"):
		_model.call("set_lights", enabled and not lights_broken)


## Visual wear that follows the damage ratio: glass cracks, dead headlights and
## an engine that starts smoking.
func set_damage_visuals(ratio: float) -> void:
	var r: float = clampf(ratio, 0.0, 1.0)
	damage_smoke = clampf((r - 0.72) / 0.28, 0.0, 1.0)
	lights_broken = r > 0.72
	if _model != null and _model.has_method("set_glass_damage"):
		_model.call("set_glass_damage", r)
	if _model != null and _model.has_method("set_lights"):
		_model.call("set_lights", _lights_wanted and not lights_broken)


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
