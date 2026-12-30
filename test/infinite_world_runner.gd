extends Node3D
## Headless checks for the infinite world core: determinism, endless road,
## surfaces, chunk streaming, physics, biome blending and snow tint.

var failures: int = 0
var world: InfiniteWorld


func _ready() -> void:
	world = InfiniteWorld.new()
	add_child(world)
	await get_tree().physics_frame
	_run_math()
	_run_road()
	_run_streaming()
	_run_biomes()
	_run_snow()
	await _run_physics()
	print("INFINITE_WORLD_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, condition: bool, detail: String = "") -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _stream_all(focus: Vector3) -> void:
	for i: int in range(30):
		world.stream_update(focus)


func _run_math() -> void:
	_check("defaults", is_equal_approx(world.chunk_size, 96.0) and world.cells == 16 and world.load_radius == 2, "size=%.0f cells=%d radius=%d" % [world.chunk_size, world.cells, world.load_radius])
	var h1: float = world.height_at(123.4, -567.8)
	var probe_world: InfiniteWorld = InfiniteWorld.new()
	var h2: float = probe_world.height_at(123.4, -567.8)
	probe_world.free()
	_check("height_deterministic", is_equal_approx(h1, h2) and is_finite(h1), "h=%.3f" % h1)
	_check("height_far_finite", is_finite(world.height_at(50000.0, -40000.0)) and is_finite(world.height_at(-80000.0, 90000.0)), "ok")
	# Road point fields.
	var rp: Dictionary = world.road_point(321.0)
	var pos: Vector3 = rp["pos"] as Vector3
	var tan: Vector3 = rp["tangent"] as Vector3
	var right: Vector3 = rp["right"] as Vector3
	_check("road_point_fields", pos is Vector3 and tan.length() > 0.99 and absf(tan.dot(right)) < 0.001 and is_equal_approx(float(rp["y"]), pos.y), "pos=(%.1f,%.1f,%.1f)" % [pos.x, pos.y, pos.z])
	var nr: Dictionary = world.nearest_road(pos + right * 2.0)
	_check("nearest_road", bool(nr["valid"]) and absf(float(nr["dist"]) - 2.0) < 0.1 and absf(float(nr["half"]) - 3.6) < 0.01, "dist=%.2f" % float(nr["dist"]))


func _run_road() -> void:
	var prev: Vector3 = (world.road_point(-2000.0)["pos"] as Vector3)
	var max_dx: float = 0.0
	var max_dy: float = 0.0
	var bad: int = 0
	var travel: int = 0
	var prev_x: float = prev.x
	var site: int = -2000
	while site <= 2000:
		var rp: Dictionary = world.road_point(float(site))
		var p: Vector3 = rp["pos"] as Vector3
		if not is_finite(p.x) or not is_finite(p.y) or not is_finite(p.z):
			bad += 1
		if site > -2000:
			max_dx = maxf(max_dx, absf(p.x - prev_x))
			max_dy = maxf(max_dy, absf(p.y - prev.y))
			travel += 5
		prev_x = p.x
		prev = p
		site += 5
	_check("road_never_ends", bad == 0 and travel == 4000, "samples=%d bad=%d span=%dm" % [int(4000 / 5) + 1, bad, travel])
	_check("road_smooth_x", max_dx < 2.0, "max |dx|=%.3f m per 5 m" % max_dx)
	_check("road_continuous_y", max_dy < 1.5, "max |dy|=%.3f m per 5 m" % max_dy)
	var rp2: Dictionary = world.road_point(0.0)
	var p2: Vector3 = rp2["pos"] as Vector3
	var right2: Vector3 = rp2["right"] as Vector3
	_check("surface_asphalt_centre", world.surface_at(p2.x, p2.z, "grass") == "asphalt", "surface=%s" % world.surface_at(p2.x, p2.z, "grass"))
	var shoulder: Vector3 = p2 + right2 * 4.4
	_check("surface_dirt_shoulder", world.surface_at(shoulder.x, shoulder.z, "grass") == "dirt", "surface=%s" % world.surface_at(shoulder.x, shoulder.z, "grass"))
	var side: Vector3 = p2 + right2 * 30.0
	var side_surface: String = world.surface_at(side.x, side.z, "grass")
	_check("surface_offroad", side_surface == "grass" or side_surface == "dirt", "surface=%s" % side_surface)
	_check("surface_keeps_base", world.surface_at(side.x, side.z, "gravel") == "gravel", "base=gravel")


func _run_streaming() -> void:
	world = InfiniteWorld.new()
	add_child(world)
	world.stream_update(Vector3(0.0, 0.0, 0.0))
	_check("first_build_touches_focus", world.is_chunk_loaded(Vector2i(0, 0)) and world.loaded_chunk_count() == 1, "loaded=%d" % world.loaded_chunk_count())
	_stream_all(Vector3(0.0, 0.0, 0.0))
	_check("ring_loads_5x5", world.loaded_chunk_count() == 25, "loaded=%d" % world.loaded_chunk_count())
	var all_inside: bool = true
	for dz: int in range(-2, 3):
		for dx: int in range(-2, 3):
			if not world.is_chunk_loaded(Vector2i(dx, dz)):
				all_inside = false
	_check("ring_covers_radius", all_inside, "5x5 complete")
	# Travelling along +z pre-builds the strip one ring ahead, never behind.
	for i: int in range(20):
		world.stream_update(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0))
	_check("travel_strip_ahead", world.is_chunk_loaded(Vector2i(0, 3)) and world.is_chunk_loaded(Vector2i(0, -2)) and not world.is_chunk_loaded(Vector2i(0, -3)), "ahead=%s behind=%s loaded=%d" % [str(world.is_chunk_loaded(Vector2i(0, 3))), str(world.is_chunk_loaded(Vector2i(0, -3))), world.loaded_chunk_count()])
	_check("travel_strip_budget", world.loaded_chunk_count() <= 35, "loaded=%d" % world.loaded_chunk_count())
	for i: int in range(20):
		world.stream_update(Vector3(0.0, 0.0, 0.0))
	_check("still_ring_without_travel", world.loaded_chunk_count() == 25 and not world.is_chunk_loaded(Vector2i(0, 3)), "loaded=%d" % world.loaded_chunk_count())
	var chunk: Node3D = world.chunk_node(Vector2i(0, 0))
	_check("chunk_children", chunk != null and chunk.get_node_or_null("Terrain") != null and chunk.get_node_or_null("TerrainBody") != null and chunk.get_node_or_null("RoadDeck") != null and chunk.get_node_or_null("RoadBody") != null, "terrain+road present")
	var terrain: MeshInstance3D = chunk.get_node("Terrain") as MeshInstance3D
	var deck: MeshInstance3D = chunk.get_node_or_null("RoadDeck") as MeshInstance3D
	var verts: PackedVector3Array = terrain.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	_check("terrain_vertex_count", verts.size() == world.cells * world.cells * 6, "verts=%d" % verts.size())
	# Shared road vertices on the chunk border z = 96 in both neighbours.
	var nxt: Node3D = world.chunk_node(Vector2i(0, 1))
	var nxt_deck: MeshInstance3D = nxt.get_node_or_null("RoadDeck") as MeshInstance3D if nxt != null else null
	var a_edge: PackedVector3Array = _border_vertices(deck, true)
	var b_edge: PackedVector3Array = _border_vertices(nxt_deck, false)
	var shared_ok: bool = a_edge.size() > 0 and a_edge.size() == b_edge.size()
	if shared_ok:
		for i: int in range(a_edge.size()):
			if not a_edge[i].is_equal_approx(b_edge[i]):
				shared_ok = false
				break
	_check("road_mesh_shared_border", shared_ok, "verts_a=%d verts_b=%d" % [a_edge.size(), b_edge.size()])
	var body: StaticBody3D = chunk.get_node("TerrainBody") as StaticBody3D
	_check("terrain_meta", str(body.get_meta("surface")) == "grass" and str(body.get_meta("kind")) == "ground", "meta ok")
	var road_body: StaticBody3D = chunk.get_node("RoadBody") as StaticBody3D
	_check("road_meta", str(road_body.get_meta("surface")) == "asphalt", "surface=asphalt")
	# Trees: MultiMesh with casts shadow on, none inside the road corridor.
	var tree_count: int = 0
	var inside_road: int = 0
	for child: Node in chunk.get_children():
		if child is MultiMeshInstance3D and (child.name == "Pines" or child.name == "Oaks"):
			var mmi: MultiMeshInstance3D = child as MultiMeshInstance3D
			tree_count += mmi.multimesh.instance_count
			for i: int in range(mmi.multimesh.instance_count):
				var p: Vector3 = mmi.multimesh.get_instance_transform(i).origin
				if world.road.lateral(p.x, p.z) < InfiniteRoadField.ROAD_HALF + InfiniteRoadField.SHOULDER:
					inside_road += 1
	_check("trees_per_chunk", tree_count >= 20 and tree_count <= 60, "trees=%d" % tree_count)
	_check("trees_avoid_road", inside_road == 0, "inside=%d" % inside_road)

	# Determinism: a fresh world produces the identical chunk geometry.
	var fresh: InfiniteWorld = InfiniteWorld.new()
	add_child(fresh)
	fresh.stream_update(Vector3(0.0, 0.0, 0.0))
	var fresh_chunk: Node3D = fresh.chunk_node(Vector2i(0, 0))
	var fresh_terrain: MeshInstance3D = fresh_chunk.get_node("Terrain") as MeshInstance3D
	var fresh_verts: PackedVector3Array = fresh_terrain.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var same: bool = fresh_verts.size() == verts.size()
	if same:
		for i: int in range(0, verts.size(), 7):
			if not verts[i].is_equal_approx(fresh_verts[i]):
				same = false
				break
	var fresh_road: MeshInstance3D = fresh_chunk.get_node_or_null("RoadDeck") as MeshInstance3D
	var fresh_edge: PackedVector3Array = _border_vertices(fresh_road, true)
	var same_edge: bool = fresh_edge.size() == a_edge.size()
	for i: int in range(mini(fresh_edge.size(), a_edge.size())):
		if not fresh_edge[i].is_equal_approx(a_edge[i]):
			same_edge = false
	_check("deterministic_chunk", same and same_edge, "verts=%d equal=%s" % [verts.size(), str(same)])
	fresh.queue_free()

	# Teleport 2 km ahead repeatedly: bounded ring and focus chunk always loaded.
	var max_loaded: int = 0
	var ring_change_worst_ms: float = 0.0
	for step: int in range(10):
		var focus: Vector3 = Vector3(120.0, 0.0, 2000.0 + float(step) * 200.0)
		world.stream_update(focus)
		var t0: int = Time.get_ticks_usec()
		_stream_all(focus)
		ring_change_worst_ms = maxf(ring_change_worst_ms, float(Time.get_ticks_usec() - t0) / 1000.0)
		max_loaded = maxi(max_loaded, world.loaded_chunk_count())
		var cell: Vector2i = Vector2i(floori(focus.x / world.chunk_size), floori(focus.z / world.chunk_size))
		if step == 9:
			_check("focus_chunk_loaded", world.is_chunk_loaded(cell), "cell=%s" % str(cell))
	world.stream_update(Vector3(120.0, 0.0, 2000.0 + 9.0 * 200.0))
	_check("ring_bounded", max_loaded <= 25 and world.loaded_chunk_count() <= 25 and world.loaded_chunk_count() >= 9, "max=%d now=%d" % [max_loaded, world.loaded_chunk_count()])
	var avg_build: float = world.build_ms_total / maxf(1.0, float(world.build_count))
	var sorted_times: Array[float] = world.build_times.duplicate()
	sorted_times.sort()
	var median_build: float = sorted_times[sorted_times.size() / 2] if not sorted_times.is_empty() else 0.0
	var p90_build: float = sorted_times[int(float(sorted_times.size()) * 0.9)] if not sorted_times.is_empty() else 0.0
	_check("build_budget", median_build <= 3.0 and avg_build <= 4.0, "median=%.2f ms p90=%.2f ms avg=%.2f ms max=%.2f ms chunks=%d" % [median_build, p90_build, avg_build, world.build_ms_max, world.build_count])
	_check("ring_change_ms", ring_change_worst_ms < 1000.0, "worst_10_ring_changes=%.1f ms (%.1f ms/chunk)" % [ring_change_worst_ms, ring_change_worst_ms / 10.0])
	world.queue_free()
	await get_tree().process_frame
	world = InfiniteWorld.new()
	add_child(world)


