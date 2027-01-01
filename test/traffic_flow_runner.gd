extends Node3D
## Headless flow check for traffic while the player drives fast: cars are always
## ahead in view, a recycled car re-enters beyond the camera far plane (820 m),
## the highway map really loads 14 cars on the wider road and the random
## traffic events (F1 / drift) change the cars and come back cleanly.
## Run: godot --headless --path . test/traffic_flow_runner.tscn

var failures: int = 0
var world: DriveWorld
var car: DriveCar
var traffic: DriveTraffic


func _ready() -> void:
	_check_director_schedule()
	await _build("open")
	await _run_open()
	_teardown()
	Settings.set_world_choice("vale_sereno", "clear", "golden", "highway")
	await _build("highway")
	await _run_highway()
	_teardown()
	Settings.set_world_choice("vale_sereno", "clear", "golden", "open")
	await _build("open")
	await _run_events()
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


func _wait(seconds: float) -> void:
	var frames: int = int(round(seconds * Engine.physics_ticks_per_second))
	for i: int in range(frames):
		await get_tree().physics_frame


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
	var kinds: Dictionary = {}
	for i: int in range(traffic.car_count):
		var kind: int = int(traffic.get("_cars")[i].get("kind"))
		kinds[kind] = int(kinds.get(kind, 0)) + 1
	_check("highway_vehicle_mix", int(kinds.get(DriveTraffic.KIND_TRUCK, 0)) >= 1 and int(kinds.get(DriveTraffic.KIND_VAN, 0)) >= 1, str(kinds))
	var oncoming: Array = traffic.get("_oncoming")
	var oncoming_visible: int = 0
	for entry: Dictionary in oncoming:
		if (entry["node"] as Node3D).visible:
			oncoming_visible += 1
	_check("oncoming_traffic", oncoming.size() >= 4 and oncoming_visible >= 2, "total=%d visible=%d" % [oncoming.size(), oncoming_visible])


func _check_director_schedule() -> void:
	var director: TrafficEventDirector = TrafficEventDirector.new(20261230)
	var step: float = 1.0 / 60.0
	var clock: float = 0.0
	var phase: String = "idle"
	var warning_at: float = 0.0
	var start_at: float = 0.0
	var events_seen: int = 0
	var first_warning_ok: bool = false
	var first_warning_seen: bool = false
	var warning_gap_ok: bool = true
	var durations_ok: bool = true
	var titles_ok: bool = true
	var ids_ok: bool = true
	while clock < 400.0:
		clock += step
		director.advance(step)
		if director.phase != phase:
			if director.phase == "warning":
				if not first_warning_seen:
					first_warning_seen = true
					first_warning_ok = clock >= 59.9 and clock <= 120.1
				warning_at = clock
				ids_ok = ids_ok and TrafficEventDirector.IDS.has(director.event_id)
				titles_ok = titles_ok and director.title() != ""
			elif director.phase == "active":
				start_at = clock
				warning_gap_ok = warning_gap_ok and absf((start_at - warning_at) - TrafficEventDirector.WARNING_TIME) < 0.05
			elif director.phase == "idle":
				var duration: float = clock - start_at
				durations_ok = durations_ok and duration >= TrafficEventDirector.DURATION_MIN - 0.05 and duration <= TrafficEventDirector.DURATION_MAX + 0.05
				events_seen += 1
			phase = director.phase
	_check("director_first_warning", first_warning_ok, "first warning within 60..120 s")
	_check("director_warning_lead", warning_gap_ok, "%.1f s before start" % TrafficEventDirector.WARNING_TIME)
	_check("director_event_duration", durations_ok and events_seen >= 2, "events=%d durations 18..25 s" % events_seen)
	_check("director_event_ids", ids_ok and titles_ok, "only known ids with titles")


func _road_coord(point: Vector3) -> Dictionary:
	var near: Dictionary = world.infinite.nearest_road(point)
	var pos: Vector3 = near["pos"] as Vector3
	var right: Vector3 = near["right"] as Vector3
	var rel: Vector3 = point - pos
	return {"lateral": rel.x * right.x + rel.z * right.z}


func _heading_error(index: int) -> float:
	var body: RigidBody3D = traffic.body_of(index)
	var forward: Vector3 = -body.global_transform.basis.z
	var tangent: Vector3 = world.infinite.road_point(traffic.progress_of(index))["tangent"] as Vector3
	return absf(wrapf(atan2(-forward.x, -forward.z) - atan2(-tangent.x, -tangent.z), -PI, PI))


