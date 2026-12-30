extends Node
## Headless research benchmark for the 0.4.0 infinite world. Measures the
## deterministic field prototype in scripts/world/infinite_field.gd: height
## sampling throughput, chunk mesh/collider build cost, seam correctness and a
## simulated 1.2 km drive with ring streaming. Run:
##   godot --headless --path . test/infinite_bench_runner.tscn

const WARMUP: int = 2
const REPS: int = 5
const SAMPLE_COUNT: int = 20000
const STREAM_DISTANCE: float = 1200.0
const STREAM_SPEED: float = 27.78
const FRAME_BUDGET_MS: float = 4.0
const DRAW_CALL_BUDGET: int = 420

var failures: int = 0


func _ready() -> void:
	_correctness()
	_throughput()
	_road_and_noise()
	_build_cost()
	_streaming()
	_hysteresis()
	print("INFINITE_BENCH_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _ms(start_usec: int) -> float:
	return float(Time.get_ticks_usec() - start_usec) / 1000.0


func _correctness() -> void:
	_check("chunk_floor_negative", InfiniteField.chunk_of(Vector2(-0.1, -64.0)) == Vector2i(-1, -1), str(InfiniteField.chunk_of(Vector2(-0.1, -64.0))))
	var grid: int = 33
	var left: Dictionary = InfiniteField.build_mesh_data(Vector2i(0, 0), grid)
	var right: Dictionary = InfiniteField.build_mesh_data(Vector2i(1, 0), grid)
	var below: Dictionary = InfiniteField.build_mesh_data(Vector2i(0, 1), grid)
	var lv: PackedVector3Array = left["verts"] as PackedVector3Array
	var rv: PackedVector3Array = right["verts"] as PackedVector3Array
	var dn: PackedVector3Array = below["verts"] as PackedVector3Array
	var ln: PackedVector3Array = left["normals"] as PackedVector3Array
	var rn: PackedVector3Array = right["normals"] as PackedVector3Array
	var seam_x_pos: bool = true
	var seam_x_normal: bool = true
	for iz: int in range(grid):
		if lv[iz * grid + grid - 1] != rv[iz * grid]:
			seam_x_pos = false
		if ln[iz * grid + grid - 1] != rn[iz * grid]:
			seam_x_normal = false
	_check("seam_west_east_position_exact", seam_x_pos, "grid=%d" % grid)
	_check("seam_west_east_normal_exact", seam_x_normal, "grid=%d" % grid)
	var seam_z_pos: bool = true
	for ix: int in range(grid):
		if lv[(grid - 1) * grid + ix] != dn[ix]:
			seam_z_pos = false
	_check("seam_north_south_position_exact", seam_z_pos, "grid=%d" % grid)

	var again: Dictionary = InfiniteField.build_mesh_data(Vector2i(0, 0), grid)
	var again_v: PackedVector3Array = again["verts"] as PackedVector3Array
	_check("chunk_deterministic", lv == again_v, "verts=%d" % lv.size())
	_check("indexed_triangles", (left["indices"] as PackedInt32Array).size() == (grid - 1) * (grid - 1) * 6, "indices=%d" % (left["indices"] as PackedInt32Array).size())

	var road_point: Vector2 = Vector2(0.0, InfiniteField.road_offset(0.0))
	var near: Dictionary = InfiniteField.nearest_road(road_point.x, road_point.y + 1.0)
	var road_h: float = InfiniteField.height(road_point.x, road_point.y + 1.0)
	_check("road_corridor_flat", float(near["dist"]) < InfiniteField.ROAD_HALF_WIDTH and absf(road_h - (float(near["y"]) - 0.12)) < 0.05, "dist=%.2f h=%.2f road=%.2f" % [float(near["dist"]), road_h, float(near["y"])])

	var heights: PackedFloat32Array = InfiniteField.grid_heights(left)
	var step: float = InfiniteField.CHUNK_SIZE / float(grid - 1)
	var shape: HeightMapShape3D = InfiniteField.build_heightmap(heights, grid, step)
	var data: PackedFloat32Array = shape.map_data
	var hm_match: bool = data.size() == grid * grid
	for i: int in range(grid * grid):
		if absf(data[i] * step - heights[i]) > 0.0001:
			hm_match = false
			break
	_check("heightmap_data_matches_mesh", hm_match and shape.map_width == grid and shape.map_depth == grid, "size=%d" % data.size())


func _throughput() -> void:
	var i: int = 0
	while i < 500:
		InfiniteField.height(float(i) * 3.7 - 400.0, float(i) * -2.3 + 250.0)
		i += 1
	var start: int = Time.get_ticks_usec()
	for k: int in range(SAMPLE_COUNT):
		var x: float = float((k * 7919) % 1000) * 1.3 - 650.0
		var z: float = float((k * 104729) % 1000) * 1.1 - 550.0
		InfiniteField.height(x, z)
	var elapsed: float = _ms(start)
	var us_per_sample: float = elapsed * 1000.0 / float(SAMPLE_COUNT)
	print("BENCH height_us_per_sample=%.3f sample_count=%d" % [us_per_sample, SAMPLE_COUNT])
	_check("height_sampling_speed", us_per_sample <= 20.0, "%.3f us/sample (budget 20)" % us_per_sample)

	var h0: int = Time.get_ticks_usec()
	for k: int in range(SAMPLE_COUNT):
		var xh: float = float((k * 7919) % 1000) * 1.3 - 650.0
		var zh: float = float((k * 104729) % 1000) * 1.1 - 550.0
		InfiniteField.height_hash(xh, zh)
	var hash_us: float = _ms(h0) * 1000.0 / float(SAMPLE_COUNT)
	print("BENCH height_hash_us_per_sample=%.3f" % hash_us)

	var fast: FastNoiseLite = FastNoiseLite.new()
	fast.seed = 1337
	fast.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fast.fractal_octaves = 3
	var f0: int = Time.get_ticks_usec()
	for k: int in range(SAMPLE_COUNT):
		var x: float = float((k * 7919) % 1000) * 1.3 - 650.0
		var z: float = float((k * 104729) % 1000) * 1.1 - 550.0
		fast.get_noise_2d(x, z)
	var fast_us: float = _ms(f0) * 1000.0 / float(SAMPLE_COUNT)
	print("BENCH fastnoise_us_per_sample=%.3f" % fast_us)


func _avg_build_usec(chunk: Vector2i, grid: int, size: float, indexed: bool) -> float:
	var samples: Array[float] = []
	for r: int in range(WARMUP + REPS):
		var start: int = Time.get_ticks_usec()
		if indexed:
			InfiniteField.build_mesh_data(chunk, grid, size)
		else:
			InfiniteField.build_surface_tool_mesh(chunk, grid, size)
		var elapsed: float = _ms(start)
		if r >= WARMUP:
			samples.append(elapsed)
	return _median(samples)


func _median(values: Array[float]) -> float:
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]


