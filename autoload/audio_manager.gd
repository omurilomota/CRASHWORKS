extends Node
## Audio playback for OPEN DRIVE. Only imported WAV streams are used at
## runtime; the sounds are synthesised or prepared offline by
## tools/generate_audio.py (sources in CREDITS.md).

const SFX_FILES: Dictionary = {
	"thud": "res://audio/thud.wav",
	"bump": "res://audio/bump.wav",
	"metal": "res://audio/metal.wav",
	"click": "res://audio/click.wav",
	"splash": "res://audio/splash.wav",
}
const LOOP_FILES: Dictionary = {
	"engine": "res://audio/engine_loop.wav",
	"skid": "res://audio/skid_loop.wav",
	"wind": "res://audio/wind_loop.wav",
	"gravel": "res://audio/gravel_loop.wav",
	"ambient": "res://audio/ambient_loop.wav",
	"rain": "res://audio/rain_loop.wav",
	"snow": "res://audio/snow_loop.wav",
}
const LOOP_BUS: Dictionary = {
	"engine": "EngineLow",
	"skid": "SFX",
	"wind": "Ambient",
	"gravel": "SFX",
	"ambient": "Ambient",
	"rain": "Ambient",
	"snow": "Ambient",
}
const DRIVING_LOOPS: Array[String] = ["engine", "skid", "wind", "gravel"]
const IMPACT_IDS: Array[String] = ["thud", "bump", "metal"]

var streams: Dictionary = {}
var loop_players: Dictionary = {}
var sfx_players: Array[AudioStreamPlayer] = []
var sfx_cursor: int = 0
var unlocked: bool = false
var driving_paused: bool = false
var _engine_pitch: float = 0.4
var _engine_high_pitch: float = 0.8
var _last_gear: int = 1
var _shift_dip: float = 0.0
var _engine_db: float = -60.0
var _engine_high_db: float = -60.0
var _wind_db: float = -60.0
var _skid_db: float = -60.0
var _gravel_db: float = -60.0
var _ambient_db: float = -60.0
var _rain_db: float = -60.0
var _snow_db: float = -60.0
var _nitro_db: float = -60.0
var _nitro_pitch: float = 1.1
var _nitro_was_active: bool = false
var _weather_muffle_db: float = 0.0
var _engine_high_player: AudioStreamPlayer = null
var _nitro_player: AudioStreamPlayer = null
var _engine_low_filter: AudioEffectLowPassFilter = null
var _engine_high_filter: AudioEffectHighPassFilter = null
var _nitro_filter: AudioEffectBandPassFilter = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_build_buses()
	for key: String in SFX_FILES.keys():
		_load_stream(key, str(SFX_FILES[key]), false)
	for key: String in LOOP_FILES.keys():
		_load_stream(key, str(LOOP_FILES[key]), true)
	for i: int in range(6):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.bus = "SFX"
		add_child(player)
		sfx_players.append(player)
	for key: String in LOOP_FILES.keys():
		var loop_player: AudioStreamPlayer = AudioStreamPlayer.new()
		loop_player.bus = str(LOOP_BUS.get(key, "SFX"))
		loop_player.stream = streams.get(key) as AudioStream
		loop_player.volume_db = -60.0
		add_child(loop_player)
		loop_players[key] = loop_player
	_engine_high_player = AudioStreamPlayer.new()
	_engine_high_player.bus = "EngineHigh"
	_engine_high_player.stream = streams.get("engine") as AudioStream
	_engine_high_player.volume_db = -60.0
	add_child(_engine_high_player)
	_nitro_player = AudioStreamPlayer.new()
	_nitro_player.bus = "Nitro"
	_nitro_player.stream = streams.get("wind") as AudioStream
	_nitro_player.volume_db = -60.0
	add_child(_nitro_player)
	Settings.changed.connect(_apply_settings)
	_apply_settings()


func _build_buses() -> void:
	var low_bus: int = _ensure_bus("EngineLow", "SFX")
	if AudioServer.get_bus_effect_count(low_bus) == 0:
		_engine_low_filter = AudioEffectLowPassFilter.new()
		_engine_low_filter.cutoff_hz = 700.0
		AudioServer.add_bus_effect(low_bus, _engine_low_filter)
	else:
		_engine_low_filter = AudioServer.get_bus_effect(low_bus, 0) as AudioEffectLowPassFilter
	var high_bus: int = _ensure_bus("EngineHigh", "SFX")
	if AudioServer.get_bus_effect_count(high_bus) == 0:
		_engine_high_filter = AudioEffectHighPassFilter.new()
		_engine_high_filter.cutoff_hz = 240.0
		AudioServer.add_bus_effect(high_bus, _engine_high_filter)
	else:
		_engine_high_filter = AudioServer.get_bus_effect(high_bus, 0) as AudioEffectHighPassFilter
	var nitro_bus: int = _ensure_bus("Nitro", "SFX")
	if AudioServer.get_bus_effect_count(nitro_bus) == 0:
		_nitro_filter = AudioEffectBandPassFilter.new()
		_nitro_filter.cutoff_hz = 800.0
		_nitro_filter.resonance = 1.1
		AudioServer.add_bus_effect(nitro_bus, _nitro_filter)
	else:
		_nitro_filter = AudioServer.get_bus_effect(nitro_bus, 0) as AudioEffectBandPassFilter