func _border_vertices(node: MeshInstance3D, _take_max: bool) -> PackedVector3Array:
	if node == null or node.mesh == null:
		return PackedVector3Array()
	var verts: PackedVector3Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var unique: Array[Vector3] = []
	for p: Vector3 in verts:
		if absf(p.z - 96.0) > 1.6:
			continue
		var found: bool = false
		for q: Vector3 in unique:
			if q.is_equal_approx(p):
				found = true
				break
		if not found:
			unique.append(p)
	unique.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	var out: PackedVector3Array = PackedVector3Array()
	for q: Vector3 in unique:
		out.append(q)
	return out


func _run_biomes() -> void:
	var counts: Dictionary = {"vale_sereno": 0, "alta_montanha": 0, "costa_dourada": 0}
	for iz: int in range(-4, 5):
		for ix: int in range(-4, 5):
			var b: String = world.biome_at(float(ix) * 700.0, float(iz) * 700.0)
			counts[b] = int(counts[b]) + 1
	_check("biomes_three_present", int(counts["vale_sereno"]) > 0 and int(counts["alta_montanha"]) > 0 and int(counts["costa_dourada"]) > 0, "%s" % str(counts))
	var alpine_sum: float = 0.0
	var coast_sum: float = 0.0
	var alpine_n: int = 0
	var coast_n: int = 0
	for iz: int in range(-6, 7):
		for ix: int in range(-6, 7):
			var x: float = float(ix) * 600.0
			var z: float = float(iz) * 600.0
			var b2: String = world.biome_at(x, z)
			var h: float = world.height_at(x, z)
			if b2 == "alta_montanha":
				alpine_sum += absf(h)
				alpine_n += 1
			elif b2 == "costa_dourada":
				coast_sum += absf(h)
				coast_n += 1
	var alpine_avg: float = alpine_sum / maxf(1.0, float(alpine_n))
	var coast_avg: float = coast_sum / maxf(1.0, float(coast_n))
	_check("biome_heights_differ", alpine_n > 0 and coast_n > 0 and alpine_avg > coast_avg * 1.3, "alpine_avg=%.2f coast_avg=%.2f" % [alpine_avg, coast_avg])
	# Blending: sampling along a line across all three biomes must show smooth
	# height (no jump larger than the local slope allows).
	var max_step: float = 0.0
	var prev_h: float = world._base_height(-3000.0, 4000.0)
	for i: int in range(1, 1201):
		var x2: float = -3000.0 + float(i) * 5.0
		var h2: float = world._base_height(x2, 4000.0)
		max_step = maxf(max_step, absf(h2 - prev_h))
		prev_h = h2
	_check("biome_blend_continuous", max_step < 1.6, "max_step=%.2f m per 5 m" % max_step)


