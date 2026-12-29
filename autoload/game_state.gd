extends Node
## Persistent, local-only progression and settings for CRASHWORKS.
## Save v2 is additive: v1 files retain their original fields and defaults.

signal money_changed(value: int)
signal contracts_changed(completed: int)
signal settings_changed()
signal history_changed()

const SAVE_PATH: String = "user://crashworks_save.json"
var save_path: String = SAVE_PATH
const SAVE_VERSION: int = 2
const MAX_CONTRACTS: int = 6
const MAX_UPGRADE_LEVEL: int = 3
const STARTING_MONEY: int = 600
const REPLAY_HISTORY_CAP: int = 3
const UPGRADE_COSTS: Dictionary = {
	"power": [250, 500, 900],
	"rigidity": [300, 600, 1000],
	"mass": [200, 450, 800],
	"ejector": [400],
}
const PAINT_COSTS: Array[int] = [0, 150, 150]
const COSMETIC_COSTS: Dictionary = {"roof_decal": 180, "wheel_style": 220}

var money: int = STARTING_MONEY
var completed_contracts: int = 0
var selected_vehicle: int = 0
var paint_index: int = 0
var owned_paints: Array[int] = [0]
var upgrades: Dictionary = {"power": 0, "rigidity": 0, "mass": 0, "ejector": 0}
var ejector_enabled: bool = false
var zen_mode: bool = false
var history: Array[Dictionary] = []
var best_run: Dictionary = {}
var settings: Dictionary = {
	"muted": false,
	"shake": true,
	"quality": "high",
	"language": "en",
	"letterbox": false,
	"auto_director": true,
	"fov": 55.0,
	"sfx_volume": 0.0,
	"ui_volume": 0.0,
	"ambient_volume": -6.0,
	"high_contrast": false,
	"reduced_motion": false,
	"telemetry": true,
}
var zen_stats: Dictionary = {"damage": 0.0, "runs": 0, "best_score": 0}
var challenge_best: int = 0
var challenge_seed: int = 0
var challenge_date: String = ""
var daily_mode: bool = false
var tutorial_seen: Dictionary = {}
var favorite_history_id: int = -1
var next_history_id: int = 1
var history_thumbnails: Dictionary = {}
var replay_ring: Array[Dictionary] = []
var owned_cosmetics: Array[String] = []
var cosmetic_indices: Dictionary = {"roof_decal": 0, "wheel_style": 0}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_game()


func _default_settings() -> Dictionary:
	return {
		"muted": false,
		"shake": true,
		"quality": "high",
		"language": "en",
		"letterbox": false,
		"auto_director": true,
		"fov": 55.0,
		"sfx_volume": 0.0,
		"ui_volume": 0.0,
		"ambient_volume": -6.0,
		"high_contrast": false,
		"reduced_motion": false,
		"telemetry": true,
	}


