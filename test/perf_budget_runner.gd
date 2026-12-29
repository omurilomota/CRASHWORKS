extends Node

var failures: Array[String] = []
var main: Node
var save_file: String = "user://crashworks_test_perf_save.json"


func _ready() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("PERF_BUDGET_FAIL: ", message)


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
	await get_tree().process_frame
	var world: LabWorld = main.get("world") as LabWorld
	_check(world != null, "world missing")
	if world == null:
		await _finish()
		return
	_check(world.body_budget == 70, "body budget is not 70")
	_check(world.debris.bodies.size() == 36, "debris pool does not contain 36 bodies")
	for tier: String in ["low", "medium", "high"]:
		world.apply_quality(tier)
		var expected: int = 14 if tier == "low" else (24 if tier == "medium" else 36)
		_check(world.debris.max_active == expected, "quality tier did not set debris cap: " + tier)
	world.apply_quality("high")
	for i: int in range(40):
		world.debris.spawn(Vector3(float(i % 6) * 0.8, 1.0, float(i) / 6.0 * 0.8), Vector3.ZERO, ThemeFactory.STEEL)
	_check(world.debris.active_count() <= 36, "debris pool exceeded its allocation cap")
	var extra: Array[RigidBody3D] = []
	for i: int in range(50):
		var body: RigidBody3D = RigidBody3D.new()
		body.name = "PerfExtra_%d" % i
		body.visible = true
		body.freeze = false
		body.add_to_group("crash_body")
		world.dynamic_root.add_child(body)
		extra.append(body)
	await get_tree().physics_frame
	world._enforce_body_budget()
	_check(world.active_body_count() <= world.body_budget, "active body budget was not enforced")
	for body: RigidBody3D in extra:
		if is_instance_valid(body):
			world.dynamic_root.remove_child(body)
			body.free()
	await get_tree().process_frame
	await get_tree().process_frame
	var draws: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	print("CHAMBER_DRAW_CALLS=", int(draws), " ACTIVE_BODIES=", world.active_body_count())
	if draws > 0.0:
		_check(draws <= 150.0, "chamber draw calls exceed 150")
		print("DRAW_CALL_VALIDATION=measured")
	else:
		print("DRAW_CALL_VALIDATION=not_measured_headless")
	main.free()
	main = null
	var stress_scene: PackedScene = load("res://test/stress.tscn") as PackedScene
	_check(stress_scene != null, "stress scene did not load")
	if stress_scene != null:
		var stress: Node3D = stress_scene.instantiate() as Node3D
		add_child(stress)
		await get_tree().process_frame
		await get_tree().process_frame
		_check(stress.bodies.size() == 120, "stress default body count is not 120")
		stress.body_count = 40
		stress.call("_build_bodies")
		await get_tree().process_frame
		_check(stress.bodies.size() == 40, "stress rebuild failed")
		stress.free()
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
	print("PERF_BUDGET_FAILURES=", failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