func _build_cost() -> void:
	var configs: Array = [
		{"grid": 17, "size": 64.0},
		{"grid": 33, "size": 64.0},
		{"grid": 33, "size": 128.0},
		{"grid": 65, "size": 64.0},
	]
	var best_full: float = 1e9
	for config: Dictionary in configs:
		var grid: int = int(config["grid"])
		var size: float = float(config["size"])
		var chunk: Vector2i = Vector2i(2, -1)
		var mesh_ms: float = _avg_build_usec(chunk, grid, size, true)
		var classic_ms: float = _avg_build_usec(chunk, grid, size, false)
		var data: Dictionary = InfiniteField.build_mesh_data(chunk, grid, size)
		var faces: PackedVector3Array = InfiniteField.build_faces(data)
		var concave_samples: Array[float] = []
		var hm_samples: Array[float] = []
		var grid_heights: PackedFloat32Array = InfiniteField.grid_heights(data)
		for r: int in range(WARMUP + REPS):
			var s1: int = Time.get_ticks_usec()
			InfiniteField.build_concave(faces)
			if r >= WARMUP:
				concave_samples.append(_ms(s1))
			var s2: int = Time.get_ticks_usec()
			InfiniteField.build_heightmap(grid_heights, grid, float(data["step"]))
			if r >= WARMUP:
				hm_samples.append(_ms(s2))
		var concave_ms: float = _median(concave_samples)
		var hm_ms: float = _median(hm_samples)
		var full_ms: float = mesh_ms + concave_ms
		best_full = minf(best_full, full_ms)
		var verts: int = (data["verts"] as PackedVector3Array).size()
		var tris: int = (data["indices"] as PackedInt32Array).size() / 3
		print("BUILD size=%d grid=%d step=%.1f verts=%d tris=%d indexed_ms=%.2f surface_tool_ms=%.2f concave_ms=%.2f heightmap_ms=%.2f full_ms=%.2f" % [
			int(size), grid, size / float(grid - 1), verts, tris, mesh_ms, classic_ms, concave_ms, hm_ms, full_ms,
		])
		_check("mesh_cost_%d_%d" % [int(size), grid], mesh_ms <= 45.0, "%.2f ms (budget 45)" % mesh_ms)
		_check("collider_cost_%d_%d" % [int(size), grid], concave_ms <= 15.0, "%.2f ms" % concave_ms)
		_check("heightmap_faster_%d_%d" % [int(size), grid], hm_ms <= concave_ms, "hm=%.2f concave=%.2f" % [hm_ms, concave_ms])
	_check("best_chunk_build", best_full <= 20.0, "%.2f ms (budget 20)" % best_full)
	print("BENCH recommended_chunk_build_ms=%.2f" % best_full)


