extends CanvasLayer
## F3 telemetry for the driving sandbox.

var label: Label
var overlay_visible: bool = false
var _timer: float = 0.0
var _car: DriveCar
var _world: DriveWorld
var _weather: DriveWeather
var _camera_mode: String = ""


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	label = Label.new()
	label.position = Vector2(16.0, 64.0)
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	visible = false


func bind(car: DriveCar, world: DriveWorld) -> void:
	_car = car
	_world = world


func bind_weather(weather: DriveWeather) -> void:
	_weather = weather


func set_camera_mode(mode: String) -> void:
	_camera_mode = mode


func toggle() -> void:
	overlay_visible = not overlay_visible
	visible = overlay_visible


func _input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		if (event as InputEventKey).keycode == KEY_F3:
			toggle()


func _process(delta: float) -> void:
	if not overlay_visible:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.25
	var fps: float = Engine.get_frames_per_second()
	var physics_ms: float = float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	var process_ms: float = float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0
	var draw_calls: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var objects: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var bodies: int = int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS))
	var lines: Array[String] = [
		"OPEN DRIVE  F3 debug",
		"FPS %d   frame %.1f ms   physics %.2f ms" % [int(fps), process_ms, physics_ms],
		"draw calls %d   objects %d   active bodies %d" % [draw_calls, objects, bodies],
	]
	if _car != null and is_instance_valid(_car):
		lines.append("speed %.1f km/h   rpm %.2f   slip %.1f deg   airborne %.2f s" % [_car.speed_kmh(), _car.rpm_ratio, rad_to_deg(_car.slip_angle), _car.airborne_time])
		lines.append("pos %.1f, %.1f, %.1f   camera %s   grounded %d/4" % [_car.global_position.x, _car.global_position.y, _car.global_position.z, _camera_mode, _car.grounded_count])
	if _world != null and is_instance_valid(_world):
		lines.append("puddles %d   props %d" % [_world.puddles.size(), _world.props.dynamic_props.size() if _world.props != null else 0])
	if _weather != null and is_instance_valid(_weather):
		var surface: String = _car.wheel_surface[2] if _car != null and is_instance_valid(_car) and _car.grounded_count > 0 else "-"
		lines.append("weather %s   rain %.2f   snow %.2f   surface %s" % [_weather.preset, _weather.rain_level, _weather.snow_level, surface])
	label.text = "\n".join(lines)
