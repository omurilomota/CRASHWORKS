extends Node3D
## Windowed 1280x720 benchmark for the infinite-world research: chunk build
## cost (64 m/16 cells and 96 m/16 cells), road ribbon cost, ring load hitch,
## FPS/draw calls with 5x5 vs 7x7 loaded chunks, visibility range and LOD,
## camera raycasts against many chunk bodies, free() vs queue_free(), and
## 10 s of continuous streaming at 25 m/s. Run with a window:
##   godot --path . --resolution 1280x720 test/bench_infinite_window.tscn

const CHUNK_SIZE: float = 64.0
const GRID: int = 17
const RING_FPS_SECONDS: float = 2.5
const STREAM_SECONDS: float = 10.0
const STREAM_SPEED: float = 25.0
const BUILD_BUDGET_MS: float = 4.0
const RAYCAST_SAMPLES: int = 600

var failures: int = 0
var material: StandardMaterial3D
var chunks_root: Node3D
var camera: Camera3D
var loaded: Dictionary = {}


func _ready() -> void:
	_setup_scene()
	await _frames(4)
	_bench_chunk_build()
	_bench_ribbon()
	await _bench_free_vs_queue()
	await _bench_ring_fps()
	await _bench_visibility_and_lod()
	await _bench_raycast()
	await _bench_stream()
	print("BENCH_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _ms(start_usec: int) -> float:
	return float(Time.get_ticks_usec() - start_usec) / 1000.0


func _median(values: Array[float]) -> float:
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]


func _frames(count: int) -> void:
	for i: int in range(count):
		await get_tree().process_frame


func _setup_scene() -> void:
	material = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.96
	material.metallic = 0.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var sky_material: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	var sky: Sky = Sky.new()
	sky.sky_material = sky_material
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.fog_enabled = true
	env.fog_density = 0.0018
	env.fog_light_color = Color(0.78, 0.84, 0.9)
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -38.0, 0.0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	add_child(sun)
	camera = Camera3D.new()
	camera.fov = 62.0
	camera.far = 600.0
	camera.position = Vector3(160.0, 110.0, 160.0)
	camera.current = true
	add_child(camera)
	camera.look_at(Vector3(0.0, 0.0, 0.0))
	chunks_root = Node3D.new()
	chunks_root.name = "Chunks"
	add_child(chunks_root)


func _make_chunk_node(coord: Vector2i, size: float = CHUNK_SIZE, grid: int = GRID, collider: bool = true) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var data: Dictionary = InfiniteField.build_mesh_data(coord, grid, size)
	var mesh_ms: float = _ms(t0)
	var root: Node3D = Node3D.new()
	root.name = "Chunk_%d_%d" % [coord.x, coord.y]
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.mesh = data["mesh"] as ArrayMesh
	mesh_instance.material_override = material
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mesh_instance)
	var collider_ms: float = 0.0
	var body: StaticBody3D = null
	if collider:
		var t1: int = Time.get_ticks_usec()
		var faces: PackedVector3Array = InfiniteField.build_faces(data)
		var shape: ConcavePolygonShape3D = InfiniteField.build_concave(faces)
		body = StaticBody3D.new()
		body.name = "Body"
		body.set_meta("surface", "grass")
		body.set_meta("kind", "ground")
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)
		root.add_child(body)
		collider_ms = _ms(t1)
	return {"node": root, "mesh": mesh_instance, "body": body, "mesh_ms": mesh_ms, "collider_ms": collider_ms, "verts": (data["verts"] as PackedVector3Array).size(), "tris": (data["indices"] as PackedInt32Array).size() / 3}


func _free_all_loaded(immediate: bool = true) -> void:
	for coord: Vector2i in loaded.keys():
		var entry: Dictionary = loaded[coord] as Dictionary
		var node: Node3D = entry["node"] as Node3D
		if immediate:
			node.free()
		else:
			node.queue_free()
	loaded.clear()