func load_game() -> void:
	# Thumbnails and replay frames are transient by design; a reload starts a
	# fresh in-memory ring while persistent metrics remain available.
	replay_ring.clear()
	history_thumbnails.clear()
	# A load is a complete state transition, including a missing/corrupt file.
	# This keeps isolated runner fixtures from inheriting another fixture.
	money = STARTING_MONEY
	completed_contracts = 0
	selected_vehicle = 0
	paint_index = 0
	owned_paints.clear()
	owned_paints.append(0)
	upgrades = {"power": 0, "rigidity": 0, "mass": 0, "ejector": 0}
	ejector_enabled = false
	zen_mode = false
	history.clear()
	best_run.clear()
	settings = _default_settings()
	zen_stats = {"damage": 0.0, "runs": 0, "best_score": 0}
	challenge_best = 0
	challenge_seed = 0
	challenge_date = ""
	daily_mode = false
	tutorial_seen.clear()
	favorite_history_id = -1
	next_history_id = 1
	owned_cosmetics.clear()
	cosmetic_indices = {"roof_decal": 0, "wheel_style": 0}
	if not FileAccess.file_exists(save_path):
		return
	var file: FileAccess = FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed
	money = maxi(0, int(data.get("money", STARTING_MONEY)))
	completed_contracts = clampi(int(data.get("completed_contracts", 0)), 0, MAX_CONTRACTS)
	selected_vehicle = clampi(int(data.get("selected_vehicle", 0)), 0, 2)
	paint_index = clampi(int(data.get("paint_index", 0)), 0, 2)
	ejector_enabled = bool(data.get("ejector_enabled", false))
	zen_mode = bool(data.get("zen_mode", false))
	var saved_upgrades: Variant = data.get("upgrades", {})
	if typeof(saved_upgrades) == TYPE_DICTIONARY:
		var upgrade_data: Dictionary = saved_upgrades
		for id: String in upgrades.keys():
			upgrades[id] = clampi(int(upgrade_data.get(id, 0)), 0, MAX_UPGRADE_LEVEL)
	var saved_paints: Variant = data.get("owned_paints", [0])
	if typeof(saved_paints) == TYPE_ARRAY:
		owned_paints.clear()
		for value: Variant in saved_paints:
			var paint_id: int = int(value)
			if paint_id >= 0 and paint_id <= 2 and not owned_paints.has(paint_id):
				owned_paints.append(paint_id)
		if not owned_paints.has(0):
			owned_paints.append(0)
	var saved_settings: Variant = data.get("settings", {})
	settings = _default_settings()
	if typeof(saved_settings) == TYPE_DICTIONARY:
		var setting_data: Dictionary = saved_settings
		for key: String in settings.keys():
			if not setting_data.has(key):
				continue
			var value: Variant = setting_data[key]
			match key:
				"quality":
					settings[key] = value if value in ["auto", "low", "medium", "high"] else "high"
				"language":
					settings[key] = value if value in ["en", "pt"] else "en"
				"fov", "sfx_volume", "ui_volume", "ambient_volume":
					settings[key] = clampf(float(value), -80.0 if key != "fov" else 35.0, 80.0 if key != "fov" else 100.0)
				_:
					if typeof(value) == typeof(settings[key]):
						settings[key] = value
	var saved_history: Variant = data.get("history", [])
	history.clear()
	next_history_id = 1
	if typeof(saved_history) == TYPE_ARRAY:
		for entry: Variant in saved_history:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var entry_dict: Dictionary = _safe_history_entry(entry as Dictionary)
			if int(entry_dict.get("id", 0)) <= 0:
				entry_dict["id"] = next_history_id
			next_history_id = maxi(next_history_id, int(entry_dict["id"]) + 1)
			history.append(entry_dict)
			if history.size() >= 5:
				break
	var saved_best: Variant = data.get("best_run", {})
	if typeof(saved_best) == TYPE_DICTIONARY:
		best_run = _safe_history_entry(saved_best as Dictionary)
	var saved_zen: Variant = data.get("zen_stats", {})
	if typeof(saved_zen) == TYPE_DICTIONARY:
		var zen_data: Dictionary = saved_zen
		zen_stats["damage"] = maxf(0.0, float(zen_data.get("damage", 0.0)))
		zen_stats["runs"] = maxi(0, int(zen_data.get("runs", 0)))
		zen_stats["best_score"] = maxi(0, int(zen_data.get("best_score", 0)))
	challenge_best = maxi(0, int(data.get("challenge_best", 0)))
	challenge_seed = int(data.get("challenge_seed", 0))
	challenge_date = str(data.get("challenge_date", ""))
	daily_mode = bool(data.get("daily_mode", false))
	var saved_tutorial: Variant = data.get("tutorial_seen", {})
	tutorial_seen.clear()
	if typeof(saved_tutorial) == TYPE_DICTIONARY:
		for key: String in (saved_tutorial as Dictionary).keys():
			tutorial_seen[key] = bool((saved_tutorial as Dictionary)[key])
	favorite_history_id = int(data.get("favorite_history_id", -1))
	var saved_cosmetics: Variant = data.get("owned_cosmetics", [])
	owned_cosmetics.clear()
	if typeof(saved_cosmetics) == TYPE_ARRAY:
		for value: Variant in saved_cosmetics:
			owned_cosmetics.append(str(value))
	var saved_cosmetic_indices: Variant = data.get("cosmetic_indices", {})
	if typeof(saved_cosmetic_indices) == TYPE_DICTIONARY:
		for id: String in cosmetic_indices.keys():
			cosmetic_indices[id] = int((saved_cosmetic_indices as Dictionary).get(id, 0))
	money_changed.emit(money)
	contracts_changed.emit(completed_contracts)
	settings_changed.emit()
	history_changed.emit()


func _safe_history_entry(entry: Dictionary) -> Dictionary:
	var result: Dictionary = entry.duplicate(true)
	result.erase("thumbnail")
	result.erase("thumbnail_texture")
	result.erase("replay_frames")
	result.erase("frames")
	if typeof(result.get("setup", {})) != TYPE_DICTIONARY:
		result["setup"] = {}
	result["favorite"] = bool(result.get("favorite", false))
	return result


