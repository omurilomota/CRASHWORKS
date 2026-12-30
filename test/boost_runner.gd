extends Node3D
## Headless checks for the boost and the pedal/steering feel on flat asphalt:
## throttle ramps in and out, boost adds speed and drains the bar, the bar
## refills after a cooldown once released, steering returns to centre and the
## gearbox follows speed.
## Run: godot --headless --path . test/boost_runner.tscn

const CarScene: PackedScene = preload("res://scenes/car.tscn")
const SPAWN: Vector3 = Vector3(0.0, 0.9, 0.0)

var failures: int = 0
var car: DriveCar


func _ready() -> void:
	_build_ground()
	car = CarScene.instantiate() as DriveCar
	add_child(car)
	car.reset_to(Transform3D(Basis.IDENTITY, SPAWN))
	await get_tree().physics_frame
	await _run()
	print("BOOST_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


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
	car.boost_input = false
	car.handbrake = false


func _run() -> void:
	_check("starts_full", car.boost_amount > 0.99 and not car.boost_active and car.current_gear == 1, "boost=%.2f gear=%d" % [car.boost_amount, car.current_gear])

	# Throttle ramps in instead of snapping, and ramps out when released.
	car.drive_input = 1.0
	await _wait(0.05)
	var early: float = car.throttle_pedal
	await _wait(1.0)
	var full: float = car.throttle_pedal
	_check("throttle_ramps_in", early > 0.02 and early < 0.5 and full > 0.9, "0.05 s=%.2f 1 s=%.2f" % [early, full])
	car.drive_input = 0.0
	await _wait(0.1)
	var easing: float = car.throttle_pedal
	await _wait(0.5)
	_check("throttle_ramps_out", easing < 0.95 and car.throttle_pedal < 0.05, "0.1 s=%.2f 0.6 s=%.2f" % [easing, car.throttle_pedal])
	_idle()

	# Boost burst: more speed than the same run without it, and the bar drains.
	car.reset_to(Transform3D(Basis.IDENTITY, SPAWN))
	await _wait(0.2)
	car.drive_input = 1.0
	await _wait(1.0)
	car.boost_input = true
	var active_seen: bool = false
	for i: int in range(180):
		await get_tree().physics_frame
		if car.boost_active:
			active_seen = true
	var boosted_speed: float = car.speed_kmh()
	var drained: float = car.boost_amount
	_check("boost_engages", active_seen, "active seen during throttle+shift")
	_check("boost_drains", drained < 0.6, "boost=%.2f" % drained)

	car.boost_input = false
	await _wait(1.0)
	var held: float = car.boost_amount
	await _wait(2.0)
	var refilled: float = car.boost_amount
	_check("boost_refills", refilled > held + 0.1, "%.2f -> %.2f after release" % [held, refilled])

	# Baseline: same throttle, same time, no boost.
	_idle()
	car.reset_to(Transform3D(Basis.IDENTITY, SPAWN))
	await _wait(0.2)
	car.drive_input = 1.0
	await _wait(4.0)
	var plain_speed: float = car.speed_kmh()
	_check("boost_adds_speed", boosted_speed > plain_speed + 6.0, "boosted=%.1f plain=%.1f km/h" % [boosted_speed, plain_speed])
	_check("gear_follows_speed", car.current_gear >= 2 and car.rpm_ratio > 0.15, "gear=%d rpm=%.2f" % [car.current_gear, car.rpm_ratio])
	_idle()

	# Nitro feeds the rear tyres: a boosted launch out-pulls the same run
	# without it, rear grip rises, the exhaust flames fire and the gear shift
	# blends torque back in instead of snapping.
	car.reset_to(Transform3D(Basis.IDENTITY, SPAWN))
	await _wait(0.2)
	car.drive_input = 1.0
	await _wait(0.2)
	car.boost_input = true
	await _wait(0.15)
	var grip_boosted: float = car.boost_grip
	await get_tree().process_frame
	var flames_on: bool = car.fx != null and car.fx.boost_fx_active()
	await _wait(2.15)
	var traction_speed: float = car.speed_kmh()
	_idle()
	await _wait(0.1)
	await get_tree().process_frame
	var flames_on_after: bool = car.fx != null and car.fx.boost_fx_active()
	_check("boost_flames", flames_on and not flames_on_after, "flames during=%s after=%s" % [str(flames_on), str(flames_on_after)])
	car.reset_to(Transform3D(Basis.IDENTITY, SPAWN))
	await _wait(0.2)
	car.drive_input = 1.0
	var shift_min: float = 1.0
	for i: int in range(150):
		await get_tree().physics_frame
		shift_min = minf(shift_min, car.shift_blend)
	var plain_launch: float = car.speed_kmh()
	_idle()
	await _wait(0.6)
	_check("boost_grip", grip_boosted > 1.2 and traction_speed > plain_launch + 2.0, "grip=%.2f boosted=%.1f plain=%.1f km/h" % [grip_boosted, traction_speed, plain_launch])
	_check("shift_blends", shift_min > 0.6 and shift_min < 0.98 and car.shift_blend > 0.99, "min=%.2f now=%.2f" % [shift_min, car.shift_blend])

	# Rear tyre smoke shows up when the car is sliding or burning out.
	await _wait(0.3)
	car.reset_to(Transform3D(Basis.IDENTITY, SPAWN))
	await _wait(0.2)
	car.drive_input = 1.0
	await _wait(1.5)
	car.handbrake = true
	car.steer_input = 0.6
	await _wait(0.7)
	await get_tree().process_frame
	_check("tyre_smoke_on_slide", car.fx != null and car.fx.smoke_fx_active(), "skid=%.2f smoke=%s" % [car.skid_level, str(car.fx != null and car.fx.smoke_fx_active())])
	_idle()

	# Steering returns to centre when released.
	car.steer_input = 0.8
	await _wait(0.4)
	var steered: float = absf(car.steer_angle)
	car.steer_input = 0.0
	await _wait(1.2)
	_check("steering_self_centres", steered > 0.1 and absf(car.steer_angle) < 0.02, "0.4 s=%.2f released=%.3f" % [steered, car.steer_angle])
	await _wait(0.2)
	_check("pedals_idle", is_zero_approx(car.throttle_pedal) and not car.boost_active and car.grounded_count == 4, "throttle=%.2f boost=%s" % [car.throttle_pedal, str(car.boost_active)])
