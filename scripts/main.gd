extends Node3D

const LabWorld = preload("res://scripts/lab_world.gd")
const CrashHUD = preload("res://scripts/hud.gd")
const Obstacle = preload("res://scripts/obstacle.gd")
const CrashMetrics = preload("res://scripts/crash_metrics.gd")
const ContractBook = preload("res://scripts/contract_book.gd")
const ReplayRecorder = preload("res://scripts/replay_recorder.gd")
const Configurator = preload("res://scripts/configurator.gd")
const Tutorial = preload("res://scripts/tutorial.gd")
const QualityDirector = preload("res://scripts/quality_director.gd")
const InputSetup = preload("res://scripts/input_setup.gd")

## CRASHWORKS application state machine. The core loop is deliberately linear:
## LAB -> RUN -> REPLAY -> REPORT -> LAB, with instant restart from any phase.

enum Phase { LAB, RUN, REPLAY, REPORT, PAUSED }

var world: LabWorld
var configurator: Configurator
var hud: CrashHUD
var phase: int = Phase.LAB
var charge_active: bool = false
var power: float = 0.0
var power_locked: bool = false
var launch_angle: float = 0.0
var launch_offset: float = 0.0
var run_started_ms: int = 0
var run_elapsed: float = 0.0
var impact_seen: bool = false
var auto_replay_done: bool = false
var hitstop_until_ms: int = 0
var slowmo_until_ms: int = 0
var manual_slowmo: bool = false
var replay_time: float = 0.0
var replay_playing: bool = false
var replay_speed: float = 0.35
var replay_duration: float = 0.0
var replay_markers: Array[Dictionary] = []
var report_data: Dictionary = {}
var run_setup: Dictionary = {}
var run_thumbnail: ImageTexture
var thumbnail_capture_pending: bool = false
var preserved_recorder_frames: Array = []
var current_history_id: int = -1
var run_reported: bool = false
var rewarded_used: bool = false
var pause_return_phase: int = Phase.LAB
var pause_started_ms: int = 0
var paused_from_focus: bool = false
var paused_from_modal: bool = false
var dragging_obstacle: Obstacle
var drag_offset: Vector3 = Vector3.ZERO
var drag_start_position: Vector3 = Vector3.ZERO
var touch_drag_index: int = -1
var angle_dragging: bool = false
var angle_last_y: float = 0.0
var orbit_dragging: bool = false
var manual_time_scale: float = 1.0
var sim_paused: bool = false
var sim_pause_started_ms: int = 0
var loop_a: float = -1.0
var loop_b: float = -1.0
var loop_enabled: bool = false
var replay_angle_override_enabled: bool = false
var replay_angle_yaw: float = 30.0
var replay_angle_pitch: float = 20.0
var quality_director: QualityDirector
var resolved_quality: String = "high"
var auto_quality_clock: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	InputSetup.ensure_actions()
	world = LabWorld.new()
	world.name = "LabWorld"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	world.setup(self)
	world.impact_happened.connect(Callable(self, "_on_impact_happened"))
	configurator = Configurator.new()
	configurator.setup(self, world)
	GameState.ensure_daily_challenge()
	quality_director = QualityDirector.new()
	resolved_quality = str(GameState.get_setting("quality"))
	if resolved_quality == "auto":
		resolved_quality = "high"
	quality_director.reset(resolved_quality)
	if GameState.daily_mode:
		world.set_run_seed(GameState.challenge_seed)
	hud = CrashHUD.new()
	hud.name = "CrashHUD"
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(hud)
	hud.setup(self)
	hud.action_requested.connect(Callable(self, "_on_hud_action"))
	L10n.language_changed.connect(Callable(self, "_on_language_changed"))
	GameState.settings_changed.connect(Callable(self, "_on_settings_changed"))
	Engine.time_scale = 1.0
	get_tree().paused = false
	hud.refresh()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if get_tree() != null:
		get_tree().paused = false
	AudioManager.set_paused(false)
	AudioManager.stop_all()


func _process(delta: float) -> void:
	_update_time_scale()
	_update_auto_quality(delta)
	if phase == Phase.LAB and charge_active and not power_locked:
		var real_delta: float = delta / maxf(Engine.time_scale, 0.05)
		power = minf(1.0, power + real_delta * 0.72)
	if phase == Phase.RUN and not sim_paused:
		run_elapsed = float(Time.get_ticks_msec() - run_started_ms) / 1000.0
		if not auto_replay_done and ((impact_seen and run_elapsed >= 3.2) or run_elapsed >= 8.0):
			enter_replay()
	if phase == Phase.REPLAY and replay_playing:
		var previous_replay_time: float = replay_time
		replay_time = minf(replay_duration, replay_time + delta * replay_speed)
		var wrapped_loop: bool = false
		if loop_enabled and loop_a >= 0.0 and loop_b > loop_a and replay_time >= loop_b:
			replay_time = loop_a
			wrapped_loop = true
		if world != null and world.recorder != null:
			world.apply_replay_frame(world.recorder.sample(replay_time))
			if wrapped_loop:
				world.reset_replay_events(loop_a)
				world.dispatch_replay_events(loop_a, replay_time)
			else:
				world.dispatch_replay_events(previous_replay_time, replay_time)
		if replay_time >= replay_duration and not loop_enabled:
			replay_playing = false
	if world != null and is_instance_valid(world):
		world.update_camera(delta)
	if hud != null and is_instance_valid(hud):
		hud.refresh()


