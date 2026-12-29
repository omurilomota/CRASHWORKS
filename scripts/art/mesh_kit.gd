class_name MeshKit
extends RefCounted
## Procedural art kit for CRASHWORKS.
## Meshes and textures are built once and cached. Runtime damage creates only
## quantized dent variants; it never rebuilds a mesh in a per-frame callback.

const ThemeFactory = preload("res://scripts/theme_factory.gd")

static var _mesh_cache: Dictionary = {}
static var _texture_cache: Dictionary = {}
static var _material_cache: Dictionary = {}


static func _cache_key(prefix: String, values: Array) -> String:
	return prefix + ":" + str(hash(values))


static func _material_key(mat: Material) -> String:
	if mat == null:
		return "none"
	if mat is StandardMaterial3D:
		var standard: StandardMaterial3D = mat
		var texture_id: int = standard.albedo_texture.get_instance_id() if standard.albedo_texture != null else 0
		return str([standard.albedo_color, standard.metallic, standard.roughness, standard.emission_enabled, standard.emission, standard.emission_energy_multiplier, standard.shading_mode, texture_id])
	return str(mat.get_instance_id())


static func _remember(cache: Dictionary, key: String, value: Variant) -> Variant:
	# A bounded cache prevents impact coordinates from growing without limit.
	if cache.size() > 768:
		cache.clear()
	cache[key] = value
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
	var facing: float = (b - a).cross(c - a).dot(normal)
	if facing > 0.0:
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
	# Main faces.
	for axis: int in range(3):
		for sign_value: float in [-1.0, 1.0]:
			var points: Array[Vector3] = _face_points(safe_size, safe_bevel, axis, sign_value)
			_quad(st, points[0], points[1], points[2], points[3], _axis_vector(axis, sign_value))
	# Edge strips. Each original cube edge has two adjacent inset faces.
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
	# Corner triangles close the remaining gaps.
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
	return _remember(_mesh_cache, key, mesh) as ArrayMesh


static func _dent_copy(source: ArrayMesh, point: Vector3, normal: Vector3, depth: float) -> ArrayMesh:
	if source == null or source.get_surface_count() == 0:
		return ArrayMesh.new()
	var arrays: Array = source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var direction: Vector3 = normal.normalized() if normal.length_squared() > 0.001 else Vector3.FORWARD
	for i: int in range(vertices.size()):
		var p: Vector3 = vertices[i]
		var distance: float = p.distance_to(point)
		var falloff: float = clampf(1.0 - distance / 1.35, 0.0, 1.0)
		falloff = falloff * falloff * (3.0 - 2.0 * falloff)
		vertices[i] = p + direction * depth * falloff
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var result: ArrayMesh = ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


static func dent_mesh(source: ArrayMesh, point: Vector3, normal: Vector3 = Vector3.FORWARD, depth: float = 0.08) -> ArrayMesh:
	if source == null:
		return ArrayMesh.new()
	var quantized_point: Vector3 = Vector3(snappedf(point.x, 0.05), snappedf(point.y, 0.05), snappedf(point.z, 0.05))
	var key: String = _cache_key("dent", [source.get_instance_id(), quantized_point, normal.normalized(), snappedf(depth, 0.01)])
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	return _remember(_mesh_cache, key, _dent_copy(source, quantized_point, normal, depth)) as ArrayMesh


static func chamfered_panel(size_value: Vector3, dent_state: int = 0, mat: Material = null) -> ArrayMesh:
	var state: int = clampi(dent_state, 0, 2)
	var base: ArrayMesh = bevel_box(size_value, minf(0.07, minf(size_value.x, minf(size_value.y, size_value.z)) * 0.18), mat)
	if state == 0:
		return base
	return dent_mesh(base, Vector3(0.0, 0.0, -size_value.z * 0.5), Vector3.FORWARD, 0.055 * float(state))


static func mesh_instance(parent: Node3D, node_name: String, mesh: Mesh, at: Vector3 = Vector3.ZERO, mat: Material = null) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = at
	if mat != null:
		instance.material_override = mat
	parent.add_child(instance)
	return instance