func _bench_chunk_build() -> void:
	for size: float in [64.0, 96.0]:
		for r: int in range(2):
			var warm_data: Dictionary = InfiniteField.build_mesh_data(Vector2i(1, 1), 17, size)
			InfiniteField.build_concave(InfiniteField.build_faces(warm_data))
		var mesh_samples: Array[float] = []
		var collider_samples: Array[float] = []
		var full_samples: Array[float] = []
		var sample_verts: int = 0
		var sample_tris: int = 0
		for r: int in range(7):
			var t0: int = Time.get_ticks_usec()
			var data: Dictionary = InfiniteField.build_mesh_data(Vector2i(2, -1), 17, size)
			var mesh_ms: float = _ms(t0)
			var t1: int = Time.get_ticks_usec()
			var faces: PackedVector3Array = InfiniteField.build_faces(data)
			InfiniteField.build_concave(faces)
			var collider_ms: float = _ms(t1)
			sample_verts = (data["verts"] as PackedVector3Array).size()
			sample_tris = (data["indices"] as PackedInt32Array).size() / 3
			mesh_samples.append(mesh_ms)
			collider_samples.append(collider_ms)
			full_samples.append(mesh_ms + collider_ms)
		print("WIN_CHUNK size=%d cells=16 verts=%d tris=%d mesh_ms=%.2f collider_concave_ms=%.2f full_ms=%.2f verts_bytes=%d" % [
			int(size), sample_verts, sample_tris,
			_median(mesh_samples), _median(collider_samples), _median(full_samples), sample_verts * 40,
		])
		_check("chunk_build_%d" % int(size), _median(full_samples) <= 20.0, "%.2f ms (budget 20)" % _median(full_samples))


func _bench_ribbon() -> void:
	for config: Dictionary in [{"length": 64.0, "segments": 16}, {"length": 96.0, "segments": 24}]:
		var samples: Array[float] = []
		for r: int in range(7):
			var t0: int = Time.get_ticks_usec()
			InfiniteField.build_road_ribbon(0.0, float(config["length"]), int(config["segments"]))
			if r >= 2:
				samples.append(_ms(t0))
		var mesh: ArrayMesh = InfiniteField.build_road_ribbon(64.0, float(config["length"]), int(config["segments"]))
		var arrays: Array = mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
		print("WIN_ROAD length=%d segments=%d verts=%d tris=%d build_ms=%.3f" % [int(config["length"]), int(config["segments"]), verts.size(), indices.size() / 3, _median(samples)])
		_check("ribbon_%d" % int(config["length"]), _median(samples) <= 2.0, "%.3f ms (budget 2)" % _median(samples))


func _bench_free_vs_queue() -> void:
	var coords: Array[Vector2i] = []
	for dz: int in range(-2, 3):
		for dx: int in range(-2, 3):
			coords.append(Vector2i(dx, dz))
	var t_build: int = Time.get_ticks_usec()
	for coord: Vector2i in coords:
		var entry: Dictionary = _make_chunk_node(coord)
		chunks_root.add_child(entry["node"] as Node3D)
	var build_ms: float = _ms(t_build)
	var t_free: int = Time.get_ticks_usec()
	for child: Node in chunks_root.get_children():
		child.free()
	var free_ms: float = _ms(t_free)
	var t_f2: int = Time.get_ticks_usec()
	for coord: Vector2i in coords:
		var entry2: Dictionary = _make_chunk_node(coord)
		chunks_root.add_child(entry2["node"] as Node3D)
	var rebuild_ms: float = _ms(t_f2)
	var t_q: int = Time.get_ticks_usec()
	for child2: Node in chunks_root.get_children():
		child2.queue_free()
	var queue_ms: float = _ms(t_q)
	var frame_start: int = Time.get_ticks_usec()
	await get_tree().process_frame
	var next_frame_ms: float = _ms(frame_start)
	print("WIN_FREE chunks=25 build_add_ms=%.2f free_all_ms=%.2f rebuild_ms=%.2f queue_free_call_ms=%.3f next_frame_ms=%.2f" % [build_ms, free_ms, rebuild_ms, queue_ms, next_frame_ms])
	_check("free_25_chunks", free_ms <= 30.0, "%.2f ms" % free_ms)
	for extra: Node in chunks_root.get_children():
		extra.free()


