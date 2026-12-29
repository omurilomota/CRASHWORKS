extends Node

var failures: Array[String] = []
var save_file: String = "user://crashworks_test_save_migration.json"
var export_file: String = ""


func _ready() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("SAVE_MIGRATION_FAIL: ", message)


func _remove(path: String) -> void:
	if not path.is_empty() and FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _read_json(path: String) -> Variant:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var result: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return result


func _run() -> void:
	GameState.save_path = save_file
	_remove(save_file)
	var v1: Dictionary = {
		"version": 1,
		"money": 123,
		"completed_contracts": 2,
		"selected_vehicle": 1,
		"upgrades": {"power": 2, "rigidity": 1, "mass": 0, "ejector": 0},
		"history": [{"speed": 12.5, "damage": 45.0, "stars": 4}],
	}
	var file: FileAccess = FileAccess.open(save_file, FileAccess.WRITE)
	_check(file != null, "could not create v1 fixture")
	if file == null:
		await _finish()
		return
	file.store_string(JSON.stringify(v1))
	file.close()
	GameState.load_game()
	_check(GameState.money == 123, "v1 money was not preserved")
	_check(GameState.completed_contracts == 2, "v1 contracts were not preserved")
	_check(GameState.selected_vehicle == 1, "v1 vehicle was not preserved")
	_check(GameState.get_upgrade_level("power") == 2, "v1 upgrades were not preserved")
	_check(GameState.history.size() == 1, "v1 history was not preserved")
	_check(GameState.settings.has("auto_director") and GameState.settings.has("reduced_motion"), "additive v2 settings defaults missing")
	GameState.save_game()
	var saved: Variant = _read_json(save_file)
	_check(typeof(saved) == TYPE_DICTIONARY and int((saved as Dictionary).get("version", 0)) == 2, "save did not advance to v2")
	if typeof(saved) == TYPE_DICTIONARY:
		var saved_dict: Dictionary = saved
		var saved_history_value: Variant = saved_dict.get("history", [])
		var saved_history: Array = saved_history_value if typeof(saved_history_value) == TYPE_ARRAY else []
		_check(saved_history.size() == 1 and not (saved_history[0] as Dictionary).has("thumbnail"), "thumbnail leaked into v2 history")
	GameState.load_game()
	_check(GameState.money == 123 and GameState.history.size() == 1, "v2 round trip lost v1 data")
	GameState.history.clear()
	GameState.replay_ring.clear()
	GameState.history_thumbnails.clear()
	GameState.next_history_id = 1
	for i: int in range(4):
		var image: Image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
		image.fill(Color(0.2, 0.4, 0.6, 1.0))
		var texture: ImageTexture = ImageTexture.create_from_image(image)
		var report: Dictionary = {
			"impact_speed_kmh": 60.0 + i,
			"damage": 100.0 + i,
			"stars": 4,
			"score": 1000 + i,
			"obstacles_destroyed": i,
			"robot_ejected": i % 2 == 0,
			"setup": {"angle": float(i), "obstacles": []},
		}
		GameState.record_run(report, texture, [{"time": 0.0, "entries": [], "props": [], "events": []}])
	_check(GameState.replay_ring.size() == 3, "in-memory replay ring is not capped at three")
	_check(GameState.history.size() == 4, "history did not record four runs")
	var disk_text: String = FileAccess.get_file_as_string(save_file)
	_check(not disk_text.contains("thumbnail") and not disk_text.contains("replay_frames") and not disk_text.contains("\"frames\""), "in-memory replay data leaked into save")
	var first_id: int = int(GameState.history[0].get("id", -1))
	var second_id: int = int(GameState.history[1].get("id", -1))
	_check(GameState.toggle_favorite(first_id), "favorite toggle failed")
	_check(bool(GameState.get_history_entry(first_id).get("favorite", false)), "favorite was not stored")
	var comparison: Dictionary = GameState.compare_runs(first_id, second_id)
	_check(not comparison.is_empty() and comparison.has("score_delta"), "run comparison failed")
	export_file = GameState.export_setup(first_id)
	_check(not export_file.is_empty() and FileAccess.file_exists(export_file), "setup export failed")
	if not export_file.is_empty():
		var exported: Variant = _read_json(export_file)
		_check(typeof(exported) == TYPE_DICTIONARY and (exported as Dictionary).has("setup"), "exported setup JSON is invalid")
	GameState.load_game()
	_check(GameState.replay_ring.is_empty(), "in-memory replay ring unexpectedly survived reload")
	print("SAVE_VERSION=", GameState.SAVE_VERSION, " REPLAY_RING=", GameState.replay_ring.size(), " HISTORY=", GameState.history.size())
	await _finish()


func _finish() -> void:
	_remove(save_file)
	_remove(export_file)
	GameState.save_path = GameState.SAVE_PATH
	print("SAVE_MIGRATION_FAILURES=", failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
