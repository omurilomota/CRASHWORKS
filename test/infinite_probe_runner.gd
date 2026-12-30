extends Node3D
## Windowed probe for the infinite world: flies along the road at 25 m/s for
## ~6 s while streaming chunks and reports FPS, draw calls and build cost.
##   godot --path . --resolution 1280x720 test/infinite_probe_runner.tscn

var failures: int = 0
var world: InfiniteWorld
var camera: Camera3D
var focus: Vector3 = Vector3.ZERO


func _ready() -> void:
	world = InfiniteWorld.new()
	add_child(world)
	camera = Camera3D.new()
	camera.name = "ProbeCamera"
	add_child(camera)
	focus = world.road_point(0.0)["pos"] as Vector3
	for i: int in range(30):
		world.stream_update(focus)
	_place_camera()
	await get_tree().process_frame
	await get_tree().process_frame
	var frames: int = 0
	var fps_sum: float = 0.0
	var draws_max: int = 0
	var objects_max: int = 0
	var elapsed: float = 0.0
	while elapsed < 6.0:
		await get_tree().process_frame
		var delta: float = get_process_delta_time()
		elapsed += delta
		focus.z += 25.0 * delta
		world.stream_update(focus)
		_place_camera()
		frames += 1
		fps_sum += 1.0 / maxf(delta, 0.0001)
		draws_max = maxi(draws_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		objects_max = maxi(objects_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))
	var avg_fps: float = fps_sum / maxf(1.0, float(frames))
	var avg_build: float = world.build_ms_total / maxf(1.0, float(world.build_count))
	var sorted_times: Array[float] = world.build_times.duplicate()
	sorted_times.sort()
	var median_build: float = sorted_times[sorted_times.size() / 2] if not sorted_times.is_empty() else 0.0
	print("PERF fps=%.1f draw_calls_max=%d objects_max=%d build_ms_avg=%.2f build_ms_median=%.2f build_ms_max=%.2f chunks_built=%d loaded=%d travel=%.0f m" % [avg_fps, draws_max, objects_max, avg_build, median_build, world.build_ms_max, world.build_count, world.loaded_chunk_count(), elapsed * 25.0])
	_check("fps", avg_fps >= 40.0, "avg=%.1f" % avg_fps)
	_check("draw_calls", draws_max <= 250, "max=%d" % draws_max)
	_check("build_budget", median_build <= 3.0, "median=%.2f avg=%.2f" % [median_build, avg_build])
	_check("loaded_bounded", world.loaded_chunk_count() <= 25, "loaded=%d" % world.loaded_chunk_count())
	print("INFINITE_PROBE_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _place_camera() -> void:
	var rp: Dictionary = world.road_point(focus.z)
	var pos: Vector3 = rp["pos"] as Vector3
	var tangent: Vector3 = rp["tangent"] as Vector3
	camera.global_position = pos + Vector3(0.0, 2.2, 0.0)
	camera.look_at(pos + tangent * 12.0 + Vector3(0.0, 0.6, 0.0), Vector3.UP)


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])
