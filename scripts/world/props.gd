@tool
class_name DriveProps
extends Node3D
## Light interactive scenery: cones, barrels, crates, hay bales, barriers and
## puddles. Props are real rigid bodies that can be knocked around.

var world: DriveWorld
var material: StandardMaterial3D
var dynamic_props: Array[Dictionary] = []
var puddle_material: StandardMaterial3D
var puddle_nodes: Array[MeshInstance3D] = []
var puddle_base_radii: Array[Vector2] = []


func build(p_world: DriveWorld) -> void:
	world = p_world
	material = MeshMerge.vertex_color_material(0.85)
	puddle_material = StandardMaterial3D.new()
	puddle_material.albedo_color = Color(0.2, 0.36, 0.44, 0.82)
	puddle_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puddle_material.roughness = 0.05
	puddle_material.metallic = 0.35
	puddle_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_build_puddles()
	_build_cones()
	_build_barrels()
	_build_crates()
	_build_hay()
	_build_barriers()


func reset_all() -> void:
	for entry: Dictionary in dynamic_props:
		var body: RigidBody3D = entry["body"] as RigidBody3D
		if not is_instance_valid(body):
			continue
		var home: Transform3D = entry["xf"] as Transform3D
		home.origin += Vector3(0.0, 0.05, 0.0)
		body.freeze = true
		body.global_transform = home
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		body.freeze = false
		body.sleeping = true


func _ground(x: float, z: float, lift: float = 0.0) -> Vector3:
	return Vector3(x, world.terrain_height(x, z) + lift, z)


## Road-relative placement frame: `dz` metres ahead of the spawn along the
## analytic road, `lateral` metres to the right of its center. `road` sits on
## the asphalt deck, `ground` snaps to the terrain, `angle` follows the road.
func _road_frame(dz: float, lateral: float) -> Dictionary:
	var point: Dictionary = world.infinite.road_point(world.spawn_z + dz)
	var pos: Vector3 = point["pos"] as Vector3
	var right: Vector3 = point["right"] as Vector3
	var tangent: Vector3 = point["tangent"] as Vector3
	var xz: Vector3 = pos + right * lateral
	return {
		"road": Vector3(xz.x, pos.y, xz.z),
		"ground": _ground(xz.x, xz.z),
		"angle": atan2(tangent.x, tangent.z),
	}


func _build_puddles() -> void:
	var spots: Array = [
		[22.0, 1.2, 3.3, 1.9],
		[64.0, -1.3, 2.7, 1.5],
		[108.0, 1.1, 3.6, 1.8],
		[165.0, -1.2, 2.9, 1.4],
		[230.0, 1.3, 3.4, 1.7],
	]
	for spot: Array in spots:
		var frame: Dictionary = _road_frame(float(spot[0]), float(spot[1]))
		var pos: Vector3 = frame["road"] as Vector3
		var angle: float = float(frame["angle"])
		var radii: Vector2 = Vector2(float(spot[2]), float(spot[3]))
		_add_puddle_mesh(Vector3(pos.x, pos.y + 0.065, pos.z), radii, angle)
		world.register_puddle(Vector3(pos.x, pos.y, pos.z), radii, angle)


func _add_puddle_mesh(center: Vector3, radii: Vector2, angle: float) -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments: int = 18
	var basis: Basis = Basis(Vector3.UP, angle)
	for i: int in range(segments):
		var a0: float = TAU * float(i) / float(segments)
		var a1: float = TAU * float(i + 1) / float(segments)
		var p0: Vector3 = Vector3.ZERO
		var p1: Vector3 = basis * Vector3(cos(a0) * radii.x, 0.0, sin(a0) * radii.y)
		var p2: Vector3 = basis * Vector3(cos(a1) * radii.x, 0.0, sin(a1) * radii.y)
		for point: Vector3 in [p0, p1, p2]:
			st.set_normal(Vector3.UP)
			st.add_vertex(point)
	var mesh: ArrayMesh = st.commit()
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = "Puddle"
	instance.mesh = mesh
	instance.position = center
	instance.material_override = puddle_material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	puddle_nodes.append(instance)
	puddle_base_radii.append(radii)


## Rain grows the puddles and snow shrinks and freezes them; the registered
## radii follow the mesh so grip detection matches what is drawn.
func set_weather_puddles(wet: float, snow: float) -> void:
	var grow: float = clampf(1.0 + 0.45 * wet - 0.6 * snow, 0.35, 1.6)
	for i: int in range(puddle_nodes.size()):
		var node: MeshInstance3D = puddle_nodes[i]
		if not is_instance_valid(node):
			continue
		node.scale = Vector3(grow, 1.0, grow)
		if i < world.puddles.size():
			var puddle: Dictionary = world.puddles[i]
			puddle["radii"] = puddle_base_radii[i] * grow
	if puddle_material != null:
		puddle_material.albedo_color = Color(0.2, 0.36, 0.44).lerp(Color(0.15, 0.28, 0.36), clampf(wet, 0.0, 1.0) * 0.6)
		puddle_material.albedo_color.a = 0.82 * (1.0 - 0.85 * clampf(snow, 0.0, 1.0))
		puddle_material.roughness = lerpf(0.05, 0.55, clampf(snow, 0.0, 1.0))