static func wheel(parent: Node3D, node_name: String, radius: float, width: float, style: String = "steel", at: Vector3 = Vector3.ZERO) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = at
	parent.add_child(root)
	var tire_mat: StandardMaterial3D = ThemeFactory.material(ThemeFactory.BLACK, 0.08)
	var hub_mat: StandardMaterial3D = ThemeFactory.material(ThemeFactory.CYAN if style == "glow" else ThemeFactory.STEEL, 0.65, 0.35 if style == "glow" else 0.0)
	var tire: CylinderMesh = CylinderMesh.new()
	tire.top_radius = radius
	tire.bottom_radius = radius
	tire.height = width
	tire.radial_segments = 16
	tire.rings = 1
	mesh_instance(root, "Tire", tire, Vector3.ZERO, tire_mat)
	var hub: CylinderMesh = CylinderMesh.new()
	hub.top_radius = radius * 0.58
	hub.bottom_radius = radius * 0.58
	hub.height = width * 1.08
	hub.radial_segments = 12
	mesh_instance(root, "Hubcap", hub, Vector3.ZERO, hub_mat)
	for i: int in range(8):
		var angle: float = TAU * float(i) / 8.0
		var tread: BoxMesh = BoxMesh.new()
		tread.size = Vector3(width * 1.04, radius * 0.12, radius * 0.18)
		var block: MeshInstance3D = mesh_instance(root, "Tread_%d" % i, tread, Vector3(cos(angle) * radius * 0.91, 0.0, sin(angle) * radius * 0.91), tire_mat)
		block.rotation.y = -angle
	return root


static func bot_capsule(parent: Node3D, node_name: String, radius: float, height: float, at: Vector3 = Vector3.ZERO, mat: Material = null) -> MeshInstance3D:
	var capsule: CapsuleMesh = CapsuleMesh.new()
	capsule.radius = radius
	capsule.height = maxf(height, radius * 2.01)
	capsule.radial_segments = 12
	capsule.rings = 5
	return mesh_instance(parent, node_name, capsule, at, mat if mat != null else ThemeFactory.material(ThemeFactory.BONE, 0.05))


static func bot_sphere(parent: Node3D, node_name: String, radius: float, at: Vector3 = Vector3.ZERO, mat: Material = null) -> MeshInstance3D:
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	return mesh_instance(parent, node_name, sphere, at, mat if mat != null else ThemeFactory.material(ThemeFactory.BONE, 0.05))


static func bot_joint(parent: Node3D, node_name: String, radius: float, at: Vector3) -> MeshInstance3D:
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	return mesh_instance(parent, node_name, sphere, at, ThemeFactory.material(ThemeFactory.STEEL, 0.55))


static func robot_faceplate(parent: Node3D, node_name: String, radius: float, at: Vector3) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = at
	parent.add_child(root)
	var plate: BoxMesh = BoxMesh.new()
	plate.size = Vector3(radius * 1.45, radius * 0.72, 0.045)
	mesh_instance(root, "Faceplate", plate, Vector3.ZERO, ThemeFactory.material(ThemeFactory.BLACK, 0.35))
	for side: float in [-1.0, 1.0]:
		var sensor: SphereMesh = SphereMesh.new()
		sensor.radius = radius * 0.11
		sensor.height = radius * 0.22
		sensor.radial_segments = 8
		sensor.rings = 4
		mesh_instance(root, "Sensor_%s" % ("L" if side < 0.0 else "R"), sensor, Vector3(side * radius * 0.34, 0.0, -0.035), ThemeFactory.unshaded_material(ThemeFactory.CYAN, 1.4))
	return root


static func serial_label(parent: Node3D, text_value: String, at: Vector3, size_value: float = 0.006) -> Label3D:
	var label: Label3D = ThemeFactory.label_3d(parent, text_value, at, ThemeFactory.CYAN)
	label.font_size = 32
	label.pixel_size = size_value
	label.outline_size = 2
	return label


static func brick_wall_multimesh(rows: int = 4, cols: int = 4, mortar: float = 0.035, palette: Array[Color] = [ThemeFactory.HAZARD, ThemeFactory.STEEL]) -> MultiMeshInstance3D:
	var result: MultiMeshInstance3D = MultiMeshInstance3D.new()
	result.name = "BrickWall"
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	var brick_mesh: BoxMesh = BoxMesh.new()
	brick_mesh.size = Vector3(0.7, 0.52, 0.5)
	multimesh.mesh = brick_mesh
	var material: StandardMaterial3D = ThemeFactory.material(Color.WHITE, 0.05)
	material.vertex_color_use_as_albedo = true
	result.material_override = material
	multimesh.instance_count = maxi(1, rows * cols)
	var index: int = 0
	for row: int in range(maxi(1, rows)):
		for column: int in range(maxi(1, cols)):
			var offset_x: float = (float(column) - float(cols - 1) * 0.5) * (0.7 + mortar) + (0.36 if row % 2 == 1 else 0.0)
			var transform: Transform3D = Transform3D(Basis(), Vector3(offset_x, 0.32 + float(row) * (0.52 + mortar), 0.0))
			multimesh.set_instance_transform(index, transform)
			var color: Color = palette[index % palette.size()] if not palette.is_empty() else ThemeFactory.STEEL
			color = color.lightened(0.08 * float((row + column) % 3))
			multimesh.set_instance_color(index, color)
			index += 1
	result.multimesh = multimesh
	return result


