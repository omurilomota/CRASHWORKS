extends Node
## Headless end-to-end drive through the real main scene: input mapping,
## acceleration, braking, reverse, reset, pause, camera cycling and audio hooks.

var failures: int = 0
var main: Node


func _ready() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	main = scene.instantiate()
	add_child(main)
	await _frames(5)
	await _run()
	print("DRIVE_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _frames(count: int) -> void:
	for i: int in range(count):
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	var frames: int = int(round(seconds * Engine.physics_ticks_per_second))
	for i: int in range(frames):
		await get_tree().physics_frame


func _release_all() -> void:
	for action: String in ["drive_forward", "drive_back", "steer_left", "steer_right", "handbrake"]:
		if Input.is_action_pressed(action):
			Input.action_release(action)


func _run() -> void:
	var car: DriveCar = main.car as DriveCar
	_check("start_menu_visible_at_start", main.start_menu.visible, "visible=true")
	var key_event: InputEventKey = InputEventKey.new()
	key_event.physical_keycode = KEY_F24
	key_event.pressed = true
	Input.parse_input_event(key_event)
	await _frames(2)
	_check("start_menu_dismissed", not main.start_menu.visible, "visible=false")

	await _wait(1.0)
	_check("spawn_grounded", car.grounded_count == 4, "grounded=%d" % car.grounded_count)
	_check("spawn_still", car.speed_kmh() < 2.0, "speed=%.2f" % car.speed_kmh())
	_check("camera_current", main.camera_rig.camera.current, "camera=current")
	_check("hud_speed_resets", main.hud._speed_label.text != "", "label=%s" % main.hud._speed_label.text)

	var start_pos: Vector3 = car.global_position
	Input.action_press("drive_forward")
	await _wait(3.0)
	var accel_speed: float = car.speed_kmh()
	var moved: float = car.global_position.distance_to(start_pos)
	_check("accelerates", accel_speed > 30.0, "speed=%.1f km/h after 3 s" % accel_speed)
	_check("moves_along_road", moved > 12.0, "moved=%.1f m" % moved)
	_check("hud_shows_speed", int(main.hud._speed_label.text) > 20, "hud=%s" % main.hud._speed_label.text)

	Input.action_release("drive_forward")
	Input.action_press("drive_back")
	await _wait(1.2)
	_check("brakes_with_back", car.speed_kmh() < 25.0 or car.forward_speed() < 4.0, "speed=%.1f" % car.speed_kmh())
	await _wait(2.2)
	_check("reverses_after_stop", car.forward_speed() < -0.5, "vfwd=%.2f" % car.forward_speed())
	Input.action_release("drive_back")
	await _wait(0.4)

	# Steering input through the real action map.
	car.reset_to(main.world.spawn_transform())
	main.camera_rig.snap()
	await _wait(0.8)
	Input.action_press("drive_forward")
	await _wait(1.6)
	var yaw_before: float = car.rotation.y
	Input.action_press("steer_left")
	await _wait(0.7)
	var yaw_delta: float = wrapf(car.rotation.y - yaw_before, -PI, PI)
	_check("steer_left_turns_left", yaw_delta > 0.12, "yaw=%.2f rad" % yaw_delta)
	Input.action_release("steer_left")
	_release_all()
	await _wait(0.3)

	# Handbrake action engages the rear lock.
	Input.action_press("handbrake")
	await _wait(0.1)
	_check("handbrake_input", car.handbrake, "handbrake=true")
	Input.action_release("handbrake")

	# Reset to road puts the car back on a road sample with no velocity.
	car.reset_to(Transform3D(Basis.IDENTITY, Vector3(30.0, world_ground_y(car), 60.0)))
	await _wait(0.2)
	main.reset_to_road()
	await _wait(0.1)
	var near: Dictionary = main.world.network.nearest(car.global_position.x, car.global_position.z)
	_check("reset_on_road", float(near["dist"]) < 0.7, "dist=%.2f" % float(near["dist"]))
	_check("reset_velocity_zero", car.linear_velocity.length() < 1.2, "v=%.2f" % car.linear_velocity.length())
	_check("reset_upright", car.global_transform.basis.y.dot(Vector3.UP) > 0.95, "up_y=%.2f" % car.global_transform.basis.y.y)

	# Camera cycling: every mode in turn and back to the first one.
	var mode_cycle: Array[String] = []
	var mode_start: String = main.camera_rig.mode_id()
	mode_cycle.append(mode_start)
	for i: int in range(ChaseCamera.MODES.size()):
		main.cycle_camera()
		mode_cycle.append(main.camera_rig.mode_id())
	var all_distinct: bool = true
	for i: int in range(1, mode_cycle.size() - 1):
		for j: int in range(i + 1, mode_cycle.size() - 1):
			if mode_cycle[i] == mode_cycle[j]:
				all_distinct = false
	_check("camera_cycles", all_distinct and mode_cycle[mode_cycle.size() - 1] == mode_start, str(mode_cycle))
	await _frames(3)
	_check("camera_stays_current", main.camera_rig.camera.current, "current=true")

	# Pause freezes physics and the menu accepts input, then resumes.
	main.toggle_pause()
	await _frames(2)
	_check("pause_sets_tree", get_tree().paused, "paused=true")
	_check("pause_menu_visible", main.pause_menu.visible, "visible=true")
	var paused_speed: float = car.speed_kmh()
	Input.action_press("drive_forward")
	await _frames(30)
	_check("pause_freezes_car", absf(car.speed_kmh() - paused_speed) < 0.01, "speed=%.2f" % car.speed_kmh())
	_release_all()
	main.toggle_pause()
	await _wait(0.5)
	_check("resume_runs", not get_tree().paused and not main.pause_menu.visible, "paused=false")
	Input.action_press("drive_forward")
	await _wait(1.2)
	_check("resume_drives", car.speed_kmh() > 5.0, "speed=%.1f" % car.speed_kmh())
	_release_all()

	# Mute setting round-trip.
	var was_muted: bool = Settings.muted
	main.toggle_mute()
	_check("mute_toggles", Settings.muted != was_muted, "muted=%s" % str(Settings.muted))
	await _frames(1)
	main.toggle_mute()
	_check("mute_restores", Settings.muted == was_muted, "muted=%s" % str(Settings.muted))

	# Audio unlock happened through the key event above.
	_check("audio_unlocked", AudioManager.unlocked, "unlocked=%s" % str(AudioManager.unlocked))
	_check("audio_streams", AudioManager.streams.size() >= 10, "streams=%d" % AudioManager.streams.size())


func world_ground_y(car: DriveCar) -> float:
	return main.world.terrain_height(car.global_position.x, 60.0) + 2.0