func _load_ring(center: Vector2i, ring: int) -> Dictionary:
	var entry_build: Array[float] = []
	var total_start: int = Time.get_ticks_usec()
	for dz: int in range(-ring, ring + 1):
		for dx: int in range(-ring, ring + 1):
			var coord: Vector2i = center + Vector2i(dx, dz)
			if loaded.has(coord):
				continue
			var t0: int = Time.get_ticks_usec()
			var entry: Dictionary = _make_chunk_node(coord)
			chunks_root.add_child(entry["node"] as Node3D)
			entry_build.append(_ms(t0))
			loaded[coord] = entry
	return {"total_ms": _ms(total_start), "count": entry_build.size(), "max_ms": _max(entry_build)}


func _max(values: Array[float]) -> float:
	var best: float = 0.0
	for value: float in values:
		best = maxf(best, value)
	return best


func _sample_fps(seconds: float) -> Dictionary:
	var start: int = Time.get_ticks_usec()
	var frames: int = 0
	var draws_max: int = 0
	var objects_max: int = 0
	var bodies_max: int = 0
	var frame_ms_max: float = 0.0
	var last: int = start
	while float(Time.get_ticks_usec() - start) / 1000000.0 < seconds:
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		frame_ms_max = maxf(frame_ms_max, float(now - last) / 1000.0)
		last = now
		frames += 1
		draws_max = maxi(draws_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		objects_max = maxi(objects_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))
		bodies_max = maxi(bodies_max, int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)))
	var elapsed: float = float(Time.get_ticks_usec() - start) / 1000000.0
	return {"fps": float(frames) / elapsed, "frames": frames, "draws_max": draws_max, "objects_max": objects_max, "bodies_max": bodies_max, "frame_ms_max": frame_ms_max}


func _bench_ring_fps() -> void:
	var ring2: Dictionary = _load_ring(Vector2i(0, 0), 2)
	await _frames(20)
	var stats5: Dictionary = await _sample_fps(RING_FPS_SECONDS)
	print("WIN_RING ring=5x5 chunks=25 build_total_ms=%.2f build_max_ms=%.2f avg_fps=%.1f draw_calls_max=%d objects_max=%d bodies_max=%d frame_ms_max=%.2f" % [
		float(ring2["total_ms"]), float(ring2["max_ms"]), float(stats5["fps"]), int(stats5["draws_max"]), int(stats5["objects_max"]), int(stats5["bodies_max"]), float(stats5["frame_ms_max"]),
	])
	var ring3: Dictionary = _load_ring(Vector2i(0, 0), 3)
	await _frames(20)
	var stats7: Dictionary = await _sample_fps(RING_FPS_SECONDS)
	print("WIN_RING ring=7x7 chunks=49 build_total_ms=%.2f build_max_ms=%.2f avg_fps=%.1f draw_calls_max=%d objects_max=%d bodies_max=%d frame_ms_max=%.2f" % [
		float(ring3["total_ms"]), float(ring3["max_ms"]), float(stats7["fps"]), int(stats7["draws_max"]), int(stats7["objects_max"]), int(stats7["bodies_max"]), float(stats7["frame_ms_max"]),
	])
	_check("ring5_fps", float(stats5["fps"]) >= 30.0, "%.1f fps" % float(stats5["fps"]))
	_check("ring7_fps", float(stats7["fps"]) >= 30.0, "%.1f fps" % float(stats7["fps"]))
	_check("ring7_draws", int(stats7["draws_max"]) <= 420, "%d draws" % int(stats7["draws_max"]))
	_check("ring5_hitch", float(ring2["total_ms"]) <= 300.0, "%.2f ms to load ring 2" % float(ring2["total_ms"]))


