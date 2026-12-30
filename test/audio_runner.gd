extends Node
## Headless checks for the audio set, settings persistence and localisation.

const AUDIO_FILES: Array[String] = [
	"engine_loop.wav", "skid_loop.wav", "wind_loop.wav", "gravel_loop.wav",
	"ambient_loop.wav", "rain_loop.wav", "snow_loop.wav", "splash.wav",
	"thud.wav", "bump.wav", "metal.wav", "click.wav",
]
const LOOP_FILES: Array[String] = [
	"engine_loop.wav", "skid_loop.wav", "wind_loop.wav", "gravel_loop.wav",
	"ambient_loop.wav", "rain_loop.wav", "snow_loop.wav",
]

var failures: int = 0


func _ready() -> void:
	await _run()
	print("AUDIO_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _read_wav(name: String) -> Dictionary:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes("res://audio/%s" % name)
	var info: Dictionary = {
		"ok": false, "frames": 0, "rate": 0, "channels": 0, "bits": 0,
		"data_offset": 0, "data_size": 0,
	}
	if bytes.size() < 44 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or bytes.slice(8, 12).get_string_from_ascii() != "WAVE":
		return info
	var offset: int = 12
	while offset + 8 <= bytes.size():
		var chunk_id: String = bytes.slice(offset, offset + 4).get_string_from_ascii()
		var chunk_size: int = bytes.decode_u32(offset + 4)
		if chunk_id == "fmt ":
			info["channels"] = bytes.decode_u16(offset + 10)
			info["rate"] = bytes.decode_u32(offset + 12)
			info["bits"] = bytes.decode_u16(offset + 22)
		elif chunk_id == "data":
			info["data_offset"] = offset + 8
			info["data_size"] = mini(chunk_size, bytes.size() - offset - 8)
			break
		offset += 8 + chunk_size + (chunk_size & 1)
	var frame_bytes: int = int(info["channels"]) * int(info["bits"]) / 8
	info["frames"] = int(info["data_size"]) / maxi(frame_bytes, 1)
	info["ok"] = int(info["channels"]) == 1 and int(info["bits"]) == 16 and int(info["rate"]) == 22050
	return info


func _wav_rms_and_edges(name: String, info: Dictionary) -> Dictionary:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes("res://audio/%s" % name)
	var start: int = int(info["data_offset"])
	var frames: int = int(info["frames"])
	var total_sq: float = 0.0
	var edge_peak: float = 0.0
	var edge: int = mini(frames / 4, int(info["rate"]) * 5 / 1000)
	for i: int in range(frames):
		var value: float = float(bytes.decode_s16(start + i * 2)) / 32768.0
		total_sq += value * value
		if i < edge or i >= frames - edge:
			edge_peak = maxf(edge_peak, absf(value))
	return {"rms": sqrt(total_sq / float(maxi(frames, 1))), "edge_peak": edge_peak}


func _run_wav_checks() -> void:
	for name: String in AUDIO_FILES:
		var info: Dictionary = _read_wav(name)
		_check("wav_format_%s" % name, bool(info["ok"]),
			"rate=%d channels=%d bits=%d frames=%d" % [info["rate"], info["channels"], info["bits"], info["frames"]])
		if not bool(info["ok"]):
			continue
		var stats: Dictionary = _wav_rms_and_edges(name, info)
		_check("wav_level_%s" % name, float(stats["rms"]) > 0.02 and float(stats["rms"]) < 0.6,
			"rms=%.3f" % float(stats["rms"]))
		if name in LOOP_FILES:
			var wav: AudioStreamWAV = AudioManager.streams.get(name.get_basename().trim_suffix("_loop")) as AudioStreamWAV
			var loop_end: int = wav.loop_end if wav != null else -1
			_check("loop_end_%s" % name, loop_end == int(info["frames"]),
				"loop_end=%d frames=%d" % [loop_end, int(info["frames"])])
			_check("loop_edges_%s" % name, float(stats["edge_peak"]) < 0.95,
				"edge_peak=%.3f" % float(stats["edge_peak"]))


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
	var payload: int = 0
	for name: String in AUDIO_FILES:
		payload += FileAccess.get_file_as_bytes("res://audio/%s" % name).size()
	_check("audio_payload_under_2mb", payload < 2_000_000, "bytes=%d" % payload)
	_run_wav_checks()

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