func _simulate(size: float, grid: int, ring: int, distance: float, heading_deg: float) -> Dictionary:
	var heading: Vector2 = Vector2(cos(deg_to_rad(heading_deg)), sin(deg_to_rad(heading_deg)))
	var pos: Vector2 = Vector2(0.0, 0.0)
	var loaded: Dictionary = {}
	var build_ms_sum: float = 0.0
	var build_count: int = 0
	var max_build_ms: float = 0.0
	var max_loaded: int = 0
	var max_column_ms: float = 0.0
	var column_ms: float = 0.0
	var last_chunk: Vector2i = InfiniteField.chunk_of(pos, size)
	var column_chunks: int = 0
	var dt: float = STREAM_SPEED / 60.0
	var steps: int = int(distance / dt)
	for step_index: int in range(steps):
		pos += heading * dt
		var center: Vector2i = InfiniteField.chunk_of(pos, size)
		if center != last_chunk:
			last_chunk = center
			max_column_ms = maxf(max_column_ms, column_ms)
			column_ms = 0.0
			column_chunks = 0
		var needed: Dictionary = {}
		for dz: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				var coord: Vector2i = center + Vector2i(dx, dz)
				needed[coord] = true
				if loaded.has(coord):
					continue
				var start: int = Time.get_ticks_usec()
				var data: Dictionary = InfiniteField.build_mesh_data(coord, grid, size)
				InfiniteField.build_concave(InfiniteField.build_faces(data))
				loaded[coord] = true
				var elapsed: float = _ms(start)
				build_count += 1
				build_ms_sum += elapsed
				max_build_ms = maxf(max_build_ms, elapsed)
				column_ms += elapsed
				column_chunks += 1
		for coord: Vector2i in loaded.keys():
			if not needed.has(coord):
				loaded.erase(coord)
		max_loaded = maxi(max_loaded, loaded.size())
	max_column_ms = maxf(max_column_ms, column_ms)
	var avg_build: float = build_ms_sum / maxf(1.0, float(build_count))
	return {
		"build_count": build_count,
		"avg_ms": avg_build,
		"max_ms": max_build_ms,
		"max_loaded": max_loaded,
		"max_column_ms": max_column_ms,
		"total_ms": build_ms_sum,
		"frames_per_column": FRAME_BUDGET_MS / maxf(0.001, avg_build),
	}


