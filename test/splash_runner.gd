extends SceneTree
## SceneTree driver for the real splash -> main scene transition.

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures.append(message)
	printerr("SPLASH_FAIL: ", message)


func _run() -> void:
	var packed: PackedScene = load("res://scenes/splash.tscn") as PackedScene
	if packed == null:
		_check(false, "splash scene did not load")
		quit(1)
		return
	var splash: Control = packed.instantiate() as Control
	root.add_child(splash)
	current_scene = splash
	await process_frame
	var button: Button = splash.get("enter_button") as Button
	_check(button != null, "splash enter button is missing")
	if button == null:
		quit(1)
		return
	print("SPLASH_READY button=", button.text)
	button.pressed.emit()
	await process_frame
	await process_frame
	await process_frame
	_check(current_scene != null, "splash transition left no current scene")
	if current_scene != null:
		print("SPLASH_TRANSITION scene=", current_scene.name, " path=", current_scene.scene_file_path)
		_check(current_scene.name == "Main", "splash did not transition to Main")
		_check(current_scene.scene_file_path == "res://scenes/main.tscn", "wrong transition scene path")
		_check(current_scene.get("phase") == 0, "transitioned main is not in LAB")
	# Let the scene and audio server finish their deferred cleanup.
	if current_scene != null:
		current_scene.free()
		current_scene = null
	paused = false
	Engine.time_scale = 1.0
	var audio: Node = root.get_node_or_null("AudioManager")
	if audio != null:
		audio.call("stop_all")
	OS.delay_msec(250)
	await process_frame
	await process_frame
	print("SPLASH_FAILURES=", failures.size())
	quit(0 if failures.is_empty() else 1)