func _run_snow() -> void:
	world.set_snow_level(1.0)
	var snowy: float = float(world.terrain_material.get_shader_parameter("snow_level"))
	_check("snow_tints_terrain", world.snow_level == 1.0 and is_equal_approx(snowy, 1.0), "shader snow=%.2f" % snowy)
	world.set_snow_level(0.0)
	var clear: float = float(world.terrain_material.get_shader_parameter("snow_level"))
	_check("clear_restores_terrain", world.snow_level == 0.0 and is_zero_approx(clear), "shader snow=%.2f" % clear)


func _run_physics() -> void:
	var focus: Vector3 = Vector3(0.0, 0.0, 0.0)
	_stream_all(focus)
	var probe: InfiniteWorld = InfiniteWorld.new()
	add_child(probe)
	probe.stream_update(Vector3(0.0, 0.0, 0.0))
	for i: int in range(30):
		probe.stream_update(Vector3(0.0, 0.0, 0.0))
	var body: RigidBody3D = RigidBody3D.new()
	body.mass = 1.0
	var shape: CollisionShape3D = CollisionShape3D.new()
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = 0.35
	shape.shape = sphere
	body.add_child(shape)
	var px: float = 144.0
	var pz: float = 48.0
	var ground: float = probe.height_at(px, pz)
	body.position = Vector3(px, ground + 2.0, pz)
	probe.add_child(body)
	for i: int in range(150):
		await get_tree().physics_frame
	var rest_gap: float = body.position.y - 0.35 - ground
	var speed: float = body.linear_velocity.length()
	_check("physics_lands_near_ground", absf(rest_gap) < 0.4 and speed < 0.4, "gap=%.3f m speed=%.3f" % [rest_gap, speed])
	probe.queue_free()
	world.queue_free()
	await get_tree().process_frame
	world = InfiniteWorld.new()
	add_child(world)
