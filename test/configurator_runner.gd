extends Node

var failures: Array[String] = []
var main: Node
var save_file: String = "user://crashworks_test_configurator_save.json"
var preset_file: String = "user://crashworks_test_configurator_presets.json"


func _ready() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("CONFIGURATOR_FAIL: ", message)


func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _signature(world: LabWorld) -> Array[String]:
	var result: Array[String] = []
	for obstacle: Obstacle in world.get_player_obstacles():
		result.append("%s:%.2f:%.2f:%.2f" % [obstacle.kind, obstacle.position.x, obstacle.position.z, rad_to_deg(obstacle.rotation.y)])
	result.sort()
	return result


func _run() -> void:
	GameState.save_path = save_file
	_remove(save_file)
	_remove(preset_file)
	GameState.load_game()
	GameState.selected_vehicle = 0
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_check(packed != null, "main scene did not load")
	if packed == null:
		await _finish()
		return
	main = packed.instantiate()
	add_child(main)
	await get_tree().process_frame
	var world: LabWorld = main.get("world") as LabWorld
	var configurator: Configurator = main.get("configurator") as Configurator
	configurator.preset_path = preset_file
	_check(world != null and configurator != null, "configurator was not integrated")
	if world == null or configurator == null:
		await _finish()
		return
	_check(world.placeable_count == 0, "initial layout obstacles count toward player cap")
	for kmh: float in [50.0, 60.0, 120.0, 150.0]:
		var power_value: float = configurator.kmh_to_power(kmh, 1.0, 0)
		var inverse: float = configurator.power_to_kmh(power_value, 1.0, 0)
		_check(absf(inverse - kmh) < 0.01, "km/h inverse failed at %.1f" % kmh)
	_check(is_equal_approx(configurator.power_to_kmh(configurator.kmh_to_power(0.0, 1.0, 0), 1.0, 0), 43.2), "low km/h did not clamp to the launch minimum")
	_check(is_equal_approx(configurator.power_to_kmh(configurator.kmh_to_power(180.0, 1.0, 0), 1.0, 0), 151.2), "high km/h did not clamp to the launch maximum")
	for i: int in range(8):
		_check(configurator.place("bricks") != null, "could not place player obstacle %d" % (i + 1))
	_check(world.placeable_count == 8, "player cap is not eight")
	_check(configurator.place("bricks") == null, "ninth player obstacle was accepted")
	_check(world.obstacles.size() == 12, "initial layout obstacles were removed or duplicated")
	configurator.clear()
	_check(world.placeable_count == 0 and world.obstacles.size() == 4, "clear affected initial layout obstacles")
	_check(configurator.undo(), "undo clear failed")
	_check(world.placeable_count == 8, "undo clear did not restore player obstacles")
	_check(configurator.redo(), "redo clear failed")
	_check(world.placeable_count == 0, "redo clear did not clear player obstacles")
	configurator.history.clear()
	configurator.redo_history.clear()
	var placed: Obstacle = configurator.place("bricks", Vector3(1.23, 0.0, -2.34))
	_check(placed != null, "snap placement failed")
	if placed != null:
		_check(is_equal_approx(placed.position.x, 1.0) and is_equal_approx(placed.position.z, -2.5), "placement did not snap to 0.5 m")
		var uid: int = int(placed.get_meta("config_uid", -1))
		configurator.select_uid(uid)
		configurator.rotate_selected(15.0)
		_check(is_equal_approx(rad_to_deg(placed.rotation.y), 15.0), "rotation step failed")
		var duplicate: Obstacle = configurator.duplicate_selected()
		_check(duplicate != null and world.placeable_count == 2, "duplicate failed")
		_check(configurator.delete_selected(), "delete selected failed")
		_check(world.placeable_count == 1, "delete did not remove selected obstacle")
		_check(configurator.undo(), "undo delete failed")
		_check(world.placeable_count == 2, "undo delete did not restore obstacle")
		_check(configurator.redo(), "redo delete failed")
		_check(world.placeable_count == 1, "redo delete did not remove obstacle")
	configurator.set_launch_kmh(77.0)
	_check(configurator.save_preset("runner"), "preset save failed")
	var preset_count: int = world.placeable_count
	configurator.clear()
	_check(configurator.load_preset("runner"), "preset load failed")
	_check(world.placeable_count == preset_count, "preset did not restore obstacle count")
	_check(absf(configurator.get_launch_kmh() - 77.0) < 0.01, "preset did not restore exact km/h")
	configurator.randomize(1234)
	var first_signature: Array[String] = _signature(world)
	configurator.randomize(1234)
	var second_signature: Array[String] = _signature(world)
	_check(first_signature == second_signature, "same randomize seed produced different layouts")
	_check(configurator.get_state().has("last_random_seed"), "randomize seed was not exposed")
	print("CONFIGURATOR_CAP=", world.placeable_count, " PRESET=", preset_count, " SEED=1234")
	await _finish()


func _finish() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	if main != null and is_instance_valid(main):
		main.free()
		main = null
	_remove(save_file)
	_remove(preset_file)
	GameState.save_path = GameState.SAVE_PATH
	AudioManager.stop_all()
	await get_tree().process_frame
	print("CONFIGURATOR_FAILURES=", failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