func _update_auto_quality(delta: float) -> void:
	if quality_director == null or str(GameState.get_setting("quality")) != "auto" or world == null:
		return
	auto_quality_clock += delta
	if auto_quality_clock < 1.0:
		return
	auto_quality_clock = 0.0
	var draws: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var next_tier: String = quality_director.update(delta, Engine.get_frames_per_second(), draws, world.active_body_count(), world.body_budget)
	if next_tier != resolved_quality:
		resolved_quality = next_tier
		world.apply_quality(resolved_quality)


func _update_time_scale() -> void:
	var now: int = Time.get_ticks_msec()
	if get_tree().paused or phase == Phase.REPLAY or phase == Phase.REPORT or phase == Phase.PAUSED:
		Engine.time_scale = 1.0
	elif now < hitstop_until_ms:
		Engine.time_scale = 0.08
	elif now < slowmo_until_ms:
		Engine.time_scale = 0.22
	elif manual_slowmo:
		Engine.time_scale = 0.25
	else:
		Engine.time_scale = manual_time_scale


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		var joypad: InputEventJoypadButton = event
		var in_modal: bool = hud != null and not hud.current_panel.is_empty()
		if in_modal:
			if joypad.pressed and joypad.button_index == JOY_BUTTON_B:
				if phase == Phase.PAUSED and hud.current_panel == "pause":
					resume_game()
				else:
					_close_modal()
				get_viewport().set_input_as_handled()
			# Do not consume A/D-pad/navigation events: the focused GUI control
			# must receive them through the normal InputMap/ui_* actions.
			return
		if joypad.button_index == JOY_BUTTON_A and not joypad.pressed:
			if charge_active or power_locked:
				release_launch()
				get_viewport().set_input_as_handled()
			return
		if not joypad.pressed:
			return
		match joypad.button_index:
			JOY_BUTTON_A:
				if phase == Phase.LAB:
					start_charge()
				elif phase == Phase.REPLAY:
					toggle_replay_play()
			JOY_BUTTON_B, JOY_BUTTON_START:
				toggle_pause()
			JOY_BUTTON_X:
				cycle_camera()
			JOY_BUTTON_Y:
				restart_run()
			JOY_BUTTON_LEFT_SHOULDER:
				frame_step_replay()
			JOY_BUTTON_RIGHT_SHOULDER:
				if world.camera_director != null:
					world.camera_director.toggle_free_fly()
			JOY_BUTTON_BACK:
				if world.camera_director != null:
					if world.camera_director.photo_active:
						world.camera_director.exit_photo_mode()
					else:
						world.camera_director.enter_photo_mode()
			JOY_BUTTON_DPAD_UP:
				toggle_manual_slowmo()
			JOY_BUTTON_DPAD_DOWN:
				if phase == Phase.RUN:
					enter_replay()
				elif phase == Phase.REPLAY:
					toggle_replay_play()
			_:
				return
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and not mouse_event.pressed and charge_active and phase == Phase.LAB:
			release_launch()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey:
		var key_event: InputEventKey = event
		var focus_owner: Control = get_viewport().gui_get_focus_owner()
		if (focus_owner is LineEdit or focus_owner is SpinBox or focus_owner is TextEdit) and key_event.keycode != KEY_ESCAPE:
			return
		if focus_owner is BaseButton and (key_event.keycode == KEY_SPACE or key_event.keycode == KEY_ENTER):
			# Let the focused button receive Space/Enter and emit its own
			# button_down/button_up or pressed action.
			return
		if key_event.keycode == KEY_SPACE:
			if key_event.pressed and not key_event.echo:
				start_charge()
			elif not key_event.pressed:
				release_launch()
			get_viewport().set_input_as_handled()
			return
		if not key_event.pressed or key_event.echo:
			return
		match key_event.keycode:
			KEY_R:
				restart_run()
			KEY_C:
				cycle_camera()
			KEY_TAB:
				show_report()
			KEY_ESCAPE:
				toggle_pause()
			KEY_M:
				toggle_mute()
			KEY_Z:
				toggle_zen()
			KEY_V:
				toggle_manual_slowmo()
			KEY_P:
				toggle_sim_pause()
			KEY_PERIOD:
				frame_step_replay()
			KEY_F:
				if world != null and world.camera_director != null:
					world.camera_director.toggle_free_fly()
			KEY_F2:
				if world != null and world.camera_director != null:
					if world.camera_director.photo_active:
						world.camera_director.exit_photo_mode()
					else:
						world.camera_director.enter_photo_mode()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
				if world != null and world.camera_director != null:
					world.camera_director.select_mode_index(int(key_event.keycode - KEY_1))
			_:
				return
		get_viewport().set_input_as_handled()