func _ensure_bus(bus_name: String, send: String) -> int:
	var index: int = AudioServer.get_bus_index(bus_name)
	if index >= 0:
		return index
	AudioServer.add_bus()
	index = AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, send)
	return index


func _load_stream(key: String, path: String, looping: bool) -> void:
	if not ResourceLoader.exists(path):
		push_warning("AudioManager: %s not found" % path)
		return
	var resource: Resource = load(path)
	if not (resource is AudioStreamWAV):
		push_warning("AudioManager: %s is not an AudioStreamWAV" % path)
		return
	var wav: AudioStreamWAV = resource as AudioStreamWAV
	if looping:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = maxi(1, roundi(wav.get_length() * float(wav.mix_rate)))
	streams[key] = wav


func _input(event: InputEvent) -> void:
	if not unlocked and (event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch):
		var pressed: bool = false
		if event is InputEventKey:
			pressed = (event as InputEventKey).pressed
		elif event is InputEventMouseButton:
			pressed = (event as InputEventMouseButton).pressed
		else:
			pressed = (event as InputEventScreenTouch).pressed
		if pressed:
			unlock()


func unlock() -> void:
	if unlocked:
		return
	unlocked = true
	for key: String in loop_players.keys():
		var player: AudioStreamPlayer = loop_players[key] as AudioStreamPlayer
		if player.stream != null and not player.playing:
			player.play()
	for extra: AudioStreamPlayer in [_engine_high_player, _nitro_player]:
		if extra != null and extra.stream != null and not extra.playing:
			extra.play()
	# No constant bed: the wind loop already follows speed and the old ambience
	# read like running water. Keep the player silent.
	_ambient_db = -60.0
	(loop_players["ambient"] as AudioStreamPlayer).volume_db = _ambient_db


func set_driving_paused(paused: bool) -> void:
	driving_paused = paused
	for key: String in DRIVING_LOOPS:
		var player: AudioStreamPlayer = loop_players.get(key) as AudioStreamPlayer
		if player != null:
			player.stream_paused = paused
	for extra: AudioStreamPlayer in [_engine_high_player, _nitro_player]:
		if extra != null:
			extra.stream_paused = paused


func update_weather(rain: float, snow: float, delta: float) -> void:
	if not unlocked:
		return
	var rain_amount: float = clampf(rain, 0.0, 1.0)
	var snow_amount: float = clampf(snow, 0.0, 1.0)
	var rain_target: float = -60.0 if rain_amount < 0.02 else -17.0 + rain_amount * 8.0
	var snow_target: float = -60.0 if snow_amount < 0.02 else -22.0 + snow_amount * 6.0
	var k: float = clampf(delta * 3.0, 0.0, 1.0)
	_rain_db = lerpf(_rain_db, rain_target, k)
	_snow_db = lerpf(_snow_db, snow_target, k)
	_weather_muffle_db = lerpf(_weather_muffle_db, -5.5 * snow_amount, k)
	_apply_loop("rain", _rain_db, 1.0)
	_apply_loop("snow", _snow_db, 1.0)