static func _textured_material(texture: Texture2D, color: Color = Color.WHITE, emissive: float = 0.0) -> StandardMaterial3D:
	var key: String = _cache_key("material", [texture.get_instance_id() if texture != null else 0, color, emissive])
	if _material_cache.has(key):
		return _material_cache[key] as StandardMaterial3D
	var material: StandardMaterial3D = ThemeFactory.material(color, 0.08, emissive)
	material.albedo_texture = texture
	_material_cache[key] = material
	return material


static func crate(parent: Node3D, node_name: String, size_value: Vector3 = Vector3.ONE * 1.18, at: Vector3 = Vector3.ZERO) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = at
	parent.add_child(root)
	var plank: ImageTexture = plank_texture()
	var body: BoxMesh = BoxMesh.new()
	body.size = size_value
	mesh_instance(root, "Planks", body, Vector3.ZERO, _textured_material(plank, ThemeFactory.AMBER.darkened(0.08)))
	for side: float in [-1.0, 1.0]:
		for axis: int in range(2):
			var corner: BoxMesh = BoxMesh.new()
			corner.size = Vector3(0.09, size_value.y + 0.04, 0.09) if axis == 0 else Vector3(size_value.x + 0.04, 0.09, 0.09)
			var p: Vector3 = Vector3(side * size_value.x * 0.48, 0.0, side * size_value.z * 0.48) if axis == 0 else Vector3(0.0, side * size_value.y * 0.48, 0.0)
			mesh_instance(root, "Corner", corner, p, ThemeFactory.material(ThemeFactory.STEEL, 0.5))
	return root


static func barrel(parent: Node3D, node_name: String, at: Vector3 = Vector3.ZERO) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = at
	parent.add_child(root)
	var body: CylinderMesh = CylinderMesh.new()
	body.top_radius = 0.46
	body.bottom_radius = 0.46
	body.height = 1.45
	body.radial_segments = 16
	mesh_instance(root, "BarrelBody", body, Vector3.ZERO, ThemeFactory.material(ThemeFactory.HAZARD, 0.35))
	for y: float in [-0.55, 0.0, 0.55]:
		var ring: TorusMesh = TorusMesh.new()
		ring.inner_radius = 0.43
		ring.outer_radius = 0.49
		ring.rings = 16
		ring.ring_segments = 6
		mesh_instance(root, "Nervure", ring, Vector3(0.0, y, 0.0), ThemeFactory.material(ThemeFactory.STEEL, 0.65))
	var band: CylinderMesh = CylinderMesh.new()
	band.top_radius = 0.48
	band.bottom_radius = 0.48
	band.height = 0.12
	band.radial_segments = 16
	mesh_instance(root, "HazardBand", band, Vector3(0.0, 0.35, 0.0), ThemeFactory.unshaded_material(ThemeFactory.AMBER, 0.3))
	var light_ring: TorusMesh = TorusMesh.new()
	light_ring.inner_radius = 0.47
	light_ring.outer_radius = 0.51
	light_ring.rings = 16
	light_ring.ring_segments = 4
	mesh_instance(root, "EmissiveRing", light_ring, Vector3(0.0, -0.35, 0.0), ThemeFactory.unshaded_material(ThemeFactory.CYAN, 0.8))
	return root


