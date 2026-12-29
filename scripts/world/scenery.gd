class_name DriveScenery
extends Node3D
## Trees, bushes, boulders, grass tufts, reeds and clouds. All static art is
## vertex-coloured and merged into a handful of MultiMeshes.

const PINE_FOLIAGE: Array[Color] = [Color("2f6b4a"), Color("3a7d52"), Color("2a5f43")]
const OAK_FOLIAGE: Array[Color] = [Color("4e8d46"), Color("5c9b4d"), Color("6ba652")]
const TRUNK: Color = Color("6b4f37")
const ROCK: Color = Color("8a8377")

var pine_foliage: Array[Color] = PINE_FOLIAGE.duplicate()
var oak_foliage: Array[Color] = OAK_FOLIAGE.duplicate()
var trunk_color: Color = TRUNK
var rock_color: Color = ROCK
var pine_ratio: float = 0.44

var world: DriveWorld
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var shared_material: StandardMaterial3D
var _collider_body: StaticBody3D
var _tree_colliders: int = 0


func build(p_world: DriveWorld) -> void:
	world = p_world
	rng.seed = 91723
	pine_foliage = DriveRegion.colors(world.region_id, "pine_foliage")
	oak_foliage = DriveRegion.colors(world.region_id, "oak_foliage")
	trunk_color = DriveRegion.color(world.region_id, "trunk")
	rock_color = DriveRegion.color(world.region_id, "rock")
	pine_ratio = DriveRegion.float_value(world.region_id, "pine_ratio", 0.44)
	shared_material = StandardMaterial3D.new()
	shared_material.vertex_color_use_as_albedo = true
	shared_material.roughness = 0.9
	shared_material.metallic = 0.0
	shared_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_collider_body = StaticBody3D.new()
	_collider_body.name = "SceneryColliders"
	_collider_body.set_meta("surface", "grass")
	_collider_body.set_meta("kind", "wood")
	add_child(_collider_body)
	_build_trees()
	_build_rocks()
	_build_reeds()
	_build_clouds()


func _can_place(x: float, z: float, clearance: float, avoid_town: bool = true) -> bool:
	if absf(x) > 296.0 or absf(z) > 296.0:
		return false
	var near: Dictionary = world.network.nearest(x, z)
	if bool(near.get("valid", false)) and float(near["dist"]) < float(near["half"]) + 2.6 + clearance:
		return false
	if Vector2(x, z).distance_to(DriveWorld.POND) < DriveWorld.POND_RADIUS + 4.0:
		return false
	if world.height_at(x, z) < world.pond_water_y + 0.5:
		return false
	if avoid_town and Vector2(x, z).distance_to(Vector2(64.0, 130.0)) < 36.0:
		return false
	if avoid_town and world.buildings != null and world.buildings.is_reserved(x, z):
		return false
	return true


func _forest_density(x: float, z: float) -> float:
	var density: float = 0.05
	density += 0.55 * _gauss(x, z, -112.0, 22.0, 74.0)
	density += 0.48 * _gauss(x, z, 132.0, -78.0, 56.0)
	density += 0.34 * _gauss(x, z, -62.0, -72.0, 52.0)
	density += 0.30 * _gauss(x, z, 22.0, 168.0, 46.0)
	return clampf(density, 0.0, 0.85)


func _gauss(x: float, z: float, cx: float, cz: float, sigma: float) -> float:
	var dx: float = x - cx
	var dz: float = z - cz
	return exp(-(dx * dx + dz * dz) / (2.0 * sigma * sigma))


