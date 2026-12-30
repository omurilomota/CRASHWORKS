extends Node3D
## Headless checks for orbiting the chase camera with the mouse: drag turns the
## orbit offset, it eases back after a rest, zoom is clamped and the hood view
## ignores both. Prints CAMERA_MOUSE_FAILURES=N and exits non-zero on failure.

const CarScene: PackedScene = preload("res://scenes/car.tscn")

var failures: int = 0
var car: DriveCar
var rig: ChaseCamera


func _ready() -> void:
	_build_ground()
	car = CarScene.instantiate() as DriveCar
	add_child(car)
	car.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.9, 0.0)))
	rig = ChaseCamera.new()
	add_child(rig)
	rig.setup(car, 0)
	await _wait(0.3)
	await _run()
	print("CAMERA_MOUSE_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _build_ground() -> void:
	var ground: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(120.0, 1.0, 120.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position = Vector3(0.0, -0.5, 0.0)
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


func _run() -> void:
	_check("starts_centred", is_zero_approx(rig.orbit_yaw) and not rig.is_orbiting(), "yaw=%.3f" % rig.orbit_yaw)
	var before: Vector3 = rig.camera.global_position
	rig.orbit_by(160.0, 60.0)
	await _wait(0.25)
	_check("drag_orbits", rig.orbit_yaw < -0.2 and rig.orbit_pitch > 0.1 and rig.is_orbiting(), "yaw=%.2f pitch=%.2f" % [rig.orbit_yaw, rig.orbit_pitch])
	var after: Vector3 = rig.camera.global_position
	var moved_angle: float = absf(atan2(before.x - car.global_position.x, before.z - car.global_position.z) - atan2(after.x - car.global_position.x, after.z - car.global_position.z))
	_check("camera_moves_around", moved_angle > 0.15, "angle=%.2f rad" % moved_angle)
	await _wait(0.6)
	_check("hold_keeps_orbit", rig.is_orbiting() and rig.orbit_yaw < -0.2, "hold=%.2f yaw=%.2f" % [rig.orbit_hold, rig.orbit_yaw])
	await _wait(3.4)
	_check("eases_back", not rig.is_orbiting() and absf(rig.orbit_yaw) < 0.05 and absf(rig.orbit_pitch) < 0.05, "yaw=%.3f pitch=%.3f" % [rig.orbit_yaw, rig.orbit_pitch])
	rig.zoom_by(20.0)
	_check("zoom_limits", is_equal_approx(rig.zoom, 1.7), "zoom=%.2f" % rig.zoom)
	rig.zoom_by(-100.0)
	_check("zoom_floor", is_equal_approx(rig.zoom, 0.55), "zoom=%.2f" % rig.zoom)
	rig.snap()
	_check("snap_resets", is_zero_approx(rig.orbit_yaw) and is_equal_approx(rig.zoom, 1.0), "zoom=%.2f" % rig.zoom)
	rig.add_trauma(0.6)
	rig.add_trauma(0.6)
	_check("trauma_does_not_stack", rig.trauma <= ChaseCamera.MAX_TRAUMA + 0.001 and rig.trauma > 0.5, "trauma=%.2f" % rig.trauma)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("impact_shakes_camera", rig.camera.global_position.distance_to(rig.smooth_pos) > 0.005, "offset=%.3f" % rig.camera.global_position.distance_to(rig.smooth_pos))
	await _wait(0.7)
	await get_tree().process_frame
	_check("trauma_settles", is_zero_approx(rig.trauma) and rig.camera.global_position.distance_to(rig.smooth_pos) < 0.002, "trauma=%.3f offset=%.4f" % [rig.trauma, rig.camera.global_position.distance_to(rig.smooth_pos)])
	rig.cycle()
	rig.cycle()
	_check("hood_mode", rig.mode_id() == "hood", "mode=%s" % rig.mode_id())
	rig.orbit_by(200.0, 80.0)
	rig.zoom_by(5.0)
	_check("hood_ignores_mouse", is_zero_approx(rig.orbit_yaw) and is_zero_approx(rig.orbit_pitch) and is_equal_approx(rig.zoom, 1.0), "yaw=%.2f zoom=%.2f" % [rig.orbit_yaw, rig.zoom])