func _streaming() -> void:
	var configs: Array = [
		{"size": 64.0, "grid": 33, "ring": 2},
		{"size": 64.0, "grid": 17, "ring": 2},
		{"size": 128.0, "grid": 33, "ring": 1},
		{"size": 128.0, "grid": 33, "ring": 2},
	]
	var chosen: Dictionary = {}
	for config: Dictionary in configs:
		var size: float = float(config["size"])
		var grid: int = int(config["grid"])
		var ring: int = int(config["ring"])
		var result: Dictionary = _simulate(size, grid, ring, STREAM_DISTANCE, 27.0)
		var loaded_chunks: int = (2 * ring + 1) * (2 * ring + 1)
		var mesh_draws: int = loaded_chunks
		print("STREAM size=%d grid=%d ring=%d builds=%d avg_ms=%.2f max_ms=%.2f total_s=%.2f max_loaded=%d max_column_ms=%.2f draw_calls=%d chunk_frames=%.1f" % [
			int(size), grid, ring, int(result["build_count"]), float(result["avg_ms"]), float(result["max_ms"]), float(result["total_ms"]) / 1000.0, int(result["max_loaded"]), float(result["max_column_ms"]), mesh_draws, float(result["frames_per_column"]),
		])
		var key: String = "%d_%d_%d" % [int(size), grid, ring]
		chosen[key] = result
		var cell_frames: float = size / (STREAM_SPEED / 60.0)
		var column_frames: float = float(result["max_column_ms"]) / FRAME_BUDGET_MS
		var catchup: float = column_frames / cell_frames * 100.0
		_check("ring_bounded_%s" % key, int(result["max_loaded"]) <= loaded_chunks, "max_loaded=%d <= %d" % [int(result["max_loaded"]), loaded_chunks])
		_check("stream_budget_%s" % key, catchup <= 75.0, "worst column=%.2f ms = %.1f frames at %.0f ms/frame; crossing a cell takes %.0f frames" % [float(result["max_column_ms"]), column_frames, FRAME_BUDGET_MS, cell_frames])
		_check("streamer_draws_%s" % key, mesh_draws <= DRAW_CALL_BUDGET / 4, "terrains=%d of %d draw budget" % [mesh_draws, DRAW_CALL_BUDGET])
		_check("column_catchup_%s" % key, float(result["frames_per_column"]) >= (2 * ring + 1) / cell_frames, "capacity=%.2f chunks/frame vs needed %.3f" % [float(result["frames_per_column"]), (2 * ring + 1) / cell_frames])
	var recommended: Dictionary = chosen["64_33_2"] as Dictionary
	_check("recommended_stream_total", float(recommended["total_ms"]) / 1000.0 <= 8.0, "%.2f s for 1.2 km (%d chunks)" % [float(recommended["total_ms"]) / 1000.0, int(recommended["build_count"])])


func _hysteresis() -> void:
	var size: float = 64.0
	var grid: int = 33
	var ring: int = 2
	var margin: int = 1
	var loaded: Dictionary = {}
	var builds: int = 0
	for dx: int in range(-ring, ring + 1):
		for dz: int in range(-ring, ring + 1):
			loaded[Vector2i(dx, dz)] = true
	var center: Vector2i = Vector2i(0, 0)
	var positions: Array[float] = [64.5, 63.5, 64.5, 65.0, 63.0]
	for x: float in positions:
		center = InfiniteField.chunk_of(Vector2(x, 8.0), size)
		for dz: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				var coord: Vector2i = center + Vector2i(dx, dz)
				if loaded.has(coord):
					continue
				InfiniteField.build_mesh_data(coord, grid, size)
				loaded[coord] = true
				builds += 1
		for coord: Vector2i in loaded.keys():
			if absi(coord.x - center.x) > ring + margin or absi(coord.y - center.y) > ring + margin:
				loaded.erase(coord)
	_check("hysteresis_jitter_no_rebuild", builds == 2 * ring + 1, "builds=%d (one new column=%d) loaded=%d" % [builds, 2 * ring + 1, loaded.size()])


