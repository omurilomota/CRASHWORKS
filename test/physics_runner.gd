extends Node3D
## Headless handling checks for DriveCar on flat asphalt: acceleration time,
## braking distance, cornering grip, handbrake slide, recovery and high-speed
## stability. Prints PHYSICS_FAILURES=N and exits non-zero on failure.

const CarScene: PackedScene = preload("res://scenes/car.tscn")
const SPAWN: Vector3 = Vector3(0.0, 0.9, 0.0)
const STD_GRAVITY: float = 9.81

var failures: int = 0
var car: DriveCar
var collision_count: int = 0


func _ready() -> void:
	_build_ground()
	car = CarScene.instantiate() as DriveCar
	add_child(car)
	car.collided.connect(_on_collided)
	car.reset_to(Transform3D(Basis.IDENTITY, SPAWN))
	await get_tree().physics_frame
	await _run()
	print("PHYSICS_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _on_collided(_strength: float, _point: Vector3, _kind: String) -> void:
	collision_count += 1


func _build_ground() -> void:
	var ground: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 4000.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position = Vector3(0.0, -0.5, -1000.0)
	ground.set_meta("surface", "asphalt")
	ground.set_meta("kind", "ground")
	add_child(ground)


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


func _idle() -> void:
	car.drive_input = 0.0
	car.brake_input = 0.0
	car.steer_input = 0.0
	car.handbrake = false


func _settle() -> void:
	_idle()
	car.reset_to(Transform3D(Basis.IDENTITY, SPAWN))
	await _wait(0.8)


func _forward() -> Vector3:
	return -car.global_transform.basis.z


func _right() -> Vector3:
	return car.global_transform.basis.x


func _yaw() -> float:
	return atan2(_forward().x, -_forward().z)


func _accelerate_to(target_kmh: float, timeout: float = 15.0) -> float:
	car.drive_input = 1.0
	var frames: int = 0
	var dt: float = 1.0 / float(Engine.physics_ticks_per_second)
	while car.speed_kmh() < target_kmh and float(frames) * dt < timeout:
		await get_tree().physics_frame
		frames += 1
	return float(frames) * dt


func _hold_speed(target_kmh: float) -> void:
	var v_fwd: float = car.forward_speed()
	car.drive_input = clampf(0.32 + (target_kmh / 3.6 - v_fwd) * 0.22, 0.0, 1.0)


func _run() -> void:
	await _test_acceleration()
	await _test_braking()
	await _test_cornering()
	await _test_handbrake()
	await _test_stability()


func _test_acceleration() -> void:
	await _settle()
	var elapsed: float = await _accelerate_to(100.0)
	_check("accel_0_100", elapsed >= 7.0 and elapsed <= 11.0, "time=%.2f s" % elapsed)
	_check("accel_grounded", car.grounded_count == 4, "grounded=%d" % car.grounded_count)
	_idle()


func _test_braking() -> void:
	await _settle()
	await _accelerate_to(80.0)
	_idle()
	await get_tree().physics_frame
	var start: Vector3 = car.global_position
	car.brake_input = 1.0
	var frames: int = 0
	var dt: float = 1.0 / float(Engine.physics_ticks_per_second)
	var max_roll: float = 0.0
	var max_pitch: float = 0.0
	while car.speed_kmh() > 0.5 and float(frames) * dt < 8.0:
		await get_tree().physics_frame
		frames += 1
		max_roll = maxf(max_roll, absf(car.body_roll))
		max_pitch = maxf(max_pitch, absf(car.body_pitch))
	var distance: float = Vector2(car.global_position.x - start.x, car.global_position.z - start.z).length()
	_check("brake_80_0_distance", distance >= 24.0 and distance <= 36.0, "dist=%.1f m time=%.2f s" % [distance, float(frames) * dt])
	_check("brake_no_flip", max_roll < 0.15 and max_pitch < 0.18, "roll=%.1f deg pitch=%.1f deg" % [rad_to_deg(max_roll), rad_to_deg(max_pitch)])
	_check("brake_grounded", car.grounded_count == 4, "grounded=%d" % car.grounded_count)
	_idle()


func _test_cornering() -> void:
	var partial_response: float = await _measure_lateral_g(0.20)
	var full_response: float = await _measure_lateral_g(1.0)
	_check("cornering_progressive_grip", partial_response > 0.25 * STD_GRAVITY and partial_response < 0.9 * full_response, "steer 0.20=%.2f g full=%.2f g" % [partial_response / STD_GRAVITY, full_response / STD_GRAVITY])
	_check("cornering_lateral_g", full_response >= 0.85 * STD_GRAVITY and full_response <= 1.10 * STD_GRAVITY, "lat_g=%.2f (%.2f m/s2)" % [full_response / STD_GRAVITY, full_response])
	_idle()


func _measure_lateral_g(steer: float) -> float:
	await _settle()
	await _accelerate_to(60.0)
	car.steer_input = steer
	var dt: float = 1.0 / float(Engine.physics_ticks_per_second)
	var settle_frames: int = int(round(1.4 / dt))
	for i: int in range(settle_frames):
		_hold_speed(60.0)
		await get_tree().physics_frame
	var yaw: float = _yaw()
	var yaw_sum: float = 0.0
	var samples: int = int(round(1.0 / dt))
	for i: int in range(samples):
		_hold_speed(60.0)
		await get_tree().physics_frame
		var next_yaw: float = _yaw()
		yaw_sum += wrapf(next_yaw - yaw, -PI, PI) / dt
		yaw = next_yaw
	var yaw_rate: float = absf(yaw_sum / float(samples))
	var lateral: float = absf(car.forward_speed()) * yaw_rate
	_idle()
	return lateral


func _test_handbrake() -> void:
	await _settle()
	await _accelerate_to(60.0)
	car.drive_input = 0.0
	car.handbrake = true
	car.steer_input = 1.0
	var dt: float = 1.0 / float(Engine.physics_ticks_per_second)
	var yaw_start: float = _yaw()
	var yaw_prev: float = yaw_start
	var frames: int = int(round(1.0 / dt))
	var slow_frames: int = int(round(0.25 / dt))
	for i: int in range(frames):
		await get_tree().physics_frame
		if i == frames - slow_frames - 1:
			yaw_prev = _yaw()
	var heading_change: float = absf(wrapf(_yaw() - yaw_start, -PI, PI))
	var yaw_rate: float = absf(wrapf(_yaw() - yaw_prev, -PI, PI)) / (float(slow_frames) * dt)
	var slip: float = rad_to_deg(atan2(car.linear_velocity.dot(_right()), maxf(absf(car.linear_velocity.dot(_forward())), 0.1)))
	_check("handbrake_slip_angle", absf(slip) >= 8.0 and absf(slip) <= 25.0, "slip=%.1f deg" % slip)
	_check("handbrake_yaw_rate", yaw_rate < 2.5, "yaw_rate=%.2f rad/s" % yaw_rate)
	_check("handbrake_no_spin", heading_change < deg_to_rad(70.0), "heading=%.1f deg" % rad_to_deg(heading_change))
	_check("handbrake_grounded", car.grounded_count == 4, "grounded=%d" % car.grounded_count)
	car.handbrake = false
	car.steer_input = 0.0
	car.drive_input = 0.5
	await _wait(2.0)
	var settled_slip: float = rad_to_deg(atan2(car.linear_velocity.dot(_right()), maxf(absf(car.linear_velocity.dot(_forward())), 0.1)))
	_check("handbrake_recovers", absf(settled_slip) < 6.0 and car.speed_kmh() > 25.0, "slip=%.1f deg speed=%.1f km/h" % [settled_slip, car.speed_kmh()])
	_idle()


func _test_stability() -> void:
	await _settle()
	await _accelerate_to(100.0)
	collision_count = 0
	var dt: float = 1.0 / float(Engine.physics_ticks_per_second)
	var frames: int = int(round(4.0 / dt))
	var toggles: int = 0
	var ungrounded_frames: int = 0
	var max_roll: float = 0.0
	var max_pitch: float = 0.0
	var speed_sum: float = 0.0
	var previous: Array[bool] = car.wheel_grounded.duplicate()
	for i: int in range(frames):
		_hold_speed(100.0)
		await get_tree().physics_frame
		if car.grounded_count != 4:
			ungrounded_frames += 1
		for w: int in range(4):
			if car.wheel_grounded[w] != previous[w]:
				toggles += 1
				previous[w] = car.wheel_grounded[w]
		max_roll = maxf(max_roll, absf(car.body_roll))
		max_pitch = maxf(max_pitch, absf(car.body_pitch))
		speed_sum += car.speed_kmh()
	var average_speed: float = speed_sum / float(frames)
	_check("stability_grounded", ungrounded_frames == 0, "ungrounded_frames=%d" % ungrounded_frames)
	_check("stability_no_toggles", toggles == 0, "toggles=%d" % toggles)
	_check("stability_no_collisions", collision_count == 0, "collisions=%d" % collision_count)
	_check("stability_attitude", max_roll < 0.06 and max_pitch < 0.08, "roll=%.2f deg pitch=%.2f deg" % [rad_to_deg(max_roll), rad_to_deg(max_pitch)])
	_check("stability_speed", average_speed > 90.0 and average_speed < 115.0, "avg=%.1f km/h" % average_speed)
	_idle()