func _build_trees() -> void:
	var meshes: Array[ArrayMesh] = [_pine_mesh(), _oak_mesh(), _bush_mesh()]
	var xforms: Array[Array] = [[], [], []]
	var attempts: int = 3400
	for i: int in range(attempts):
		var x: float = rng.randf_range(-290.0, 290.0)
		var z: float = rng.randf_range(-290.0, 290.0)
		var density: float = _forest_density(x, z)
		if rng.randf() > density:
			continue
		if not _can_place(x, z, 1.0):
			continue
		var roll: float = rng.randf()
		var variant: int = 0 if roll < pine_ratio else (1 if roll < 0.82 else 2)
		var scale_value: float = rng.randf_range(0.82, 1.32)
		if variant == 2:
			scale_value = rng.randf_range(0.7, 1.25)
		var yaw: float = rng.randf() * TAU
		var y: float = world.terrain_height(x, z) - 0.08
		var xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(scale_value, scale_value * rng.randf_range(0.9, 1.15), scale_value)), Vector3(x, y, z))
		xforms[variant].append(xf)
		if variant < 2:
			var near: Dictionary = world.network.nearest(x, z)
			if bool(near.get("valid", false)) and float(near["dist"]) < 60.0 and _tree_colliders < 430:
				_add_tree_collider(x, y, z, 0.32 * scale_value, 3.0 * scale_value)
				_tree_colliders += 1
	for v: int in range(meshes.size()):
		var list: Array = xforms[v]
		if list.is_empty():
			continue
		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.name = ["Pines", "Oaks", "Bushes"][v]
		var multimesh: MultiMesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = meshes[v]
		multimesh.instance_count = list.size()
		for i: int in range(list.size()):
			multimesh.set_instance_transform(i, list[i] as Transform3D)
		mmi.multimesh = multimesh
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if v < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


func _add_tree_collider(x: float, y: float, z: float, radius: float, height: float) -> void:
	var shape: CollisionShape3D = CollisionShape3D.new()
	var cylinder: CylinderShape3D = CylinderShape3D.new()
	cylinder.radius = radius
	cylinder.height = height
	shape.shape = cylinder
	shape.position = Vector3(x, y + height * 0.5, z)
	_collider_body.add_child(shape)


func _build_rocks() -> void:
	var rock_mesh: ArrayMesh = _rock_mesh()
	var xforms: Array[Transform3D] = []
	for i: int in range(140):
		var x: float = rng.randf_range(-280.0, 280.0)
		var z: float = rng.randf_range(-280.0, 280.0)
		if not _can_place(x, z, 1.4, false):
			continue
		if world.height_at(x, z) < world.pond_water_y + 0.2 and Vector2(x, z).distance_to(DriveWorld.POND) > DriveWorld.POND_RADIUS:
			continue
		var s: float = rng.randf_range(0.35, 1.15)
		if rng.randf() < 0.14:
			s = rng.randf_range(1.3, 2.3)
		var basis: Basis = Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.25, 0.25))
		basis = basis.scaled(Vector3(s * rng.randf_range(0.8, 1.3), s * rng.randf_range(0.55, 0.9), s * rng.randf_range(0.8, 1.3)))
		var y: float = world.terrain_height(x, z) - 0.12 * s
		var xf: Transform3D = Transform3D(basis, Vector3(x, y, z))
		xforms.append(xf)
		if s > 1.3:
			var near: Dictionary = world.network.nearest(x, z)
			if bool(near.get("valid", false)) and float(near["dist"]) < 28.0:
				var shape: CollisionShape3D = CollisionShape3D.new()
				var sphere: SphereShape3D = SphereShape3D.new()
				sphere.radius = 1.1 * s
				shape.shape = sphere
				shape.position = Vector3(x, y + 0.6 * s, z)
				_collider_body.add_child(shape)
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "Rocks"
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = rock_mesh
	multimesh.instance_count = xforms.size()
	for i: int in range(xforms.size()):
		multimesh.set_instance_transform(i, xforms[i])
	mmi.multimesh = multimesh
	add_child(mmi)


