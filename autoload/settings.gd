extends Node
## Small persistent preference store for OPEN DRIVE.

signal changed

const PATH: String = "user://open_drive.cfg"

var muted: bool = false
var volume: float = 0.8
var camera_index: int = 0


func _ready() -> void:
	load_settings()


func load_settings() -> void:
	var config: ConfigFile = ConfigFile.new()
	if config.load(PATH) != OK:
		return
	muted = bool(config.get_value("audio", "muted", muted))
	volume = clampf(float(config.get_value("audio", "volume", volume)), 0.0, 1.0)
	camera_index = int(config.get_value("game", "camera_index", camera_index))


func save_settings() -> void:
	var config: ConfigFile = ConfigFile.new()
	config.set_value("audio", "muted", muted)
	config.set_value("audio", "volume", volume)
	config.set_value("game", "camera_index", camera_index)
	config.save(PATH)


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
