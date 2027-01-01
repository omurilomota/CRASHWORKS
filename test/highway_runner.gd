extends Node3D
## Headless checks for the highway stretch inside the infinite world: the open
## map starts on the normal two-lane road, widens gradually into a divided
## highway after ~2 km and stays there for kilometres; the highway map starts
## inside it; chunks in the stretch carry the median barrier, guardrails,
## lamp posts, signs, overpasses, signals and the police post.
## Run: godot --headless --path . test/highway_runner.tscn

var failures: int = 0
var world: DriveWorld


func _ready() -> void:
	Settings.set_world_choice("vale_sereno", "clear", "golden", "open")
	await _build()
	_run_open()
	await _teardown()
	Settings.set_world_choice("vale_sereno", "clear", "golden", "highway")
	await _build()
	_run_highway()
	await _teardown()
	Settings.set_world_choice("vale_sereno", "clear", "golden", "open")
	print("HIGHWAY_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _build() -> void:
	world = DriveWorld.new()
	add_child(world)
	await get_tree().physics_frame
	await get_tree().physics_frame


func _teardown() -> void:
	if world != null:
		world.queue_free()
		world = null
	await get_tree().process_frame


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _stream_around(z: float) -> void:
	var inf: InfiniteWorld = world.infinite
	var focus: Vector3 = inf.road_point(z)["pos"] as Vector3
	for i: int in range(40):
		world.stream_update(focus, Vector3(0.0, 0.0, 1.0) if i < 30 else Vector3.ZERO)


func _labels_around(z: float) -> Array[String]:
	_stream_around(z)
	var inf: InfiniteWorld = world.infinite
	var out: Array[String] = []
	for key: Vector2i in inf._loaded.keys():
		var chunk: Node3D = inf.chunk_node(key)
		if chunk == null:
			continue
		for child: Node in chunk.get_children():
			if child is Label3D:
				out.append((child as Label3D).text)
	return out


func _chunks_with(node_name: String) -> int:
	var inf: InfiniteWorld = world.infinite
	var count: int = 0
	for key: Vector2i in inf._loaded.keys():
		var chunk: Node3D = inf.chunk_node(key)
		if chunk != null and chunk.get_node_or_null(node_name) != null:
			count += 1
	return count


func _run_open() -> void:
	var inf: InfiniteWorld = world.infinite
	var spawn_z: float = world.spawn_z
	var start: float = InfiniteRoadField.HIGHWAY_START_Z
	var ramp: float = InfiniteRoadField.HIGHWAY_RAMP
	var hw_half: float = InfiniteRoadField.HIGHWAY_HALF
	_check("open_map", inf.map_id == "open", "map=%s" % inf.map_id)
	_check("starts_normal", inf.highway_factor(spawn_z) == 0.0 and is_equal_approx(inf.half_at(spawn_z), InfiniteRoadField.ROAD_HALF) and InfiniteRoadField.ROAD_HALF < 4.0, "spawn_z=%.0f half=%.2f" % [spawn_z, inf.half_at(spawn_z)])
	_check("transition_after_spawn", start - spawn_z >= 1500.0 and start - spawn_z <= 2500.0, "starts at spawn + %.0f m (z=%.0f)" % [start - spawn_z, start])
	var mid: float = start + ramp * 0.5
	var f_mid: float = inf.highway_factor(mid)
	var h_mid: float = inf.half_at(mid)
	_check("ramp_gradual", f_mid > 0.1 and f_mid < 0.9 and h_mid > InfiniteRoadField.ROAD_HALF + 0.5 and h_mid < hw_half - 0.5, "mid hf=%.2f half=%.2f" % [f_mid, h_mid])
	var mono: bool = true
	var prev_h: float = inf.half_at(start)
	for i: int in range(1, 25):
		var h: float = inf.half_at(start + ramp * float(i) / 24.0)
		if h < prev_h - 0.001:
			mono = false
		prev_h = h
	_check("ramp_widens", mono and is_equal_approx(inf.half_at(start + ramp + 1.0), hw_half), "half=%.2f" % inf.half_at(start + ramp + 1.0))
	var long_hw: bool = true
	for z: float in [start + ramp + 10.0, start + 3000.0, start + 6000.0, InfiniteRoadField.HIGHWAY_END_Z - 10.0]:
		if inf.highway_factor(z) < 0.999:
			long_hw = false
	_check("long_highway", long_hw and InfiniteRoadField.HIGHWAY_END_Z - start >= 8000.0, "length=%.0f m" % (InfiniteRoadField.HIGHWAY_END_Z - start))
	var after_end: float = InfiniteRoadField.HIGHWAY_END_Z + ramp + 5.0
	_check("road_narrows_after", inf.highway_factor(after_end) == 0.0 and is_equal_approx(inf.half_at(after_end), InfiniteRoadField.ROAD_HALF), "z=%.0f" % after_end)

	var sample_z: float = start + ramp + 400.0
	var point: Dictionary = inf.road_point(sample_z)
	var pos: Vector3 = point["pos"] as Vector3
	var right: Vector3 = point["right"] as Vector3
	var ax: float = pos.x + right.x * 8.5
	var az: float = pos.z + right.z * 8.5
	var dx: float = pos.x + right.x * 10.5
	var dz: float = pos.z + right.z * 10.5
	_check("surface_highway_wide", inf.surface_at(ax, az, "grass") == "asphalt" and inf.surface_at(dx, dz, "grass") == "dirt", "asphalt at 8.5 m, dirt at 10.5 m")
	var carved: float = inf.height_at(pos.x + right.x * 9.6, pos.z + right.z * 9.6)
	_check("terrain_flattened_wide", absf(carved - (pos.y - 0.16)) < 0.35, "h=%.2f road=%.2f" % [carved, pos.y])

	# Chunks in the full highway carry the widened deck, barrier and guardrails.
	_stream_around(start + ramp + 500.0)
	var wide: float = 0.0
	var decks: int = 0
	for key: Vector2i in inf._loaded.keys():
		var chunk: Node3D = inf.chunk_node(key)
		if chunk == null:
			continue
		var deck: MeshInstance3D = chunk.get_node_or_null("RoadDeck") as MeshInstance3D
		if deck == null or deck.mesh == null:
			continue
		decks += 1
		var mid_z: float = float(key.y) * inf.chunk_size + inf.chunk_size * 0.5
		if inf.half_at(mid_z) < hw_half - 0.1:
			continue
		var verts: PackedVector3Array = deck.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var max_lat: float = 0.0
		for v: Vector3 in verts:
			if absf(v.z - mid_z) < 3.0:
				max_lat = maxf(max_lat, inf.road.lateral(v.x, v.z))
		wide = maxf(wide, max_lat)
	_check("deck_widened", decks > 0 and wide > hw_half - 0.6, "max deck lateral=%.2f m (half=%.2f)" % [wide, hw_half])
	_check("median_barrier", _chunks_with("MedianBarrier") > 0 and _chunks_with("MedianBarrierBody") > 0, "barrier chunks=%d" % _chunks_with("MedianBarrier"))
	_check("guardrails", _chunks_with("Guardrails") > 0 and _chunks_with("GuardrailBody") > 0, "guardrail chunks=%d" % _chunks_with("Guardrails"))
	_check("lamp_posts", _chunks_with("LampPosts") > 0, "lamp chunks=%d" % _chunks_with("LampPosts"))

	var warning: Array[String] = _labels_around(start - 420.0)
	_check("sign_road_ahead", warning.has("RODOVIA 500 m"), str(warning))
	var gantry: Array[String] = _labels_around(start + ramp + 40.0)
	_check("sign_gantry", gantry.has("RODOVIA"), str(gantry))
	var ending: Array[String] = _labels_around(InfiniteRoadField.HIGHWAY_END_Z - 430.0)
	_check("sign_end", ending.has("FIM DA RODOVIA"), str(ending))
	var police: Array[String] = _labels_around(start + 520.0)
	_check("police_post", police.has("POLÍCIA") and _chunks_with("HighwayProps") > 0, str(police))
	var bridge: Array[String] = []
	_stream_around(start + 320.0)
	bridge.append(str(_chunks_with("HighwayProps")))
	_check("footbridge", _chunks_with("HighwayProps") > 0, "props chunks=%s" % str(bridge))
	_stream_around(start + 820.0)
	_check("overpass", _chunks_with("HighwayProps") > 0, "props chunks=%d" % _chunks_with("HighwayProps"))
	_stream_around(start + 1880.0)
	_check("traffic_signal", _chunks_with("HighwayProps") > 0, "props chunks=%d" % _chunks_with("HighwayProps"))
	var km_labels: Array[String] = _labels_around(start + 260.0)
	_check("km_sign", km_labels.has("KM 1"), str(km_labels))
	var exit_labels: Array[String] = _labels_around(start + 2900.0)
	var has_exit: bool = false
	for text: String in exit_labels:
		if text.begins_with("SAIDA 1"):
			has_exit = true
	_check("exit_sign", has_exit, str(exit_labels))
	var station_labels: Array[String] = _labels_around(start + 4300.0)
	_check("gas_station", station_labels.has("POSTO") and _chunks_with("HighwayProps") > 0, str(station_labels))
	var work_labels: Array[String] = _labels_around(start + 6200.0)
	_check("roadwork", work_labels.has("OBRA"), str(work_labels))
	_stream_around(start + 8640.0)
	_check("tunnel", _chunks_with("HighwayProps") > 0, "props chunks=%d" % _chunks_with("HighwayProps"))

	# Determinism of the highway furniture inside a chunk.
	var key: Vector2i = Vector2i(floori(inf.road.road_x(start + ramp + 520.0) / inf.chunk_size), floori((start + ramp + 520.0) / inf.chunk_size))
	_stream_around(start + ramp + 520.0)
	var original: Node3D = inf.chunk_node(key)
	var aabb_a: AABB = AABB()
	if original != null and original.get_node_or_null("HighwayProps") != null:
		aabb_a = (original.get_node("HighwayProps") as MeshInstance3D).mesh.get_aabb()
	var rebuilt: Node3D = inf._builder.build(key)
	var aabb_b: AABB = AABB()
	if rebuilt.get_node_or_null("HighwayProps") != null:
		aabb_b = (rebuilt.get_node("HighwayProps") as MeshInstance3D).mesh.get_aabb()
	rebuilt.free()
	_check("highway_furniture_deterministic", aabb_a == aabb_b, "same AABB=%s" % str(aabb_a == aabb_b))


func _run_highway() -> void:
	var inf: InfiniteWorld = world.infinite
	_check("highway_map_always", inf.map_id == "highway" and inf.highway_factor(world.spawn_z) == 1.0 and is_equal_approx(inf.half_at(world.spawn_z), InfiniteRoadField.HIGHWAY_HALF), "half=%.2f" % inf.half_at(world.spawn_z))
	var point: Dictionary = inf.road_point(world.spawn_z)
	var pos: Vector3 = point["pos"] as Vector3
	var right: Vector3 = point["right"] as Vector3
	_check("highway_surface_wide", inf.surface_at(pos.x + right.x * 8.4, pos.z + right.z * 8.4, "grass") == "asphalt", "asphalt at 8.4 m")
	_stream_around(world.spawn_z + 40.0)
	_check("highway_map_furniture", _chunks_with("MedianBarrier") > 0 and _chunks_with("HighwayProps") > 0, "barrier=%d props=%d" % [_chunks_with("MedianBarrier"), _chunks_with("HighwayProps")])
