extends Node

const ReplayRecorder = preload("res://scripts/replay_recorder.gd")
const ReplayTimeline = preload("res://scripts/ui/replay_timeline.gd")

var failures: Array[String] = []
var main: Node
var save_file: String = "user://crashworks_test_replay_save.json"
var timeline: ReplayTimeline
var last_seek: float = -1.0


func _ready() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("REPLAY_TIMELINE_FAIL: ", message)


func _on_seek(value: float) -> void:
	last_seek = value


func _run() -> void:
	GameState.save_path = save_file
	if FileAccess.file_exists(save_file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file))
	GameState.load_game()
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_check(packed != null, "main scene did not load")
	if packed == null:
		await _finish()
		return
	main = packed.instantiate()
	add_child(main)
	await get_tree().process_frame
	var world: LabWorld = main.get("world") as LabWorld
	var recorder: ReplayRecorder = world.recorder if world != null else null
	_check(recorder != null, "recorder missing")
	if recorder == null:
		await _finish()
		return
	var frames: Array = []
	for i: int in range(4):
		var frame: Dictionary = {
			"time": float(i) * ReplayRecorder.FIXED_STEP,
			"entries": [], "props": [], "events": [], "trauma": float(i) * 0.1,
			"chassis_speed": float(i),
		}
		if i == 1:
			frame["events"] = [{"type": 5, "kind": "rest", "time": frame["time"], "point": Vector3.ZERO, "impulse": 0.0}]
		frames.append(frame)
	recorder.load_frames(frames)
	_check(recorder.frame_count() == 4, "load_frames did not preserve frame count")
	_check(is_equal_approx(recorder.sample(ReplayRecorder.FIXED_STEP * 0.5).get("time", -1.0), 0.0), "binary sample did not select previous fixed frame")
	_check(is_equal_approx(recorder.sample(ReplayRecorder.FIXED_STEP).get("time", -1.0), ReplayRecorder.FIXED_STEP), "binary sample missed exact fixed frame")
	_check(is_equal_approx(recorder.frame_at_fixed_step(2).get("time", -1.0), ReplayRecorder.FIXED_STEP * 2.0), "fixed-step frame lookup failed")
	_check(recorder.markers().size() == 1, "event markers were not cached correctly")
	main.set("phase", 2)
	main.set("replay_duration", recorder.duration() + ReplayRecorder.FIXED_STEP)
	main.set("replay_time", 0.0)
	main.set("replay_playing", false)
	main.call("seek_replay", 0.0)
	main.call("frame_step_replay")
	_check(is_equal_approx(float(main.get("replay_time")), ReplayRecorder.FIXED_STEP), "frame-step is not exactly 1/60 s")
	main.call("set_replay_speed", 0.01)
	_check(is_equal_approx(float(main.get("replay_speed")), 0.05), "replay minimum speed is not 0.05")
	main.call("set_replay_speed", 3.0)
	_check(is_equal_approx(float(main.get("replay_speed")), 2.0), "replay maximum speed is not 2.0")
	main.call("seek_replay", recorder.duration() * 0.25)
	main.call("set_loop_a")
	main.call("seek_replay", recorder.duration() * 0.75)
	main.call("set_loop_b")
	main.call("toggle_loop")
	_check(bool(main.get("loop_enabled")), "A/B loop did not enable")
	var old_yaw: float = float(world.get("orbit_yaw"))
	main.call("set_replay_angle_override", 45.0, 25.0)
	_check(bool(main.get("replay_angle_override_enabled")), "angle override did not enable")
	_check(not is_equal_approx(old_yaw, float(world.get("orbit_yaw"))), "angle override did not change orbit yaw")
	main.call("toggle_replay_angle_override")
	_check(not bool(main.get("replay_angle_override_enabled")), "angle override did not toggle off")
	_check(is_equal_approx(old_yaw, float(world.get("orbit_yaw"))), "angle override did not restore yaw")
	timeline = ReplayTimeline.new()
	add_child(timeline)
	timeline.size = Vector2(200.0, 44.0)
	await get_tree().process_frame
	timeline.seek_requested.connect(Callable(self, "_on_seek"))
	timeline.set_timeline(2.0, 0.0, [{"kind": "impact", "time": 1.0}, {"kind": "eject", "time": 0.5}])
	_check(timeline._marker_color("impact") != timeline._marker_color("eject"), "event marker colors are not distinct")
	var timeline_width: float = timeline.size.x
	timeline._seek_from_position(Vector2(timeline_width * 0.5, 20.0))
	_check(is_equal_approx(last_seek, timeline.duration * 0.5), "timeline mouse scrub failed")
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.index = 0
	touch.position = Vector2(timeline_width * 0.75, 20.0)
	touch.pressed = true
	timeline._gui_input(touch)
	_check(is_equal_approx(last_seek, timeline.duration * 0.75), "timeline touch scrub failed")
	print("REPLAY_FRAMES=", recorder.frame_count(), " STEP=", ReplayRecorder.FIXED_STEP, " MARKERS=", recorder.markers().size())
	await _finish()


func _finish() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	if timeline != null and is_instance_valid(timeline):
		timeline.free()
		timeline = null
	if main != null and is_instance_valid(main):
		main.free()
		main = null
	AudioManager.stop_all()
	if FileAccess.file_exists(save_file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file))
	GameState.save_path = GameState.SAVE_PATH
	await get_tree().process_frame
	print("REPLAY_TIMELINE_FAILURES=", failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
