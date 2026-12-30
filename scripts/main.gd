@tool
extends Node3D
## OPEN DRIVE entry point: input, camera switching, reset, pause and audio/FX
## wiring for the driving sandbox.

const HudScript = preload("res://scripts/ui/hud.gd")
const PauseScript = preload("res://scripts/ui/pause_menu.gd")
const StartScript = preload("res://scripts/ui/start_menu.gd")

@onready var world: DriveWorld = $World
@onready var car: DriveCar = $Car
@onready var camera_rig: ChaseCamera = $CameraRig
@onready var fx: DriveFX = $FX
@onready var weather: DriveWeather = $Weather
@onready var damage: DriveDamage = $Damage
@onready var hud: HudScript = $UI/HUD
@onready var pause_menu: PauseScript = $UI/PauseMenu
@onready var start_menu: StartScript = $UI/StartMenu

static var _skip_menu: bool = false
static var _keys_hint_shown: bool = false
static var _resume_weather: String = ""
static var _resume_atmosphere: String = ""

var traffic: DriveTraffic
var drift: DriftScore
var paused: bool = false
var speed_score: SpeedScore
var _service_cooldown: float = 0.0
const PAINT_OPTIONS: Array[String] = ["e0653f", "3f7f86", "e2b04a", "b8bcbf", "2f3438", "b23a48"]
var _in_puddle: bool = false
var _brake_lights_on: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	if Engine.is_editor_hint():
		_preview_in_editor()
		return
	_rng.seed = 20261229
	_setup_input_actions()
	process_mode = Node.PROCESS_MODE_ALWAYS
	for node: Node in [$World, $Car, $CameraRig, $FX, $Weather, $Damage]:
		node.process_mode = Node.PROCESS_MODE_PAUSABLE
	$UI.process_mode = Node.PROCESS_MODE_ALWAYS
	car.surface_provider = Callable(world, "surface_for")
	car.collided.connect(_on_car_collided)
	car.set_body_style_id(_car_style_id())
	car.reset_to(world.spawn_transform())
	damage.health_changed.connect(_on_damage_changed)
	damage.part_broken.connect(_on_part_broken)
	damage.setup(car)
	drift = DriftScore.new()
	drift.name = "DriftScore"
	add_child(drift)
	drift.banked.connect(_on_drift_banked)
	speed_score = SpeedScore.new()
	speed_score.name = "SpeedScore"
	add_child(speed_score)
	speed_score.banked.connect(_on_speed_banked)
	_apply_tuning()
	traffic = DriveTraffic.new()
	traffic.name = "Traffic"
	add_child(traffic)
	traffic.process_mode = Node.PROCESS_MODE_PAUSABLE
	traffic.setup(world, car)
	camera_rig.setup(car, Settings.camera_index)
	fx.setup(car, world)
	weather.setup(world, car)
	_apply_cli_weather()
	DebugOverlay.bind(car, world)
	DebugOverlay.bind_weather(weather)
	DebugOverlay.set_camera_mode(camera_rig.mode_id())
	hud.pause_pressed.connect(toggle_pause)
	hud.camera_pressed.connect(cycle_camera)
	hud.mute_pressed.connect(toggle_mute)
	hud.set_muted(Settings.muted)
	hud.set_camera_mode(camera_rig.mode_id())
	pause_menu.set_muted(Settings.muted)
	pause_menu.resume_requested.connect(func() -> void: set_paused(false))
	pause_menu.reset_road_requested.connect(_on_pause_reset_road)
	pause_menu.restart_requested.connect(_on_pause_restart)
	pause_menu.restore_requested.connect(_on_pause_restore)
	pause_menu.sound_toggled.connect(toggle_mute)
	pause_menu.tuning_step.connect(_on_tuning_step)
	pause_menu.volume_changed.connect(func(value: float) -> void: Settings.set_volume(value))
	start_menu.start_requested.connect(_on_start_requested)
	if _skip_menu:
		_skip_menu = false
		hud.dismiss_intro()
		_apply_choice(_resume_weather, _resume_atmosphere)
		_resume_weather = ""
		_resume_atmosphere = ""
	else:
		_open_menu()


## Editor-only preview: frames the spawn with the real car and opens the menu so
## main.tscn shows the world, the car and the interface instead of empty nodes.
func _preview_in_editor() -> void:
	set_process(false)
	set_process_unhandled_input(false)
	if world == null or car == null:
		return
	car.global_transform = world.spawn_transform()
	hud.dismiss_intro()
	start_menu.open(str(Settings.region_id), str(Settings.weather_preset), str(Settings.atmosphere_profile), str(Settings.car_style), str(Settings.map_id))
	if camera_rig != null and camera_rig.get_node_or_null("EditorPreviewCamera") == null:
		var preview_camera: Camera3D = Camera3D.new()
		preview_camera.name = "EditorPreviewCamera"
		preview_camera.fov = 68.0
		camera_rig.add_child(preview_camera)
		preview_camera.global_position = car.global_position + Vector3(0.0, 3.4, -8.5)
		preview_camera.look_at(car.global_position + Vector3(0.0, 0.9, 5.0), Vector3.UP)
		preview_camera.current = true