func _bench_visibility_and_lod() -> void:
	var before_draws: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var outer: int = 0
	for coord: Vector2i in loaded.keys():
		if absi(coord.x) > 2 or absi(coord.y) > 2:
			var entry: Dictionary = loaded[coord] as Dictionary
			var mesh_instance: MeshInstance3D = entry["mesh"] as MeshInstance3D
			mesh_instance.visibility_range_end = 170.0
			outer += 1
	await _frames(15)
	var after_draws: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	print("WIN_VISIBILITY outer_chunks=%d draws_before=%d draws_after=%d" % [outer, before_draws, after_draws])
	_check("visibility_range_helps", after_draws < before_draws, "before=%d after=%d (outer=%d)" % [before_draws, after_draws, outer])
	for coord: Vector2i in loaded.keys():
		var entry2: Dictionary = loaded[coord] as Dictionary
		(entry2["mesh"] as MeshInstance3D).visibility_range_end = 0.0

	var lod_samples: Array[float] = []
	for r: int in range(7):
		var t0: int = Time.get_ticks_usec()
		InfiniteField.build_mesh_data(Vector2i(3, 3), 9, CHUNK_SIZE)
		InfiniteField.build_concave(InfiniteField.build_faces(InfiniteField.build_mesh_data(Vector2i(3, 3), 9, CHUNK_SIZE)))
		if r >= 2:
			lod_samples.append(_ms(t0))
	var full_samples: Array[float] = []
	for r: int in range(7):
		var t1: int = Time.get_ticks_usec()
		var data: Dictionary = InfiniteField.build_mesh_data(Vector2i(3, 3), 17, CHUNK_SIZE)
		InfiniteField.build_concave(InfiniteField.build_faces(data))
		if r >= 2:
			full_samples.append(_ms(t1))
	print("WIN_LOD grid9_full_ms=%.2f grid17_full_ms=%.2f" % [_median(lod_samples), _median(full_samples)])


func _bench_raycast() -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	await get_tree().physics_frame
	var hits: int = 0
	var total_start: int = Time.get_ticks_usec()
	for k: int in range(RAYCAST_SAMPLES):
		var cx: float = float((k * 73) % 360) - 180.0
		var cz: float = float((k * 151) % 360) - 180.0
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(cx, 90.0, cz), Vector3(cx, -40.0, cz))
		var result: Dictionary = space.intersect_ray(query)
		if not result.is_empty():
			hits += 1
	var total_ms: float = _ms(total_start)
	print("WIN_RAYCAST casts=%d total_ms=%.2f us_per_cast=%.1f hits=%d chunks=49" % [RAYCAST_SAMPLES, total_ms, total_ms * 1000.0 / float(RAYCAST_SAMPLES), hits])
	_check("raycast_hits", hits == RAYCAST_SAMPLES, "hits=%d/%d" % [hits, RAYCAST_SAMPLES])
	_check("raycast_cost", total_ms * 1000.0 / float(RAYCAST_SAMPLES) <= 200.0, "%.1f us/cast" % (total_ms * 1000.0 / float(RAYCAST_SAMPLES)))