func _finish_obstacle_drag() -> void:
	var obstacle: Obstacle = dragging_obstacle
	dragging_obstacle = null
	touch_drag_index = -1
	if obstacle == null or not is_instance_valid(obstacle) or configurator == null:
		return
	if obstacle.position.distance_to(drag_start_position) > 0.01:
		configurator.select_uid(int(obstacle.get_meta("config_uid", -1)))
		configurator.move_selected(obstacle.position, drag_start_position)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed and phase == Phase.LAB:
			var touch_hit: Variant = _pointer_on_floor(touch.position)
			if typeof(touch_hit) == TYPE_VECTOR3:
				var touch_point: Vector3 = touch_hit
				dragging_obstacle = world.obstacle_near(touch_point, 2.2)
				if dragging_obstacle != null:
					touch_drag_index = touch.index
					drag_offset = dragging_obstacle.position - touch_point
					drag_start_position = dragging_obstacle.position
					get_viewport().set_input_as_handled()
		elif not touch.pressed and touch.index == touch_drag_index:
			_finish_obstacle_drag()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == touch_drag_index and dragging_obstacle != null and phase == Phase.LAB:
			var drag_hit: Variant = _pointer_on_floor(drag.position)
			if typeof(drag_hit) == TYPE_VECTOR3:
				var drag_point: Vector3 = drag_hit
				world.move_obstacle(dragging_obstacle, drag_point + drag_offset)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			if mouse.pressed and phase == Phase.LAB:
				var hit: Variant = _pointer_on_floor(mouse.position)
				if typeof(hit) == TYPE_VECTOR3:
					var point: Vector3 = hit
					dragging_obstacle = world.obstacle_near(point, 2.2)
					if dragging_obstacle != null:
						drag_offset = dragging_obstacle.position - point
						drag_start_position = dragging_obstacle.position
			elif not mouse.pressed:
				_finish_obstacle_drag()
				orbit_dragging = false
			elif mouse.pressed and phase == Phase.REPLAY:
				orbit_dragging = true
		elif mouse.button_index == MOUSE_BUTTON_RIGHT:
			angle_dragging = mouse.pressed and phase == Phase.LAB
			angle_last_y = mouse.position.y
	elif event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		if dragging_obstacle != null and phase == Phase.LAB:
			var hit: Variant = _pointer_on_floor(motion.position)
			if typeof(hit) == TYPE_VECTOR3:
				var point: Vector3 = hit
				world.move_obstacle(dragging_obstacle, point + drag_offset)
		elif angle_dragging and phase == Phase.LAB:
			launch_angle = clampf(launch_angle - (motion.position.y - angle_last_y) * 0.18, -10.0, 35.0)
			angle_last_y = motion.position.y
			world.set_launch_config(launch_angle, launch_offset)
		elif orbit_dragging and phase == Phase.REPLAY and (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			world.orbit_by(-motion.relative.x * 0.008, motion.relative.y * 0.006)


func _pointer_on_floor(screen_position: Vector2) -> Variant:
	if world == null:
		return null
	var camera: Camera3D = world.get_active_camera()
	if camera == null or not camera.current:
		return null
	var plane: Plane = Plane(Vector3.UP, -0.2)
	return plane.intersects_ray(camera.project_ray_origin(screen_position), camera.project_ray_normal(screen_position))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		AudioManager.set_paused(true, true)
		if (phase == Phase.LAB or phase == Phase.RUN) and not get_tree().paused:
			paused_from_focus = true
			pause_return_phase = phase
			if phase == Phase.RUN:
				pause_started_ms = Time.get_ticks_msec()
			phase = Phase.PAUSED
			get_tree().paused = true
			if hud != null:
				hud.open_panel("pause")
				hud.show_toast(L10n.tr_text("focus_pause"))


func _mark_pause_clock() -> void:
	if phase == Phase.RUN:
		pause_started_ms = Time.get_ticks_msec()


func _restore_pause_clock() -> void:
	if pause_return_phase == Phase.RUN and pause_started_ms > 0:
		run_started_ms += Time.get_ticks_msec() - pause_started_ms
	pause_started_ms = 0


func start_charge() -> void:
	if phase != Phase.LAB:
		return
	AudioManager.unlock()
	charge_active = true
	if not power_locked:
		power = 0.0


func release_launch() -> void:
	if phase != Phase.LAB or (not charge_active and not power_locked):
		return
	charge_active = false
	var was_power_locked: bool = power_locked
	var launch_power: float = power if was_power_locked else maxf(power, 0.08)
	power_locked = false
	phase = Phase.RUN
	run_started_ms = Time.get_ticks_msec()
	run_elapsed = 0.0
	impact_seen = false
	auto_replay_done = false
	run_reported = false
	rewarded_used = false
	report_data.clear()
	hitstop_until_ms = 0
	slowmo_until_ms = 0
	manual_slowmo = false
	world.set_launch_config(launch_angle, launch_offset)
	if configurator != null:
		run_setup = configurator.capture_preset("current")
	world.begin_run(launch_power)
	hud.refresh()


func _on_impact_happened(_info: Dictionary) -> void:
	impact_seen = true
	capture_run_thumbnail()
	var now: int = Time.get_ticks_msec()
	hitstop_until_ms = now + 70
	slowmo_until_ms = now + 720
	shake_camera(0.65)
	hud.show_toast(L10n.tr_text("impact"))


func capture_run_thumbnail() -> void:
	if thumbnail_capture_pending:
		return
	thumbnail_capture_pending = true
	await RenderingServer.frame_post_draw
	var viewport_texture: ViewportTexture = get_viewport().get_texture()
	if viewport_texture != null:
		var image: Image = viewport_texture.get_image()
		if image != null and not image.is_empty():
			run_thumbnail = ImageTexture.create_from_image(image)
	thumbnail_capture_pending = false


func shake_camera(amount: float) -> void:
	if world != null:
		world.shake_amount = maxf(world.shake_amount, amount)
		if world.impact_director != null and is_instance_valid(world.impact_director):
			world.impact_director.trauma = maxf(world.impact_director.trauma, amount)


func enter_replay() -> void:
	if phase != Phase.RUN or world == null or world.recorder == null:
		return
	if world.recorder.frame_count() < 2:
		hud.show_toast(L10n.tr_text("no_run_report"))
		return
	auto_replay_done = true
	replay_duration = world.recorder.duration()
	replay_markers = world.recorder.markers()
	replay_time = 0.0
	replay_playing = true
	replay_speed = 0.35
	phase = Phase.REPLAY
	world.begin_replay()
	world.reset_replay_events()
	world.dispatch_replay_events(-0.001, 0.0)
	world.set_orbit_target(world.current_impact_point)
	Engine.time_scale = 1.0
	hud.close_panel()
	hud.refresh()


func replay_from_report() -> void:
	if phase != Phase.REPORT or world == null or world.recorder == null:
		return
	if not preserved_recorder_frames.is_empty():
		world.recorder.load_frames(preserved_recorder_frames)
		preserved_recorder_frames.clear()
	phase = Phase.REPLAY
	replay_duration = world.recorder.duration()
	replay_markers = world.recorder.markers()
	replay_time = 0.0
	replay_playing = true
	world.apply_replay_frame(world.recorder.sample(0.0))
	world.reset_replay_events()
	world.dispatch_replay_events(-0.001, 0.0)
	hud.close_panel()
	hud.refresh()


func toggle_replay_play() -> void:
	if phase != Phase.REPLAY:
		return
	if not replay_playing and replay_time >= replay_duration:
		replay_time = 0.0
	replay_playing = not replay_playing
	hud.refresh()


func seek_replay(value: float, emit_events: bool = false) -> void:
	if phase != Phase.REPLAY:
		return
	var previous_time: float = replay_time
	replay_time = clampf(value, 0.0, replay_duration)
	replay_playing = false
	if world.recorder != null:
		world.apply_replay_frame(world.recorder.sample(replay_time))
		if emit_events:
			world.dispatch_replay_events(previous_time, replay_time)
		else:
			world.reset_replay_events(replay_time)
	hud.refresh()


func set_replay_speed(value: float) -> void:
	replay_speed = clampf(value, 0.05, 2.0)
	hud.refresh()


func set_replay_angle_override(yaw_degrees: float, pitch_degrees: float = 20.0) -> void:
	if phase != Phase.REPLAY:
		return
	replay_angle_yaw = clampf(yaw_degrees, -180.0, 180.0)
	replay_angle_pitch = clampf(pitch_degrees, 5.0, 67.0)
	replay_angle_override_enabled = true
	if world != null and world.camera_director != null:
		world.camera_director.set_replay_angle_override(replay_angle_yaw, replay_angle_pitch)
	else:
		world.orbit_yaw = deg_to_rad(replay_angle_yaw)
		world.orbit_pitch = deg_to_rad(replay_angle_pitch)
	hud.refresh()


func toggle_replay_angle_override() -> void:
	if phase != Phase.REPLAY:
		return
	replay_angle_override_enabled = not replay_angle_override_enabled
	if world != null and world.camera_director != null:
		if replay_angle_override_enabled:
			world.camera_director.set_replay_angle_override(replay_angle_yaw, replay_angle_pitch)
		else:
			world.camera_director.clear_replay_angle_override()
	hud.refresh()


func frame_step_replay() -> void:
	if phase != Phase.REPLAY:
		return
	replay_playing = false
	var current_step: int = roundi(replay_time * 60.0)
	var next_time: float = minf(replay_duration, float(current_step + 1) * ReplayRecorder.FIXED_STEP)
	seek_replay(next_time, true)


func toggle_sim_pause() -> void:
	if phase != Phase.RUN:
		return
	sim_paused = not sim_paused
	if sim_paused:
		sim_pause_started_ms = Time.get_ticks_msec()
	else:
		run_started_ms += Time.get_ticks_msec() - sim_pause_started_ms
		sim_pause_started_ms = 0
	get_tree().paused = sim_paused
	AudioManager.set_paused(sim_paused)
	hud.refresh()


func set_time_scale(value: float) -> void:
	manual_time_scale = clampf(value, 0.05, 2.0)
	hud.refresh()


func set_loop_a() -> void:
	if phase != Phase.REPLAY:
		return
	loop_a = clampf(replay_time, 0.0, replay_duration)
	if loop_b >= 0.0 and loop_b <= loop_a:
		loop_b = replay_duration
	hud.refresh()


func set_loop_b() -> void:
	if phase != Phase.REPLAY:
		return
	loop_b = clampf(replay_time, 0.0, replay_duration)
	if loop_a >= 0.0 and loop_b <= loop_a:
		loop_a = 0.0
	hud.refresh()


func toggle_loop() -> void:
	if phase != Phase.REPLAY:
		return
	if loop_a < 0.0:
		loop_a = 0.0
	if loop_b <= loop_a:
		loop_b = replay_duration
	loop_enabled = not loop_enabled
	hud.refresh()


func show_report() -> void:
	if phase == Phase.LAB or (phase == Phase.PAUSED and pause_return_phase != Phase.RUN):
		hud.show_toast(L10n.tr_text("no_run_report"))
		return
	if phase == Phase.REPORT:
		hud.set_report_data(report_data)
		hud.open_panel("report")
		return
	if phase == Phase.RUN or (phase == Phase.PAUSED and pause_return_phase == Phase.RUN):
		world.begin_report_pause()
		paused_from_focus = false
		paused_from_modal = false
		pause_started_ms = 0
	elif phase == Phase.REPLAY:
		# Replay already owns a paused snapshot; keep that exact state.
		replay_duration = world.recorder.duration()
	if not run_reported:
		_finalize_report()
	phase = Phase.REPORT
	Engine.time_scale = 1.0
	hud.set_report_data(report_data)
	hud.open_panel("report")
	hud.refresh()


func _finalize_report() -> void:
	var metrics: Dictionary = world.metrics.duplicate(true)
	var speed: float = float(metrics.get("impact_speed_kmh", 0.0))
	var damage_value: float = float(metrics.get("damage", 0.0))
	var obstacles: int = int(metrics.get("obstacles_destroyed", 0))
	var ejected: bool = bool(metrics.get("robot_ejected", false))
	var intrusion_value: float = float(metrics.get("intrusion", 0.0))
	var stars: int = CrashMetrics.stars(intrusion_value, world.intrusion_threshold)
	var score_value: int = CrashMetrics.score(speed, damage_value, obstacles, ejected)
	var previous_best: int = int(GameState.best_run.get("score", -1))
	var base_reward: int = CrashMetrics.reward(damage_value, obstacles, stars)
	var contract_index: int = GameState.completed_contracts
	var evaluation_metrics: Dictionary = metrics.duplicate(true)
	evaluation_metrics["stars"] = stars
	evaluation_metrics["score"] = score_value
	var contract_completed: bool = false
	var contract_reward: int = 0
	if not GameState.zen_mode and contract_index < GameState.MAX_CONTRACTS and _contract_satisfied(contract_index, evaluation_metrics):
		contract_completed = true
		contract_reward = int(ContractBook.definitions()[contract_index]["reward"])
		GameState.complete_contract(contract_index, contract_reward)
		AdsBridge.request_interstitial()
	GameState.add_money(base_reward)
	report_data = {
		"impact_speed_kmh": speed,
		"peak_g": float(metrics.get("peak_g", 0.0)),
		"crush_depth": float(metrics.get("crush_depth", 0.0)),
		"pieces_lost": int(metrics.get("pieces_lost", 0)),
		"robot_ejected": ejected,
		"damage": damage_value,
		"obstacles_destroyed": obstacles,
		"intrusion": intrusion_value,
		"stars": stars,
		"score": score_value,
		"best_score": maxi(previous_best, score_value),
		"new_best": score_value > previous_best,
		"base_reward": base_reward,
		"contract_reward": contract_reward,
		"total_reward": base_reward + contract_reward,
		"bonus_reward": 0,
		"contract_completed": contract_completed,
		"rewarded_used": false,
		"zen": GameState.zen_mode,
	}
	report_data["setup"] = run_setup.duplicate(true) if not run_setup.is_empty() else {}
	var frames_for_history: Array = world.recorder.frames if world != null and world.recorder != null else []
	GameState.record_run(report_data, run_thumbnail, frames_for_history)
	if not GameState.history.is_empty():
		current_history_id = int(GameState.history[0].get("id", -1))
	run_reported = true
	rewarded_used = false
	if base_reward > 0:
		AudioManager.play_sfx("reward", -3.0, 1.0)
	if stars >= 3:
		AudioManager.play_sfx("star_chime", -4.0, 1.0)
	if contract_completed:
		AudioManager.play_sfx("contract", -2.0, 1.0)


func _contract_satisfied(index: int, metrics: Dictionary) -> bool:
	return ContractBook.is_satisfied(index, metrics)


func request_report_bonus() -> void:
	if phase != Phase.REPORT or rewarded_used:
		return
	rewarded_used = true
	AdsBridge.request_rewarded("report_2x")
	var bonus: int = int(report_data.get("total_reward", 0))
	GameState.add_money(bonus)
	report_data["rewarded_used"] = true
	report_data["bonus_reward"] = bonus
	report_data["total_reward"] = int(report_data.get("total_reward", 0)) + bonus
	AudioManager.play_sfx("reward", -2.0, 1.15)
	hud.set_report_data(report_data)
	hud.open_panel("report")


func replay_history_entry(id: int) -> void:
	if world == null or world.recorder == null:
		return
	var frames: Array = GameState.get_replay_frames(id)
	if frames.is_empty():
		hud.show_toast(L10n.tr_text("replay_unavailable"))
		return
	if preserved_recorder_frames.is_empty():
		preserved_recorder_frames = world.recorder.frames.duplicate(true)
	world.recorder.load_frames(frames)
	phase = Phase.REPLAY
	auto_replay_done = true
	replay_duration = world.recorder.duration()
	replay_markers = world.recorder.markers()
	replay_time = 0.0
	replay_playing = true
	world.begin_replay()
	world.reset_replay_events()
	world.dispatch_replay_events(-0.001, 0.0)
	hud.close_panel()
	hud.refresh()


func compare_history(first_id: int, second_id: int) -> void:
	var comparison: Dictionary = GameState.compare_runs(first_id, second_id)
	if comparison.is_empty():
		hud.show_toast(L10n.tr_text("comparison_unavailable"))
		return
	hud.set_comparison_data(comparison)
	hud.open_panel("history_compare")


func favorite_history(id: int) -> void:
	GameState.toggle_favorite(id)
	hud.refresh()


func export_history(id: int) -> void:
	var path: String = GameState.export_setup(id)
	if path.is_empty():
		hud.show_toast(L10n.tr_text("comparison_unavailable"))
	else:
		hud.show_toast(L10n.tr_text("setup_exported") + ": " + path)


func restart_run() -> void:
	charge_active = false
	power_locked = false
	sim_paused = false
	sim_pause_started_ms = 0
	manual_time_scale = 1.0
	loop_a = -1.0
	loop_b = -1.0
	loop_enabled = false
	power = 0.0
	run_started_ms = 0
	run_elapsed = 0.0
	hitstop_until_ms = 0
	slowmo_until_ms = 0
	manual_slowmo = false
	phase = Phase.LAB
	paused_from_focus = false
	paused_from_modal = false
	pause_started_ms = 0
	get_tree().paused = false
	AudioManager.set_paused(false)
	Engine.time_scale = 1.0
	if world != null and is_instance_valid(world):
		# Replace the whole world, not just its dynamic children. Detaching the
		# old world first keeps its bodies out of the new physics space; merely
		# assigning a new World3D while the old world is still in the tree lets
		# Godot re-register those bodies and preserves solver history.
		var previous_camera: String = world.camera_mode
		var previous_quality: String = world.quality
		var old_world: LabWorld = world
		remove_child(old_world)
		old_world.queue_free()
		var viewport: Viewport = get_viewport()
		if viewport != null:
			# Viewport.set_world_3d() releases its old resource reference before
			# asking the renderer to detach the old scenario. Keep that scenario
			# alive for the duration of the assignment to avoid a null-scenario
			# error; the viewport no longer uses it as soon as this returns.
			var previous_world: World3D = viewport.find_world_3d()
			viewport.world_3d = World3D.new()
			previous_world = null
		var run_seed: int = GameState.challenge_seed if GameState.daily_mode else 202603
		world = LabWorld.new()
		world.name = "LabWorld"
		world.process_mode = Node.PROCESS_MODE_PAUSABLE
		world.set_run_seed(run_seed)
		add_child(world)
		world.setup(self)
		world.impact_happened.connect(Callable(self, "_on_impact_happened"))
		world.set_run_seed(run_seed)
		world.set_launch_config(launch_angle, launch_offset)
		world.apply_quality(previous_quality)
		world.set_camera_mode(previous_camera)
		if configurator != null:
			configurator.world_ref = world
	if configurator != null:
		configurator.history.clear()
		configurator.redo_history.clear()
		configurator.selected_uid = -1
		if world != null:
			world.hide_obstacle_selection()
	report_data.clear()
	run_setup.clear()
	run_thumbnail = null
	thumbnail_capture_pending = false
	preserved_recorder_frames.clear()
	run_reported = false
	rewarded_used = false
	impact_seen = false
	auto_replay_done = false
	replay_time = 0.0
	replay_playing = false
	replay_markers.clear()
	if hud != null:
		hud.close_panel()
		hud.refresh()


func back_to_lab() -> void:
	restart_run()


func toggle_pause() -> void:
	if sim_paused:
		toggle_sim_pause()
		return
	if phase == Phase.REPLAY or phase == Phase.REPORT:
		return
	if phase == Phase.PAUSED:
		resume_game()
		return
	if phase == Phase.LAB or phase == Phase.RUN:
		pause_return_phase = phase
		_mark_pause_clock()
		phase = Phase.PAUSED
		paused_from_focus = false
		paused_from_modal = false
		get_tree().paused = true
		AudioManager.set_paused(true)
		hud.open_panel("pause")


func resume_game() -> void:
	if phase != Phase.PAUSED:
		return
	sim_paused = false
	sim_pause_started_ms = 0
	_restore_pause_clock()
	phase = pause_return_phase
	get_tree().paused = false
	AudioManager.resume_audio()
	paused_from_focus = false
	paused_from_modal = false
	hud.close_panel()
	hud.refresh()


func toggle_zen() -> void:
	GameState.toggle_zen()
	if GameState.zen_mode:
		GameState.set_daily_mode(false)
	if phase != Phase.LAB:
		restart_run()
	hud.show_toast(L10n.tr_text("zen_contract_off") if GameState.zen_mode else L10n.tr_text("zen_off"))
	hud.refresh()


func toggle_daily_challenge() -> void:
	var enabled: bool = GameState.toggle_daily_mode()
	if enabled:
		GameState.zen_mode = false
		GameState.save_game()
	if phase != Phase.LAB:
		restart_run()
	world.set_run_seed(GameState.challenge_seed if enabled else 202603)
	hud.show_toast(L10n.tr_text("daily_on") if enabled else L10n.tr_text("daily_off"))
	hud.refresh()


func toggle_manual_slowmo() -> void:
	if phase != Phase.LAB and phase != Phase.RUN:
		return
	manual_slowmo = not manual_slowmo
	AudioManager.play_sfx("slowmo_in" if manual_slowmo else "slowmo_out", -5.0, 1.0)
	hud.show_toast(L10n.tr_text("slowmo_on") if manual_slowmo else L10n.tr_text("slowmo_off"))


func toggle_mute() -> void:
	AudioManager.toggle_mute()
	hud.show_toast(L10n.tr_text("mute_changed"))
	hud.refresh()


func cycle_camera() -> void:
	if world != null:
		world.cycle_camera()


func place_obstacle(kind: String) -> void:
	if phase != Phase.LAB or world == null:
		return
	var obstacle: Obstacle = configurator.place(kind) if configurator != null else world.place_obstacle(kind)
	if obstacle == null:
		hud.show_toast(L10n.tr_text("max_obstacles"))
	else:
		hud.show_toast(L10n.tr_text("obstacle_placed"))
	hud.refresh()


func _open_modal(kind: String) -> void:
	if phase == Phase.RUN:
		pause_return_phase = Phase.RUN
		_mark_pause_clock()
		phase = Phase.PAUSED
		paused_from_modal = true
		get_tree().paused = true
		AudioManager.set_paused(true)
	hud.open_panel(kind)


func _close_modal() -> void:
	if paused_from_modal:
		_restore_pause_clock()
		phase = pause_return_phase
		paused_from_modal = false
		get_tree().paused = false
		AudioManager.resume_audio()
		hud.close_panel()
	elif phase == Phase.PAUSED:
		hud.open_panel("pause")
	elif phase == Phase.REPORT:
		hud.set_report_data(report_data)
		hud.open_panel("report")
	else:
		hud.close_panel()
	hud.refresh()


func _on_hud_action(action: String, value: String) -> void:
	if action.begins_with("place_"):
		place_obstacle(action.substr(6))
		return
	match action:
		"charge_start":
			start_charge()
		"charge_release":
			release_launch()
		"restart":
			restart_run()
		"back_lab":
			back_to_lab()
		"camera":
			cycle_camera()
		"camera_orbit":
			world.set_camera_mode("orbit")
		"camera_close":
			world.set_camera_mode("close")
		"camera_chase":
			world.set_camera_mode("chase")
		"camera_mode":
			world.set_camera_mode(value)
		"camera_free":
			if world.camera_director != null:
				world.camera_director.toggle_free_fly()
		"camera_photo":
			if world.camera_director != null:
				if world.camera_director.photo_active:
					world.camera_director.exit_photo_mode()
				else:
					world.camera_director.enter_photo_mode()
		"replay":
			if phase == Phase.RUN:
				enter_replay()
			elif phase == Phase.REPLAY:
				toggle_replay_play()
		"replay_play":
			toggle_replay_play()
		"replay_seek":
			seek_replay(float(value))
		"replay_speed":
			set_replay_speed(float(value))
		"replay_angle":
			set_replay_angle_override(float(value), replay_angle_pitch)
		"replay_angle_pitch":
			set_replay_angle_override(replay_angle_yaw, float(value))
		"replay_angle_toggle":
			toggle_replay_angle_override()
		"replay_frame_step":
			frame_step_replay()
		"replay_loop_a":
			set_loop_a()
		"replay_loop_b":
			set_loop_b()
		"replay_loop":
			toggle_loop()
		"sim_pause":
			toggle_sim_pause()
		"time_scale":
			set_time_scale(float(value))
		"report", "report_tab":
			show_report()
		"report_replay":
			replay_from_report()
		"history_replay":
			replay_history_entry(int(value))
		"history_compare":
			var ids: PackedStringArray = value.split(",")
			if ids.size() == 2:
				compare_history(int(ids[0]), int(ids[1]))
		"history_favorite":
			favorite_history(int(value))
		"history_export":
			export_history(int(value))
		"reward_2x":
			request_report_bonus()
		"garage", "vehicles":
			_open_modal("garage")
		"contracts":
			_open_modal("contracts")
		"settings":
			_open_modal("settings")
		"close_panel":
			_close_modal()
		"pause":
			toggle_pause()
		"resume":
			resume_game()
		"zen":
			toggle_zen()
		"daily":
			toggle_daily_challenge()
		"tutorial_dismiss":
			var tutorial_context: String = Tutorial.context_for(_phase_name(), hud.current_panel)
			GameState.mark_tutorial_seen(tutorial_context)
			if hud.current_panel == "configurator":
				hud.open_panel("configurator")
			else:
				hud.refresh()
		"slowmo":
			toggle_manual_slowmo()
		"mute":
			toggle_mute()
		"mute_set":
			AudioManager.set_muted(value != "true")
		"shake_set":
			GameState.set_setting("shake", value == "true")
		"reduced_motion_set":
			GameState.set_setting("reduced_motion", value == "true")
			if world.impact_director != null:
				world.impact_director.set_reduced_motion(value == "true")
		"letterbox_set":
			GameState.set_setting("letterbox", value == "true")
			if world.impact_director != null:
				world.impact_director.set_letterbox(value == "true")
		"auto_director_set":
			GameState.set_setting("auto_director", value == "true")
			if world.camera_director != null:
				world.camera_director.auto_director = value == "true"
		"high_contrast_set":
			GameState.set_setting("high_contrast", value == "true")
			hud.set_high_contrast(value == "true")
		"telemetry_set":
			GameState.set_setting("telemetry", value == "true")
			DebugOverlay.set_telemetry_enabled(value == "true")
		"volume_sfx":
			GameState.set_setting("sfx_volume", float(value))
		"volume_ui":
			GameState.set_setting("ui_volume", float(value))
		"volume_ambient":
			GameState.set_setting("ambient_volume", float(value))
		"quality_set":
			GameState.set_setting("quality", value)
			if value == "auto" and quality_director != null:
				resolved_quality = "high"
				quality_director.reset(resolved_quality)
				world.apply_quality(resolved_quality)
			hud.show_toast(L10n.tr_text("quality_changed"))
		"language_set":
			L10n.set_language(value)
		"angle":
			launch_angle = float(value)
			world.set_launch_config(launch_angle, launch_offset)
		"position":
			launch_offset = float(value)
			world.set_launch_config(launch_angle, launch_offset)
		"launch_kmh":
			if configurator != null:
				configurator.set_launch_kmh(float(value))
		"undo":
			if configurator != null:
				configurator.undo()
		"redo":
			if configurator != null:
				configurator.redo()
		"rotate_obstacle":
			if configurator != null:
				configurator.rotate_selected(float(value) if not value.is_empty() else 15.0)
		"duplicate_obstacle":
			if configurator != null:
				configurator.duplicate_selected()
		"delete_obstacle":
			if configurator != null:
				configurator.delete_selected()
		"select_obstacle":
			if configurator != null:
				configurator.select_uid(int(value))
		"randomize":
			if configurator != null:
				configurator.randomize(int(value) if not value.is_empty() else 0)
		"save_preset":
			if configurator != null:
				hud.show_toast(L10n.tr_text("preset_saved") if configurator.save_preset(value) else L10n.tr_text("preset_failed"))
		"load_preset":
			if configurator != null:
				hud.show_toast(L10n.tr_text("preset_loaded") if configurator.load_preset(value) else L10n.tr_text("preset_failed"))
		"configurator":
			_open_modal("configurator")
		"clear_obstacles":
			if phase == Phase.LAB:
				if configurator != null:
					configurator.clear()
				else:
					world.clear_placeable_obstacles()
				hud.show_toast(L10n.tr_text("obstacles_cleared"))
		"buy_upgrade":
			_buy_upgrade(value)
		"toggle_ejector":
			GameState.toggle_ejector()
			if world.vehicle != null:
				world.vehicle.set_ejector_enabled(GameState.ejector_enabled)
			hud.show_toast(L10n.tr_text("ejector_on") if GameState.ejector_enabled else L10n.tr_text("ejector_off"))
			hud.open_panel("garage")
		"select_vehicle":
			GameState.select_vehicle(int(value))
			restart_run()
			hud.show_toast(L10n.tr_text("vehicle_changed"))
		"paint":
			_select_paint(int(value))
		"cosmetic":
			if GameState.purchase_cosmetic(value) and world.vehicle != null:
				world.vehicle.apply_cosmetics()
				hud.open_panel("garage")
			elif world.vehicle != null:
				world.vehicle.apply_cosmetics()
		_:
			return


func _buy_upgrade(id: String) -> void:
	if GameState.purchase_upgrade(id):
		if world.vehicle != null:
			world.vehicle.set_upgrade_values(float(GameState.get_upgrade_level("mass")) * 80.0, 1.0 + float(GameState.get_upgrade_level("rigidity")) * 0.18)
			world.vehicle.set_ejector_enabled(GameState.ejector_enabled)
		hud.show_toast(L10n.tr_text("purchased"))
		hud.open_panel("garage")
	else:
		hud.show_toast(L10n.tr_text("insufficient_funds"))


func _select_paint(index: int) -> void:
	if GameState.select_paint(index):
		if world.vehicle != null:
			world.vehicle.set_paint_color(GameState.paint_color())
		hud.open_panel("garage")
	else:
		hud.show_toast(L10n.tr_text("insufficient_funds"))


func _on_settings_changed() -> void:
	if world != null and is_instance_valid(world):
		var requested_quality: String = str(GameState.get_setting("quality"))
		if requested_quality != "auto":
			resolved_quality = requested_quality
			if quality_director != null:
				quality_director.reset(resolved_quality)
			world.apply_quality(resolved_quality)
		elif quality_director != null:
			world.apply_quality(resolved_quality)
		if world.vehicle != null:
			world.vehicle.set_paint_color(GameState.paint_color())
			world.vehicle.set_ejector_enabled(GameState.ejector_enabled)
			world.vehicle.apply_cosmetics()
	if hud != null and is_instance_valid(hud):
		hud.refresh()


func _on_language_changed(_language: String) -> void:
	call_deferred("rebuild_hud")


func rebuild_hud() -> void:
	if hud == null or not is_instance_valid(hud):
		return
	var old_panel: String = hud.current_panel
	var old_report: Dictionary = hud.report_data.duplicate(true)
	remove_child(hud)
	hud.queue_free()
	hud = CrashHUD.new()
	hud.name = "CrashHUD"
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(hud)
	hud.setup(self)
	hud.action_requested.connect(Callable(self, "_on_hud_action"))
	if not old_panel.is_empty():
		hud.set_report_data(old_report)
		hud.open_panel(old_panel)
	hud.refresh()


func get_ui_snapshot() -> Dictionary:
	var duration: float = replay_duration
	if world != null and world.recorder != null and phase == Phase.REPLAY:
		duration = world.recorder.duration()
	return {
		"state": _phase_name(),
		"money": GameState.money,
		"power": power,
		"angle": launch_angle,
		"position": launch_offset,
		"obstacle_count": world.placeable_count if world != null else 0,
		"zen": GameState.zen_mode,
		"daily": GameState.daily_mode,
		"daily_seed": GameState.challenge_seed,
		"zen_stats": GameState.zen_stats.duplicate(true),
		"muted": AudioManager.muted,
		"slowmo": manual_slowmo,
		"replay_playing": replay_playing,
		"replay_time": replay_time,
		"replay_duration": duration,
		"replay_speed": replay_speed,
		"replay_markers": replay_markers,
		"loop_a": loop_a,
		"loop_b": loop_b,
		"loop_enabled": loop_enabled,
		"replay_angle_override": replay_angle_override_enabled,
		"replay_angle_yaw": replay_angle_yaw,
		"replay_angle_pitch": replay_angle_pitch,
		"camera_mode": world.camera_mode if world != null else "orbit",
		"resolved_quality": resolved_quality,
		"sim_paused": sim_paused,
		"time_scale": manual_time_scale,
		"launch_kmh": configurator.get_launch_kmh() if configurator != null else 0.0,
		"selected_uid": configurator.selected_uid if configurator != null else -1,
		"can_undo": not configurator.history.is_empty() if configurator != null else false,
		"can_redo": not configurator.redo_history.is_empty() if configurator != null else false,
	}


func get_report_data() -> Dictionary:
	return report_data


func vehicle_specs() -> Array[Dictionary]:
	if world != null and is_instance_valid(world):
		return world.vehicle_specs()
	var empty: Array[Dictionary] = []
	return empty


func _phase_name() -> String:
	match phase:
		Phase.RUN:
			return "run"
		Phase.REPLAY:
			return "replay"
		Phase.REPORT:
			return "report"
		Phase.PAUSED:
			return "paused"
		_:
			return "lab"
