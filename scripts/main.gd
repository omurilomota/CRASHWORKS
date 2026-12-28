extends Node3D

const LabWorld = preload("res://scripts/lab_world.gd")
const CrashHUD = preload("res://scripts/hud.gd")
const Obstacle = preload("res://scripts/obstacle.gd")
const CrashMetrics = preload("res://scripts/crash_metrics.gd")
const ContractBook = preload("res://scripts/contract_book.gd")
const ReplayRecorder = preload("res://scripts/replay_recorder.gd")

## CRASHWORKS application state machine. The core loop is deliberately linear:
## LAB -> RUN -> REPLAY -> REPORT -> LAB, with instant restart from any phase.

enum Phase { LAB, RUN, REPLAY, REPORT, PAUSED }

var world: LabWorld
var hud: CrashHUD
var phase: int = Phase.LAB
var charge_active: bool = false
var power: float = 0.0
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
var report_data: Dictionary = {}
var run_reported: bool = false
var rewarded_used: bool = false
var pause_return_phase: int = Phase.LAB
var pause_started_ms: int = 0
var paused_from_focus: bool = false
var paused_from_modal: bool = false
var dragging_obstacle: Obstacle
var drag_offset: Vector3 = Vector3.ZERO
var angle_dragging: bool = false
var angle_last_y: float = 0.0
var orbit_dragging: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	world = LabWorld.new()
	world.name = "LabWorld"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	world.setup(self)
	world.impact_happened.connect(Callable(self, "_on_impact_happened"))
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
	if phase == Phase.LAB and charge_active:
		var real_delta: float = delta / maxf(Engine.time_scale, 0.05)
		power = minf(1.0, power + real_delta * 0.72)
	if phase == Phase.RUN:
		run_elapsed = float(Time.get_ticks_msec() - run_started_ms) / 1000.0
		if not auto_replay_done and ((impact_seen and run_elapsed >= 3.2) or run_elapsed >= 8.0):
			enter_replay()
	if phase == Phase.REPLAY and replay_playing:
		replay_time = minf(replay_duration, replay_time + delta * replay_speed)
		if world != null and world.recorder != null:
			world.apply_replay_frame(world.recorder.sample(replay_time))
		if replay_time >= replay_duration:
			replay_playing = false
	if world != null and is_instance_valid(world):
		world.update_camera(delta)
	if hud != null and is_instance_valid(hud):
		hud.refresh()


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
		Engine.time_scale = 1.0


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and not mouse_event.pressed and charge_active and phase == Phase.LAB:
			release_launch()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey:
		var key_event: InputEventKey = event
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
			_:
				return
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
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
			elif not mouse.pressed:
				dragging_obstacle = null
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
	var camera: Camera3D = world.orbit_camera if world.camera_mode == "orbit" else (world.close_camera if world.camera_mode == "close" else world.chase_camera)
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
	power = 0.0


func release_launch() -> void:
	if phase != Phase.LAB or not charge_active:
		return
	charge_active = false
	var launch_power: float = maxf(power, 0.08)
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
	world.begin_run(launch_power)
	AudioManager.play_sfx("whoosh", -3.0, 1.0)
	hud.refresh()


func _on_impact_happened(_info: Dictionary) -> void:
	impact_seen = true
	var now: int = Time.get_ticks_msec()
	hitstop_until_ms = now + 70
	slowmo_until_ms = now + 720
	shake_camera(0.65)
	hud.show_toast(L10n.tr_text("impact"))


func shake_camera(amount: float) -> void:
	if world != null:
		world.shake_amount = maxf(world.shake_amount, amount)


func enter_replay() -> void:
	if phase != Phase.RUN or world == null or world.recorder == null:
		return
	if world.recorder.frame_count() < 2:
		hud.show_toast(L10n.tr_text("no_run_report"))
		return
	auto_replay_done = true
	replay_duration = world.recorder.duration()
	replay_time = 0.0
	replay_playing = true
	replay_speed = 0.35
	phase = Phase.REPLAY
	world.begin_replay()
	world.set_orbit_target(world.current_impact_point)
	world.set_camera_mode("orbit")
	Engine.time_scale = 1.0
	hud.close_panel()
	hud.refresh()