static func barrier(parent: Node3D, node_name: String, size_value: Vector3 = Vector3(3.0, 1.35, 0.65), at: Vector3 = Vector3.ZERO) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = at
	parent.add_child(root)
	var concrete: ImageTexture = concrete_texture()
	var body: ArrayMesh = bevel_box(size_value, 0.055, _textured_material(concrete, ThemeFactory.STEEL.darkened(0.2)))
	mesh_instance(root, "Concrete", body)
	for side: float in [-1.0, 1.0]:
		var rebar: CylinderMesh = CylinderMesh.new()
		rebar.top_radius = 0.025
		rebar.bottom_radius = 0.025
		rebar.height = size_value.y * 0.8
		rebar.radial_segments = 6
		mesh_instance(root, "Rebar", rebar, Vector3(side * size_value.x * 0.32, size_value.y * 0.48, 0.0), ThemeFactory.material(ThemeFactory.HAZARD, 0.7))
	return root


static func ramp(parent: Node3D, node_name: String, at: Vector3 = Vector3.ZERO) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = at
	root.rotation.x = deg_to_rad(18.0)
	parent.add_child(root)
	var deck: ArrayMesh = bevel_box(Vector3(3.0, 0.25, 3.2), 0.04, ThemeFactory.material(ThemeFactory.AMBER, 0.25))
	mesh_instance(root, "Deck", deck, Vector3(0.0, 0.48, 0.0))
	for side: float in [-1.0, 1.0]:
		var rail: BoxMesh = BoxMesh.new()
		rail.size = Vector3(0.08, 0.22, 3.2)
		mesh_instance(root, "GuardRail", rail, Vector3(side * 1.48, 0.72, 0.0), ThemeFactory.material(ThemeFactory.STEEL, 0.65))
	for i: int in range(5):
		var stripe: BoxMesh = BoxMesh.new()
		stripe.size = Vector3(2.7, 0.035, 0.18)
		mesh_instance(root, "GripStripe", stripe, Vector3(0.0, 0.64 + float(i) * 0.17, -1.2 + float(i) * 0.55), ThemeFactory.unshaded_material(ThemeFactory.GRAPHITE, 0.0))
	return root


static func truss(parent: Node3D, node_name: String, length: float = 44.0, at: Vector3 = Vector3.ZERO) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = at
	parent.add_child(root)
	for side: float in [-1.0, 1.0]:
		var beam: BoxMesh = BoxMesh.new()
		beam.size = Vector3(0.12, 0.12, length)
		mesh_instance(root, "Chord", beam, Vector3(side * 5.5, 4.2, 0.0), ThemeFactory.material(ThemeFactory.STEEL, 0.7))
	for z: int in range(-20, 21, 4):
		var cross: BoxMesh = BoxMesh.new()
		cross.size = Vector3(11.0, 0.1, 0.1)
		mesh_instance(root, "CrossBeam", cross, Vector3(0.0, 4.2, float(z)), ThemeFactory.material(ThemeFactory.STEEL.darkened(0.15), 0.7))
	return root


static func booth(parent: Node3D, node_name: String, at: Vector3 = Vector3(4.2, 2.2, 4.0)) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = at
	parent.add_child(root)
	var frame: ArrayMesh = bevel_box(Vector3(2.4, 2.0, 2.0), 0.06, ThemeFactory.material(ThemeFactory.STEEL, 0.65))
	mesh_instance(root, "BoothFrame", frame)
	var glass_mat: StandardMaterial3D = ThemeFactory.material(ThemeFactory.CYAN, 0.1)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.albedo_color = Color(0.18, 0.75, 0.9, 0.22)
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var glass: BoxMesh = BoxMesh.new()
	glass.size = Vector3(2.1, 1.45, 0.035)
	mesh_instance(root, "ObservationGlass", glass, Vector3(0.0, 0.1, -1.02), glass_mat)
	return root


static func cable_run(parent: Node3D, node_name: String, length: float = 40.0, at: Vector3 = Vector3.ZERO) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = at
	parent.add_child(root)
	for side: float in [-1.0, 1.0]:
		var cable: CylinderMesh = CylinderMesh.new()
		cable.top_radius = 0.025
		cable.bottom_radius = 0.025
		cable.height = length
		cable.radial_segments = 6
		var instance: MeshInstance3D = mesh_instance(root, "Cable", cable, Vector3(side * 4.8, 3.85, 0.0), ThemeFactory.material(ThemeFactory.BLACK, 0.1))
		instance.rotation.x = PI * 0.5
	return root


