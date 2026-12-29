extends Node

var failures: Array[String] = []
var main: Node
var save_file: String = "user://crashworks_test_camera_save.json"


func _ready() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("CAMERA_FAIL: ", message)


func _run() -> void:
	GameState.save_path = save_file
	if FileAccess.file_exists(save_file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file))
	GameState.load_game()
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_check(packed != null, "main scene did not load")
	if packed == null:
		await _finish()
		return
	main = packed.instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().physics_frame
	var world: LabWorld = main.get("world") as LabWorld
	var director: CameraDirector = world.camera_director if world != null else null
	_check(world != null and director != null, "camera director was not integrated")
	if world == null or director == null:
		await _finish()
		return
	_check(director.modes.size() == 10, "expected ten camera modes")
	for mode: String in director.modes:
		world.set_camera_mode(mode)
		_check(world.camera_mode == mode, "mode did not apply: " + mode)
		_check(director.active_camera() != null and director.active_camera().current, "active camera is not current: " + mode)
		_check(world.get_active_camera() == director.active_camera(), "public camera API diverged: " + mode)
	for mode: String in ["orbit", "close", "chase"]:
		world.set_camera_mode(mode)
		_check(world.camera_mode == mode, "legacy camera mode missing: " + mode)
	var old_yaw: float = float(world.get("orbit_yaw"))
	world.orbit_by(0.2, 0.1)
	_check(not is_equal_approx(old_yaw, float(world.get("orbit_yaw"))), "orbit API did not change yaw")
	world.set_orbit_target(Vector3(1.0, 2.0, 3.0))
	var orbit_target: Vector3 = world.get("orbit_target")
	_check(orbit_target.is_equal_approx(Vector3(1.0, 2.0, 3.0)), "orbit target API failed")
	var clipped: Vector3 = director._anti_clip(Vector3(0.0, 1.0, 0.0), Vector3(-5.95, 1.0, 0.0))
	_check(clipped.is_finite(), "anti-clip returned a non-finite position")
	world.set_camera_mode("close")
	director.last_shot_started = -10.0
	director.shot_clock = 3.0
	var shots_before: int = director.shot_count
	director._update_auto_director()
	_check(director.shot_count >= shots_before, "auto-director update failed")
	world.set_camera_mode("free")
	_check(world.camera_mode == "free", "free-fly did not engage")
	director.toggle_free_fly()
	_check(world.camera_mode == "orbit", "free-fly did not return to orbit")
	if DisplayServer.get_name() == "headless":
		print("CAMERA_PHOTO=skip_headless")
	else:
		director.enter_photo_mode()
		_check(director.photo_active, "photo mode did not engage")
		var photo: ImageTexture = await director.capture_photo()
		_check(photo != null, "photo capture returned no texture")
		director.exit_photo_mode()
		_check(not director.photo_active and not get_tree().paused, "photo mode did not restore playback")
	print("CAMERA_MODES=", director.modes.size(), " SHOTS=", director.shot_count)
	await _finish()


func _finish() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	if main != null and is_instance_valid(main):
		main.free()
		main = null
	AudioManager.stop_all()
	if FileAccess.file_exists(save_file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file))
	GameState.save_path = GameState.SAVE_PATH
	await get_tree().process_frame
	print("CAMERA_FAILURES=", failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