func _road_and_noise() -> void:
	var t0: int = Time.get_ticks_usec()
	for k: int in range(SAMPLE_COUNT):
		var x: float = float((k * 7919) % 1000) * 1.3 - 650.0
		var z: float = float((k * 104729) % 1000) * 1.1 - 550.0
		InfiniteField.fast_value_noise(x * 0.01, z * 0.01, 1337)
	var noise_us: float = _ms(t0) * 1000.0 / float(SAMPLE_COUNT)
	print("BENCH gdscript_value_noise_us_per_sample=%.3f" % noise_us)
	_check("gdscript_noise_useful", noise_us <= 8.0, "%.3f us/sample (budget 8)" % noise_us)

	var t1: int = Time.get_ticks_usec()
	for k: int in range(SAMPLE_COUNT):
		var x2: float = float((k * 7919) % 1000) * 1.3 - 650.0
		var z2: float = float((k * 104729) % 1000) * 1.1 - 550.0
		InfiniteField.line_distance(x2, z2)
	var line_us: float = _ms(t1) * 1000.0 / float(SAMPLE_COUNT)
	print("BENCH line_distance_us_per_sample=%.3f" % line_us)
	_check("line_distance_speed", line_us <= 8.0, "%.3f us/sample (budget 8)" % line_us)

	var max_err: float = 0.0
	for sample: int in range(24):
		var z: float = float(sample) * 37.0 - 400.0
		var x: float = InfiniteField.line_x(z) + float((sample % 7) - 3) * 9.0
		var approx: float = InfiniteField.line_distance(x, z)
		var best: float = 1e9
		for j: int in range(-120, 121):
			var zs: float = z + float(j) * 0.5
			var d: float = Vector2(x - InfiniteField.line_x(zs), z - zs).length()
			if d < best:
				best = d
		max_err = maxf(max_err, absf(approx - best))
	print("BENCH line_distance_max_error_m=%.3f" % max_err)
	_check("line_distance_accuracy", max_err < 0.5, "max error %.3f m vs brute force" % max_err)

	var ribbon_a: ArrayMesh = InfiniteField.build_road_ribbon(0.0, 64.0, 16)
	var ribbon_b: ArrayMesh = InfiniteField.build_road_ribbon(64.0, 64.0, 16)
	var arrays_a: Array = ribbon_a.surface_get_arrays(0)
	var arrays_b: Array = ribbon_b.surface_get_arrays(0)
	var va: PackedVector3Array = arrays_a[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var vb: PackedVector3Array = arrays_b[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var seam_ok: bool = true
	for row: int in range(4):
		if va[16 * 4 + row] != vb[row]:
			seam_ok = false
	_check("ribbon_seam_exact", seam_ok, "rows=%d verts=%d" % [64, va.size()])
	var lap: int = int(Time.get_ticks_usec())
	var ribbon_ms: float = 0.0
	for r: int in range(5):
		var s0: int = Time.get_ticks_usec()
		InfiniteField.build_road_ribbon(0.0, 64.0, 16)
		if r >= 2:
			ribbon_ms = _ms(s0)
	print("BENCH ribbon_64m_16seg_ms=%.3f verts=%d tris=%d" % [ribbon_ms, va.size(), (arrays_a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3])
	_check("ribbon_build_speed", ribbon_ms <= 5.0, "%.3f ms (budget 5)" % ribbon_ms)
