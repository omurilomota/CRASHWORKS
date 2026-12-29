extends Node
## Runtime workflow regression test. Run with an isolated XDG_DATA_HOME so the
## save file exercised here never touches a developer's normal CRASHWORKS save.

var failures: Array[String] = []
var main: Node
var world: LabWorld


func _ready() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures.append(message)
	printerr("WORKFLOW_FAIL: ", message)


func _run() -> void:
	AudioManager.set_muted(false)
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_check(false, "main scene did not load")
		await _finish()
		return
	main = packed.instantiate()
	add_child(main)
	await get_tree().process_frame
	world = main.get("world") as LabWorld
	_check(int(main.get("phase")) == 0, "main did not start in LAB")
	if world == null:
		_check(false, "LabWorld was not created")
		await _finish()
		return
	_check(world.vehicle != null and world.vehicle.chassis != null, "vehicle chassis was not created")
	_check(world.recorder != null, "replay recorder was not created")
	_check(AudioManager.streams.size() == AudioManager.SFX_FILES.size(), "not all configured SFX streams were imported")
	_check(AudioManager.ambient_player.stream is AudioStreamWAV, "ambient WAV was not imported")

	# Audio unlock and global mute are exposed by the same autoload used by the
	# splash and HUD. The dummy audio driver still exercises playback state.
	AudioManager.unlock()
	AudioManager.play_sfx("click")
	_check(bool(AudioManager.get("audio_unlocked")), "audio did not unlock")
	var sfx_playing: bool = false
	for player: AudioStreamPlayer in AudioManager.sfx_players:
		if player.playing:
			sfx_playing = true
			break
	_check(sfx_playing, "SFX did not enter the playing state")
	AudioManager.set_muted(true)
	for bus_index: int in range(AudioServer.get_bus_count()):
		_check(AudioServer.is_bus_mute(bus_index), "mute did not reach bus %d" % bus_index)
	AudioManager.set_muted(false)
	for bus_index: int in range(AudioServer.get_bus_count()):
		_check(not AudioServer.is_bus_mute(bus_index), "unmute did not reach bus %d" % bus_index)

	var hud: CrashHUD = main.get("hud") as CrashHUD
	_check(hud != null, "HUD was not created")
	if hud == null:
		await _finish()
		return
	var old_camera: String = world.camera_mode
	hud.camera_button.pressed.emit()
	_check(world.camera_mode != old_camera, "HUD camera button did not cycle cameras")
	var old_muted: bool = AudioManager.muted
	hud.mute_button.pressed.emit()
	_check(AudioManager.muted != old_muted, "HUD mute button did not toggle mute")
	hud.mute_button.pressed.emit()

	main.call("toggle_pause")
	_check(int(main.get("phase")) == 4 and get_tree().paused, "pause did not enter PAUSED")
	_check(AudioManager.ambient_player.stream_paused, "pause did not pause ambient audio")
	var unrelated_input: InputEventKey = InputEventKey.new()
	unrelated_input.keycode = KEY_M
	unrelated_input.pressed = true
	AudioManager._input(unrelated_input)
	_check(AudioManager.ambient_player.stream_paused, "unrelated input resumed audio during a manual pause")
	main.call("resume_game")
	_check(int(main.get("phase")) == 0 and not get_tree().paused, "resume did not return to LAB")
	_check(not AudioManager.ambient_player.stream_paused, "resume did not unpause ambient audio")

	main.call("_on_hud_action", "quality_set", "low")
	_check(world.quality == "low", "quality action did not update the world")
	main.call("_on_hud_action", "quality_set", "high")
	main.call("_on_hud_action", "language_set", "pt")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(L10n.language == "pt", "Portuguese language action did not apply")
	main.call("_on_hud_action", "language_set", "en")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(L10n.language == "en", "English language action did not apply")

	var old_obstacles: int = world.placeable_count
	main.call("place_obstacle", "bricks")
	_check(world.placeable_count == old_obstacles + 1, "obstacle placement did not add a prop")
	main.call("_on_hud_action", "clear_obstacles", "")
	_check(world.placeable_count == 0, "clear obstacles did not remove placeable props")
	# Restart must clear transient time-scale state from the previous run.
	main.set("hitstop_until_ms", Time.get_ticks_msec() + 1000)
	main.set("slowmo_until_ms", Time.get_ticks_msec() + 1000)
	main.set("manual_slowmo", true)
	main.call("restart_run")
	await get_tree().process_frame
	# restart_run replaces LabWorld so its physics space is clean. Reacquire the
	# current world instead of retaining a reference to the freed previous one.
	world = main.get("world") as LabWorld
	_check(world != null, "restart did not recreate the world")
	if world == null:
		await _finish()
		return
	_check(not bool(main.get("manual_slowmo")), "restart retained manual slow-motion")
	_check(is_equal_approx(Engine.time_scale, 1.0), "restart retained a transient time scale")

	# Use the actual HUD launch signals, then let real physics produce impact.
	hud = main.get("hud") as CrashHUD
	if hud == null:
		_check(false, "HUD disappeared before launch")
		await _finish()
		return
	hud.launch_button.button_down.emit()
	main.set("power", 1.0)
	hud.launch_button.button_up.emit()
	_check(int(main.get("phase")) == 1, "HUD launch did not enter RUN")
	for i: int in range(360):
		await get_tree().physics_frame
		if bool(main.get("impact_seen")):
			break
	_check(bool(main.get("impact_seen")), "physics run produced no impact")
	_check(float(world.metrics.get("impact_speed_kmh", 0.0)) > 0.0, "impact speed was not measured")
	_check(world.recorder.frame_count() >= 2, "replay recorder captured too few frames")

	if int(main.get("phase")) == 1:
		main.call("enter_replay")
	await get_tree().process_frame
	_check(int(main.get("phase")) == 2, "replay did not enter REPLAY")
	if int(main.get("phase")) == 2:
		var duration: float = float(main.get("replay_duration"))
		main.call("seek_replay", duration * 0.5)
		_check(is_equal_approx(float(main.get("replay_time")), duration * 0.5), "replay scrub did not seek")
		main.call("set_replay_speed", 0.75)
		_check(is_equal_approx(float(main.get("replay_speed")), 0.75), "replay speed did not change")
		var playing_before: bool = bool(main.get("replay_playing"))
		main.call("toggle_replay_play")
		_check(bool(main.get("replay_playing")) != playing_before, "replay play/pause did not toggle")

	main.call("show_report")
	await get_tree().process_frame
	_check(int(main.get("phase")) == 3, "report did not enter REPORT")
	var report: Dictionary = main.get("report_data")
	_check(not report.is_empty(), "report data is empty")
	if not report.is_empty():
		var total_before: int = int(report.get("total_reward", 0))
		main.call("request_report_bonus")
		report = main.get("report_data")
		_check(bool(report.get("rewarded_used", false)), "report bonus could not be used")
		_check(int(report.get("total_reward", 0)) == total_before * 2, "report bonus did not double the total")
		main.call("replay_from_report")
		await get_tree().process_frame
		_check(int(main.get("phase")) == 2, "report replay did not return to REPLAY")

	# Verify the actual JSON round trip without depending on a prior best run.
	GameState.add_money(37)
	var expected_money: int = GameState.money
	GameState.money = 0
	GameState.load_game()
	_check(GameState.money == expected_money, "save reload did not restore money")

	main.call("restart_run")
	await get_tree().process_frame
	for i: int in range(10):
		main.call("restart_run")
		await get_tree().process_frame
		world = main.get("world") as LabWorld
		_check(world != null, "restart %d did not recreate the world" % (i + 1))
		if world == null:
			await _finish()
			return
		_check(int(main.get("phase")) == 0, "restart %d did not return to LAB" % (i + 1))
		_check(world.vehicle != null and world.vehicle.chassis != null, "restart %d lost the vehicle" % (i + 1))
		_check(world.recorder.frame_count() == 0, "restart %d retained replay frames" % (i + 1))

	await _finish()


func _finish() -> void:
	if main != null and is_instance_valid(main):
		main.free()
		main = null
	get_tree().paused = false
	Engine.time_scale = 1.0
	AudioManager.stop_all()
	# Let the dummy audio thread consume stop requests before ObjectDB and
	# ResourceCache cleanup run at engine shutdown.
	OS.delay_msec(300)
	await get_tree().process_frame
	await get_tree().process_frame
	print("WORKFLOW_FAILURES=", failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
