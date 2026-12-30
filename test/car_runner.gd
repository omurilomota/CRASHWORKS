extends Node3D
## Headless physics runner for DriveCar: settle, accelerate, brake, reverse,
## steer, handbrake, slope and reset. Prints CAR_FAILURES=N and exits non-zero
## when any assertion fails.

const CarScene: PackedScene = preload("res://scenes/car.tscn")

var failures: int = 0
var car: DriveCar
var start_xf: Transform3D


func _ready() -> void:
	_build_ground()
	car = CarScene.instantiate() as DriveCar
	add_child(car)
	car.collided.connect(_on_collided)
	start_xf = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.9, 0.0))
	car.reset_to(start_xf)
	await get_tree().physics_frame
	await _run()
	print("CAR_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _on_collided(_strength: float, _point: Vector3, _kind: String) -> void:
	pass


func _build_ground() -> void:
	var ground: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(600.0, 1.0, 900.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position = Vector3(0.0, -0.5, 0.0)
	ground.set_meta("surface", "asphalt")
	ground.set_meta("kind", "ground")
	add_child(ground)
	# 10 degree uphill starts around z = -400 heading toward -Z.
	var ramp: StaticBody3D = StaticBody3D.new()
	var ramp_shape: CollisionShape3D = CollisionShape3D.new()
	var ramp_box: BoxShape3D = BoxShape3D.new()
	ramp_box.size = Vector3(40.0, 1.0, 120.0)
	ramp_shape.shape = ramp_box
	ramp.add_child(ramp_shape)
	ramp.position = Vector3(120.0, 0.0, -420.0)
	ramp.rotation.x = deg_to_rad(-10.0)
	ramp.set_meta("surface", "asphalt")
	ramp.set_meta("kind", "ground")
	add_child(ramp)


func _wait(seconds: float) -> void:
	var frames: int = int(round(seconds * Engine.physics_ticks_per_second))
	for i: int in range(frames):
		await get_tree().physics_frame


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _idle(note: String = "") -> void:
	car.drive_input = 0.0
	car.brake_input = 0.0
	car.steer_input = 0.0
	car.handbrake = false
	if note != "":
		print("# %s" % note)


func _run() -> void:
	_idle()
	await _wait(1.2)
	var rest_height: float = car.global_position.y
	_check("settle_grounded", car.grounded_count == 4, "grounded=%d" % car.grounded_count)
	_check("settle_still", car.speed_kmh() < 0.6, "speed=%.2f km/h" % car.speed_kmh())
	_check("settle_height", rest_height > 0.42 and rest_height < 0.72, "y=%.3f" % rest_height)
	var rest_roll: float = car.body_roll
	var rest_pitch: float = car.body_pitch

	# Acceleration.
	var accel_start: Vector3 = car.global_position
	car.drive_input = 1.0
	await _wait(3.0)
	_check("accel_speed", car.speed_kmh() > 42.0, "speed=%.1f km/h after 3 s" % car.speed_kmh())
	_check("accel_forward", car.forward_speed() > 10.0, "vfwd=%.1f m/s" % car.forward_speed())
	_check("accel_grounded", car.grounded_count == 4, "grounded=%d" % car.grounded_count)
	_check("accel_distance", car.global_position.distance_to(accel_start) > 17.0, "dist=%.1f m" % car.global_position.distance_to(accel_start))

	# Braking.
	car.drive_input = 0.0
	car.brake_input = 1.0
	var brake_start: Vector3 = car.global_position
	await _wait(1.0)
	var after_1s: float = car.speed_kmh()
	await _wait(2.0)
	var brake_dist: float = car.global_position.distance_to(brake_start)
	_check("brake_stops", car.speed_kmh() < 2.0, "speed=%.2f km/h" % car.speed_kmh())
	_check("brake_progress", after_1s < 30.0, "speed_after_1s=%.1f km/h" % after_1s)
	_check("brake_distance", brake_dist < 40.0, "dist=%.1f m" % brake_dist)
	_check("brake_no_flip", absf(car.body_roll - rest_roll) < 0.2, "roll=%.1f deg" % rad_to_deg(car.body_roll))

	# Reverse.
	_idle()
	car.drive_input = -1.0
	await _wait(2.5)
	_check("reverse_moves", car.forward_speed() < -2.5, "vfwd=%.1f m/s" % car.forward_speed())
	_idle()
	await _wait(0.6)

	# Steering right at speed.
	car.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.9, 0.0)))
	await _wait(0.8)
	car.drive_input = 1.0
	await _wait(1.8)
	var yaw_before: float = car.rotation.y
	car.steer_input = 1.0
	car.drive_input = 0.5
	await _wait(0.9)
	var yaw_delta: float = wrapf(car.rotation.y - yaw_before, -PI, PI)
	_check("steer_right_yaw", yaw_delta < -0.25, "yaw_delta=%.2f rad" % yaw_delta)
	_check("steer_grounded", car.grounded_count == 4, "grounded=%d" % car.grounded_count)
	_check("steer_no_flip", absf(car.body_roll) < 0.25, "roll=%.1f deg" % rad_to_deg(car.body_roll))

	# Handbrake drift.
	var yaw_hb: float = car.rotation.y
	car.handbrake = true
	car.steer_input = 1.0
	await _wait(0.8)
	var hb_rate: float = absf(wrapf(car.rotation.y - yaw_hb, -PI, PI)) / 0.8
	_check("handbrake_slides", car.skid_level > 0.3 and hb_rate > 0.5, "skid=%.2f yaw_rate=%.2f rad/s" % [car.skid_level, hb_rate])
	_idle()
	await _wait(0.4)

	# Reset restores position and velocity.
	car.reset_to(start_xf)
	_check("reset_position", car.global_position.distance_to(start_xf.origin) < 0.02, "pos=%s" % str(car.global_position))
	_check("reset_velocity", car.linear_velocity.length() < 0.05, "v=%.2f" % car.linear_velocity.length())
	_check("reset_rotation", absf(car.rotation.y) < 0.01, "yaw=%.3f" % car.rotation.y)
	await _wait(0.1)

	# Slope: face uphill on the 10 degree ramp.
	var ramp_basis: Basis = Basis(Vector3.RIGHT, deg_to_rad(-10.0))
	var slope_basis: Basis = Basis(Vector3.RIGHT, deg_to_rad(-10.0))
	var slope_origin: Vector3 = Vector3(120.0, 0.0, -420.0) + slope_basis * Vector3(0.0, 0.5, 35.0) + slope_basis.y * 0.75
	# Forward (-Z of the car) must point up the ramp: rotate around X by -10 deg.
	slope_basis = Basis(Vector3.RIGHT, deg_to_rad(-10.0))
	car.reset_to(Transform3D(slope_basis, slope_origin))
	await _wait(1.0)
	_check("slope_grounded", car.grounded_count == 4, "grounded=%d" % car.grounded_count)
	var slope_start: Vector3 = car.global_position
	car.drive_input = 1.0
	await _wait(3.0)
	var climbed: float = car.global_position.distance_to(slope_start)
	_check("slope_climbs", climbed > 8.0, "climbed=%.1f m vfwd=%.1f m/s" % [climbed, car.forward_speed()])
	_idle()
	await _wait(0.3)
