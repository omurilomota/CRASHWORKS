extends Node3D
## Headless checks for the generated world: roads, terrain carving, colliders,
## scenery, props, puddles and reset points.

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
	_check("roads_count", world.network.roads.size() == 3, "roads=%d" % world.network.roads.size())
	var loop: Dictionary = world.network.roads[0]
	_check("loop_closed", bool(loop["closed"]) and (loop["centers"] as Array).size() > 150, "samples=%d length=%.0f m" % [(loop["centers"] as Array).size(), float(loop["length"])])
	var trail: Dictionary = world.network.roads[1]
	_check("trail_length", float(trail["length"]) > 350.0, "length=%.0f m" % float(trail["length"]))
	_check("terrain_grid", world.heights.size() == DriveWorld.GRID, "rows=%d" % world.heights.size())

	var spawn: Transform3D = world.spawn_transform()
	var near_spawn: Dictionary = world.network.nearest(spawn.origin.x, spawn.origin.z)
	_check("spawn_on_road", bool(near_spawn["valid"]) and float(near_spawn["dist"]) < 0.5, "dist=%.2f" % float(near_spawn["dist"]))
	_check("spawn_lifted", absf(spawn.origin.y - (float(near_spawn["y"]) + 0.62)) < 0.05, "y=%.2f road=%.2f" % [spawn.origin.y, float(near_spawn["y"])])
	var ground_y: float = world.height_at(spawn.origin.x + 18.0, spawn.origin.z + 6.0)
	var road_y: float = float(world.network.nearest(spawn.origin.x, spawn.origin.z)["y"])
	_check("terrain_meets_road", absf(ground_y - road_y) < 4.0, "ground=%.2f road=%.2f" % [ground_y, road_y])

	var reset: Transform3D = world.reset_transform(Vector3(40.0, 20.0, 70.0))
	var near_reset: Dictionary = world.network.nearest(reset.origin.x, reset.origin.z)
	_check("reset_snaps_to_road", float(near_reset["dist"]) < 0.6, "dist=%.2f" % float(near_reset["dist"]))

	var road_bodies: int = 0
	for child: Node in world.get_node("Roads").get_children():
		if child is StaticBody3D:
			road_bodies += 1
	_check("road_colliders", road_bodies == 3, "bodies=%d" % road_bodies)
	_check("terrain_collider", world.grass_body != null and world.grass_body.get_meta("surface") == "grass", "surface=grass")

	var trees: int = 0
	var rocks: int = 0
	for child: Node in world.scenery.get_children():
		if child is MultiMeshInstance3D:
			var mmi: MultiMeshInstance3D = child as MultiMeshInstance3D
			if mmi.name == "Rocks":
				rocks = mmi.multimesh.instance_count
			elif mmi.name != "Reeds":
				trees += mmi.multimesh.instance_count
	_check("trees_scattered", trees > 150, "trees=%d" % trees)
	_check("rocks_scattered", rocks > 25, "rocks=%d" % rocks)
	_check("scenery_colliders", world.scenery._collider_body.get_child_count() > 40, "shapes=%d" % world.scenery._collider_body.get_child_count())
	_check("building_colliders", world.buildings.colliders.get_child_count() >= 12, "shapes=%d" % world.buildings.colliders.get_child_count())
	_check("windmill_blades", world.buildings.blades != null, "present")
	_check("props_count", world.props.dynamic_props.size() >= 24, "props=%d" % world.props.dynamic_props.size())
	_check("puddles", world.puddles.size() == 5, "puddles=%d" % world.puddles.size())

	var puddle: Dictionary = world.puddles[0]
	var center: Vector2 = puddle["center"] as Vector2
	var sample_pos: Vector3 = Vector3(center.x, float(puddle["y"]), center.y)
	_check("puddle_surface", world.surface_for(sample_pos, "asphalt") == "puddle", "surface=puddle")
	_check("grass_surface", world.surface_for(Vector3(-20.0, 0.0, 40.0), "grass") == "grass", "surface=grass")

	# Sun, environment and boundary exist.
	_check("sun_and_environment", world.sun != null and world.environment != null, "light=%s" % str(world.sun != null))
	_check("boundary_collider", world.get_node_or_null("Boundary") != null, "present")

	# Road surface samples over each road resolve to their surface metadata.
	for road: Dictionary in world.network.roads:
		var centers: Array = road["centers"]
		var mid: Vector3 = centers[centers.size() / 2] as Vector3
		var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state if world.is_inside_tree() else null
		if space != null:
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(mid + Vector3(0.0, 5.0, 0.0), mid - Vector3(0.0, 3.0, 0.0)))
			var hit_surface: String = str((hit.get("collider") as Object).get_meta("surface")) if not hit.is_empty() and hit.get("collider") != null and (hit.get("collider") as Object).has_meta("surface") else "none"
			_check("road_%s_collider_surface" % road["id"], hit_surface == str(road["surface"]), "found=%s expected=%s" % [hit_surface, str(road["surface"])])

	# Level-2 architecture and roads: junction snapping, curbs/lines/bridge,
	# guardrails, village density and reserved zones.
	var loop_centers: Array = loop["centers"]
	var trail_centers: Array = trail["centers"]
	var trail_start: Vector3 = trail_centers[0] as Vector3
	var trail_end: Vector3 = trail_centers[trail_centers.size() - 1] as Vector3
	var spur_start: Vector3 = (world.network.roads[2]["centers"] as Array)[0] as Vector3
	_check("junction_trail_start_flush", _dist_to_polyline(trail_start, loop_centers, true) < 0.05, "dist=%.3f" % _dist_to_polyline(trail_start, loop_centers, true))
	_check("junction_trail_end_flush", _dist_to_polyline(trail_end, loop_centers, true) < 0.05, "dist=%.3f" % _dist_to_polyline(trail_end, loop_centers, true))
	_check("junction_spur_start_flush", _dist_to_polyline(spur_start, loop_centers, true) < 0.05, "dist=%.3f" % _dist_to_polyline(spur_start, loop_centers, true))
	var roads_node: Node = world.get_node("Roads")
	var furniture: Node = roads_node.get_node_or_null("RoadFurniture")
	var furniture_shapes: int = (furniture.get_node("RoadFurnitureBody") as StaticBody3D).get_child_count() if furniture != null else 0
	_check("road_furniture_colliders", furniture != null and furniture_shapes >= 20, "shapes=%d" % furniture_shapes)
	var detail_ok: bool = roads_node.get_node_or_null("RoadCurbs") != null and roads_node.get_node_or_null("RoadLines") != null and roads_node.get_node_or_null("RoadBridge") != null and roads_node.get_node_or_null("RoadStream") != null and roads_node.get_node_or_null("RoadGuardrails") != null
	_check("road_detail_meshes", detail_ok, "curbs+lines+bridge+stream+guardrails")
	var houses: int = world.buildings._spots.size()
	_check("village_density", houses >= 9, "houses=%d" % houses)
	var chapel_origin: Vector3 = world.buildings._chapel["origin"] as Vector3
	_check("village_reserved_zones", world.buildings.is_reserved(chapel_origin.x, chapel_origin.z) and world.buildings._reserved.size() >= 12, "zones=%d" % world.buildings._reserved.size())
	_check("proc_textures_cached", ProcTex.texture("roof") != null and ProcTex.texture("asphalt") != null and ProcTex.texture("stone") != null, "roof+asphalt+stone")
	# Ground queries follow the rendered triangles exactly so props and trees sit on the mesh.
	var mismatch: float = 0.0
	var face_count: int = world.terrain_faces.size() / 3
	var stride: int = maxi(1, face_count / 150)
	for k: int in range(0, face_count, stride):
		var a: Vector3 = world.terrain_faces[k * 3]
		var b: Vector3 = world.terrain_faces[k * 3 + 1]
		var c: Vector3 = world.terrain_faces[k * 3 + 2]
		var centroid: Vector3 = (a + b + c) / 3.0
		mismatch = maxf(mismatch, absf(world.terrain_height(centroid.x, centroid.z) - centroid.y))
	_check("terrain_height_matches_mesh", mismatch < 0.02, "max=%.4f m" % mismatch)
	var floating: int = 0
	for entry: Dictionary in world.props.dynamic_props:
		var node: RigidBody3D = entry.get("body") as RigidBody3D
		if node == null:
			continue
		var ground: float = world.terrain_height(node.global_position.x, node.global_position.z)
		if node.global_position.y - ground > 3.0:
			floating += 1
	_check("props_not_floating", floating == 0, "floating=%d of %d" % [floating, world.props.dynamic_props.size()])


func _dist_to_polyline(point: Vector3, centers: Array, closed: bool) -> float:
	var n: int = centers.size()
	var segments: int = n if closed else n - 1
	var best: float = INF
	for i: int in range(segments):
		var a: Vector3 = centers[i] as Vector3
		var b: Vector3 = centers[(i + 1) % n] as Vector3
		var abx: float = b.x - a.x
		var abz: float = b.z - a.z
		var apx: float = point.x - a.x
		var apz: float = point.z - a.z
		var len2: float = abx * abx + abz * abz
		var t: float = clampf((apx * abx + apz * abz) / maxf(len2, 0.0001), 0.0, 1.0)
		var dx: float = a.x + abx * t - point.x
		var dz: float = a.z + abz * t - point.z
		best = minf(best, sqrt(dx * dx + dz * dz))
	return best