func update_drive(rpm_ratio: float, load_value: float, speed_kmh: float, skid: float, offroad: bool, grounded: bool, delta: float, gear: int = 1, boost_active: bool = false, boost_amount: float = 1.0) -> void:
	if not unlocked:
		return
	var rpm: float = clampf(rpm_ratio, 0.0, 1.0)
	var load: float = clampf(load_value, 0.0, 1.0)
	var speed_factor: float = clampf(speed_kmh / 130.0, 0.0, 1.0)
	if gear != _last_gear:
		_last_gear = gear
		_shift_dip = 1.0
	_shift_dip = maxf(0.0, _shift_dip - delta * 3.0)
	var dip: float = _shift_dip
	if not grounded:
		rpm = maxf(rpm, 0.35 + load * 0.35)
	var smooth: float = clampf(delta * 7.0, 0.0, 1.0)
	var low_pitch_target: float = (0.36 + rpm * 0.64 + speed_factor * 0.07) * (1.0 - dip * 0.16)
	var high_pitch_target: float = (0.74 + rpm * 1.28 + load * 0.08) * (1.0 - dip * 0.30)
	_engine_pitch = lerpf(_engine_pitch, low_pitch_target, smooth)
	_engine_high_pitch = lerpf(_engine_high_pitch, high_pitch_target, clampf(delta * 9.0, 0.0, 1.0))
	var engine_target: float = -24.0 + load * 5.0 + rpm * 4.5 + speed_factor * 2.5 + _weather_muffle_db - dip * 3.0
	var low_target_db: float = engine_target + 1.5
	var high_target_db: float = engine_target - 14.0 + rpm * 7.5 + load * 5.0
	var wind_target: float = -36.0 + clampf(speed_kmh / 140.0, 0.0, 1.0) * 21.0 + _weather_muffle_db
	var skid_target: float = -60.0 if skid < 0.05 else -34.0 + clampf(skid, 0.0, 1.0) * 24.0 + _weather_muffle_db
	var gravel_target: float = -60.0
	if offroad and grounded and speed_kmh > 4.0:
		gravel_target = -27.0 + clampf(speed_kmh / 70.0, 0.0, 1.0) * 13.0 + _weather_muffle_db
	_engine_db = lerpf(_engine_db, low_target_db, smooth)
	_engine_high_db = lerpf(_engine_high_db, high_target_db, smooth)
	_wind_db = lerpf(_wind_db, wind_target, smooth)
	_skid_db = lerpf(_skid_db, skid_target, smooth)
	_gravel_db = lerpf(_gravel_db, gravel_target, smooth)
	_apply_loop("engine", _engine_db, _engine_pitch)
	if _engine_high_player != null:
		_engine_high_player.volume_db = _engine_high_db
		_engine_high_player.pitch_scale = _engine_high_pitch
	if _engine_low_filter != null:
		_engine_low_filter.cutoff_hz = 190.0 + rpm * 600.0 + load * 190.0 + speed_factor * 140.0
	_apply_loop("wind", _wind_db, 1.0)
	_apply_loop("skid", _skid_db, 0.95)
	_apply_loop("gravel", _gravel_db, 1.0)
	_update_nitro(boost_active and grounded, boost_amount, rpm, speed_factor, delta)


func _update_nitro(active: bool, boost_amount: float, rpm: float, speed_factor: float, delta: float) -> void:
	if active and not _nitro_was_active:
		_nitro_pitch = 0.72
	_nitro_was_active = active
	var target_db: float = -60.0
	var target_pitch: float = 1.05
	if active:
		target_db = -15.0 + clampf(boost_amount, 0.0, 1.0) * 2.5 + speed_factor * 3.5 + _weather_muffle_db
		target_pitch = 1.35 + speed_factor * 0.95 + rpm * 0.35
	_nitro_db = lerpf(_nitro_db, target_db, clampf(delta * (12.0 if active else 5.0), 0.0, 1.0))
	_nitro_pitch = lerpf(_nitro_pitch, target_pitch, clampf(delta * (10.0 if active else 4.0), 0.0, 1.0))
	if _nitro_player != null:
		_nitro_player.volume_db = _nitro_db
		_nitro_player.pitch_scale = clampf(_nitro_pitch, 0.5, 3.0)
	if _nitro_filter != null:
		_nitro_filter.cutoff_hz = 520.0 + speed_factor * 900.0 + (300.0 if active else 0.0)


func _apply_loop(key: String, volume_db: float, pitch: float) -> void:
	var player: AudioStreamPlayer = loop_players.get(key) as AudioStreamPlayer
	if player == null:
		return
	player.volume_db = volume_db
	player.pitch_scale = pitch


func play_sfx(id: String, volume_db: float = 0.0, pitch: float = 1.0, bus: String = "SFX") -> void:
	if not unlocked or Settings.muted or not streams.has(id) or sfx_players.is_empty():
		return
	var chosen: String = id
	var volume: float = volume_db
	var rate: float = pitch
	if id == "thud":
		var roll: float = _rng.randf()
		if roll > 0.82:
			chosen = "metal"
			volume -= 3.5
			rate *= 0.82
		elif roll > 0.56:
			chosen = "bump"
			volume -= 1.5
			rate *= 0.88
	if id in IMPACT_IDS:
		volume += _rng.randf_range(-1.5, 1.0)
		rate *= _rng.randf_range(0.94, 1.06)
	if not streams.has(chosen):
		chosen = id
	var player: AudioStreamPlayer = sfx_players[sfx_cursor]
	sfx_cursor = (sfx_cursor + 1) % sfx_players.size()
	player.stop()
	player.stream = streams[chosen] as AudioStream
	player.bus = bus
	player.volume_db = volume
	player.pitch_scale = clampf(rate, 0.55, 1.9)
	player.play()


func play_ui(id: String = "click") -> void:
	play_sfx(id, -6.0, 1.0, "UI")


func _apply_settings() -> void:
	var master: int = AudioServer.get_bus_index("Master")
	if master >= 0:
		AudioServer.set_bus_mute(master, Settings.muted)
		AudioServer.set_bus_volume_db(master, linear_to_db(maxf(Settings.volume, 0.001)))
