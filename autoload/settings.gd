@tool
extends Node
## Small persistent preference store for OPEN DRIVE.

signal changed

const PATH: String = "user://open_drive.cfg"

var muted: bool = false
var volume: float = 0.8
var camera_index: int = 0
var region_id: String = "vale_sereno"
var weather_preset: String = ""
var atmosphere_profile: String = ""
var car_style: String = "coupe"
var map_id: String = "open"
var best_drift: int = 0
var best_speed: int = 0
var trip_z: float = 0.0
var trip_km: float = 0.0
var stat_fines: int = 0
var stat_crashes: int = 0
var stat_top_kmh: int = 0
var challenges_done: String = ""
## Garage tuning: paint id, engine map (0 econ, 1 normal, 2 sport) and turbo
## level (0..2). Applied to the car and saved between sessions.
var tuning_paint: int = -1
var tuning_rim: int = 0
var tuning_engine: int = 1
var tuning_turbo: int = 1
var _world_dirty: bool = false


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	load_settings()


func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


func load_settings() -> void:
	var config: ConfigFile = ConfigFile.new()
	if config.load(PATH) != OK:
		return
	muted = bool(config.get_value("audio", "muted", muted))
	volume = clampf(float(config.get_value("audio", "volume", volume)), 0.0, 1.0)
	camera_index = int(config.get_value("game", "camera_index", camera_index))
	best_drift = int(config.get_value("game", "best_drift", best_drift))
	best_speed = int(config.get_value("game", "best_speed", best_speed))
	tuning_paint = int(config.get_value("tuning", "paint", tuning_paint))
	tuning_rim = clampi(int(config.get_value("tuning", "rim", tuning_rim)), 0, 2)
	tuning_engine = clampi(int(config.get_value("tuning", "engine", tuning_engine)), 0, 2)
	tuning_turbo = clampi(int(config.get_value("tuning", "turbo", tuning_turbo)), 0, 2)
	if not _is_headless():
		region_id = str(config.get_value("world", "region_id", region_id))
		weather_preset = str(config.get_value("world", "weather_preset", weather_preset))
		atmosphere_profile = str(config.get_value("world", "atmosphere_profile", atmosphere_profile))
		car_style = str(config.get_value("world", "car_style", car_style))
		map_id = DriveMap.resolve(str(config.get_value("world", "map_id", map_id)))
		trip_z = maxf(0.0, float(config.get_value("trip", "z", trip_z)))
		trip_km = maxf(0.0, float(config.get_value("trip", "km", trip_km)))
		stat_fines = maxi(0, int(config.get_value("stats", "fines", stat_fines)))
		stat_crashes = maxi(0, int(config.get_value("stats", "crashes", stat_crashes)))
		stat_top_kmh = maxi(0, int(config.get_value("stats", "top_kmh", stat_top_kmh)))
		challenges_done = str(config.get_value("stats", "challenges", challenges_done))


func save_settings() -> void:
	var config: ConfigFile = ConfigFile.new()
	config.load(PATH)
	config.set_value("audio", "muted", muted)
	config.set_value("audio", "volume", volume)
	config.set_value("game", "camera_index", camera_index)
	config.set_value("game", "best_drift", best_drift)
	config.set_value("game", "best_speed", best_speed)
	config.set_value("tuning", "paint", tuning_paint)
	config.set_value("tuning", "rim", tuning_rim)
	config.set_value("tuning", "engine", tuning_engine)
	config.set_value("tuning", "turbo", tuning_turbo)
	if _world_dirty or not _is_headless():
		config.set_value("world", "region_id", region_id)
		config.set_value("world", "weather_preset", weather_preset)
		config.set_value("world", "atmosphere_profile", atmosphere_profile)
		config.set_value("world", "car_style", car_style)
		config.set_value("world", "map_id", map_id)
		config.set_value("trip", "z", trip_z)
		config.set_value("trip", "km", trip_km)
		config.set_value("stats", "fines", stat_fines)
		config.set_value("stats", "crashes", stat_crashes)
		config.set_value("stats", "top_kmh", stat_top_kmh)
		config.set_value("stats", "challenges", challenges_done)
	config.save(PATH)


func set_best_drift(value: int) -> void:
	if value <= best_drift:
		return
	best_drift = value
	save_settings()
	changed.emit()


func set_muted(value: bool) -> void:
	if muted == value:
		return
	muted = value
	save_settings()
	changed.emit()


func set_volume(value: float) -> void:
	var clamped: float = clampf(value, 0.0, 1.0)
	if is_equal_approx(volume, clamped):
		return
	volume = clamped
	save_settings()
	changed.emit()


func set_camera_index(value: int) -> void:
	if camera_index == value:
		return
	camera_index = value
	save_settings()


func set_car_style(id: String) -> void:
	var wanted: String = id if CarModel.STYLES.has(id) else "coupe"
	if car_style == wanted:
		return
	car_style = wanted
	_world_dirty = true
	save_settings()
	changed.emit()


func set_best_speed(value: int) -> void:
	if value <= best_speed:
		return
	best_speed = value
	save_settings()


func set_tuning(paint: int, engine: int, turbo: int) -> void:
	var new_paint: int = paint
	var new_engine: int = clampi(engine, 0, 2)
	var new_turbo: int = clampi(turbo, 0, 2)
	if new_paint == tuning_paint and new_engine == tuning_engine and new_turbo == tuning_turbo:
		return
	tuning_paint = new_paint
	tuning_engine = new_engine
	tuning_turbo = new_turbo
	save_settings()
	changed.emit()


func set_world_choice(region: String, weather: String, atmosphere: String, map: String = "") -> void:
	var wanted_map: String = DriveMap.resolve(map) if map != "" else map_id
	if region_id == region and weather_preset == weather and atmosphere_profile == atmosphere and map_id == wanted_map:
		return
	region_id = region
	weather_preset = weather
	atmosphere_profile = atmosphere
	map_id = wanted_map
	_world_dirty = true
	save_settings()
	changed.emit()


func set_rim(value: int) -> void:
	tuning_rim = clampi(value, 0, 2)
	save_settings()
