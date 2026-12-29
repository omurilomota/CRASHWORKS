extends Node
## Runtime playback only uses imported AudioStreamWAV files. There is no
## procedural audio generation, reverb effects, or Doppler nodes.

const SFX_FILES: Dictionary = {
	"thud": "res://audio/thud.wav",
	"metal": "res://audio/metal.wav",
	"whoosh": "res://audio/whoosh.wav",
	"reward": "res://audio/reward.wav",
	"click": "res://audio/click.wav",
	"contract": "res://audio/contract.wav",
	"crunch_a": "res://audio/crunch_a.wav",
	"crunch_b": "res://audio/crunch_b.wav",
	"crunch_c": "res://audio/crunch_c.wav",
	"glass": "res://audio/glass.wav",
	"brick_crumble": "res://audio/brick_crumble.wav",
	"eject_whoosh": "res://audio/eject_whoosh.wav",
	"slowmo_in": "res://audio/slowmo_in.wav",
	"slowmo_out": "res://audio/slowmo_out.wav",
	"star_chime": "res://audio/star_chime.wav",
	"ui_hover": "res://audio/ui_hover.wav",
	"explosion_boost": "res://audio/explosion_boost.wav",
}

var streams: Dictionary = {}
var sfx_players: Array[AudioStreamPlayer] = []
var ambient_player: AudioStreamPlayer
var audio_unlocked: bool = false
var muted: bool = false
var paused_for_focus: bool = false
var player_cursor: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i: int in range(8):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.bus = "SFX"
		add_child(player)
		sfx_players.append(player)
	for key: String in SFX_FILES.keys():
		var path: String = SFX_FILES[key]
		if ResourceLoader.exists(path):
			var stream: Resource = load(path)
			if stream is AudioStreamWAV:
				streams[key] = stream
			else:
				push_warning("AudioManager: %s is not an AudioStreamWAV" % [path])
		else:
			push_warning("AudioManager: %s not found" % [path])
	ambient_player = AudioStreamPlayer.new()
	ambient_player.bus = "Ambient"
	add_child(ambient_player)
	if ResourceLoader.exists("res://audio/ambient.wav"):
		var ambient_stream: Resource = load("res://audio/ambient.wav")
		if ambient_stream is AudioStreamWAV:
			var wav: AudioStreamWAV = ambient_stream as AudioStreamWAV
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			# 16-bit mono PCM contains two bytes per sample frame.
			wav.loop_end = int(wav.data.size() * 0.5)
			ambient_player.stream = wav
		else:
			push_warning("AudioManager: ambient.wav is not an AudioStreamWAV")
	else:
		push_warning("AudioManager: ambient.wav not found")
	muted = bool(GameState.get_setting("muted"))
	if not GameState.settings_changed.is_connected(Callable(self, "_on_settings_changed")):
		GameState.settings_changed.connect(Callable(self, "_on_settings_changed"))
	_apply_settings()


func _input(event: InputEvent) -> void:
	var is_input: bool = event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey or event is InputEventJoypadButton
	if is_input and paused_for_focus:
		resume_audio()
	if audio_unlocked:
		return
	if is_input:
		unlock()


func unlock() -> void:
	if audio_unlocked:
		return
	audio_unlocked = true
	if ambient_player.stream != null and not ambient_player.playing:
		ambient_player.play()


func play_sfx(id: String, volume_db: float = 0.0, pitch: float = 1.0, bus: String = "SFX") -> void:
	if not audio_unlocked or muted or not streams.has(id) or sfx_players.is_empty():
		return
	var player: AudioStreamPlayer = sfx_players[player_cursor]
	player_cursor = (player_cursor + 1) % sfx_players.size()
	player.stop()
	player.stream = streams[id]
	player.bus = bus
	player.volume_db = volume_db
	player.pitch_scale = clampf(pitch, 0.55, 1.8)
	player.play()


func play_ui(id: String = "click") -> void:
	play_sfx(id, -5.0, 1.0, "UI")


func set_muted(value: bool) -> void:
	muted = value
	GameState.set_setting("muted", value)
	_apply_mute()


func toggle_mute() -> void:
	set_muted(not muted)


func _apply_mute() -> void:
	for bus_index: int in range(AudioServer.get_bus_count()):
		AudioServer.set_bus_mute(bus_index, muted)


func _apply_bus_levels() -> void:
	for bus_name: String in ["SFX", "UI", "Ambient"]:
		var bus_index: int = AudioServer.get_bus_index(bus_name)
		if bus_index < 0:
			continue
		var setting_id: String = "ambient_volume" if bus_name == "Ambient" else (bus_name.to_lower() + "_volume")
		AudioServer.set_bus_volume_db(bus_index, float(GameState.get_setting(setting_id)))


func _apply_settings() -> void:
	_apply_mute()
	_apply_bus_levels()


func _on_settings_changed() -> void:
	muted = bool(GameState.get_setting("muted"))
	_apply_settings()


func set_paused(value: bool, focus_pause: bool = false) -> void:
	# Only focus loss opts into input-driven audio resume. A manual pause must
	# remain silent until the player explicitly resumes the game.
	paused_for_focus = value and focus_pause
	for player: AudioStreamPlayer in sfx_players:
		player.stream_paused = value
	if ambient_player != null:
		ambient_player.stream_paused = value


func resume_audio() -> void:
	set_paused(false)
	if audio_unlocked and ambient_player.stream != null and not ambient_player.playing:
		ambient_player.play()


func stop_all() -> void:
	for player: AudioStreamPlayer in sfx_players:
		player.stop()
	if ambient_player != null:
		ambient_player.stop()


func _exit_tree() -> void:
	stop_all()
