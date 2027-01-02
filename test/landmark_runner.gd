extends Node3D
## Headless checks for the roadside landmarks: sites repeat every ~720 m with a
## deterministic jitter, each biome gets its own set, every site builds meshes
## and colliders inside the chunk ring, no building sits on the road, night
## lights the windows and the build stays inside the chunk budget.
## Run: godot --headless --path . test/landmark_runner.tscn

var failures: int = 0
var world: DriveWorld


func _ready() -> void:
	world = DriveWorld.new()
	add_child(world)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_run()
	print("LANDMARK_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _run() -> void:
	var infinite: InfiniteWorld = world.infinite
	var lm: InfiniteLandmarkField = infinite.landmarks
	_check("landmark_field", lm != null and infinite.landmark_material != null, "field + landmark material")

	# Sites are deterministic and sit every ~720 m (jitter keeps them apart).
	var spacing_ok: bool = true
	var deterministic: bool = true
	for i: int in range(-3, 6):
		var z: float = lm.site_z(i)
		var next_z: float = lm.site_z(i + 1)
		if next_z - z < 400.0 or next_z - z > 1040.0:
			spacing_ok = false
		if not is_equal_approx(z, lm.site_z(i)):
			deterministic = false
	_check("site_spacing", spacing_ok, "z=%.0f..%.0f" % [lm.site_z(-3), lm.site_z(5)])
	_check("site_deterministic", deterministic, "same index -> same z")

	# Biomes all produce their sets over a long stretch of road.
	var biomes: Dictionary = {}
	for i: int in range(-12, 24):
		var biome: String = lm.site_biome(i)
		biomes[biome] = int(biomes.get(biome, 0)) + 1
	_check("biomes_covered", biomes.size() == 3, str(biomes))

	# The spawn ring must contain at least one landmark mesh and its colliders.
	var meshes: int = 0
	var bodies: int = 0
	var shapes: int = 0
	var windows: int = 0
	var on_road: int = 0
	var sample_site: int = 0
	for i: int in range(-2, 3):
		for key: Vector2i in infinite._loaded.keys():
			var chunk: Node3D = infinite.chunk_node(key)
			if chunk == null:
				continue
			var mesh_node: MeshInstance3D = chunk.get_node_or_null("Landmarks") as MeshInstance3D
			if mesh_node != null and mesh_node.mesh != null:
				meshes += 1
				var box: AABB = mesh_node.mesh.get_aabb()
				# Every landmark vertex must sit beside the road, never on it.
				var arrays: Array = mesh_node.mesh.surface_get_arrays(0)
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
				var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] as PackedColorArray
				for c: Color in colors:
					if c.a < 0.9:
						windows += 1
						break
				for v: Vector3 in verts:
					if infinite.road.lateral(v.x, v.z) < InfiniteRoadField.CARVE_START - 1.0:
						on_road += 1
			var body: StaticBody3D = chunk.get_node_or_null("LandmarkBody") as StaticBody3D
			if body != null:
				bodies += 1
				shapes += body.get_child_count()
				if shapes > 0 and sample_site == 0:
					sample_site = 1
		break
	_check("landmark_meshes_present", meshes > 0 and windows > 0, "meshes=%d windows=%d" % [meshes, windows])
	_check("landmark_colliders", bodies > 0 and shapes >= bodies, "bodies=%d shapes=%d" % [bodies, shapes])
	_check("landmarks_off_road", on_road == 0, "vertices on road=%d" % on_road)

	# Night turns the window material warm and bright; day cools it back down.
	world.atmosphere.apply_profile("night", true)
	var night_energy: float = float(infinite.landmark_material.get_shader_parameter("glow_energy"))
	world.atmosphere.apply_profile("golden", true)
	var day_energy: float = float(infinite.landmark_material.get_shader_parameter("glow_energy"))
	_check("windows_lit_at_night", night_energy > 1.0, "energy=%.2f" % night_energy)
	_check("windows_dark_by_day", is_zero_approx(day_energy), "energy=%.2f" % day_energy)

	# Build cost stays inside the chunk budget with landmarks included.
	var worst: float = 0.0
	for key: Vector2i in infinite._loaded.keys():
		worst = maxf(worst, infinite.build_ms_max)
	_check("build_budget", worst < 12.0, "worst chunk build=%.2f ms" % worst)

	# Town: carried by the same landmark field, with a market sign on the square.
	var town_z: float = lm.town_z(0)
	var town_focus: Vector3 = infinite.road_point(town_z)["pos"] as Vector3
	for i: int in range(30):
		world.stream_update(town_focus, Vector3(0.0, 0.0, 1.0) if i < 24 else Vector3.ZERO)
	var town_chunks: int = 0
	var town_sign: bool = false
	for key: Vector2i in infinite._loaded.keys():
		var chunk: Node3D = infinite.chunk_node(key)
		if chunk == null:
			continue
		if chunk.get_node_or_null("Town") != null:
			town_chunks += 1
		for child: Node in chunk.get_children():
			if child is Label3D and (child as Label3D).text == "MERCADO":
				town_sign = true
	_check("town_built", town_chunks > 0 and town_sign, "chunks=%d sign=%s z=%.0f" % [town_chunks, str(town_sign), town_z])

	# Determinism: rebuilding a chunk yields the same landmark geometry.
	var center: Vector2i = Vector2i(0, 0)
	var first_chunk: Node3D = infinite.chunk_node(center)
	var aabb_a: AABB = AABB()
	if first_chunk != null and first_chunk.get_node_or_null("Landmarks") != null:
		aabb_a = (first_chunk.get_node("Landmarks") as MeshInstance3D).mesh.get_aabb()
	var rebuilt: Node3D = infinite._builder.build(center)
	var aabb_b: AABB = AABB()
	if rebuilt.get_node_or_null("Landmarks") != null:
		aabb_b = (rebuilt.get_node("Landmarks") as MeshInstance3D).mesh.get_aabb()
	rebuilt.free()
	_check("landmark_deterministic_geometry", aabb_a == aabb_b, "same AABB=%s" % str(aabb_a == aabb_b))