func _build_reeds() -> void:
	var mesh: ArrayMesh = _reed_mesh()
	var xforms: Array[Transform3D] = []
	for i: int in range(190):
		var angle: float = rng.randf() * TAU
		var radius: float = DriveWorld.POND_RADIUS + rng.randf_range(-7.0, 3.0)
		var x: float = DriveWorld.POND.x + cos(angle) * radius
		var z: float = DriveWorld.POND.y + sin(angle) * radius
		var y: float = world.terrain_height(x, z)
		if y < world.pond_water_y - 0.55 or y > world.pond_water_y + 0.5:
			continue
		var s: float = rng.randf_range(0.7, 1.4)
		xforms.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, y, z)))
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "Reeds"
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = xforms.size()
	for i: int in range(xforms.size()):
		multimesh.set_instance_transform(i, xforms[i])
	mmi.multimesh = multimesh
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _build_clouds() -> void:
	var cloud_mesh: ArrayMesh = _cloud_mesh()
	var holder: Node3D = Node3D.new()
	holder.name = "Clouds"
	add_child(holder)
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = cloud_mesh
	var instances: Array[Transform3D] = []
	for i: int in range(14):
		var angle: float = float(i) / 14.0 * TAU + rng.randf_range(-0.2, 0.2)
		var radius: float = rng.randf_range(120.0, 420.0)
		var s: float = rng.randf_range(9.0, 22.0)
		var basis: Basis = Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 2.4, s * 0.52, s * 1.25))
		instances.append(Transform3D(basis, Vector3(cos(angle) * radius, rng.randf_range(68.0, 108.0), sin(angle) * radius)))
	multimesh.instance_count = instances.size()
	for i: int in range(instances.size()):
		multimesh.set_instance_transform(i, instances[i])
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "CloudInstances"
	mmi.multimesh = multimesh
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mmi)
	set_meta("cloud_holder", holder)


func _process(delta: float) -> void:
	if has_meta("cloud_holder"):
		var holder: Node3D = get_meta("cloud_holder") as Node3D
		if is_instance_valid(holder):
			holder.rotate_y(delta * 0.0035)


# --- Mesh builders ---------------------------------------------------------

func _gauss_trim_mesh(mesh: Mesh) -> Array:
	return mesh.get_mesh_arrays()


func _append(st: SurfaceTool, mesh: Mesh, xform: Transform3D, color: Color) -> void:
	var arrays: Array = mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var count: int = indices.size() if indices.size() > 0 else verts.size()
	var n_basis: Basis = xform.basis.inverse().transposed()
	for k: int in range(count):
		var idx: int = indices[k] if indices.size() > 0 else k
		var normal: Vector3 = normals[idx] if idx < normals.size() else Vector3.UP
		st.set_normal((n_basis * normal).normalized())
		st.set_color(color)
		st.add_vertex(xform * verts[idx])


func _cylinder(radius_top: float, radius_bottom: float, height: float, segments: int = 6) -> CylinderMesh:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius_top
	mesh.bottom_radius = radius_bottom
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	return mesh


func _cone(radius: float, height: float, segments: int = 7) -> CylinderMesh:
	return _cylinder(0.0, radius, height, segments)


func _sphere(radius: float, radial: int = 7, rings: int = 4) -> SphereMesh:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = radial
	mesh.rings = rings
	return mesh


func _finish(st: SurfaceTool) -> ArrayMesh:
	var mesh: ArrayMesh = st.commit()
	if mesh != null and mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, shared_material)
	return mesh


func _pine_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append(st, _cylinder(0.16, 0.28, 2.6, 6), Transform3D(Basis.IDENTITY, Vector3(0.0, 1.3, 0.0)), trunk_color.darkened(0.1))
	_append(st, _cone(1.95, 2.9, 7), Transform3D(Basis.IDENTITY, Vector3(0.0, 3.2, 0.0)), pine_foliage[0])
	_append(st, _cone(1.55, 2.4, 7), Transform3D(Basis(Vector3.UP, 0.4), Vector3(0.0, 4.6, 0.0)), pine_foliage[1])
	_append(st, _cone(1.05, 2.0, 7), Transform3D(Basis(Vector3.UP, 0.8), Vector3(0.0, 5.9, 0.0)), pine_foliage[2])
	return _finish(st)