static func _new_image(width: int, height: int) -> Image:
	var image: Image = Image.create(maxi(1, width), maxi(1, height), false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	return image


static func _texture_from_image(image: Image, key: String) -> ImageTexture:
	if _texture_cache.has(key):
		return _texture_cache[key] as ImageTexture
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	_texture_cache[key] = texture
	return texture


static func checker_texture(size_value: int = 128, cells: int = 8) -> ImageTexture:
	var key: String = _cache_key("checker", [size_value, cells])
	if _texture_cache.has(key):
		return _texture_cache[key] as ImageTexture
	var image: Image = _new_image(size_value, size_value)
	var cell: int = maxi(1, int(float(size_value) / float(maxi(1, cells))))
	for y: int in range(size_value):
		for x: int in range(size_value):
			var dark: bool = (int(float(x) / float(cell)) + int(float(y) / float(cell))) % 2 == 0
			image.set_pixel(x, y, ThemeFactory.BONE if dark else ThemeFactory.BLACK)
	return _texture_from_image(image, key)


static func hazard_texture(size_value: int = 128) -> ImageTexture:
	var key: String = _cache_key("hazard", [size_value])
	if _texture_cache.has(key):
		return _texture_cache[key] as ImageTexture
	var image: Image = _new_image(size_value, size_value)
	for y: int in range(size_value):
		for x: int in range(size_value):
			var stripe: bool = int(float(x + y) / float(maxi(8, int(float(size_value) / 8.0)))) % 2 == 0
			image.set_pixel(x, y, ThemeFactory.AMBER if stripe else ThemeFactory.BLACK)
	return _texture_from_image(image, key)


static func plank_texture(size_value: int = 128) -> ImageTexture:
	var key: String = _cache_key("plank", [size_value])
	if _texture_cache.has(key):
		return _texture_cache[key] as ImageTexture
	var image: Image = _new_image(size_value, size_value)
	for y: int in range(size_value):
		for x: int in range(size_value):
			var grain: float = 0.05 * sin(float(x) * 0.19 + float(y) * 0.03)
			var seam: bool = y % maxi(12, int(float(size_value) / 6.0)) < 2
			image.set_pixel(x, y, ThemeFactory.AMBER.darkened(0.18 + grain + (0.18 if seam else 0.0)))
	return _texture_from_image(image, key)


static func concrete_texture(size_value: int = 128) -> ImageTexture:
	var key: String = _cache_key("concrete", [size_value])
	if _texture_cache.has(key):
		return _texture_cache[key] as ImageTexture
	var image: Image = _new_image(size_value, size_value)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7719
	for y: int in range(size_value):
		for x: int in range(size_value):
			var noise: float = rng.randf_range(-0.055, 0.055)
			image.set_pixel(x, y, ThemeFactory.STEEL.darkened(0.2 + noise))
	return _texture_from_image(image, key)


static func _draw_digit(image: Image, digit: int, x0: int, y0: int, scale_value: int, color: Color) -> void:
	var glyphs: Array[String] = [
		"01110", "10001", "10011", "10101", "11001", "10001", "01110",
		"00100", "01100", "00100", "00100", "00100", "00100", "01110",
		"01110", "10001", "00001", "00010", "00100", "01000", "11111",
		"11110", "00001", "00001", "01110", "00001", "00001", "11110",
		"00010", "00110", "01010", "10010", "11111", "00010", "00010",
		"11111", "10000", "10000", "11110", "00001", "00001", "11110",
		"01110", "10000", "10000", "11110", "10001", "10001", "01110",
		"11111", "00001", "00010", "00100", "01000", "01000", "01000",
		"01110", "10001", "10001", "01110", "10001", "10001", "01110",
		"01110", "10001", "10001", "01111", "00001", "00001", "01110",
	]
	var glyph_index: int = clampi(digit, 0, 9) * 7
	for row: int in range(7):
		for col: int in range(5):
			if glyphs[glyph_index + row].substr(col, 1) != "1":
				continue
			for dy: int in range(scale_value):
				for dx: int in range(scale_value):
					var px: int = x0 + col * scale_value + dx
					var py: int = y0 + row * scale_value + dy
					if px >= 0 and py >= 0 and px < image.get_width() and py < image.get_height():
						image.set_pixel(px, py, color)


static func number_decal(number_value: int, size_value: int = 64) -> ImageTexture:
	var key: String = _cache_key("number", [number_value, size_value])
	if _texture_cache.has(key):
		return _texture_cache[key] as ImageTexture
	var image: Image = _new_image(size_value, size_value)
	var digits: String = str(absi(number_value))
	var scale_value: int = maxi(1, int(float(size_value) / 18.0))
	var start_x: int = maxi(0, int(float(size_value - digits.length() * 6 * scale_value) / 2.0))
	for i: int in range(digits.length()):
		_draw_digit(image, int(digits.substr(i, 1)), start_x + i * 6 * scale_value, maxi(0, int(float(size_value - 7 * scale_value) / 2.0)), scale_value, ThemeFactory.BONE)
	return _texture_from_image(image, key)


static func floor_markings_texture(size_value: Vector2i = Vector2i(512, 2048)) -> ImageTexture:
	var key: String = _cache_key("floor", [size_value])
	if _texture_cache.has(key):
		return _texture_cache[key] as ImageTexture
	var image: Image = _new_image(size_value.x, size_value.y)
	var base: Color = ThemeFactory.GRAPHITE.lightened(0.055)
	image.fill(base)
	var width: int = image.get_width()
	var height: int = image.get_height()
	# Draw only the pixels used by markings. This avoids two full-image scans
	# during startup while retaining a procedural, draw-call-free floor texture.
	var border_width: int = maxi(1, int(float(width) * 0.025))
	for y: int in range(height):
		for x: int in range(border_width):
			var border_color: Color = ThemeFactory.AMBER if (x + y) % 32 < 16 else ThemeFactory.BLACK
			image.set_pixel(x, y, border_color)
			image.set_pixel(width - 1 - x, y, border_color)
	var lane_half_width: int = maxi(1, int(float(width) * 0.006))
	var lane_centers: Array[int] = [int(float(width) * 0.27), int(float(width) * 0.73)]
	for lane_index: int in range(lane_centers.size()):
		for y: int in range(height):
			for offset: int in range(-lane_half_width, lane_half_width + 1):
				var x: int = clampi(lane_centers[lane_index] + offset, 0, width - 1)
				image.set_pixel(x, y, ThemeFactory.AMBER if lane_index == 0 else ThemeFactory.CYAN)
	for tick: int in range(0, 21, 5):
		var y: int = clampi(int(float(tick) / 20.0 * float(height - 1)), 0, height - 1)
		for x: int in range(int(float(width) * 0.08), int(float(width) * 0.92)):
			image.set_pixel(x, y, ThemeFactory.STEEL.darkened(0.35))
	# Three target rings near the far end, bounded to their own rectangles.
	var center: Vector2 = Vector2(float(width) * 0.5, float(height) * 0.91)
	for ring: int in range(3):
		var radius: float = float(mini(width, height)) * (0.12 - float(ring) * 0.035)
		var min_x: int = maxi(0, int(center.x - radius - 3.0))
		var max_x: int = mini(width - 1, int(center.x + radius + 3.0))
		var min_y: int = maxi(0, int(center.y - radius - 3.0))
		var max_y: int = mini(height - 1, int(center.y + radius + 3.0))
		for y: int in range(min_y, max_y + 1):
			for x: int in range(min_x, max_x + 1):
				var distance: float = Vector2(float(x), float(y)).distance_to(center)
				if absf(distance - radius) < 2.0:
					image.set_pixel(x, y, ThemeFactory.AMBER if ring % 2 == 0 else ThemeFactory.CYAN)
	for i: int in range(7):
		var number: int = i * 5
		_draw_digit(image, int(float(number) / 10.0), int(width * 0.82), int(height * (0.1 + float(i) * 0.11)), 2, ThemeFactory.CYAN)
		_draw_digit(image, number % 10, int(width * 0.82) + 12, int(height * (0.1 + float(i) * 0.11)), 2, ThemeFactory.CYAN)
	return _texture_from_image(image, key)


static func gradient_sky() -> Sky:
	var key: String = "gradient_sky"
	if _texture_cache.has(key):
		return _texture_cache[key] as Sky
	var sky_material: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("17233a")
	sky_material.sky_horizon_color = Color("6b7890")
	sky_material.ground_bottom_color = ThemeFactory.GRAPHITE
	sky_material.ground_horizon_color = ThemeFactory.STEEL.darkened(0.35)
	sky_material.sky_energy_multiplier = 0.65
	sky_material.ground_energy_multiplier = 0.35
	var sky: Sky = Sky.new()
	sky.sky_material = sky_material
	_texture_cache[key] = sky
	return sky


static func clear_cache() -> void:
	_mesh_cache.clear()
	_texture_cache.clear()
	_material_cache.clear()