func replay_from_report() -> void:
	if phase != Phase.REPORT or world == null or world.recorder == null:
		return
	phase = Phase.REPLAY
	replay_duration = world.recorder.duration()
	replay_time = 0.0
	replay_playing = true
	world.apply_replay_frame(world.recorder.sample(0.0))
	world.set_camera_mode("orbit")
	hud.close_panel()
	hud.refresh()


func toggle_replay_play() -> void:
	if phase != Phase.REPLAY:
		return
	if not replay_playing and replay_time >= replay_duration:
		replay_time = 0.0
	replay_playing = not replay_playing
	hud.refresh()


func seek_replay(value: float) -> void:
	if phase != Phase.REPLAY:
		return
	replay_time = clampf(value, 0.0, replay_duration)
	replay_playing = false
	if world.recorder != null:
		world.apply_replay_frame(world.recorder.sample(replay_time))
	hud.refresh()


func set_replay_speed(value: float) -> void:
	replay_speed = clampf(value, 0.1, 1.0)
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
	var contract_completed: bool = false
	var contract_reward: int = 0
	if not GameState.zen_mode and contract_index < GameState.MAX_CONTRACTS and _contract_satisfied(contract_index, metrics):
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
	GameState.record_run(report_data)
	run_reported = true
	rewarded_used = false
	if base_reward > 0:
		AudioManager.play_sfx("reward", -3.0, 1.0)
	if contract_completed:
		AudioManager.play_sfx("contract", -2.0, 1.0)


func _contract_satisfied(index: int, metrics: Dictionary) -> bool:
	match index:
		0:
			return float(metrics.get("impact_speed_kmh", 0.0)) >= 60.0 and float(metrics.get("frontal", 0.0)) >= 0.65
		1:
			return bool(metrics.get("robot_ejected", false)) and float(metrics.get("damage", 0.0)) >= 800.0
		2:
			return int(metrics.get("obstacles_destroyed", 0)) >= 2
	return false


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


func restart_run() -> void:
	charge_active = false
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
		if world.snapshot_valid:
			world.restore_snapshot()
		world.reset_run()
		world.set_launch_config(launch_angle, launch_offset)
	report_data.clear()
	run_reported = false
	rewarded_used = false
	impact_seen = false
	auto_replay_done = false
	replay_time = 0.0
	replay_playing = false
	if hud != null:
		hud.close_panel()
		hud.refresh()


func back_to_lab() -> void:
	restart_run()


func toggle_pause() -> void:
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
	if phase != Phase.LAB:
		restart_run()
	hud.show_toast(L10n.tr_text("zen_contract_off") if GameState.zen_mode else L10n.tr_text("zen_off"))
	hud.refresh()


func toggle_manual_slowmo() -> void:
	if phase != Phase.LAB and phase != Phase.RUN:
		return
	manual_slowmo = not manual_slowmo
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
	var obstacle: Obstacle = world.place_obstacle(kind)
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
		"report", "report_tab":
			show_report()
		"report_replay":
			replay_from_report()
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
		"slowmo":
			toggle_manual_slowmo()
		"mute":
			toggle_mute()
		"mute_set":
			AudioManager.set_muted(value != "true")
		"shake_set":
			GameState.set_setting("shake", value == "true")
		"quality_set":
			GameState.set_setting("quality", value)
			if world != null:
				world.apply_quality(value)
			hud.show_toast(L10n.tr_text("quality_changed"))
		"language_set":
			L10n.set_language(value)
		"angle":
			launch_angle = float(value)
			world.set_launch_config(launch_angle, launch_offset)
		"position":
			launch_offset = float(value)
			world.set_launch_config(launch_angle, launch_offset)
		"clear_obstacles":
			if phase == Phase.LAB:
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
		world.apply_quality(str(GameState.get_setting("quality")))
		if world.vehicle != null:
			world.vehicle.set_paint_color(GameState.paint_color())
			world.vehicle.set_ejector_enabled(GameState.ejector_enabled)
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
		"muted": AudioManager.muted,
		"slowmo": manual_slowmo,
		"replay_playing": replay_playing,
		"replay_time": replay_time,
		"replay_duration": duration,
		"replay_speed": replay_speed,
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
