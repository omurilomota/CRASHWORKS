extends Node3D
## Headless flow check for traffic while the player drives fast: cars are always
## ahead in view, a recycled car re-enters beyond the camera far plane (820 m)
## and the highway map really loads 14 cars on the wider road.
## Run: godot --headless --path . test/traffic_flow_runner.tscn

var failures: int = 0
var world: DriveWorld
var car: DriveCar
var traffic: DriveTraffic


func _ready() -> void:
	await _build("open")
	await _run_open()
	_teardown()
	Settings.set_world_choice("vale_sereno", "clear", "golden", "highway")
	await _build("highway")
	await _run_highway()
	Settings.set_world_choice("vale_sereno", "clear", "golden", "open")
	print("TRAFFIC_FLOW_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _build(map_id: String) -> void:
	Settings.set_world_choice("vale_sereno", "clear", "golden", map_id)
	world = DriveWorld.new()
	add_child(world)
	await get_tree().physics_frame
	await get_tree().physics_frame
	car = (load("res://scenes/car.tscn") as PackedScene).instantiate() as DriveCar
	add_child(car)
	car.surface_provider = Callable(world, "surface_for")
	car.reset_to(world.spawn_transform())
	car.freeze = true
	traffic = DriveTraffic.new()
	add_child(traffic)
	traffic.setup(world, car)


func _teardown() -> void:
	if traffic != null:
		traffic.queue_free()
	if car != null:
		car.queue_free()
	if world != null:
		world.queue_free()


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _advance_player(z: float) -> void:
	var point: Dictionary = world.infinite.road_point(z)
	var pos: Vector3 = point["pos"] as Vector3
	car.global_transform = Transform3D(Basis.IDENTITY, pos + Vector3(0.0, 1.2, 0.0))


func _player_z() -> float:
	return float(world.infinite.nearest_road(car.global_position)["z"])


func _run_open() -> void:
	var min_ahead: int = 999
	var jumps_ok: bool = true
	var worst_jump: float = INF
	var previous: Array[float] = []
	for i: int in range(traffic.car_count):
		previous.append(traffic.progress_of(i))
	var z: float = _player_z()
	# Drive at 25 m/s (90 km/h) for 12 s.
	for step: int in range(24):
		z += 12.5
		_advance_player(z)
		car.linear_velocity = Vector3(0.0, 0.0, 25.0)
		for f: int in range(30):
			await get_tree().physics_frame
		var pz: float = _player_z()
		var ahead: int = 0
		for i: int in range(traffic.car_count):
			var prog: float = traffic.progress_of(i)
			if prog > pz + 10.0 and prog < pz + 700.0:
				ahead += 1
			if prog - previous[i] > 200.0:
				var jump: float = prog - pz
				worst_jump = minf(worst_jump, jump)
				if jump < 400.0:
					jumps_ok = false
			previous[i] = prog
		if step >= 2:
			min_ahead = mini(min_ahead, ahead)
	_check("traffic_stays_ahead", min_ahead >= 1, "min ahead=%d" % min_ahead)
	_check("reentry_far_ahead", jumps_ok and worst_jump < INF and worst_jump > 400.0, "closest re-entry=%.0f m ahead (fade starts there)" % worst_jump)


func _run_highway() -> void:
	_check("highway_map_active", world.infinite.map_id == "highway", "map=%s" % world.infinite.map_id)
	_check("highway_width", is_equal_approx(InfiniteRoadField.ROAD_HALF, 6.4), "half=%.1f" % InfiniteRoadField.ROAD_HALF)
	_check("highway_cars", traffic.car_count == 14, "cars=%d" % traffic.car_count)
	var lanes: Dictionary = {}
	for i: int in range(traffic.car_count):
		var pos: Vector3 = traffic.body_of(i).global_position
		var lateral: float = snappedf(world.infinite.road.lateral(pos.x, pos.z), 0.5)
		lanes[lateral] = int(lanes.get(lateral, 0)) + 1
	_check("highway_two_lanes", lanes.size() >= 2, str(lanes))
