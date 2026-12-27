extends Node

var main: Node3D


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		push_error("SMOKE: main scene did not load")
		get_tree().quit(1)
		return
	main = packed.instantiate() as Node3D
	add_child(main)
	await get_tree().process_frame
	print("SMOKE_READY phase=", main.get("phase"), " bodies=", get_tree().get_nodes_in_group("crash_body").size())
	main.call("start_charge")
	main.set("power", 1.0)
	main.call("release_launch")
	for i: int in range(240):
		await get_tree().physics_frame
		if bool(main.get("impact_seen")):
			break
	print("SMOKE_IMPACT phase=", main.get("phase"), " impact=", main.get("impact_seen"), " metrics=", main.get("world").get("metrics"))
	if int(main.get("phase")) == 1:
		main.call("enter_replay")
	await get_tree().process_frame
	print("SMOKE_REPLAY phase=", main.get("phase"), " frames=", main.get("world").get("recorder").call("frame_count"))
	main.call("show_report")
	await get_tree().process_frame
	print("SMOKE_REPORT phase=", main.get("phase"), " report=", main.get("report_data"))
	if int(main.get("phase")) == 3:
		main.call("replay_from_report")
		await get_tree().process_frame
		print("SMOKE_REPORT_REPLAY phase=", main.get("phase"))
	printerr("MARK_BEFORE_RESTART")
	main.call("restart_run")
	printerr("MARK_AFTER_RESTART")
	await get_tree().process_frame
	print("SMOKE_RESTART phase=", main.get("phase"))
	printerr("MARK_BEFORE_FREE")
	main.free()
	printerr("MARK_AFTER_FREE")
	await get_tree().process_frame
	await get_tree().process_frame
	# AudioStreamPlayer.stop() asks the audio server to fade playbacks out.
	# Headless runs can reach quit before the dummy audio thread mixes that
	# request, so give it a real mix interval before tearing down the engine.
	AudioManager.stop_all()
	OS.delay_msec(250)
	await get_tree().process_frame
	await get_tree().process_frame
	printerr("MARK_BEFORE_QUIT")
	get_tree().quit()