func _bench_stream() -> void:
	_free_all_loaded(true)
	await _frames(3)
	var center: Vector2i = Vector2i(0, 0)
	var start_pos: Vector2 = Vector2(0.0, 0.0)
	var ring: int = 2
	var pending: Array[Vector2i] = []
	var added: Dictionary = {}
	for dz: int in range(-ring, ring + 1):
		for dx: int in range(-ring, ring + 1):
			pending.append(Vector2i(dx, dz))
	var start_time: int = Time.get_ticks_usec()
	var work_sum: float = 0.0
	var work_max: float = 0.0
	var build_sum: float = 0.0
	var build_max: float = 0.0
	var built: int = 0
	var freed: int = 0
	var frames: int = 0
	var draws_max: int = 0
	var bodies_max: int = 0
	var max_loaded: int = 0
	var ray_total_us: int = 0
	var ray_hits: int = 0
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var last_tick: int = Time.get_ticks_usec()
	while float(Time.get_ticks_usec() - start_time) / 1000000.0 < STREAM_SECONDS:
		await get_tree().process_frame
		var frame_start: int = Time.get_ticks_usec()
		var dt: float = minf(float(frame_start - last_tick) / 1000000.0, 0.1)
		last_tick = frame_start
		start_pos += Vector2(0.0, STREAM_SPEED * dt)
		var new_center: Vector2i = InfiniteField.chunk_of(start_pos, CHUNK_SIZE)
		if new_center != center or pending.is_empty():
			center = new_center
			for dz: int in range(-ring, ring + 1):
				for dx: int in range(-ring, ring + 1):
					var coord: Vector2i = center + Vector2i(dx, dz)
					if not added.has(coord) and not pending.has(coord):
						pending.append(coord)
			for coord2: Vector2i in added.keys():
				if absi(coord2.x - center.x) > ring + 1 or absi(coord2.y - center.y) > ring + 1:
					var entry: Dictionary = added[coord2] as Dictionary
					(entry["node"] as Node3D).queue_free()
					added.erase(coord2)
					freed += 1
		pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return (a - center).length_squared() < (b - center).length_squared())
		while not pending.is_empty() and _ms(frame_start) < BUILD_BUDGET_MS:
			var coord3: Vector2i = pending.pop_front()
			if added.has(coord3):
				continue
			var t0: int = Time.get_ticks_usec()
			var entry3: Dictionary = _make_chunk_node(coord3)
			chunks_root.add_child(entry3["node"] as Node3D)
			var chunk_ms: float = _ms(t0)
			build_sum += chunk_ms
			build_max = maxf(build_max, chunk_ms)
			added[coord3] = entry3
			built += 1
		var z: float = start_pos.y
		var cx: float = InfiniteField.line_x(z)
		var cy: float = InfiniteField.line_y(z)
		camera.position = Vector3(cx, cy + 5.0, z)
		camera.look_at(Vector3(InfiniteField.line_x(z + 30.0), InfiniteField.line_y(z + 30.0) + 2.0, z + 30.0))
		var ray_start: int = Time.get_ticks_usec()
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(cx, cy + 40.0, z), Vector3(cx, cy - 30.0, z))
		var hit: Dictionary = space.intersect_ray(query)
		ray_total_us += Time.get_ticks_usec() - ray_start
		if not hit.is_empty():
			ray_hits += 1
		var frame_work: float = _ms(frame_start)
		work_sum += frame_work
		work_max = maxf(work_max, frame_work)
		frames += 1
		draws_max = maxi(draws_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		bodies_max = maxi(bodies_max, int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)))
		max_loaded = maxi(max_loaded, added.size())
	var elapsed: float = float(Time.get_ticks_usec() - start_time) / 1000000.0
	print("WIN_STREAM seconds=%.1f speed=%.0f frames=%d avg_fps=%.1f chunks_built=%d chunks_freed=%d avg_build_ms=%.2f max_build_ms=%.2f work_ms_avg=%.2f work_ms_max=%.2f draw_calls_max=%d bodies_max=%d max_loaded=%d raycasts=%d ray_hits=%d raycast_us_avg=%.1f" % [
		elapsed, STREAM_SPEED, frames, float(frames) / elapsed, built, freed, build_sum / maxf(1.0, float(built)), build_max, work_sum / maxf(1.0, float(frames)), work_max, draws_max, bodies_max, max_loaded, frames, ray_hits, float(ray_total_us) / maxf(1.0, float(frames)),
	])
	_check("stream_fps", float(frames) / elapsed >= 25.0, "%.1f fps" % (float(frames) / elapsed))
	_check("stream_work_budget", work_max <= 10.0, "max work/frame %.2f ms (budget 10)" % work_max)
	_check("stream_draws", draws_max <= 420, "%d draws" % draws_max)
	_check("stream_raycast_hits", ray_hits >= frames - 2, "%d/%d" % [ray_hits, frames])
	_check("stream_built", built >= 35, "built=%d incl. initial 25 (moving 250 m ≈ 4 columns)" % built)
	for coord4: Vector2i in added.keys():
		var entry4: Dictionary = added[coord4] as Dictionary
		(entry4["node"] as Node3D).free()
	added.clear()
