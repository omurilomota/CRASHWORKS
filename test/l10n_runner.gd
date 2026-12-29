extends Node

const ContractBook = preload("res://scripts/contract_book.gd")

var failures: Array[String] = []
var save_file: String = "user://crashworks_test_l10n_save.json"


func _ready() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("L10N_FAIL: ", message)


func _run() -> void:
	GameState.save_path = save_file
	if FileAccess.file_exists(save_file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file))
	_check(L10n.EN.size() == L10n.PT.size(), "EN/PT-BR key counts differ")
	for key: String in L10n.EN.keys():
		_check(L10n.PT.has(key), "PT-BR missing key: " + key)
		_check(not str(L10n.EN[key]).is_empty() and not str(L10n.PT[key]).is_empty(), "empty translation: " + key)
	for key: String in L10n.PT.keys():
		_check(L10n.EN.has(key), "EN missing key: " + key)
	for definition: Dictionary in ContractBook.definitions():
		for field: String in ["title_key", "desc_key", "short_key"]:
			var key: String = str(definition.get(field, ""))
			_check(L10n.EN.has(key) and L10n.PT.has(key), "contract translation missing: " + key)
	for context: String in ["lab", "run", "replay", "configurator"]:
		var key: String = "tutorial_" + context
		_check(L10n.EN.has(key) and L10n.PT.has(key), "tutorial translation missing: " + key)
	L10n.language = "en"
	_check(L10n.tr_text("lab") == L10n.EN["lab"], "English lookup failed")
	L10n.set_language("pt")
	_check(L10n.language == "pt" and L10n.tr_text("lab") == L10n.PT["lab"], "Portuguese lookup failed")
	L10n.set_language("en")
	_check(L10n.tr_text("not_a_real_key") == "not_a_real_key", "missing-key fallback failed")
	print("L10N_EN_KEYS=", L10n.EN.size(), " L10N_PT_KEYS=", L10n.PT.size())
	if FileAccess.file_exists(save_file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file))
	print("L10N_FAILURES=", failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
