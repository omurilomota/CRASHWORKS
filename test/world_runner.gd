extends Node3D
## Headless checks for the streaming infinite world behind DriveWorld: the road
## never ends, the selected region is the biome where the drive starts, chunks
## stream around the focus, terrain meets the road, colliders carry surfaces,
## props and puddles follow the road and the weather changes surface names.

var failures: int = 0
var world: DriveWorld


func _ready() -> void:
	world = DriveWorld.new()
	add_child(world)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_run()
	print("WORLD_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _run() -> void:
	var infinite: InfiniteWorld = world.infinite
	_check("infinite_present", infinite != null and world.network != null, "infinite=%s" % str(infinite != null))

	# Road continuity: 4 km ahead of the spawn stays finite and smooth.
	var bad: int = 0
	var max_dx: float = 0.0
	var max_dy: float = 0.0
	var prev: Dictionary = infinite.road_point(world.spawn_z)
	for i: int in range(1, 801):
		var point: Dictionary = infinite.road_point(world.spawn_z + float(i) * 5.0)
		var pos: Vector3 = point["pos"] as Vector3
		var tangent: Vector3 = point["tangent"] as Vector3
		if not (is_finite(pos.x) and is_finite(pos.z) and is_finite(pos.y)) or tangent.length() < 0.99:
			bad += 1
		var prev_pos: Vector3 = prev["pos"] as Vector3
		max_dx = maxf(max_dx, absf(pos.x - prev_pos.x))
		max_dy = maxf(max_dy, absf(pos.y - prev_pos.y))
		prev = point
	_check("road_never_ends", bad == 0 and max_dx < 2.0 and max_dy < 1.5, "bad=%d max|dx|=%.3f max|dy|=%.3f" % [bad, max_dx, max_dy])

	# Spawn: on the asphalt, lifted like the old spawn and inside the chosen biome.
	var spawn: Transform3D = world.spawn_transform()
	var near_spawn: Dictionary = world.network.nearest(spawn.origin.x, spawn.origin.z)
	_check("spawn_on_road", bool(near_spawn["valid"]) and float(near_spawn["dist"]) < 0.5, "dist=%.2f" % float(near_spawn["dist"]))
	_check("spawn_lifted", absf(spawn.origin.y - (float(near_spawn["y"]) + DriveWorld.SPAWN_LIFT)) < 0.05, "y=%.2f road=%.2f" % [spawn.origin.y, float(near_spawn["y"])])
	var spawn_biome: String = infinite.biome_at(spawn.origin.x, spawn.origin.z)
	_check("spawn_in_region_biome", spawn_biome == world.region_id, "biome=%s region=%s" % [spawn_biome, world.region_id])

	# Every region finds a start: the map really changes with the choice.
	var starts_ok: bool = true
	var starts_detail: String = ""
	for region_id: String in InfiniteBiomeField.IDS:
		var z: float = world._pick_spawn_z(region_id)
		var x: float = (infinite.road_point(z)["pos"] as Vector3).x
		var found: String = infinite.biome_at(x, z)
		if found != region_id:
			starts_ok = false
		starts_detail += "%s@%.0f=%s " % [region_id, z, found]
	_check("regions_find_their_biome", starts_ok, starts_detail.strip_edges())

	# Reset points snap back onto the road with the spawn lift.
	var target_point: Dictionary = infinite.road_point(world.spawn_z + 120.0)
	var off_road: Vector3 = (target_point["pos"] as Vector3) + (target_point["right"] as Vector3) * 26.0
	var reset: Transform3D = world.reset_transform(off_road)
	var near_reset: Dictionary = world.network.nearest(reset.origin.x, reset.origin.z)
	_check("reset_snaps_to_road", float(near_reset["dist"]) < 0.6 and absf(reset.origin.y - (float(near_reset["y"]) + DriveWorld.SPAWN_LIFT)) < 0.05, "dist=%.2f y=%.2f road=%.2f" % [float(near_reset["dist"]), reset.origin.y, float(near_reset["y"])])

	# Terrain is carved down to meet the road at the shoulder.
	var shoulder_point: Dictionary = infinite.road_point(world.spawn_z + 6.0)
	var shoulder_pos: Vector3 = (shoulder_point["pos"] as Vector3) + (shoulder_point["right"] as Vector3) * 6.5
	var ground_y: float = world.terrain_height(shoulder_pos.x, shoulder_pos.z)
	var road_y: float = float(shoulder_point["y"])
	_check("terrain_meets_road", absf(ground_y - road_y) < 2.0, "ground=%.2f road=%.2f" % [ground_y, road_y])

	# Chunk streaming around the focus keeps the ring bounded and follows the car.
	var loaded_at_start: int = infinite.loaded_chunk_count()
	_check("chunks_streamed", loaded_at_start >= 9 and loaded_at_start <= 25, "loaded=%d" % loaded_at_start)
	var spawn_cell: Vector2i = Vector2i(floori(spawn.origin.x / infinite.chunk_size), floori(spawn.origin.z / infinite.chunk_size))
	_check("spawn_chunk_loaded", infinite.is_chunk_loaded(spawn_cell), "cell=%s" % str(spawn_cell))
	var far_focus: Vector3 = spawn.origin + Vector3(0.0, 0.0, infinite.chunk_size * 3.0)
	var steps: int = 0
	while steps < 80:
		infinite.stream_update(far_focus)
		steps += 1
		if infinite.is_chunk_loaded(Vector2i(floori(far_focus.x / infinite.chunk_size), floori(far_focus.z / infinite.chunk_size))):
			break
	var far_cell: Vector2i = Vector2i(floori(far_focus.x / infinite.chunk_size), floori(far_focus.z / infinite.chunk_size))
	_check("stream_follows_focus", infinite.is_chunk_loaded(far_cell) and infinite.loaded_chunk_count() <= 25, "steps=%d loaded=%d" % [steps, infinite.loaded_chunk_count()])
	_check("stream_frees_behind", not infinite.is_chunk_loaded(spawn_cell), "spawn cell freed")
	var spawn_back: bool = false
	steps = 0
	while steps < 80 and not spawn_back:
		infinite.stream_update(spawn.origin)
		steps += 1
		spawn_back = infinite.is_chunk_loaded(spawn_cell)
	_check("stream_returns_to_spawn", spawn_back, "steps=%d" % steps)

	# Colliders in the spawn chunk carry the surface metadata the car reads.
	var spawn_chunk: Node3D = infinite.chunk_node(spawn_cell)
	var terrain_body: Object = spawn_chunk.get_node_or_null("TerrainBody") if spawn_chunk != null else null
	var road_body: Object = spawn_chunk.get_node_or_null("RoadBody") if spawn_chunk != null else null
	_check("terrain_collider", terrain_body is StaticBody3D and str(terrain_body.get_meta("surface")) == "grass", "surface=grass")
	_check("road_collider", road_body is StaticBody3D and str(road_body.get_meta("surface")) == "asphalt", "surface=asphalt")
	var road_chunk_cell: Vector2i = Vector2i(floori(float(shoulder_point["pos"].x) / infinite.chunk_size), floori(float(shoulder_point["pos"].z) / infinite.chunk_size))
	if not infinite.is_chunk_loaded(road_chunk_cell):
		var guard: int = 0
		while guard < 80 and not infinite.is_chunk_loaded(road_chunk_cell):
			infinite.stream_update(shoulder_point["pos"] as Vector3)
			guard += 1

	# Props and puddles are placed relative to the road ahead of the spawn.
	_check("props_count", world.props.dynamic_props.size() >= 24, "props=%d" % world.props.dynamic_props.size())
	_check("puddles", world.puddles.size() == 5, "puddles=%d" % world.puddles.size())
	var puddle: Dictionary = world.puddles[0]
	var center: Vector2 = puddle["center"] as Vector2
	var sample_pos: Vector3 = Vector3(center.x, float(puddle["y"]), center.y)
	_check("puddle_surface", world.surface_for(sample_pos, "asphalt") == "puddle", "surface=%s" % world.surface_for(sample_pos, "asphalt"))
	var road_center: Vector3 = (shoulder_point["pos"] as Vector3)
	_check("asphalt_surface", world.surface_for(road_center, "grass") == "asphalt", "surface=%s" % world.surface_for(road_center, "grass"))
	var side_pos: Vector3 = road_center + (shoulder_point["right"] as Vector3) * 40.0
	_check("grass_surface", world.surface_for(side_pos, "grass") == "grass", "surface=%s" % world.surface_for(side_pos, "grass"))
	var floating: int = 0
	for entry: Dictionary in world.props.dynamic_props:
		var node: RigidBody3D = entry.get("body") as RigidBody3D
		if node == null:
			continue
		var ground: float = world.terrain_height(node.global_position.x, node.global_position.z)
		if node.global_position.y - ground > 3.0:
			floating += 1
	_check("props_not_floating", floating == 0, "floating=%d of %d" % [floating, world.props.dynamic_props.size()])

	# Weather changes surface names, terrain tint and puddle sizes, then clears.
	var base_radius: Vector2 = world.puddles[0]["radii"] as Vector2
	world.set_weather(1.0, 0.0)
	var wet_surface: String = world.surface_for(road_center, "grass")
	var wet_puddle: float = (world.puddles[0]["radii"] as Vector2).x
	_check("rain_wets_asphalt", wet_surface == "asphalt_wet", "surface=%s" % wet_surface)
	_check("rain_grows_puddles", wet_puddle > base_radius.x * 1.2, "radius=%.2f -> %.2f" % [base_radius.x, wet_puddle])
	world.set_weather(0.0, 1.0)
	var snow_surface: String = world.surface_for(road_center, "grass")
	var snowy_ground: float = float(infinite.terrain_material.get_shader_parameter("snow_level"))
	_check("snow_covers_surfaces", snow_surface == "snow", "surface=%s" % snow_surface)
	_check("snow_covers_ground", infinite.snow_level == 1.0 and is_equal_approx(snowy_ground, 1.0), "shader snow=%.2f" % snowy_ground)
	world.set_weather(0.0, 0.0)
	var dry_surface: String = world.surface_for(road_center, "grass")
	var clear_ground: float = float(infinite.terrain_material.get_shader_parameter("snow_level"))
	_check("clear_restores_world", dry_surface == "asphalt" and infinite.snow_level == 0.0 and is_zero_approx(clear_ground), "surface=%s shader snow=%.2f" % [dry_surface, clear_ground])

	# Sun, environment and atmosphere exist.
	_check("sun_and_environment", world.sun != null and world.environment != null and world.atmosphere != null, "light=%s" % str(world.sun != null))
