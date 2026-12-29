extends Node

const RUN_FRAMES: int = 90
const TEST_SEED: int = 202603

var failures: Array[String] = []
var save_file: String = "user://crashworks_test_determinism_save.json"
var instance: Node
var world: LabWorld
var phase: String = "create_first"
var tick: int = 0
var first: Dictionary = {}
var second: Dictionary = {}
var third: Dictionary = {}


func _ready() -> void:
	GameState.save_path = save_file
	if FileAccess.file_exists(save_file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file))
	GameState.load_game()
	GameState.selected_vehicle = 0
	GameState.daily_mode = false
	GameState.set_setting("quality", "low")
	GameState.ensure_daily_challenge()
	Engine.time_scale = 1.0
	get_tree().paused = false
	set_physics_process(true)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("DETERMINISM_FAIL: ", message)


func _disconnect_controller_callback() -> void:
	# Keep wall-clock hitstop and automatic replay out of this physics-only
	# comparison. The production restart and all physics bodies remain intact.
	var controller_callback: Callable = Callable(instance, "_on_impact_happened")
	if world.impact_happened.is_connected(controller_callback):
		world.impact_happened.disconnect(controller_callback)


func _create_world() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_check(false, "main scene did not load")
		phase = "finish"
		return
	instance = packed.instantiate()
	add_child(instance)
	world = instance.get("world") as LabWorld
	if world == null:
		_check(false, "world did not initialize")
		phase = "finish"
		return
	_disconnect_controller_callback()
	world.set_run_seed(TEST_SEED)
	world.begin_run(1.0)
	tick = 0


func _restart_and_launch() -> void:
	instance.call("restart_run")
	world = instance.get("world") as LabWorld
	if world == null:
		_check(false, "restart did not initialize a world")
		phase = "finish"
		return
	_disconnect_controller_callback()
	world.set_run_seed(TEST_SEED)
	world.begin_run(1.0)
	tick = 0


func _capture() -> Dictionary:
	var result: Dictionary = {
		"metrics": world.metrics.duplicate(true),
		"chassis": world.vehicle.chassis.global_transform,
		"broken": [],
		"impact_count": world.impact_count,
	}
	for part: RigidBody3D in world.vehicle.parts:
		if bool(part.get_meta("broken", false)):
			(result["broken"] as Array).append(String(part.name))
	(result["broken"] as Array).sort()
	return result


func _physics_process(_delta: float) -> void:
	match phase:
		"create_first":
			_create_world()
			if phase != "finish":
				phase = "run_first"
		"run_first":
			tick += 1
			if tick >= RUN_FRAMES:
				first = _capture()
				_restart_and_launch()
				if phase != "finish":
					phase = "run_second"
		"run_second":
			tick += 1
			if tick >= RUN_FRAMES:
				second = _capture()
				_restart_and_launch()
				if phase != "finish":
					phase = "run_third"
		"run_third":
			tick += 1
			if tick >= RUN_FRAMES:
				third = _capture()
				phase = "destroy"
		"destroy":
			if instance != null and is_instance_valid(instance):
				instance.queue_free()
			instance = null
			world = null
			phase = "finish"
		"finish":
			_finish()


func _compare_pair(label: String, baseline: Dictionary, candidate: Dictionary) -> void:
	_check(not baseline.is_empty() and not candidate.is_empty(), "simulation runs did not initialize: " + label)
	if baseline.is_empty() or candidate.is_empty():
		return
	_check(int(baseline.get("impact_count", 0)) > 0 and int(candidate.get("impact_count", 0)) > 0, "same-seed runs did not produce impacts: " + label)
	_check(int(baseline.get("impact_count", 0)) == int(candidate.get("impact_count", 0)), "impact count diverged: " + label)
	var baseline_metrics: Dictionary = baseline.get("metrics", {})
	var candidate_metrics: Dictionary = candidate.get("metrics", {})
	for key: String in ["impact_speed_kmh", "damage", "peak_g", "crush_depth", "intrusion"]:
		_check(absf(float(baseline_metrics.get(key, 0.0)) - float(candidate_metrics.get(key, 0.0))) < 0.001, "metric diverged: " + key + " (" + label + ")")
	for key: String in ["pieces_lost", "obstacles_destroyed", "robot_ejected"]:
		_check(baseline_metrics.get(key, null) == candidate_metrics.get(key, null), "metric diverged: " + key + " (" + label + ")")
	var baseline_transform: Transform3D = baseline.get("chassis", Transform3D())
	var candidate_transform: Transform3D = candidate.get("chassis", Transform3D())
	_check(baseline_transform.is_equal_approx(candidate_transform), "chassis transform diverged: " + label)
	_check(baseline.get("broken", []) == candidate.get("broken", []), "seeded part breaks diverged: " + label)


func _compare() -> void:
	_compare_pair("1 vs 2", first, second)
	_compare_pair("2 vs 3", second, third)
	_compare_pair("1 vs 3", first, third)
	for index: int in range(3):
		var result: Dictionary = [first, second, third][index]
		print("DETERMINISM_RUN_", index + 1, " metrics=", result.get("metrics", {}), " impacts=", int(result.get("impact_count", 0)), " chassis=", result.get("chassis", Transform3D()))


func _finish() -> void:
	_compare()
	get_tree().paused = false
	Engine.time_scale = 1.0
	if FileAccess.file_exists(save_file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file))
	GameState.save_path = GameState.SAVE_PATH
	AudioManager.stop_all()
	# Let the dummy audio thread mix the stop request before engine teardown.
	OS.delay_msec(250)
	print("DETERMINISM_SEED=", TEST_SEED, " FRAMES=", RUN_FRAMES)
	print("DETERMINISM_FAILURES=", failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
