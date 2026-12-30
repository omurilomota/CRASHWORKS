extends Node
## Windowed capture harness: loads the real game, drives it for a few seconds
## and writes PNG screenshots plus telemetry. Usage:
##   godot --path . test/capture_runner.tscn -- --out=C:/tmp/shots/shot_%d.png [--z=<road z>]

var main: Node
var out_path: String = "user://open_drive_%d.png"
var start_z: float = INF
var shot_index: int = 0


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_path = arg.substr(6)
		elif arg.begins_with("--z="):
			start_z = arg.substr(4).to_float()
	var scene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	main = scene.instantiate()
	add_child(main)
	await _frames(20)
	if is_finite(start_z):
		var point: Dictionary = main.world.infinite.road_point(start_z)
		main.car.reset_to(main.world.reset_transform(point["pos"] as Vector3))
		for i: int in range(30):
			main.world.stream_update(main.car.global_position)
		main.camera_rig.snap()
		await _frames(20)
	_capture()
	main.hud.dismiss_intro()
	main.start_menu.dismiss()
	Input.action_press("drive_forward")
	await _seconds(1.4)
	_capture()
	await _seconds(2.2)
	_capture()
	Input.action_press("steer_right")
	await _seconds(0.7)
	_capture()
	Input.action_release("steer_right")
	Input.action_press("brake") if InputMap.has_action("brake") else null
	Input.action_release("drive_forward")
	main.cycle_camera()
	await _seconds(0.8)
	_capture()
	main.cycle_camera()
	await _seconds(0.8)
	_capture()
	print("CAPTURE_SUMMARY fps=%d draws=%d objects=%d bodies=%d car_pos=%s speed=%.1f" % [
		int(Engine.get_frames_per_second()),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)),
		str(main.car.global_position),
		main.car.speed_kmh(),
	])
	get_tree().quit(0)


func _frames(count: int) -> void:
	for i: int in range(count):
		await get_tree().process_frame


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _capture() -> void:
	var image: Image = get_viewport().get_texture().get_image()
	var path: String = out_path.replace("%d", str(shot_index))
	image.save_png(path)
	print("CAPTURE %s" % path)
	shot_index += 1
