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
			wav.loop_end = int(wav.data.size() * 0.5)
			ambient_player.stream = wav
		else:
			push_warning("AudioManager: ambient.wav is not an AudioStreamWAV")
	else:
		push_warning("AudioManager: ambient.wav not found")
	muted = bool(GameState.get_setting("muted"))
	_apply_mute()


func _input(event: InputEvent) -> void:
	var is_input: bool = event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey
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
