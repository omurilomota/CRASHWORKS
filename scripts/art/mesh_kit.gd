class_name MeshKit
extends RefCounted
## Procedural art helpers shared by the car and the world. Chamfered boxes
## are generated once and cached by size, bevel and material.

static var _mesh_cache: Dictionary = {}


static func _cache_key(prefix: String, values: Array) -> String:
	return prefix + ":" + str(hash(values))


static func _material_key(mat: Material) -> String:
	if mat == null:
		return "none"
	if mat is StandardMaterial3D:
		var standard: StandardMaterial3D = mat
		return str([standard.albedo_color, standard.metallic, standard.roughness, standard.emission_enabled, standard.emission, standard.emission_energy_multiplier])
	return str(mat.get_instance_id())


static func _remember(key: String, value: Variant) -> Variant:
	if _mesh_cache.size() > 512:
		_mesh_cache.clear()
	_mesh_cache[key] = value
	return value


static func _component(value: Vector3, axis: int) -> float:
	match axis:
		0:
			return value.x
		1:
			return value.y
		_:
			return value.z


static func _with_component(value: Vector3, axis: int, component: float) -> Vector3:
	var result: Vector3 = value
	match axis:
		0:
			result.x = component
		1:
			result.y = component
		_:
			result.z = component
	return result


static func _axis_vector(axis: int, sign_value: float = 1.0) -> Vector3:
	match axis:
		0:
			return Vector3(sign_value, 0.0, 0.0)
		1:
			return Vector3(0.0, sign_value, 0.0)
		_:
			return Vector3(0.0, 0.0, sign_value)


static func _add_vertex(st: SurfaceTool, point: Vector3, normal: Vector3) -> void:
	st.set_normal(normal.normalized())
	st.set_uv(Vector2(point.x + point.z, point.y) * 0.35)
	st.add_vertex(point)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	# Godot front faces are clockwise seen from outside; orient each polygon
	# against its outward hint so every chamfer strip faces outward.
	if (b - a).cross(c - a).dot(normal) > 0.0:
		_add_vertex(st, a, normal)
		_add_vertex(st, c, normal)
		_add_vertex(st, b, normal)
		_add_vertex(st, a, normal)
		_add_vertex(st, d, normal)
		_add_vertex(st, c, normal)
	else:
		_add_vertex(st, a, normal)
		_add_vertex(st, b, normal)
		_add_vertex(st, c, normal)
		_add_vertex(st, a, normal)
		_add_vertex(st, c, normal)
		_add_vertex(st, d, normal)


static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	if (b - a).cross(c - a).dot(normal) > 0.0:
		_add_vertex(st, a, normal)
		_add_vertex(st, c, normal)
		_add_vertex(st, b, normal)
	else:
		_add_vertex(st, a, normal)
		_add_vertex(st, b, normal)
		_add_vertex(st, c, normal)


static func _face_points(size_value: Vector3, bevel: float, axis: int, sign_value: float) -> Array[Vector3]:
	var half: Vector3 = size_value * 0.5
	var u_axis: int = (axis + 1) % 3
	var v_axis: int = (axis + 2) % 3
	var result: Array[Vector3] = []
	var signs: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for sign_pair: Vector2 in signs:
		var point: Vector3 = Vector3.ZERO
		point = _with_component(point, axis, _component(half, axis) * sign_value)
		point = _with_component(point, u_axis, sign_pair.x * maxf(0.001, _component(half, u_axis) - bevel))
		point = _with_component(point, v_axis, sign_pair.y * maxf(0.001, _component(half, v_axis) - bevel))
		result.append(point)
	return result


## A closed chamfered box: six inset faces, twelve edge strips and eight corners.
static func bevel_box(size_value: Vector3, bevel: float = 0.06, mat: Material = null) -> ArrayMesh:
	var safe_size: Vector3 = Vector3(maxf(size_value.x, 0.02), maxf(size_value.y, 0.02), maxf(size_value.z, 0.02))
	var safe_bevel: float = clampf(bevel, 0.001, minf(safe_size.x, minf(safe_size.y, safe_size.z)) * 0.24)
	var key: String = _cache_key("bevel", [safe_size, safe_bevel, _material_key(mat)])
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if mat != null:
		st.set_material(mat)
	var half: Vector3 = safe_size * 0.5
	for axis: int in range(3):
		for sign_value: float in [-1.0, 1.0]:
			var points: Array[Vector3] = _face_points(safe_size, safe_bevel, axis, sign_value)
			_quad(st, points[0], points[1], points[2], points[3], _axis_vector(axis, sign_value))
	for edge_axis: int in range(3):
		var a_axis: int = (edge_axis + 1) % 3
		var b_axis: int = (edge_axis + 2) % 3
		for a_sign: float in [-1.0, 1.0]:
			for b_sign: float in [-1.0, 1.0]:
				var a0: Vector3 = Vector3.ZERO
				var a1: Vector3 = Vector3.ZERO
				var b0: Vector3 = Vector3.ZERO
				var b1: Vector3 = Vector3.ZERO
				for c_sign: float in [-1.0, 1.0]:
					var pa: Vector3 = Vector3.ZERO
					pa = _with_component(pa, a_axis, a_sign * _component(half, a_axis))
					pa = _with_component(pa, b_axis, b_sign * maxf(0.001, _component(half, b_axis) - safe_bevel))
					pa = _with_component(pa, edge_axis, c_sign * maxf(0.001, _component(half, edge_axis) - safe_bevel))
					var pb: Vector3 = Vector3.ZERO
					pb = _with_component(pb, a_axis, a_sign * maxf(0.001, _component(half, a_axis) - safe_bevel))
					pb = _with_component(pb, b_axis, b_sign * _component(half, b_axis))
					pb = _with_component(pb, edge_axis, c_sign * maxf(0.001, _component(half, edge_axis) - safe_bevel))
					if c_sign < 0.0:
						a0 = pa
						b0 = pb
					else:
						a1 = pa
						b1 = pb
				var edge_normal: Vector3 = (_axis_vector(a_axis, a_sign) + _axis_vector(b_axis, b_sign)).normalized()
				_quad(st, a0, a1, b1, b0, edge_normal)
	for x_sign: float in [-1.0, 1.0]:
		for y_sign: float in [-1.0, 1.0]:
			for z_sign: float in [-1.0, 1.0]:
				var signs: Array[float] = [x_sign, y_sign, z_sign]
				var corner_points: Array[Vector3] = []
				for normal_axis: int in range(3):
					var p: Vector3 = Vector3.ZERO
					for axis: int in range(3):
						var coordinate: float = signs[axis] * _component(half, axis)
						if axis != normal_axis:
							coordinate = signs[axis] * maxf(0.001, _component(half, axis) - safe_bevel)
						p = _with_component(p, axis, coordinate)
					corner_points.append(p)
				var corner_normal: Vector3 = Vector3(x_sign, y_sign, z_sign).normalized()
				_triangle(st, corner_points[0], corner_points[1], corner_points[2], corner_normal)
	var mesh: ArrayMesh = st.commit()
	if mesh == null:
		return ArrayMesh.new()
	return _remember(key, mesh) as ArrayMesh


static func mesh_instance(parent: Node3D, node_name: String, mesh: Mesh, at: Vector3 = Vector3.ZERO, mat: Material = null) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = at
	if mat != null:
		instance.material_override = mat
	parent.add_child(instance)
	return instance


static func clear_cache() -> void:
	_mesh_cache.clear()
