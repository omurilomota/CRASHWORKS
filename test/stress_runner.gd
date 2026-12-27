extends Node
## Stress-scene lifecycle and telemetry smoke test.

var failures: Array[String] = []
var stress: Node3D


func _ready() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures.append(message)
	printerr("STRESS_FAIL: ", message)


func _run() -> void:
	var packed: PackedScene = load("res://test/stress.tscn") as PackedScene
	if packed == null:
		_check(false, "stress scene did not load")
		await _finish()
		return
	stress = packed.instantiate() as Node3D
	add_child(stress)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(stress.bodies.size() == 120, "default stress body count is not 120")
	_check(stress.count_input != null and stress.readout != null, "stress UI is missing")
	if stress.count_input == null or stress.readout == null:
		await _finish()
		return
	stress.count_input.value = 17
	stress.call("_on_apply")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(stress.bodies.size() == 17, "stress APPLY did not rebuild to 17 bodies")
	stress.call("_on_reset")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(stress.bodies.size() == 17, "stress RESET changed the configured count")
	stress.body_count = 40
	stress.call("_build_bodies")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(stress.bodies.size() == 40, "stress rebuild did not reach 40 bodies")
	_check(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME) >= 0.0, "draw-call monitor is invalid")
	_check(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) >= 0.0, "physics monitor is invalid")
	print("STRESS Bodies=", stress.bodies.size(), " FPS=", Engine.get_frames_per_second(), " draws=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	await _finish()


func _finish() -> void:
	if stress != null and is_instance_valid(stress):
		stress.free()
		stress = null
	get_tree().paused = false
	Engine.time_scale = 1.0
	AudioManager.stop_all()
	OS.delay_msec(250)
	await get_tree().process_frame
	await get_tree().process_frame
	print("STRESS_FAILURES=", failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