func _spawn_prop(mesh: Mesh, shapes: Array, mass_value: float, pos: Vector3, yaw: float, kind: String, node_name: String) -> RigidBody3D:
	var body: RigidBody3D = RigidBody3D.new()
	body.name = node_name
	body.mass = mass_value
	body.set_meta("kind", kind)
	body.can_sleep = true
	var visual: MeshInstance3D = MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	for entry: Array in shapes:
		var shape_node: CollisionShape3D = CollisionShape3D.new()
		shape_node.shape = entry[0] as Shape3D
		shape_node.transform = entry[1] as Transform3D
		body.add_child(shape_node)
	var xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw), pos)
	body.transform = xf
	add_child(body)
	dynamic_props.append({"body": body, "xf": xf})
	return body


func _build_cones() -> void:
	var half: float = InfiniteRoadField.ROAD_HALF
	# Slalom cones on the road ahead of the spawn.
	for i: int in range(5):
		var side: float = 1.5 if i % 2 == 0 else -1.5
		var frame: Dictionary = _road_frame(34.0 + 3.5 * float(i), side)
		var spot: Vector3 = frame["road"] as Vector3
		_spawn_prop(_cone_mesh(), _cone_shapes(), 3.5, Vector3(spot.x, spot.y + 0.04, spot.z), 0.0, "prop", "ConeSlalom_%d" % i)
	# Roadside pair just past the spawn.
	for i: int in range(2):
		var frame: Dictionary = _road_frame(11.0 + 5.0 * float(i), half + 0.9)
		var spot: Vector3 = frame["ground"] as Vector3
		_spawn_prop(_cone_mesh(), _cone_shapes(), 3.5, Vector3(spot.x, spot.y + 0.06, spot.z), 0.0, "prop", "ConeRoad_%d" % i)
	# Taper group further ahead, pinching the lane from both shoulders.
	for i: int in range(5):
		var side: float = 1.0 if i % 2 == 0 else -1.0
		var frame: Dictionary = _road_frame(84.0 + 4.0 * float(i), side * (half - 0.7 - 0.35 * float(i)))
		var spot: Vector3 = frame["road"] as Vector3
		_spawn_prop(_cone_mesh(), _cone_shapes(), 3.5, Vector3(spot.x, spot.y + 0.04, spot.z), 0.0, "prop", "ConeTaper_%d" % i)


func _cone_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	MeshMerge.box(st, Vector3(0.46, 0.055, 0.46), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.03, 0.0)), Color("2b2e33"))
	MeshMerge.cylinder(st, 0.035, 0.21, 0.62, 9, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.36, 0.0)), Color("f26a2e"))
	MeshMerge.cylinder(st, 0.105, 0.135, 0.15, 9, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.37, 0.0)), Color("f4eee0"))
	return MeshMerge.finish(st, material)


func _cone_shapes() -> Array:
	var shape: CylinderShape3D = CylinderShape3D.new()
	shape.radius = 0.23
	shape.height = 0.68
	return [[shape, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.34, 0.0))]]


func _build_barrels() -> void:
	var spots: Array = [
		[29.0, 6.8], [30.8, 8.1], [28.4, 9.0], [62.0, -7.6], [96.0, 7.3],
	]
	for i: int in range(spots.size()):
		var frame: Dictionary = _road_frame(float(spots[i][0]), float(spots[i][1]))
		var spot: Vector3 = frame["ground"] as Vector3
		var body_color: Color = Color("3f7a8c") if i % 2 == 0 else Color("c2502f")
		_spawn_prop(_barrel_mesh(body_color), _barrel_shapes(), 24.0, Vector3(spot.x, spot.y + 0.05, spot.z), float(i) * 0.7, "prop", "Barrel_%d" % i)


func _barrel_mesh(body_color: Color) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	MeshMerge.cylinder(st, 0.4, 0.4, 1.04, 12, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.54, 0.0)), body_color)
	for ring_y: float in [0.16, 0.54, 0.92]:
		MeshMerge.cylinder(st, 0.425, 0.425, 0.08, 12, Transform3D(Basis.IDENTITY, Vector3(0.0, ring_y, 0.0)), Color("2b343a"))
	MeshMerge.cylinder(st, 0.34, 0.34, 0.04, 12, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.065, 0.0)), Color("d9d2c2"))
	return MeshMerge.finish(st, material)


