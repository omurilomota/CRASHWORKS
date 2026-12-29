class_name Configurator
extends RefCounted
## Launch/setup editor with executable commands and local JSON presets.

const ConfiguratorCommand = preload("res://scripts/configurator_command.gd")
const PRESET_PATH: String = "user://crashworks_presets.json"
var preset_path: String = PRESET_PATH
const SNAP_STEP: float = 0.5
const ROTATION_STEP: float = 15.0
const PLAYER_CAP: int = 8

var controller: Node
var world_ref: Node
var history: Array[ConfiguratorCommand] = []
var redo_history: Array[ConfiguratorCommand] = []
var selected_uid: int = -1
var last_random_seed: int = 0


func setup(p_controller: Node, p_world: Node) -> void:
	controller = p_controller
	world_ref = p_world


func snap(value: float, step: float = SNAP_STEP) -> float:
	return snappedf(value, maxf(0.01, step))


func kmh_to_power(kmh: float, spec_power: float = 1.0, power_level: int = 0) -> float:
	var safe_kmh: float = maxf(0.0, kmh)
	var multiplier: float = maxf(0.01, spec_power * (1.0 + float(power_level) * 0.08))
	return clampf((safe_kmh / 3.6 / multiplier - 12.0) / 30.0, 0.0, 1.0)


func power_to_kmh(power_value: float, spec_power: float = 1.0, power_level: int = 0) -> float:
	var multiplier: float = maxf(0.01, spec_power * (1.0 + float(power_level) * 0.08))
	# Keep this formula identical to LabWorld.begin_run(). The inverse is
	# exact only inside the physical launch range; outside it is clamped.
	return (12.0 + 30.0 * clampf(power_value, 0.0, 1.0)) * multiplier * 3.6


func current_spec_power() -> float:
	if world_ref == null or world_ref.get("vehicle") == null:
		return 1.0
	var vehicle: Node = world_ref.get("vehicle") as Node
	var spec: Dictionary = vehicle.get("spec")
	return float(spec.get("power", 1.0))


func set_launch_kmh(kmh: float) -> void:
	var power_value: float = kmh_to_power(kmh, current_spec_power(), GameState.get_upgrade_level("power"))
	controller.set("power", power_value)
	controller.set("power_locked", true)


func get_launch_kmh() -> float:
	return power_to_kmh(float(controller.get("power")), current_spec_power(), GameState.get_upgrade_level("power"))


func _execute(command: ConfiguratorCommand) -> void:
	command.execute()
	history.append(command)
	redo_history.clear()


func undo() -> bool:
	if history.is_empty():
		return false
	var command: ConfiguratorCommand = history.pop_back()
	command.undo()
	redo_history.append(command)
	selected_uid = -1
	world_ref.call("hide_obstacle_selection")
	return true


func redo() -> bool:
	if redo_history.is_empty():
		return false
	var command: ConfiguratorCommand = redo_history.pop_back()
	command.execute()
	history.append(command)
	return true


func select_uid(uid: int) -> void:
	var obstacle: Obstacle = world_ref.call("find_config_obstacle", uid) as Obstacle
	selected_uid = uid if obstacle != null else -1
	if obstacle != null:
		world_ref.call("show_obstacle_selection", obstacle)
	else:
		world_ref.call("hide_obstacle_selection")


func selected_obstacle() -> Obstacle:
	return world_ref.call("find_config_obstacle", selected_uid) as Obstacle


func place(kind: String, at: Vector3 = Vector3(999999.0, 0.0, 999999.0), rotation_degrees: float = 0.0) -> Obstacle:
	if int(world_ref.get("placeable_count")) >= PLAYER_CAP:
		return null
	if at.x > 10000.0:
		var index: int = int(world_ref.get("next_obstacle_id"))
		at = Vector3(-2.5 + float(index % 3) * 2.5, 0.0, -2.0 - float(index) * 2.7)
	at = Vector3(snap(at.x), 0.0, snap(at.z))
	var uid: int = int(world_ref.call("reserve_config_uid"))
	var execute: Callable = Callable(world_ref, "place_obstacle_at").bind(kind, at, rotation_degrees, uid)
	var undo_callback: Callable = Callable(world_ref, "delete_obstacle_by_uid").bind(uid)
	_execute(ConfiguratorCommand.new("place_" + kind, execute, undo_callback))
	var obstacle: Obstacle = world_ref.call("find_config_obstacle", uid) as Obstacle
	select_uid(uid)
	return obstacle


