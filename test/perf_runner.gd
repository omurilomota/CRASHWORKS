extends Node
## Windowed performance probe: drives for a few seconds and reports FPS, draw
## calls, objects and active physics bodies. Run with a real window:
##   godot --path . test/perf_runner.tscn

var failures: int = 0
var main: Node


func _ready() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	main = scene.instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hud.dismiss_intro()
	Input.action_press("drive_forward")
	# Let the world finish its first frames before sampling.
	for i: int in range(90):
		await get_tree().process_frame
	var frames: int = 0
	var fps_sum: float = 0.0
	var draws_max: int = 0
	var objects_max: int = 0
	var bodies_max: int = 0
	var physics_max: float = 0.0
	var process_max: float = 0.0
	var physics_sum: float = 0.0
	var process_sum: float = 0.0
	var samples: int = 0
	var elapsed: float = 0.0
	while elapsed < 6.0:
		await get_tree().process_frame
		var delta: float = get_process_delta_time()
		elapsed += delta
		frames += 1
		fps_sum += 1.0 / maxf(delta, 0.0001)
		draws_max = maxi(draws_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		objects_max = maxi(objects_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))
		bodies_max = maxi(bodies_max, int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)))
		var physics_now: float = float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
		var process_now: float = float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0
		if physics_now > physics_max:
			physics_max = physics_now
			print("PHYS_SPIKE t=%.2f ms=%.2f pos=%s" % [elapsed, physics_now, str(main.car.global_position)])
		if process_now > process_max:
			process_max = process_now
			print("PROC_SPIKE t=%.2f ms=%.2f" % [elapsed, process_now])
		physics_sum += physics_now
		process_sum += process_now
		samples += 1
	Input.action_release("drive_forward")
	var avg_fps: float = fps_sum / maxf(1.0, float(frames))
	print("PERF avg_fps=%.1f draw_calls_max=%d objects_max=%d active_bodies_max=%d physics_ms_max=%.2f physics_ms_avg=%.2f process_ms_max=%.2f process_ms_avg=%.2f car_speed=%.1f" % [avg_fps, draws_max, objects_max, bodies_max, physics_max, physics_sum / maxf(1.0, float(samples)), process_max, process_sum / maxf(1.0, float(samples)), main.car.speed_kmh()])
	_check("draw_calls", draws_max <= 420, "max=%d" % draws_max)
	_check("active_bodies", bodies_max <= 90, "max=%d" % bodies_max)
	var physics_avg: float = physics_sum / maxf(1.0, float(samples))
	_check("physics_budget", physics_avg <= 4.0, "avg=%.2f ms (first-frame spike %.2f ms)" % [physics_avg, physics_max])
	_check("fps", avg_fps >= 40.0, "avg=%.1f" % avg_fps)
	print("PERF_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])