func _run_events() -> void:
	traffic.events_enabled = false
	_check("event_idle", traffic.current_event == "" and traffic.event_title == "" and not traffic.event_warning and traffic.event_time_left == 0.0, "phase=%s" % traffic.event_phase)
	var changes: Array = []
	traffic.event_changed.connect(func(event_id: String, title: String, duration: float) -> void:
		changes.append([event_id, title, duration])
	)
	var shell: MeshInstance3D = traffic.body_of(0).get_node("Body") as MeshInstance3D
	var wing: MeshInstance3D = traffic.body_of(0).get_node("F1Wing") as MeshInstance3D
	var fx: CPUParticles3D = traffic.body_of(0).get_node("EventFX") as CPUParticles3D
	var base_mesh: Mesh = shell.mesh
	_check("event_fx_is_cpu", fx != null and fx is CPUParticles3D and not fx.emitting, "CPU particles for trail and smoke")

	traffic.force_event(TrafficEventDirector.F1, 9.0)
	_check("f1_api", traffic.current_event == "f1" and traffic.event_title == "TODO MUNDO DE F1" and traffic.event_time_left > 8.0, "title=%s left=%.1f" % [traffic.event_title, traffic.event_time_left])
	_check("f1_signal", changes.size() == 1 and str(changes[0][0]) == "f1" and str(changes[0][1]) == "TODO MUNDO DE F1" and float(changes[0][2]) == 9.0, str(changes))
	_check("f1_visual", shell.mesh != base_mesh and shell.scale != Vector3.ONE and wing.visible and fx.emitting and fx.visible, "livery+wing+trail")
	await _wait(5.0)
	var top_speed: float = 0.0
	for i: int in range(traffic.car_count):
		top_speed = maxf(top_speed, traffic.speed_of(i))
	_check("f1_fast_convoy", traffic.current_event == "f1" and top_speed > 14.5, "top speed=%.1f m/s" % top_speed)

	traffic.force_event(TrafficEventDirector.DRIFT, 9.0)
	var last: Array = changes[changes.size() - 1] as Array
	_check("drift_api", traffic.current_event == "drift" and traffic.event_title == "TODO MUNDO NO DRIFT" and str(last[0]) == "drift", "title=%s" % traffic.event_title)
	_check("drift_visual", shell.mesh == base_mesh and not wing.visible and fx.emitting and fx.visible, "f1 kit off and smoke on")
	var max_angle: float = 0.0
	var corridor_ok: bool = true
	for step: int in range(45):
		await get_tree().physics_frame
		for i: int in range(traffic.car_count):
			max_angle = maxf(max_angle, _heading_error(i))
			var pos: Vector3 = traffic.body_of(i).global_position
			var lateral: float = absf(float(_road_coord(pos)["lateral"]))
			if lateral + 0.87 >= InfiniteRoadField.ROAD_HALF or absf(lateral - DriveTraffic.LANE_OFFSET) > 0.6:
				corridor_ok = false
	_check("drift_angles", traffic.current_event == "drift" and max_angle > 0.1, "max heading offset=%.2f rad" % max_angle)
	_check("drift_keeps_trajectory", corridor_ok, "cars stay in lane corridor")

	traffic.cancel_event()
	last = changes[changes.size() - 1] as Array
	_check("event_cancel", traffic.current_event == "" and traffic.event_title == "" and traffic.event_time_left == 0.0 and not traffic.event_warning, "phase=%s" % traffic.event_phase)
	_check("cancel_signal", changes.size() == 4 and str(last[0]) == "", str(last))
	_check("event_visual_restored", shell.mesh == base_mesh and not wing.visible and not fx.emitting and not fx.visible, "stock look back")
	await _wait(1.0)
	var straight_ok: bool = true
	for i: int in range(traffic.car_count):
		straight_ok = straight_ok and _heading_error(i) < 0.06
	_check("drift_straightens", straight_ok, "cars aligned with the road again")

	traffic.force_event(TrafficEventDirector.F1, 0.3)
	await _wait(0.8)
	_check("event_expires", traffic.current_event == "" and traffic.event_time_left == 0.0, "phase=%s" % traffic.event_phase)
	traffic.force_event("unknown")
	_check("event_unknown_ignored", traffic.current_event == "", "event=%s" % traffic.current_event)
