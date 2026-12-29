extends Node

const ContractBook = preload("res://scripts/contract_book.gd")

var failures: Array[String] = []
var save_file: String = "user://crashworks_test_contracts_save.json"


func _ready() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("CONTRACTS_FAIL: ", message)


func _run() -> void:
	GameState.save_path = save_file
	if FileAccess.file_exists(save_file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file))
	GameState.load_game()
	var definitions: Array[Dictionary] = ContractBook.definitions()
	_check(definitions.size() == 6 and GameState.MAX_CONTRACTS == 6, "expected six contracts")
	var satisfying: Array[Dictionary] = [
		{"impact_speed_kmh": 60.0, "frontal": 0.65},
		{"robot_ejected": true, "damage": 800.0},
		{"obstacles_destroyed": 2},
		{"peak_g": 6.0, "crush_depth": 0.12},
		{"obstacles_destroyed": 4, "damage": 1200.0},
		{"stars": 4, "robot_ejected": true, "score": 2500},
	]
	for i: int in range(6):
		_check(not ContractBook.is_satisfied(i, {}), "empty metrics satisfied contract %d" % i)
		_check(ContractBook.is_satisfied(i, satisfying[i]), "valid metrics rejected contract %d" % i)
	GameState.money = 0
	GameState.completed_contracts = 0
	for i: int in range(6):
		var reward: int = int(definitions[i].get("reward", 0))
		_check(GameState.complete_contract(i, reward), "sequential contract completion failed: %d" % i)
		_check(GameState.completed_contracts == i + 1, "contract progression did not advance")
	_check(not GameState.complete_contract(5, 1800), "completed contract could be completed twice")
	_check(GameState.money == 6250, "contract rewards were not accumulated")
	GameState.zen_mode = true
	GameState.history.clear()
	GameState.zen_stats = {"damage": 0.0, "runs": 0, "best_score": 0}
	GameState.record_run({"damage": 125.0, "score": 900, "setup": {}})
	_check(int(GameState.zen_stats.get("runs", 0)) == 1, "Zen run stat was not recorded")
	_check(is_equal_approx(float(GameState.zen_stats.get("damage", 0.0)), 125.0), "Zen damage stat was not recorded")
	GameState.daily_mode = false
	GameState.challenge_date = ""
	var daily: Dictionary = GameState.ensure_daily_challenge()
	_check(int(daily.get("seed", 0)) == GameState.daily_challenge_seed(), "daily seed is not date-derived")
	GameState.set_daily_mode(true)
	GameState.record_run({"damage": 50.0, "score": 1234, "setup": {}})
	_check(GameState.challenge_best == 1234, "daily best score was not recorded")
	GameState.set_daily_mode(false)
	GameState.money = 1000
	GameState.owned_cosmetics.clear()
	GameState.cosmetic_indices = {"roof_decal": 0, "wheel_style": 0}
	_check(GameState.purchase_cosmetic("roof_decal"), "roof cosmetic purchase failed")
	_check(GameState.owned_cosmetics.has("roof_decal") and int(GameState.cosmetic_indices["roof_decal"]) == 1, "roof cosmetic was not enabled")
	_check(GameState.purchase_cosmetic("roof_decal") and int(GameState.cosmetic_indices["roof_decal"]) == 0, "owned cosmetic toggle failed")
	_check(GameState.purchase_cosmetic("wheel_style"), "wheel cosmetic purchase failed")
	GameState.mark_tutorial_seen("lab")
	_check(GameState.is_tutorial_seen("lab"), "tutorial dismissal was not persisted")
	print("CONTRACTS=", definitions.size(), " DAILY_SEED=", GameState.challenge_seed, " ZEN_RUNS=", int(GameState.zen_stats.get("runs", 0)))
	if FileAccess.file_exists(save_file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file))
	GameState.save_path = GameState.SAVE_PATH
	print("CONTRACTS_FAILURES=", failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
