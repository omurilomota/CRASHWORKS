extends Node
## Audio playback for OPEN DRIVE. Only imported WAV streams are used at
## runtime; the sounds are recorded CC0/CC-BY samples prepared offline by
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
	"engine": "SFX",
	"skid": "SFX",
	"wind": "Ambient",
	"gravel": "SFX",
	"ambient": "Ambient",
	"rain": "Ambient",
	"snow": "Ambient",
}
const DRIVING_LOOPS: Array[String] = ["engine", "skid", "wind", "gravel"]

var streams: Dictionary = {}
var loop_players: Dictionary = {}
var sfx_players: Array[AudioStreamPlayer] = []
var sfx_cursor: int = 0
var unlocked: bool = false
var driving_paused: bool = false
var _engine_pitch: float = 0.7
var _last_gear: int = 1
var _shift_dip: float = 0.0
var _engine_db: float = -60.0
var _wind_db: float = -60.0
var _skid_db: float = -60.0
var _gravel_db: float = -60.0
var _ambient_db: float = -60.0
var _rain_db: float = -60.0
var _snow_db: float = -60.0
var _weather_muffle_db: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	Settings.changed.connect(_apply_settings)
	_apply_settings()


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


func update_drive(rpm_ratio: float, load_value: float, speed_kmh: float, skid: float, offroad: bool, grounded: bool, delta: float, gear: int = 1) -> void:
	if not unlocked:
		return
	var rpm: float = clampf(rpm_ratio, 0.0, 1.0)
	var speed_factor: float = clampf(speed_kmh / 115.0, 0.0, 1.0)
	if gear != _last_gear:
		_last_gear = gear
		_shift_dip = 1.0
	_shift_dip = maxf(0.0, _shift_dip - delta * 2.4)
	var target_pitch: float = (0.58 + rpm * 0.95 + speed_factor * 0.32) * (1.0 - _shift_dip * 0.22)
	_engine_pitch = lerpf(_engine_pitch, target_pitch, clampf(delta * 7.0, 0.0, 1.0))
	var engine_target: float = -25.0 + clampf(load_value, 0.0, 1.0) * 5.5 + rpm * 4.0 + speed_factor * 3.0 + _weather_muffle_db
	var wind_target: float = -36.0 + clampf(speed_kmh / 140.0, 0.0, 1.0) * 21.0 + _weather_muffle_db
	var skid_target: float = -60.0 if skid < 0.05 else -34.0 + clampf(skid, 0.0, 1.0) * 24.0 + _weather_muffle_db
	var gravel_target: float = -60.0
	if offroad and grounded and speed_kmh > 4.0:
		gravel_target = -27.0 + clampf(speed_kmh / 70.0, 0.0, 1.0) * 13.0 + _weather_muffle_db
	var k: float = clampf(delta * 7.0, 0.0, 1.0)
	_engine_db = lerpf(_engine_db, engine_target, k)
	_wind_db = lerpf(_wind_db, wind_target, k)
	_skid_db = lerpf(_skid_db, skid_target, k)
	_gravel_db = lerpf(_gravel_db, gravel_target, k)
	_apply_loop("engine", _engine_db, _engine_pitch)
	_apply_loop("wind", _wind_db, 1.0)
	_apply_loop("skid", _skid_db, 0.95)
	_apply_loop("gravel", _gravel_db, 1.0)


func _apply_loop(key: String, volume_db: float, pitch: float) -> void:
	var player: AudioStreamPlayer = loop_players.get(key) as AudioStreamPlayer
	if player == null:
		return
	player.volume_db = volume_db
	player.pitch_scale = pitch


func play_sfx(id: String, volume_db: float = 0.0, pitch: float = 1.0, bus: String = "SFX") -> void:
	if not unlocked or Settings.muted or not streams.has(id) or sfx_players.is_empty():
		return
	var player: AudioStreamPlayer = sfx_players[sfx_cursor]
	sfx_cursor = (sfx_cursor + 1) % sfx_players.size()
	player.stop()
	player.stream = streams[id] as AudioStream
	player.bus = bus
	player.volume_db = volume_db
	player.pitch_scale = clampf(pitch, 0.55, 1.9)
	player.play()


func play_ui(id: String = "click") -> void:
	play_sfx(id, -6.0, 1.0, "UI")


func _apply_settings() -> void:
	var master: int = AudioServer.get_bus_index("Master")
	if master >= 0:
		AudioServer.set_bus_mute(master, Settings.muted)
		AudioServer.set_bus_volume_db(master, linear_to_db(maxf(Settings.volume, 0.001)))
