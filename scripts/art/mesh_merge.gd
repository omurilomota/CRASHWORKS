class_name MeshMerge
extends RefCounted
## Appends primitive meshes into vertex-coloured SurfaceTools so scenery and
## buildings share a handful of materials and draw calls. UVs use a compact
## world mapping so small procedural textures tile without extra work.

const UV_SCALE: float = 0.30


static func uv_wall(point: Vector3) -> Vector2:
	return Vector2(point.x + point.z, point.y) * UV_SCALE


static func uv_ground(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z) * UV_SCALE


static func append(st: SurfaceTool, mesh: Mesh, xform: Transform3D, color: Color) -> void:
	var arrays: Array = mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var count: int = indices.size() if indices.size() > 0 else verts.size()
	var n_basis: Basis = xform.basis.inverse().transposed()
	for k: int in range(count):
		var idx: int = indices[k] if indices.size() > 0 else k
		var normal: Vector3 = normals[idx] if idx < normals.size() else Vector3.UP
		var point: Vector3 = xform * verts[idx]
		st.set_normal((n_basis * normal).normalized())
		st.set_uv(uv_wall(point))
		st.set_color(color)
		st.add_vertex(point)


static func box(st: SurfaceTool, size_value: Vector3, xform: Transform3D, color: Color) -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size_value
	append(st, mesh, xform, color)


static func cylinder(st: SurfaceTool, radius_top: float, radius_bottom: float, height: float, segments: int, xform: Transform3D, color: Color) -> void:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius_top
	mesh.bottom_radius = radius_bottom
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	append(st, mesh, xform, color)


static func _emit_poly(st: SurfaceTool, points: Array[Vector3], normal: Vector3, color: Color, planar: bool) -> void:
	for point: Vector3 in points:
		st.set_normal(normal)
		st.set_uv(uv_ground(point) if planar else uv_wall(point))
		st.set_color(color)
		st.add_vertex(point)


static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3, color: Color) -> void:
	_quad(st, a, b, c, d, hint, color, false)


static func quad_ground(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3, color: Color) -> void:
	_quad(st, a, b, c, d, hint, color, true)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3, color: Color, planar: bool) -> void:
	var points: Array[Vector3] = [a, b, c, d]
	var normal: Vector3 = (b - a).cross(c - a)
	if normal.dot(hint) > 0.0:
		_emit_poly(st, [a, c, b, a, d, c], normal.normalized(), color, planar)
	else:
		_emit_poly(st, [a, b, c, a, c, d], (-normal).normalized(), color, planar)


static func triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, hint: Vector3, color: Color) -> void:
	var normal: Vector3 = (b - a).cross(c - a)
	if normal.dot(hint) > 0.0:
		_emit_poly(st, [a, c, b], normal.normalized(), color, false)
	else:
		_emit_poly(st, [a, b, c], (-normal).normalized(), color, false)


static func finish(st: SurfaceTool, material: Material) -> ArrayMesh:
	var mesh: ArrayMesh = st.commit()
	if mesh != null and mesh.get_surface_count() > 0 and material != null:
		mesh.surface_set_material(0, material)
	return mesh


## Commits a keyed set of SurfaceTools into one multi-surface ArrayMesh, each
## surface carrying its own material (order follows the keys array).
static func finish_surfaces(tools: Dictionary, keys: Array, materials: Dictionary) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	for key: String in keys:
		if not tools.has(key):
			continue
		var st: SurfaceTool = tools[key] as SurfaceTool
		if st == null:
			continue
		var arrays: Array = st.commit_to_arrays()
		if arrays.is_empty():
			continue
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		if verts == null or verts.is_empty():
			continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var surface: int = mesh.get_surface_count() - 1
		var material: Material = materials.get(key, null) as Material
		if material != null:
			mesh.surface_set_material(surface, material)
	return mesh


static func vertex_color_material(roughness: float = 0.9) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = roughness
	material.metallic = 0.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material