func _setup_input_actions() -> void:
	_define_action("drive_forward", [KEY_W, KEY_UP])
	_define_action("drive_back", [KEY_S, KEY_DOWN])
	_define_action("steer_left", [KEY_A, KEY_LEFT])
	_define_action("steer_right", [KEY_D, KEY_RIGHT])
	_define_action("handbrake", [KEY_SPACE])
	_define_action("boost", [KEY_SHIFT])
	_define_action("reset_car", [KEY_R])
	_define_action("cycle_camera", [KEY_C])
	_define_action("toggle_pause", [KEY_ESCAPE, KEY_P])
	_define_action("toggle_mute", [KEY_M])
	_define_action("cycle_weather", [KEY_F4])
	_define_action("cycle_atmosphere", [KEY_F6])


func _define_action(action: StringName, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key: int in keys:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = key as Key
		InputMap.action_add_event(action, event)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			if camera_rig != null and not paused:
				camera_rig.orbit_by(motion.relative.x, motion.relative.y)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event as InputEventMouseButton
		if button.pressed and camera_rig != null and not paused:
			if button.button_index == MOUSE_BUTTON_WHEEL_UP:
				camera_rig.zoom_by(-1.0)
			elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				camera_rig.zoom_by(1.0)
		return
	if not (event is InputEventKey) or not (event as InputEventKey).pressed or (event as InputEventKey).echo:
		return
	if start_menu.visible:
		_on_start_requested(start_menu.region_id, start_menu.weather, start_menu.atmosphere, start_menu.car_style, start_menu.map_id)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("toggle_pause"):
		toggle_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cycle_camera"):
		cycle_camera()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_mute"):
		toggle_mute()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("reset_car"):
		reset_to_road()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cycle_weather"):
		cycle_weather()
	elif event.is_action_pressed("cycle_atmosphere"):
		cycle_atmosphere()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if paused:
		return
	_read_driving_input()
	world.stream_update(car.global_position, car.linear_velocity)
	_update_car_lights()
	AudioManager.update_weather(weather.rain_level, weather.snow_level, delta)
	AudioManager.update_drive(
		car.rpm_ratio,
		car.engine_load,
		car.speed_kmh(),
		car.skid_level,
		_is_offroad(),
		car.grounded_count > 0,
		delta,
		car.current_gear
	)
	drift.update_state(car, delta)
	speed_score.update_state(car, delta)
	_check_service(delta)
	hud.set_speed(car.speed_kmh())
	hud.set_race(car.rpm_ratio, car.current_gear, car.speed_kmh(), car.boost_amount, car.boost_active)
	hud.set_damage(damage.health)
	hud.set_drift(drift.active, drift.pending, drift.multiplier)
	hud.set_speed_combo(speed_score.active, speed_score.pending, speed_score.multiplier)
	_update_puddle_sound()


func _read_driving_input() -> void:
	var forward: bool = Input.is_action_pressed("drive_forward") or hud.touch_throttle
	var back: bool = Input.is_action_pressed("drive_back") or hud.touch_brake
	var steer: float = Input.get_axis("steer_left", "steer_right") + hud.touch_steer
	var handbrake: bool = Input.is_action_pressed("handbrake") or hud.touch_handbrake
	car.boost_input = Input.is_action_pressed("boost") or hud.touch_boost
	if start_menu.visible and (forward or back or absf(steer) > 0.01):
		_on_start_requested(start_menu.region_id, start_menu.weather, start_menu.atmosphere, start_menu.car_style, start_menu.map_id)
	car.handbrake = handbrake
	car.steer_input = clampf(steer, -1.0, 1.0)
	var v_fwd: float = car.forward_speed()
	if forward and not back:
		if v_fwd < -0.8:
			car.drive_input = 0.0
			car.brake_input = 1.0
		else:
			car.drive_input = 1.0
			car.brake_input = 0.0
	elif back and not forward:
		if v_fwd > 0.8:
			car.drive_input = 0.0
			car.brake_input = 1.0
		else:
			car.drive_input = -1.0
			car.brake_input = 0.0
	elif forward and back:
		car.drive_input = 0.0
		car.brake_input = 1.0
	else:
		car.drive_input = 0.0
		car.brake_input = 0.0


func _update_car_lights() -> void:
	var profile: String = world.atmosphere.current_profile if world.atmosphere != null else ""
	var low_light: bool = profile == "night" or profile == "dusk" or profile == "overcast"
	var bad_weather: bool = weather.rain_level > 0.35 or weather.snow_level > 0.35
	car.set_lights(low_light or bad_weather)
	var braking: bool = car.brake_input > 0.05 or car.handbrake
	if braking != _brake_lights_on:
		_brake_lights_on = braking
		car.set_brake_lights(braking)


func _is_offroad() -> bool:
	if car.grounded_count == 0:
		return false
	for i: int in range(car.wheel_surface.size()):
		if not car.wheel_grounded[i]:
			continue
		var surface: String = car.wheel_surface[i]
		if surface == "dirt" or surface == "grass" or surface == "mud":
			return true
	return false


func _update_puddle_sound() -> void:
	var puddle: bool = false
	for i: int in range(car.wheel_surface.size()):
		if car.wheel_grounded[i] and car.wheel_surface[i] == "puddle":
			puddle = true
			break
	if puddle and not _in_puddle and car.speed_kmh() > 8.0:
		AudioManager.play_sfx("splash", -4.0, _rng.randf_range(0.9, 1.1))
	_in_puddle = puddle


func toggle_pause() -> void:
	set_paused(not paused)


func set_paused(value: bool) -> void:
	if paused == value:
		return
	paused = value
	get_tree().paused = paused
	AudioManager.set_driving_paused(paused)
	if paused:
		pause_menu.open()
	else:
		pause_menu.close()
		hud.show_hint_again()


func cycle_camera() -> void:
	var mode: String = camera_rig.cycle()
	Settings.set_camera_index(camera_rig.mode_index)
	hud.set_camera_mode(mode)
	DebugOverlay.set_camera_mode(mode)
	hud.show_toast(L10n.t("toast_camera") % L10n.t("cam_%s" % mode))
	AudioManager.play_ui()


func toggle_mute() -> void:
	Settings.set_muted(not Settings.muted)
	hud.set_muted(Settings.muted)
	pause_menu.set_muted(Settings.muted)
	AudioManager.play_ui()


func _open_menu() -> void:
	hud.dismiss_intro()
	start_menu.open(str(Settings.region_id), str(Settings.weather_preset), str(Settings.atmosphere_profile), str(Settings.car_style), str(Settings.map_id))


func _car_style_id() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--car="):
			return arg.substr(6)
	return str(Settings.car_style)


func _on_start_requested(region: String, weather_preset: String, atmosphere_profile: String, car_style: String = "", map_id: String = "") -> void:
	start_menu.dismiss()
	Settings.set_world_choice(region, weather_preset, atmosphere_profile, map_id)
	if car_style != "":
		Settings.set_car_style(car_style)
		car.set_body_style_id(car_style)
		damage.repair()
	AudioManager.play_ui()
	var wanted_map: String = DriveMap.resolve(map_id) if map_id != "" else world.infinite.map_id
	if region != world.region_id or wanted_map != world.infinite.map_id:
		if get_tree().current_scene == self:
			_skip_menu = true
			_resume_weather = weather_preset
			_resume_atmosphere = atmosphere_profile
			get_tree().reload_current_scene()
		return
	_apply_choice(weather_preset, atmosphere_profile)
	hud.show_toast(L10n.t("toast_map") % L10n.t("map_%s" % world.infinite.map_id))
	if not _keys_hint_shown:
		_keys_hint_shown = true


func _apply_choice(weather_preset: String, atmosphere_profile: String) -> void:
	if atmosphere_profile != "" and world.atmosphere != null:
		world.atmosphere.apply_profile(atmosphere_profile, true)
	if weather_preset != "":
		weather.set_weather(weather_preset, 1.0, 0.0, true)


func cycle_atmosphere() -> void:
	if world.atmosphere == null:
		return
	var profile: String = world.atmosphere.cycle_profile()
	hud.show_toast(L10n.t("toast_atmosphere") % L10n.t("atm_%s" % profile))


func cycle_weather() -> void:
	var next_preset: String = weather.cycle_preset(2.5)
	hud.show_toast(L10n.t("toast_weather") % L10n.t("weather_%s" % next_preset))
	AudioManager.play_ui()


## User args: --weather=<clear|rain|snow> [--weather-strength=0..1] [--weather-snap].
func _apply_cli_weather() -> void:
	var wanted: String = ""
	var wanted_strength: float = 1.0
	var snap: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--weather="):
			wanted = arg.substr(10)
		elif arg.begins_with("--weather-strength="):
			wanted_strength = clampf(arg.substr(19).to_float(), 0.0, 1.0)
		elif arg == "--weather-snap":
			snap = true
	if wanted == "":
		return
	weather.set_weather(wanted, wanted_strength, 0.0 if snap else DriveWeather.TRANSITION_TIME, snap)


func _on_pause_reset_road() -> void:
	reset_to_road()
	set_paused(false)


func _on_pause_restart() -> void:
	restart_at_start()
	set_paused(false)


func _on_pause_restore() -> void:
	world.props.reset_all()
	hud.show_toast(L10n.t("toast_restored"))


func reset_to_road() -> void:
	if drift != null:
		drift.bank_now()
	if speed_score != null:
		speed_score.bank_now()
	var was_damaged: bool = damage.damage_ratio() > 0.0
	var target: Transform3D = world.reset_transform(car.global_position)
	car.reset_to(target)
	damage.repair()
	if traffic != null:
		traffic.reset()
	camera_rig.snap()
	hud.show_toast(L10n.t("toast_repaired") if was_damaged else L10n.t("toast_reset"))
	AudioManager.play_ui()


func restart_at_start() -> void:
	if drift != null:
		drift.bank_now()
	if speed_score != null:
		speed_score.bank_now()
	car.reset_to(world.spawn_transform())
	damage.repair()
	if traffic != null:
		traffic.reset()
	camera_rig.snap()
	world.props.reset_all()
	hud.show_toast(L10n.t("toast_restart"))


func _on_damage_changed(health: float) -> void:
	hud.set_damage(health)


func _on_part_broken(part_id: String) -> void:
	var part_name: String = L10n.t("part_%s" % part_id)
	hud.show_toast(L10n.t("toast_part_lost") % part_name)
	AudioManager.play_sfx("metal", -8.0, _rng.randf_range(0.85, 1.1))


func _on_car_collided(strength: float, world_position: Vector3, kind: String) -> void:
	if drift != null:
		drift.on_collision(strength)
	if speed_score != null:
		speed_score.on_collision(strength)
	if strength < 140.0:
		return
	damage.apply_hit(strength, world_position, kind)
	var amount: float = clampf(strength / 4200.0, 0.07, 0.55)
	camera_rig.add_trauma(amount * 1.3)
	fx.burst(world_position + Vector3(0.0, 0.25, 0.0))
	if kind == "prop":
		var sound: String = "metal" if strength > 520.0 else "bump"
		AudioManager.play_sfx(sound, -10.0 + amount * 12.0, _rng.randf_range(0.9, 1.18))
	else:
		AudioManager.play_sfx("thud", -8.0 + amount * 12.0, _rng.randf_range(0.88, 1.1))


func _on_speed_banked(points: int, _best: int, _is_record: bool) -> void:
	hud.show_toast(L10n.t("toast_speed_banked") % points)


func _apply_tuning() -> void:
	if car == null:
		return
	car.set_tuning(Settings.tuning_engine, Settings.tuning_turbo)
	var model: CarModel = car.get_node_or_null("Model") as CarModel
	if model == null:
		return
	var paint_index: int = Settings.tuning_paint
	if paint_index >= 0 and paint_index < PAINT_OPTIONS.size():
		model.set_paint_color(Color(PAINT_OPTIONS[paint_index]))
	else:
		model.set_paint_color(Color("e0653f"))


func _on_tuning_step(kind: String) -> void:
	if kind == "paint":
		var next: int = Settings.tuning_paint + 1
		if next >= PAINT_OPTIONS.size():
			next = -1
		Settings.set_tuning(next, Settings.tuning_engine, Settings.tuning_turbo)
	elif kind == "engine":
		Settings.set_tuning(Settings.tuning_paint, (Settings.tuning_engine + 1) % 3, Settings.tuning_turbo)
	elif kind == "turbo":
		Settings.set_tuning(Settings.tuning_paint, Settings.tuning_engine, (Settings.tuning_turbo + 1) % 3)
	_apply_tuning()
	pause_menu.refresh_tuning()
	AudioManager.play_ui()


## Roadside service bay: rolling into a shop pad repairs the car.
func _check_service(delta: float) -> void:
	_service_cooldown = maxf(0.0, _service_cooldown - delta)
	if _service_cooldown > 0.0 or damage.health >= DriveDamage.MAX_HEALTH - 0.1:
		return
	if car.speed_kmh() > 8.0:
		return
	var info: Dictionary = world.infinite.nearest_road(car.global_position)
	var z: float = float(info["z"])
	var index: int = int(round((z - 420.0) / InfiniteLandmarkField.SERVICE_SPACING))
	var site: Dictionary = world.infinite.landmarks.service_point(index)
	var center: Vector3 = site["pos"] as Vector3
	if Vector2(car.global_position.x - center.x, car.global_position.z - center.z).length() < 7.0:
		damage.repair()
		_service_cooldown = 25.0
		hud.show_toast(L10n.t("toast_serviced"))
		AudioManager.play_ui()


func _on_drift_banked(points: int, best: int, is_record: bool) -> void:
	if is_record:
		hud.show_toast(L10n.t("toast_drift_record") % best)
	else:
		hud.show_toast(L10n.t("toast_drift_banked") % points)
