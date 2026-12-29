extends Node3D
## Headless checks for ambient traffic: cars spawn in the loop's right-hand
## lane on the asphalt, drive forward, hold the corridor, yield to a player
## parked in their lane, resume once the lane clears and reset cleanly.
## Run: godot --headless --path . test/traffic_runner.tscn

const LOOP_ROAD: int = 0
const CAR_HALF_WIDTH: float = 0.87
const CAR_HALF_LENGTH: float = 1.93

var failures: int = 0
var world: DriveWorld
var car: DriveCar
var traffic: DriveTraffic
var loop_centers: Array[Vector3] = []
var loop_rights: Array[Vector3] = []
var loop_arcs: PackedFloat32Array = PackedFloat32Array()
var loop_length: float = 0.0
var wrap_length: float = 0.0
var spawn_positions: Array[Vector3] = []


func _ready() -> void:
	world = DriveWorld.new()
	add_child(world)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var road: Dictionary = world.network.roads[LOOP_ROAD]
	loop_centers = road["centers"]
	loop_rights = road["rights"]
	loop_arcs = road["arcs"]
	var n: int = loop_centers.size()
	wrap_length = loop_centers[0].distance_to(loop_centers[n - 1])
	loop_length = float(loop_arcs[n - 1]) + wrap_length
	var car_scene: PackedScene = load("res://scenes/car.tscn") as PackedScene
	car = car_scene.instantiate() as DriveCar
	add_child(car)
	car.surface_provider = Callable(world, "surface_for")
	car.reset_to(world.spawn_transform())
	traffic = DriveTraffic.new()
	traffic.name = "Traffic"
	add_child(traffic)
	traffic.setup(world, car, 4)
	for i: int in range(traffic.car_count):
		spawn_positions.append(traffic.body_of(i).global_position)
	await _wait(0.6)
	await _run()
	print("TRAFFIC_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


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


func _ahead(from: float, to: float) -> float:
	return fposmod(to - from, loop_length)


## Closest point on the loop to `point`, measured on the centreline polyline.
func _project(point: Vector3) -> Dictionary:
	var n: int = loop_centers.size()
	var best: int = 0
	var best_d2: float = INF
	for i: int in range(n):
		var c: Vector3 = loop_centers[i]
		var dx: float = c.x - point.x
		var dz: float = c.z - point.z
		var d2: float = dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best = i
	var result: Dictionary = {"s": 0.0, "dist": 999.0, "lateral": 0.0, "y": 0.0}
	for offset: int in range(-1, 1):
		var a_index: int = posmod(best + offset, n)
		var b_index: int = (a_index + 1) % n
		var a: Vector3 = loop_centers[a_index]
		var b: Vector3 = loop_centers[b_index]
		var abx: float = b.x - a.x
		var abz: float = b.z - a.z
		var len2: float = abx * abx + abz * abz
		if len2 < 0.0001:
			continue
		var t: float = clampf(((point.x - a.x) * abx + (point.z - a.z) * abz) / len2, 0.0, 1.0)
		var q: Vector3 = a.lerp(b, t)
		var rel: Vector2 = Vector2(point.x - q.x, point.z - q.z)
		var dist: float = rel.length()
		if dist >= float(result["dist"]):
			continue
		var right: Vector3 = loop_rights[a_index].lerp(loop_rights[b_index], t).normalized()
		var seg_len: float = (loop_arcs[b_index] - loop_arcs[a_index]) if b_index > a_index else wrap_length
		result["s"] = fposmod(float(loop_arcs[a_index]) + seg_len * t, loop_length)
		result["dist"] = dist
		result["lateral"] = rel.dot(Vector2(right.x, right.z))
		result["y"] = q.y
	return result


func _lane_error(point: Vector3) -> float:
	return absf(absf(float(_project(point)["lateral"])) - DriveTraffic.LANE_OFFSET)


func _on_loop(point: Vector3) -> bool:
	var near: Dictionary = world.network.nearest(point.x, point.z)
	return bool(near["valid"]) and int(world.network.sample_road[int(near["index"])]) == LOOP_ROAD


func _all_finite(point: Vector3) -> bool:
	return is_finite(point.x) and is_finite(point.y) and is_finite(point.z)


func _run() -> void:
	var half_width: float = float(world.network.roads[LOOP_ROAD]["width"]) * 0.5
	_check("car_count", traffic.car_count == 4, "count=%d" % traffic.car_count)

	# Spawn: every car sits in the right-hand lane, on the asphalt, clear of the player.
	var starts: Array[float] = []
	var worst_lane_error: float = 0.0
	var footprint_inside: bool = true
	var deck_height_error: float = 0.0
	var on_loop: bool = true
	var clear_of_player: bool = true
	var player_s: float = float(_project(car.global_position)["s"])
	var min_spacing: float = INF
	for i: int in range(traffic.car_count):
		var body: RigidBody3D = traffic.body_of(i)
		var pos: Vector3 = body.global_position
		var coord: Dictionary = _project(pos)
		var s: float = float(coord["s"])
		starts.append(s)
		worst_lane_error = maxf(worst_lane_error, _lane_error(pos))
		if absf(float(coord["lateral"])) + CAR_HALF_WIDTH > half_width:
			footprint_inside = false
		deck_height_error = maxf(deck_height_error, absf(pos.y - (float(coord["y"]) + RoadNetwork.DECK_Y + DriveTraffic.RIDE_HEIGHT)))
		on_loop = on_loop and _on_loop(pos)
		clear_of_player = clear_of_player and _ahead(player_s, s) > 25.0 and _ahead(s, player_s) > 25.0
		for j: int in range(i):
			var gap: float = minf(_ahead(starts[j], s), _ahead(s, starts[j]))
			min_spacing = minf(min_spacing, gap)
	_check("spawn_in_lane", worst_lane_error < 0.08, "max lane error=%.3f m, lane=%.1f m" % [worst_lane_error, DriveTraffic.LANE_OFFSET])
	_check("spawn_on_asphalt", footprint_inside and on_loop, "footprint inside half-width %.2f m" % half_width)
	_check("spawn_on_deck", deck_height_error < 0.03, "max height error=%.3f m" % deck_height_error)
	_check("spawn_clear_of_player", clear_of_player, "all cars > 25 m from player")
	_check("spawn_spread", min_spacing > 100.0, "min spacing=%.1f m" % min_spacing)
	var meta_kind: String = str(traffic.body_of(0).get_meta("kind", ""))
	_check("body_kind_meta", meta_kind == "traffic", "kind=%s" % meta_kind)

	# 5 s in: every car has driven forward at a sane cruising speed.
	await _wait(5.0)
	var moved_min: float = INF
	var speed_min: float = INF
	var speed_max: float = 0.0
	var lane_drift: float = 0.0
	for i: int in range(traffic.car_count):
		var pos: Vector3 = traffic.body_of(i).global_position
		moved_min = minf(moved_min, _ahead(starts[i], float(_project(pos)["s"])))
		lane_drift = maxf(lane_drift, _lane_error(pos))
		speed_min = minf(speed_min, traffic.speed_of(i))
		speed_max = maxf(speed_max, traffic.speed_of(i))
	_check("cars_move_forward", moved_min > 22.0, "min advance=%.1f m in 5 s" % moved_min)
	_check("cruise_speed", speed_min > 7.5 and speed_max < 12.5, "%.1f..%.1f m/s (%.0f..%.0f km/h)" % [speed_min, speed_max, speed_min * 3.6, speed_max * 3.6])
	_check("lane_held_while_cruising", lane_drift < 0.15, "max drift=%.3f m" % lane_drift)

	# 10 s in: still on the loop, still in the corridor, still spaced apart.
	await _wait(5.0)
	var corridor_ok: bool = true
	var finite_ok: bool = true
	var spacing_ok: bool = true
	var progresses: Array[float] = []
	for i: int in range(traffic.car_count):
		var pos: Vector3 = traffic.body_of(i).global_position
		finite_ok = finite_ok and _all_finite(pos) and _all_finite(traffic.body_of(i).global_transform.basis.z)
		corridor_ok = corridor_ok and _on_loop(pos) and absf(float(_project(pos)["lateral"])) + CAR_HALF_WIDTH < half_width and _lane_error(pos) < 0.15
		progresses.append(float(_project(pos)["s"]))
	for i: int in range(traffic.car_count):
		for j: int in range(i):
			var gap: float = minf(_ahead(progresses[j], progresses[i]), _ahead(progresses[i], progresses[j]))
			spacing_ok = spacing_ok and gap > 6.0
	_check("stays_on_loop_10s", corridor_ok, "all %d cars inside the lane corridor" % traffic.car_count)
	_check("keeps_spacing", spacing_ok, "no car within 6 m of another")
	_check("positions_finite", finite_ok, "no NaN in positions or bases")

	# A parked player in the lane stops the car behind without being bumped.
	var target: int = 0
	var target_s: float = float(_project(traffic.body_of(target).global_position)["s"])
	car.reset_to(traffic.lane_transform(target_s + 20.0))
	await _wait(0.4)
	var min_gap: float = INF
	var stopped_after: float = -1.0
	var elapsed: float = 0.0
	while elapsed < 7.0:
		await _wait(0.1)
		elapsed += 0.1
		var coord: Dictionary = _project(traffic.body_of(target).global_position)
		var player_coord: Dictionary = _project(car.global_position)
		var gap: float = _ahead(float(coord["s"]), float(player_coord["s"]))
		min_gap = minf(min_gap, gap)
		if stopped_after < 0.0 and traffic.speed_of(target) < 0.4 and gap < 12.0:
			stopped_after = elapsed
	_check("blocked_car_slows", stopped_after > 0.0, "stopped after %.1f s at %.1f m behind player" % [stopped_after, min_gap])
	_check("blocked_car_holds_gap", min_gap > CAR_HALF_LENGTH * 2.0 + 0.5, "min center gap=%.1f m" % min_gap)
	_check("blocked_car_not_creeping", traffic.speed_of(target) < 1.0, "speed=%.2f m/s" % traffic.speed_of(target))
	_check("no_contact_with_player", traffic.collision_count == 0, "collisions=%d" % traffic.collision_count)

	# Player drives off: the queue clears and the car resumes.
	var resume_from: float = float(_project(traffic.body_of(target).global_position)["s"])
	car.reset_to(world.spawn_transform())
	await _wait(3.0)
	var resumed_speed: float = traffic.speed_of(target)
	var resume_advance: float = _ahead(resume_from, float(_project(traffic.body_of(target).global_position)["s"]))
	_check("resumes_when_clear", resumed_speed > 4.0, "speed=%.1f m/s" % resumed_speed)
	_check("resumes_forward", resume_advance > 8.0, "advance=%.1f m in 3 s" % resume_advance)

	# Collision counter follows the player's own collision report.
	var hit_position: Vector3 = traffic.body_of(2).global_position
	car.collided.emit(240.0, hit_position, "traffic")
	car.collided.emit(240.0, hit_position, "road")
	_check("collision_counter", traffic.collision_count == 1, "count=%d after traffic + road report" % traffic.collision_count)

	# reset(): everyone back on their spawn point, stopped, and moving again after.
	for i: int in range(traffic.car_count):
		traffic.body_of(i).global_position += Vector3(30.0, 0.0, 0.0)
	await _wait(0.5)
	traffic.reset()
	var worst_reset: float = 0.0
	var stopped_all: bool = true
	for i: int in range(traffic.car_count):
		worst_reset = maxf(worst_reset, traffic.body_of(i).global_position.distance_to(spawn_positions[i]))
		stopped_all = stopped_all and traffic.speed_of(i) == 0.0
	_check("reset_restores_positions", worst_reset < 0.05, "max offset=%.3f m" % worst_reset)
	_check("reset_restores_speed", stopped_all and traffic.collision_count == 0, "speeds=0 collisions=0")
	await _wait(1.0)
	var moving_again: bool = true
	for i: int in range(traffic.car_count):
		moving_again = moving_again and traffic.speed_of(i) > 1.5 and _lane_error(traffic.body_of(i).global_position) < 0.15
	_check("restarts_after_reset", moving_again, "all cars accelerating in lane")
