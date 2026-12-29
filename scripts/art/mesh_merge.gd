class_name MeshMerge
extends RefCounted
## Appends primitive meshes into a vertex-coloured SurfaceTool so scenery and
## buildings share one material and a handful of draw calls.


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
		st.set_normal((n_basis * normal).normalized())
		st.set_color(color)
		st.add_vertex(xform * verts[idx])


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


static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3, color: Color) -> void:
	var points: Array[Vector3] = [a, b, c, d]
	var normal: Vector3 = (b - a).cross(c - a)
	if normal.dot(hint) > 0.0:
		points = [a, c, b, a, d, c]
		normal = normal.normalized()
	else:
		points = [a, b, c, a, c, d]
		normal = (-normal).normalized()
	for point: Vector3 in points:
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(point)


static func triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, hint: Vector3, color: Color) -> void:
	var normal: Vector3 = (b - a).cross(c - a)
	if normal.dot(hint) > 0.0:
		for point: Vector3 in [a, c, b]:
			st.set_normal(normal.normalized())
			st.set_color(color)
			st.add_vertex(point)
	else:
		for point: Vector3 in [a, b, c]:
			st.set_normal((-normal).normalized())
			st.set_color(color)
			st.add_vertex(point)


static func finish(st: SurfaceTool, material: Material) -> ArrayMesh:
	var mesh: ArrayMesh = st.commit()
	if mesh != null and mesh.get_surface_count() > 0 and material != null:
		mesh.surface_set_material(0, material)
	return mesh


static func vertex_color_material(roughness: float = 0.9) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = roughness
	material.metallic = 0.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material