func move_selected(at: Vector3, before_position: Vector3 = Vector3(999999.0, 0.0, 999999.0)) -> void:
	var obstacle: Obstacle = selected_obstacle()
	if obstacle == null:
		return
	var before: Vector3 = obstacle.position if before_position.x > 10000.0 else before_position
	var after: Vector3 = Vector3(snap(at.x), 0.0, snap(at.z))
	var uid: int = selected_uid
	var execute: Callable = Callable(world_ref, "move_obstacle_by_uid").bind(uid, after)
	var undo_callback: Callable = Callable(world_ref, "move_obstacle_by_uid").bind(uid, before)
	_execute(ConfiguratorCommand.new("move", execute, undo_callback))
	world_ref.call("show_obstacle_selection", obstacle)


func rotate_selected(delta_degrees: float = ROTATION_STEP) -> void:
	var obstacle: Obstacle = selected_obstacle()
	if obstacle == null:
		return
	var before: float = rad_to_deg(obstacle.rotation.y)
	var after: float = before + delta_degrees
	var uid: int = selected_uid
	_execute(ConfiguratorCommand.new("rotate", Callable(world_ref, "rotate_obstacle_by_uid").bind(uid, after), Callable(world_ref, "rotate_obstacle_by_uid").bind(uid, before)))
	world_ref.call("show_obstacle_selection", obstacle)


func duplicate_selected() -> Obstacle:
	var obstacle: Obstacle = selected_obstacle()
	if obstacle == null or int(world_ref.get("placeable_count")) >= PLAYER_CAP:
		return null
	var data: Dictionary = world_ref.call("obstacle_snapshot", obstacle)
	var uid: int = int(world_ref.call("reserve_config_uid"))
	var at: Vector3 = Vector3(snap(obstacle.position.x + SNAP_STEP), 0.0, snap(obstacle.position.z + SNAP_STEP))
	var execute: Callable = Callable(world_ref, "place_obstacle_at").bind(str(data["kind"]), at, float(data["rot"]), uid)
	var undo_callback: Callable = Callable(world_ref, "delete_obstacle_by_uid").bind(uid)
	_execute(ConfiguratorCommand.new("duplicate", execute, undo_callback))
	var duplicate: Obstacle = world_ref.call("find_config_obstacle", uid) as Obstacle
	select_uid(uid)
	return duplicate


func delete_selected() -> bool:
	var obstacle: Obstacle = selected_obstacle()
	if obstacle == null:
		return false
	var data: Dictionary = world_ref.call("obstacle_snapshot", obstacle)
	var uid: int = selected_uid
	var execute: Callable = Callable(world_ref, "delete_obstacle_by_uid").bind(uid)
	var undo_callback: Callable = Callable(self, "_restore_snapshots").bind([data])
	_execute(ConfiguratorCommand.new("delete", execute, undo_callback))
	selected_uid = -1
	return true


func clear() -> void:
	var snapshots: Array = []
	for obstacle: Obstacle in world_ref.call("get_player_obstacles"):
		snapshots.append(world_ref.call("obstacle_snapshot", obstacle))
	if snapshots.is_empty():
		return
	_execute(ConfiguratorCommand.new("clear", Callable(world_ref, "clear_placeable_obstacles"), Callable(self, "_restore_snapshots").bind(snapshots)))
	selected_uid = -1


func _restore_snapshots(snapshots: Array) -> void:
	for value: Variant in snapshots:
		if typeof(value) == TYPE_DICTIONARY:
			var data: Dictionary = value
			world_ref.call("restore_obstacle_snapshot", data, int(data.get("uid", -1)))


func _randomize_execute(seed_value: int) -> void:
	world_ref.call("clear_placeable_obstacles")
	world_ref.call("set_run_seed", seed_value)
	last_random_seed = seed_value
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var kinds: Array[String] = ["bricks", "ramp", "concrete", "boxes", "barrel"]
	var count: int = rng.randi_range(3, 8)
	for i: int in range(count):
		var uid: int = int(world_ref.call("reserve_config_uid"))
		var at: Vector3 = Vector3(snap(rng.randf_range(-4.0, 4.0)), 0.0, snap(rng.randf_range(-16.0, 5.0)))
		world_ref.call("place_obstacle_at", kinds[rng.randi_range(0, kinds.size() - 1)], at, float(rng.randi_range(0, 23)) * ROTATION_STEP, uid)
	controller.set("launch_angle", rng.randf_range(-10.0, 35.0))
	controller.set("launch_offset", snap(rng.randf_range(-4.0, 4.0)))
	world_ref.call("set_launch_config", float(controller.get("launch_angle")), float(controller.get("launch_offset")))