func save_game() -> void:
	var safe_history: Array[Dictionary] = []
	for entry: Dictionary in history:
		safe_history.append(_safe_history_entry(entry))
	var data: Dictionary = {
		"version": SAVE_VERSION,
		"money": money,
		"completed_contracts": completed_contracts,
		"selected_vehicle": selected_vehicle,
		"paint_index": paint_index,
		"owned_paints": owned_paints,
		"upgrades": upgrades.duplicate(true),
		"ejector_enabled": ejector_enabled,
		"zen_mode": zen_mode,
		"settings": settings.duplicate(true),
		"history": safe_history,
		"best_run": _safe_history_entry(best_run) if not best_run.is_empty() else {},
		"zen_stats": zen_stats.duplicate(true),
		"challenge_best": challenge_best,
		"challenge_seed": challenge_seed,
		"challenge_date": challenge_date,
		"daily_mode": daily_mode,
		"tutorial_seen": tutorial_seen.duplicate(true),
		"favorite_history_id": favorite_history_id,
		"owned_cosmetics": owned_cosmetics,
		"cosmetic_indices": cosmetic_indices.duplicate(true),
	}
	var file: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()


func add_money(amount: int) -> void:
	money = maxi(0, money + amount)
	money_changed.emit(money)
	save_game()


func spend_money(amount: int) -> bool:
	if amount < 0 or money < amount:
		return false
	money -= amount
	money_changed.emit(money)
	save_game()
	return true


func get_upgrade_level(id: String) -> int:
	return int(upgrades.get(id, 0))


func get_upgrade_cost(id: String) -> int:
	var level: int = get_upgrade_level(id)
	var costs: Variant = UPGRADE_COSTS.get(id, [])
	if typeof(costs) != TYPE_ARRAY:
		return 0
	var cost_array: Array = costs
	if level >= cost_array.size():
		return 0
	return int(cost_array[level])


func is_upgrade_maxed(id: String) -> bool:
	if id == "ejector":
		return get_upgrade_level(id) >= 1
	return get_upgrade_level(id) >= MAX_UPGRADE_LEVEL


func purchase_upgrade(id: String) -> bool:
	if not UPGRADE_COSTS.has(id) or is_upgrade_maxed(id):
		return false
	var cost: int = get_upgrade_cost(id)
	if not spend_money(cost):
		return false
	upgrades[id] = get_upgrade_level(id) + 1
	if id == "ejector":
		ejector_enabled = true
	settings_changed.emit()
	save_game()
	return true


func toggle_ejector() -> void:
	if get_upgrade_level("ejector") <= 0:
		return
	ejector_enabled = not ejector_enabled
	settings_changed.emit()
	save_game()


func select_vehicle(index: int) -> void:
	if index < 0 or index > 2:
		return
	selected_vehicle = index
	save_game()


func select_paint(index: int) -> bool:
	if index < 0 or index > 2:
		return false
	if not owned_paints.has(index):
		var cost: int = PAINT_COSTS[index]
		if not spend_money(cost):
			return false
		owned_paints.append(index)
	paint_index = index
	settings_changed.emit()
	save_game()
	return true


func paint_color() -> Color:
	match paint_index:
		1:
			return Color("2ee6ff")
		2:
			return Color("f4ead8")
		_:
			return Color("ffb020")


func complete_contract(index: int, reward: int) -> bool:
	if index != completed_contracts or index < 0 or index >= MAX_CONTRACTS:
		return false
	completed_contracts += 1
	add_money(reward)
	contracts_changed.emit(completed_contracts)
	save_game()
	return true


func record_run(report: Dictionary, thumbnail: ImageTexture = null, replay_frames: Array = []) -> void:
	var entry: Dictionary = {
		"id": next_history_id,
		"speed": float(report.get("impact_speed_kmh", 0.0)),
		"damage": float(report.get("damage", 0.0)),
		"stars": int(report.get("stars", 1)),
		"score": int(report.get("score", 0)),
		"obstacles": int(report.get("obstacles_destroyed", 0)),
		"ejected": bool(report.get("robot_ejected", false)),
		"setup": report.get("setup", {}) if typeof(report.get("setup", {})) == TYPE_DICTIONARY else {},
		"favorite": false,
	}
	next_history_id += 1
	history.push_front(entry)
	while history.size() > 5:
		history.pop_back()
	var previous_best: int = int(best_run.get("score", -1))
	if int(entry["score"]) > previous_best:
		best_run = _safe_history_entry(entry)
	if thumbnail != null:
		history_thumbnails[entry["id"]] = thumbnail
	if not replay_frames.is_empty():
		replay_ring.push_front({"id": entry["id"], "frames": replay_frames.duplicate(true)})
		while replay_ring.size() > REPLAY_HISTORY_CAP:
			replay_ring.pop_back()
	if zen_mode:
		zen_stats["runs"] = int(zen_stats.get("runs", 0)) + 1
		zen_stats["damage"] = float(zen_stats.get("damage", 0.0)) + float(entry["damage"])
		zen_stats["best_score"] = maxi(int(zen_stats.get("best_score", 0)), int(entry["score"]))
	elif daily_mode:
		challenge_best = maxi(challenge_best, int(entry["score"]))
	history_changed.emit()
	save_game()


