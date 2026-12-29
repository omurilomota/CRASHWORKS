extends Node
## Headless checks for the audio set, settings persistence and localisation.

var failures: int = 0


func _ready() -> void:
	_run()
	print("AUDIO_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _run() -> void:
	for key: String in AudioManager.SFX_FILES.keys():
		_check("sfx_%s" % key, AudioManager.streams.has(key), "loaded=%s" % str(AudioManager.streams.has(key)))
	for key: String in AudioManager.LOOP_FILES.keys():
		var has_stream: bool = AudioManager.streams.has(key)
		var wav: AudioStreamWAV = AudioManager.streams.get(key) as AudioStreamWAV
		var looping: bool = wav != null and wav.loop_mode == AudioStreamWAV.LOOP_FORWARD
		var mono: bool = wav != null and not wav.stereo
		_check("loop_%s" % key, has_stream and looping and mono, "rate=%d loop=%s" % [wav.mix_rate if wav != null else 0, str(looping)])
	_check("ambient_wav_present", FileAccess.file_exists("res://audio/ambient_loop.wav"), "file=true")
	_check("engine_wav_size", FileAccess.get_file_as_bytes("res://audio/engine_loop.wav").size() > 20000, "bytes=%d" % FileAccess.get_file_as_bytes("res://audio/engine_loop.wav").size())

	AudioManager.unlock()
	AudioManager.update_drive(0.5, 1.0, 40.0, 0.3, true, true, 0.016)
	AudioManager.play_sfx("click", -6.0)
	await get_tree().process_frame
	_check("unlocked", AudioManager.unlocked, "unlocked=true")

	var original_mute: bool = Settings.muted
	var original_volume: float = Settings.volume
	Settings.set_muted(not original_mute)
	await get_tree().process_frame
	var master: int = AudioServer.get_bus_index("Master")
	_check("mute_applies_to_bus", AudioServer.is_bus_mute(master) == Settings.muted, "muted=%s" % str(Settings.muted))
	Settings.set_muted(original_mute)
	Settings.set_volume(0.35)
	_check("volume_applies", absf(db_to_linear(AudioServer.get_bus_volume_db(master)) - 0.35) < 0.02, "volume=%.2f" % Settings.volume)
	Settings.set_volume(original_volume)
	_check("settings_file_saved", FileAccess.file_exists("user://open_drive.cfg"), "path=user://open_drive.cfg")

	var pt: Dictionary = L10n.STRINGS["pt"] as Dictionary
	var en: Dictionary = L10n.STRINGS["en"] as Dictionary
	var missing: Array[String] = []
	for key: String in en.keys():
		if not pt.has(key):
			missing.append(key)
	for key: String in pt.keys():
		if not en.has(key):
			missing.append(key)
	_check("l10n_parity", missing.is_empty(), "missing=%d" % missing.size())
	_check("l10n_fallback", L10n.t("hud_pause") != "hud_pause", "text=%s" % L10n.t("hud_pause"))