func randomize(seed_value: int = 0) -> void:
	var actual_seed: int = seed_value if seed_value != 0 else int(Time.get_unix_time_from_system())
	var snapshots: Array = []
	for obstacle: Obstacle in world_ref.call("get_player_obstacles"):
		snapshots.append(world_ref.call("obstacle_snapshot", obstacle))
	var old_angle: float = float(controller.get("launch_angle"))
	var old_offset: float = float(controller.get("launch_offset"))
	var old_seed: int = int(world_ref.get("run_seed"))
	var execute: Callable = Callable(self, "_randomize_execute").bind(actual_seed)
	var undo_callback: Callable = Callable(self, "_undo_randomize").bind(snapshots, old_angle, old_offset, old_seed)
	_execute(ConfiguratorCommand.new("randomize", execute, undo_callback))


func _undo_randomize(snapshots: Array, angle: float, offset: float, seed_value: int) -> void:
	world_ref.call("clear_placeable_obstacles")
	_restore_snapshots(snapshots)
	controller.set("launch_angle", angle)
	controller.set("launch_offset", offset)
	world_ref.set("run_seed", seed_value)
	world_ref.call("set_launch_config", angle, offset)


func capture_preset(preset_name: String) -> Dictionary:
	var obstacle_data: Array = []
	for obstacle: Obstacle in world_ref.call("get_player_obstacles"):
		obstacle_data.append(world_ref.call("obstacle_snapshot", obstacle))
	return {
		"version": 1,
		"name": preset_name,
		"vehicle": GameState.selected_vehicle,
		"angle": float(controller.get("launch_angle")),
		"offset": float(controller.get("launch_offset")),
		"power_kmh": get_launch_kmh(),
		"ejector": GameState.ejector_enabled,
		"obstacles": obstacle_data,
	}


func _read_presets() -> Array:
	if not FileAccess.file_exists(preset_path):
		return []
	var file: FileAccess = FileAccess.open(preset_path, FileAccess.READ)
	if file == null:
		return []
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) == TYPE_ARRAY:
		return parsed as Array
	if typeof(parsed) == TYPE_DICTIONARY:
		var data: Dictionary = parsed
		var values: Variant = data.get("presets", [])
		if typeof(values) == TYPE_ARRAY:
			return values as Array
	return []


func _write_presets(presets: Array) -> bool:
	var file: FileAccess = FileAccess.open(preset_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"version": 1, "presets": presets}, "\t"))
	file.close()
	return true


func save_preset(preset_name: String) -> bool:
	if preset_name.strip_edges().is_empty():
		return false
	var presets: Array = _read_presets()
	var preset: Dictionary = capture_preset(preset_name)
	var replaced: bool = false
	for i: int in range(presets.size()):
		if typeof(presets[i]) == TYPE_DICTIONARY and str((presets[i] as Dictionary).get("name", "")) == preset_name:
			presets[i] = preset
			replaced = true
			break
	if not replaced:
		presets.append(preset)
	return _write_presets(presets)


func load_preset(preset_name: String) -> bool:
	for value: Variant in _read_presets():
		if typeof(value) != TYPE_DICTIONARY:
			continue
		var preset: Dictionary = value
		if str(preset.get("name", "")) != preset_name:
			continue
		GameState.select_vehicle(clampi(int(preset.get("vehicle", 0)), 0, 2))
		controller.set("launch_angle", float(preset.get("angle", 0.0)))
		controller.set("launch_offset", float(preset.get("offset", 0.0)))
		set_launch_kmh(float(preset.get("power_kmh", 0.0)))
		GameState.ejector_enabled = bool(preset.get("ejector", false))
		world_ref.call("clear_placeable_obstacles")
		var obstacles: Variant = preset.get("obstacles", [])
		if typeof(obstacles) == TYPE_ARRAY:
			_restore_snapshots(obstacles as Array)
		world_ref.call("set_launch_config", float(controller.get("launch_angle")), float(controller.get("launch_offset")))
		return true
	return false


func preset_json(preset_name: String) -> String:
	return JSON.stringify(capture_preset(preset_name), "\t")


func get_state() -> Dictionary:
	return {
		"launch_kmh": get_launch_kmh(),
		"selected_uid": selected_uid,
		"player_count": int(world_ref.get("placeable_count")),
		"undo_count": history.size(),
		"redo_count": redo_history.size(),
		"last_random_seed": last_random_seed,
	}