func get_history_entry(id: int) -> Dictionary:
	for entry: Dictionary in history:
		if int(entry.get("id", -1)) == id:
			return entry
	return {}


func get_thumbnail(id: int) -> ImageTexture:
	return history_thumbnails.get(id, null) as ImageTexture


func get_replay_frames(id: int) -> Array:
	for item: Dictionary in replay_ring:
		if int(item.get("id", -1)) == id:
			var frames: Variant = item.get("frames", [])
			return frames as Array if typeof(frames) == TYPE_ARRAY else []
	return []


func toggle_favorite(id: int) -> bool:
	for entry: Dictionary in history:
		if int(entry.get("id", -1)) != id:
			continue
		var make_favorite: bool = not bool(entry.get("favorite", false))
		if make_favorite:
			for other: Dictionary in history:
				other["favorite"] = false
		entry["favorite"] = make_favorite
		favorite_history_id = id if make_favorite else (-1 if favorite_history_id == id else favorite_history_id)
		history_changed.emit()
		save_game()
		return bool(entry["favorite"])
	return false


func compare_runs(first_id: int, second_id: int) -> Dictionary:
	var first: Dictionary = get_history_entry(first_id)
	var second: Dictionary = get_history_entry(second_id)
	if first.is_empty() or second.is_empty():
		return {}
	return {
		"first": first,
		"second": second,
		"score_delta": int(first.get("score", 0)) - int(second.get("score", 0)),
		"damage_delta": float(first.get("damage", 0.0)) - float(second.get("damage", 0.0)),
	}


func export_setup(id: int) -> String:
	var entry: Dictionary = get_history_entry(id)
	if entry.is_empty():
		return ""
	var path: String = "user://crashworks_setup_%d.json" % id
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(JSON.stringify({"version": 1, "setup": entry.get("setup", {}), "metrics": _safe_history_entry(entry)}, "\t"))
	file.close()
	return path


func daily_date_key() -> String:
	var date: Dictionary = Time.get_datetime_dict_from_system(true)
	return "%04d-%02d-%02d" % [int(date.get("year", 1970)), int(date.get("month", 1)), int(date.get("day", 1))]


func daily_challenge_seed() -> int:
	var value: int = absi(hash("crashworks-daily-" + daily_date_key())) % 2147483647
	return value if value > 0 else 202603


func ensure_daily_challenge() -> Dictionary:
	var date_key: String = daily_date_key()
	var seed_value: int = daily_challenge_seed()
	if challenge_date != date_key:
		challenge_date = date_key
		challenge_seed = seed_value
		challenge_best = 0
		save_game()
	elif challenge_seed == 0:
		challenge_seed = seed_value
	return {"date": challenge_date, "seed": challenge_seed, "best": challenge_best, "active": daily_mode}


func set_daily_mode(value: bool) -> void:
	daily_mode = value
	# Zen and daily are alternative run modes. Keep the persisted state
	# consistent even when callers use GameState directly instead of Main.
	if daily_mode:
		zen_mode = false
	ensure_daily_challenge()
	save_game()


func toggle_daily_mode() -> bool:
	set_daily_mode(not daily_mode)
	return daily_mode


func is_tutorial_seen(context: String) -> bool:
	return bool(tutorial_seen.get(context, false))


func mark_tutorial_seen(context: String) -> void:
	if context.is_empty():
		return
	tutorial_seen[context] = true
	save_game()


func get_setting(id: String) -> Variant:
	return settings.get(id, null)


func set_setting(id: String, value: Variant) -> void:
	settings[id] = value
	settings_changed.emit()
	save_game()


func toggle_zen() -> void:
	zen_mode = not zen_mode
	if zen_mode:
		daily_mode = false
	save_game()


func purchase_cosmetic(id: String) -> bool:
	if not COSMETIC_COSTS.has(id):
		return false
	if owned_cosmetics.has(id):
		cosmetic_indices[id] = 1 - int(cosmetic_indices.get(id, 0))
		settings_changed.emit()
		save_game()
		return true
	if not spend_money(int(COSMETIC_COSTS[id])):
		return false
	owned_cosmetics.append(id)
	cosmetic_indices[id] = 1
	settings_changed.emit()
	save_game()
	return true