func _barrel_shapes() -> Array:
	var shape: CylinderShape3D = CylinderShape3D.new()
	shape.radius = 0.42
	shape.height = 1.08
	return [[shape, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.54, 0.0))]]


func _build_crates() -> void:
	var spots: Array = [
		[44.0, -7.0], [45.2, -8.4], [43.2, -9.2], [72.0, 6.8],
	]
	for i: int in range(spots.size()):
		var frame: Dictionary = _road_frame(float(spots[i][0]), float(spots[i][1]))
		var spot: Vector3 = frame["ground"] as Vector3
		_spawn_prop(_crate_mesh(), _crate_shapes(), 16.0, Vector3(spot.x, spot.y + 0.45, spot.z), float(i) * 0.9 + 0.2, "prop", "Crate_%d" % i)


func _crate_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var s: float = 0.82
	MeshMerge.box(st, Vector3(s, s, s), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.41, 0.0)), Color("b08a5b"))
	for side: float in [-1.0, 1.0]:
		MeshMerge.box(st, Vector3(0.1, s + 0.03, 0.1), Transform3D(Basis.IDENTITY, Vector3(side * s * 0.46, 0.41, s * 0.46)), Color("6f5133"))
		MeshMerge.box(st, Vector3(0.1, s + 0.03, 0.1), Transform3D(Basis.IDENTITY, Vector3(side * s * 0.46, 0.41, -s * 0.46)), Color("6f5133"))
		MeshMerge.box(st, Vector3(s + 0.03, 0.1, 0.1), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.41 + side * s * 0.46, s * 0.46)), Color("6f5133"))
		MeshMerge.box(st, Vector3(s + 0.03, 0.1, 0.1), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.41 + side * s * 0.46, -s * 0.46)), Color("6f5133"))
	return MeshMerge.finish(st, material)


func _crate_shapes() -> Array:
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(0.84, 0.84, 0.84)
	return [[shape, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.41, 0.0))]]


func _build_hay() -> void:
	var spots: Array = [
		[58.0, 9.0, 0.2], [59.8, 10.4, 1.4], [61.0, 8.2, 2.2],
	]
	for i: int in range(spots.size()):
		var frame: Dictionary = _road_frame(float(spots[i][0]), float(spots[i][1]))
		var spot: Vector3 = frame["ground"] as Vector3
		var yaw: float = float(spots[i][2])
		_spawn_prop(_hay_mesh(), _hay_shapes(), 42.0, Vector3(spot.x, spot.y + 0.72, spot.z), yaw, "prop", "Hay_%d" % i)


func _hay_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lying: Basis = Basis(Vector3.RIGHT, deg_to_rad(90.0))
	MeshMerge.cylinder(st, 0.62, 0.62, 1.1, 12, Transform3D(lying, Vector3(0.0, 0.0, 0.0)), Color("d7af58"))
	for z: float in [-0.4, 0.0, 0.4]:
		MeshMerge.cylinder(st, 0.66, 0.66, 0.09, 12, Transform3D(lying, Vector3(0.0, 0.0, z)), Color("b28a3d"))
	return MeshMerge.finish(st, material)


func _hay_shapes() -> Array:
	var shape: CylinderShape3D = CylinderShape3D.new()
	shape.radius = 0.62
	shape.height = 1.1
	return [[shape, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90.0)), Vector3(0.0, 0.0, 0.0))]]


func _build_barriers() -> void:
	var half: float = InfiniteRoadField.ROAD_HALF
	var spots: Array = [
		[18.0, half + 1.5], [18.0, -(half + 1.5)],
		[140.0, half + 1.3], [140.0, -(half + 1.3)],
	]
	for i: int in range(spots.size()):
		var frame: Dictionary = _road_frame(float(spots[i][0]), float(spots[i][1]))
		var spot: Vector3 = frame["ground"] as Vector3
		_spawn_prop(_barrier_mesh(), _barrier_shapes(), 14.0, Vector3(spot.x, spot.y + 0.75, spot.z), float(frame["angle"]), "prop", "Barrier_%d" % i)


func _barrier_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(4):
		var x: float = -0.72 + float(i) * 0.48
		var color: Color = Color("f26a2e") if i % 2 == 0 else Color("f4eee0")
		MeshMerge.box(st, Vector3(0.48, 0.3, 0.09), Transform3D(Basis.IDENTITY, Vector3(x, 0.15, 0.0)), color)
	for side: float in [-1.0, 1.0]:
		MeshMerge.box(st, Vector3(0.1, 0.82, 0.1), Transform3D(Basis(Vector3.RIGHT, deg_to_rad(side * 16.0)), Vector3(side * 0.75, -0.18, 0.0)), Color("6a6f75"))
	return MeshMerge.finish(st, material)


func _barrier_shapes() -> Array:
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(1.9, 0.62, 0.3)
	return [[shape, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.0))]]