func _oak_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append(st, _cylinder(0.2, 0.34, 2.6, 6), Transform3D(Basis.IDENTITY, Vector3(0.0, 1.3, 0.0)), trunk_color)
	var crown: Array = [
		[2.0, Vector3(0.0, 4.3, 0.0), Vector3(1.1, 0.88, 1.1), oak_foliage[0]],
		[1.35, Vector3(1.05, 3.8, 0.35), Vector3(1.0, 0.9, 1.0), oak_foliage[1]],
		[1.3, Vector3(-0.95, 3.9, -0.4), Vector3(1.0, 0.92, 1.0), oak_foliage[1]],
		[1.15, Vector3(0.15, 5.25, 0.2), Vector3(1.0, 0.85, 1.0), oak_foliage[2]],
	]
	for part: Array in crown:
		var sphere: SphereMesh = _sphere(float(part[0]), 7, 4)
		var basis: Basis = Basis.IDENTITY.scaled(part[2] as Vector3)
		_append(st, sphere, Transform3D(basis, part[1] as Vector3), part[3] as Color)
	return _finish(st)


func _bush_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append(st, _sphere(0.85, 7, 3), Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.72, 1.0)), Vector3(0.0, 0.55, 0.0)), oak_foliage[0].darkened(0.08))
	_append(st, _sphere(0.6, 6, 3), Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.7, 1.0)), Vector3(0.62, 0.4, 0.2)), oak_foliage[1].darkened(0.12))
	return _finish(st)


func _rock_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sphere: SphereMesh = _sphere(1.0, 6, 3)
	var arrays: Array = sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var wobble: Array[float] = []
	for i: int in range(verts.size()):
		var v: Vector3 = verts[i]
		var noise: float = 0.82 + 0.3 * absf(sin(v.x * 3.7 + v.y * 5.1 + v.z * 2.9))
		verts[i] = Vector3(v.x * noise, maxf(v.y * noise * 0.8, -0.55), v.z * noise)
	for k: int in range(indices.size()):
		var idx: int = indices[k]
		st.set_normal(normals[idx])
		var shade: float = 0.92 + 0.12 * sin(float(idx) * 1.7)
		st.set_color(Color(rock_color.r * shade, rock_color.g * shade, rock_color.b * shade))
		st.add_vertex(verts[idx])
	return _finish(st)


func _reed_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var reed: Color = Color("9aa85a")
	for i: int in range(5):
		var angle: float = float(i) * 1.3
		var offset: Vector3 = Vector3(cos(angle) * 0.22, 0.0, sin(angle) * 0.22)
		var height: float = 1.0 + 0.25 * sin(float(i) * 2.1)
		_append(st, _cone(0.05, height, 4), Transform3D(Basis(Vector3.UP, angle), offset + Vector3(0.0, height * 0.5, 0.0)), reed)
	return _finish(st)


func _cloud_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var puff: Color = Color("fff6ea")
	var parts: Array = [
		[1.0, Vector3(0.0, 0.0, 0.0)],
		[0.72, Vector3(0.95, -0.08, 0.15)],
		[0.66, Vector3(-0.9, -0.12, -0.2)],
		[0.55, Vector3(0.3, 0.28, -0.35)],
	]
	for part: Array in parts:
		_append(st, _sphere(float(part[0]), 8, 4), Transform3D(Basis.IDENTITY, part[1] as Vector3), puff)
	var mesh: ArrayMesh = st.commit()
	var cloud_mat: StandardMaterial3D = StandardMaterial3D.new()
	cloud_mat.vertex_color_use_as_albedo = true
	cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud_mat.albedo_color = Color(1.0, 0.98, 0.94, 0.92)
	cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.surface_set_material(0, cloud_mat)
	return mesh
