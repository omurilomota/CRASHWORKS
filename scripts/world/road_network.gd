class_name RoadNetwork
extends RefCounted
## Spline roads sampled by arc length. The same samples feed terrain carving,
## road meshes, reset points and prop placement.

const SPACING: float = 2.5
const GRID_CELL: float = 12.0
const BLEND_START: float = 5.2
const BLEND_END: float = 15.0

const ROAD_DEFS: Array[Dictionary] = [
	{
		"id": "loop",
		"surface": "asphalt",
		"width": 6.8,
		"shoulder": 1.9,
		"closed": true,
		"points": [
			Vector2(60.0, 120.0), Vector2(100.0, 55.0), Vector2(92.0, -30.0),
			Vector2(40.0, -88.0), Vector2(-38.0, -108.0), Vector2(-105.0, -72.0),
			Vector2(-132.0, -5.0), Vector2(-108.0, 72.0), Vector2(-48.0, 118.0),
			Vector2(8.0, 126.0),
		],
	},
	{
		"id": "trail",
		"surface": "dirt",
		"width": 5.0,
		"shoulder": 1.6,
		"closed": false,
		"points": [
			Vector2(100.0, 55.0), Vector2(146.0, 38.0), Vector2(172.0, -6.0),
			Vector2(166.0, -60.0), Vector2(120.0, -96.0), Vector2(62.0, -64.0),
			Vector2(20.0, -30.0), Vector2(-22.0, 4.0), Vector2(-70.0, 42.0),
			Vector2(-108.0, 72.0),
		],
	},
	{
		"id": "spur",
		"surface": "dirt",
		"width": 4.4,
		"shoulder": 1.4,
		"closed": false,
		"points": [
			Vector2(-105.0, -72.0), Vector2(-140.0, -90.0), Vector2(-170.0, -118.0),
			Vector2(-182.0, -148.0),
		],
	},
]

var roads: Array[Dictionary] = []
var sample_pos: Array[Vector3] = []
var sample_right: Array[Vector3] = []
var sample_road: PackedInt32Array = PackedInt32Array()
var sample_half: PackedFloat32Array = PackedFloat32Array()
var _grid: Dictionary = {}
var _grid_rect: Rect2 = Rect2()
var asphalt_material: StandardMaterial3D
var dirt_material: StandardMaterial3D
var shoulder_material: StandardMaterial3D
var line_material: StandardMaterial3D


func build(base_height: Callable) -> void:
	for def: Dictionary in ROAD_DEFS:
		var centers: Array[Vector3] = _sample_curve(def["points"] as Array, bool(def["closed"]), SPACING)
		var ys: PackedFloat32Array = PackedFloat32Array()
		ys.resize(centers.size())
		for i: int in range(centers.size()):
			ys[i] = float(base_height.call(centers[i].x, centers[i].z))
		ys = _smooth_loop(ys, 9, bool(def["closed"]))
		ys = _smooth_loop(ys, 9, bool(def["closed"]))
		for i: int in range(centers.size()):
			centers[i].y = ys[i] + 0.05
		var rights: Array[Vector3] = []
		var arcs: PackedFloat32Array = PackedFloat32Array()
		arcs.resize(centers.size())
		var run: float = 0.0
		for i: int in range(centers.size()):
			var prev: Vector3 = centers[posmod(i - 1, centers.size())] if bool(def["closed"]) else centers[maxi(i - 1, 0)]
			var next: Vector3 = centers[posmod(i + 1, centers.size())] if bool(def["closed"]) else centers[mini(i + 1, centers.size() - 1)]
			var tangent: Vector3 = (next - prev)
			tangent.y = 0.0
			if tangent.length_squared() < 0.0001:
				tangent = Vector3(0.0, 0.0, -1.0)
			tangent = tangent.normalized()
			rights.append(tangent.cross(Vector3.UP).normalized())
			if i > 0:
				run += centers[i].distance_to(centers[i - 1])
			arcs[i] = run
		roads.append({
			"id": def["id"],
			"surface": def["surface"],
			"width": float(def["width"]),
			"shoulder": float(def["shoulder"]),
			"closed": bool(def["closed"]),
			"centers": centers,
			"rights": rights,
			"arcs": arcs,
			"length": run,
		})
	_build_grid()


func _sample_curve(points: Array, closed: bool, spacing: float) -> Array[Vector3]:
	var dense: Array[Vector3] = []
	var count: int = points.size()
	var segments: int = count if closed else count - 1
	for seg: int in range(segments):
		var p0: Vector2 = points[posmod(seg - 1, count)] if closed else points[maxi(seg - 1, 0)]
		var p1: Vector2 = points[seg]
		var p2: Vector2 = points[(seg + 1) % count] if closed else points[mini(seg + 1, count - 1)]
		var p3: Vector2 = points[posmod(seg + 2, count)] if closed else points[mini(seg + 2, count - 1)]
		for step: int in range(16):
			var t: float = float(step) / 16.0
			var b: Vector2 = _catmull(p0, p1, p2, p3, t)
			dense.append(Vector3(b.x, 0.0, b.y))
	if closed:
		dense.append(dense[0])
	else:
		var last: Vector2 = points[count - 1]
		dense.append(Vector3(last.x, 0.0, last.y))
	var result: Array[Vector3] = []
	result.append(dense[0])
	var since_sample: float = 0.0
	for i: int in range(1, dense.size()):
		var a: Vector3 = dense[i - 1]
		var b: Vector3 = dense[i]
		var seg_len: float = a.distance_to(b)
		if seg_len <= 0.0001:
			continue
		var along: float = spacing - since_sample
		while along <= seg_len:
			result.append(a.lerp(b, along / seg_len))
			along += spacing
		since_sample = seg_len - (along - spacing)
	if closed and result.size() > 1 and result[result.size() - 1].distance_to(result[0]) < spacing * 0.5:
		result.pop_back()
	return result


func _catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


func _smooth_loop(values: PackedFloat32Array, radius: int, closed: bool) -> PackedFloat32Array:
	var result: PackedFloat32Array = PackedFloat32Array()
	result.resize(values.size())
	var n: int = values.size()
	for i: int in range(n):
		var total: float = 0.0
		var weight: float = 0.0
		for k: int in range(-radius, radius + 1):
			var index: int = i + k
			if closed:
				index = posmod(index, n)
			else:
				index = clampi(index, 0, n - 1)
			var w: float = 1.0 - absf(float(k)) / float(radius + 1)
			total += values[index] * w
			weight += w
		result[i] = total / maxf(weight, 0.001)
	return result


func _build_grid() -> void:
	_grid.clear()
	sample_pos.clear()
	sample_right.clear()
	sample_road = PackedInt32Array()
	sample_half = PackedFloat32Array()
	for r_index: int in range(roads.size()):
		var road: Dictionary = roads[r_index]
		var centers: Array[Vector3] = road["centers"]
		var rights: Array[Vector3] = road["rights"]
		var half: float = float(road["width"]) * 0.5
		for i: int in range(centers.size()):
			var index: int = sample_pos.size()
			sample_pos.append(centers[i])
			sample_right.append(rights[i])
			sample_road.append(r_index)
			sample_half.append(half)
			var cell: Vector2i = Vector2i(floori(centers[i].x / GRID_CELL), floori(centers[i].z / GRID_CELL))
			if not _grid.has(cell):
				_grid[cell] = PackedInt32Array()
			var bucket: PackedInt32Array = _grid[cell]
			bucket.append(index)
			_grid[cell] = bucket


func nearest(x: float, z: float, search_all: bool = false) -> Dictionary:
	var cell: Vector2i = Vector2i(floori(x / GRID_CELL), floori(z / GRID_CELL))
	var best: int = -1
	var best_d2: float = INF
	var ring: int = 0
	while ring <= 48:
		for offset_z: int in range(-ring, ring + 1):
			for offset_x: int in range(-ring, ring + 1):
				if ring > 0 and absi(offset_x) != ring and absi(offset_z) != ring:
					continue
				var key: Vector2i = Vector2i(cell.x + offset_x, cell.y + offset_z)
				if not _grid.has(key):
					continue
				var bucket: PackedInt32Array = _grid[key]
				for index: int in bucket:
					var p: Vector3 = sample_pos[index]
					var dx: float = p.x - x
					var dz: float = p.z - z
					var d2: float = dx * dx + dz * dz
					if d2 < best_d2:
						best_d2 = d2
						best = index
		if best >= 0 and ring >= 1:
			break
		ring += 1
		if not search_all and ring > 2:
			break
	if best < 0:
		return {"valid": false, "dist": 999.0, "y": 0.0, "half": 0.0, "index": -1}
	return {"valid": true, "dist": sqrt(best_d2), "y": sample_pos[best].y, "half": sample_half[best], "index": best}


func nearest_transform(x: float, z: float, lift: float = 0.62) -> Transform3D:
	var near: Dictionary = nearest(x, z, true)
	if not bool(near.get("valid", false)):
		return Transform3D(Basis.IDENTITY, Vector3(x, 30.0, z))
	var index: int = int(near["index"])
	var p: Vector3 = sample_pos[index]
	var road: Dictionary = roads[sample_road[index]]
	var centers: Array[Vector3] = road["centers"]
	var closed: bool = bool(road["closed"])
	var n: int = centers.size()
	var prev: Vector3 = centers[posmod(index - 1, n)] if closed else centers[maxi(index - 1, 0)]
	var next: Vector3 = centers[posmod(index + 1, n)] if closed else centers[mini(index + 1, n - 1)]
	var tangent: Vector3 = next - prev
	tangent.y = 0.0
	if tangent.length_squared() < 0.0001:
		tangent = Vector3(0.0, 0.0, -1.0)
	tangent = tangent.normalized()
	var yaw: float = atan2(-tangent.x, -tangent.z)
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, p.y + lift, p.z))


func sample_at(road_index: int, fraction: float) -> Dictionary:
	var road: Dictionary = roads[road_index]
	var centers: Array[Vector3] = road["centers"]
	var rights: Array[Vector3] = road["rights"]
	var n: int = centers.size()
	var index: int = clampi(int(round(fraction * float(n - 1))), 0, n - 1)
	var tangent: Vector3 = rights[index].cross(Vector3.UP).normalized() * -1.0
	return {"pos": centers[index], "right": rights[index], "tangent": tangent, "half": float(road["width"]) * 0.5}


func build_visuals(parent: Node3D) -> void:
	asphalt_material = _surface_material(Color("454a52"), 0.92)
	dirt_material = _surface_material(Color("a3855f"), 0.97)
	shoulder_material = _surface_material(Color("8d8676"), 0.95)
	line_material = _surface_material(Color("efe6cf"), 0.8)
	line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var asphalt_mat: StandardMaterial3D = asphalt_material
	var dirt_mat: StandardMaterial3D = dirt_material
	var shoulder_mat: StandardMaterial3D = shoulder_material
	var line_mat: StandardMaterial3D = line_material
	for road_index: int in range(roads.size()):
		var road: Dictionary = roads[road_index]
		var centers: Array[Vector3] = road["centers"]
		var rights: Array[Vector3] = road["rights"]
		var arcs: PackedFloat32Array = road["arcs"]
		var closed: bool = bool(road["closed"])
		var half: float = float(road["width"]) * 0.5
		var shoulder: float = float(road["shoulder"])
		var surface: String = str(road["surface"])
		var road_mat: StandardMaterial3D = asphalt_mat if surface == "asphalt" else dirt_mat
		var st_road: SurfaceTool = _tool(road_mat)
		var st_shoulder: SurfaceTool = _tool(shoulder_mat)
		var st_lines: SurfaceTool = _tool(line_mat) if surface == "asphalt" else null
		var collision_faces: PackedVector3Array = PackedVector3Array()
		var n: int = centers.size()
		var segment_count: int = n if closed else n - 1
		for i: int in range(segment_count):
			var j: int = (i + 1) % n
			var c0: Vector3 = centers[i]
			var c1: Vector3 = centers[j]
			var r0: Vector3 = rights[i]
			var r1: Vector3 = rights[j]
			var l0: Vector3 = c0 - r0 * half + Vector3.UP * 0.03
			var rr0: Vector3 = c0 + r0 * half + Vector3.UP * 0.03
			var l1: Vector3 = c1 - r1 * half + Vector3.UP * 0.03
			var rr1: Vector3 = c1 + r1 * half + Vector3.UP * 0.03
			var tint: float = 0.94 + 0.12 * _hash01(float(i) * 0.37 + float(road_index) * 5.1)
			var color: Color = Color(tint, tint, tint)
			_add_up_quad(st_road, l0, rr0, rr1, l1, color, collision_faces)
			# Shoulders blend the deck down to the terrain.
			var shore0_l: Vector3 = c0 - r0 * (half + shoulder)
			shore0_l.y = float(sample_y_at(c0 - r0 * (half + shoulder))) + 0.03
			var shore1_l: Vector3 = c1 - r1 * (half + shoulder)
			shore1_l.y = float(sample_y_at(c1 - r1 * (half + shoulder))) + 0.03
			var shore0_r: Vector3 = c0 + r0 * (half + shoulder)
			shore0_r.y = float(sample_y_at(c0 + r0 * (half + shoulder))) + 0.03
			var shore1_r: Vector3 = c1 + r1 * (half + shoulder)
			shore1_r.y = float(sample_y_at(c1 + r1 * (half + shoulder))) + 0.03
			_add_up_quad(st_shoulder, shore0_l, l0, l1, shore1_l, color, collision_faces)
			_add_up_quad(st_shoulder, rr0, shore0_r, shore1_r, rr1, color, collision_faces)
			if st_lines != null:
				var a0: float = arcs[i]
				var a1: float = arcs[j] if j > i else float(road["length"])
				var dash_len: float = 3.0
				var gap_len: float = 3.4
				var period: float = dash_len + gap_len
				var cursor: float = ceilf(a0 / period) * period
				while cursor < a1:
					var t0: float = clampf((cursor - a0) / maxf(a1 - a0, 0.01), 0.0, 1.0)
					var t1: float = clampf((cursor + dash_len - a0) / maxf(a1 - a0, 0.01), 0.0, 1.0)
					var tangent: Vector3 = c1 - c0
					tangent.y = 0.0
					tangent = tangent.normalized() if tangent.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
					var width_dir: Vector3 = tangent.cross(Vector3.UP).normalized() * 0.085
					var p0: Vector3 = c0.lerp(c1, t0) + Vector3.UP * 0.05
					var p1: Vector3 = c0.lerp(c1, t1) + Vector3.UP * 0.05
					_add_flat_quad(st_lines, p0 - width_dir, p0 + width_dir, p1 + width_dir, p1 - width_dir, Color.WHITE)
					cursor += period
		_add_mesh(parent, "Road_%s" % road["id"], st_road, road_mat)
		_add_mesh(parent, "Shoulders_%s" % road["id"], st_shoulder, shoulder_mat)
		if st_lines != null:
			_add_mesh(parent, "Lines_%s" % road["id"], st_lines, line_mat)
		var body: StaticBody3D = StaticBody3D.new()
		body.name = "RoadBody_%s" % road["id"]
		body.set_meta("surface", surface)
		body.set_meta("kind", "road")
		var shape: CollisionShape3D = CollisionShape3D.new()
		var concave: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
		concave.backface_collision = true
		concave.set_faces(collision_faces)
		shape.shape = concave
		body.add_child(shape)
		parent.add_child(body)


var _terrain_height_probe: Callable = Callable()


func set_height_probe(probe: Callable) -> void:
	_terrain_height_probe = probe


func sample_y_at(point: Vector3) -> float:
	if _terrain_height_probe.is_valid():
		return float(_terrain_height_probe.call(point.x, point.z))
	return point.y - 0.1


## Blends road materials between dry, wet and snow-covered looks. Called by
## DriveWeather with 0..1 levels; both zero restores the original look.
func set_weather_look(wet: float, snow: float) -> void:
	if asphalt_material == null:
		return
	var wetness: float = clampf(wet, 0.0, 1.0)
	var cover: float = clampf(snow, 0.0, 1.0)
	asphalt_material.albedo_color = Color("454a52").lerp(Color("22262c"), wetness * 0.6).lerp(Color("c4cdd8"), cover * 0.6)
	asphalt_material.roughness = lerpf(lerpf(0.92, 0.28, wetness), 0.78, cover)
	asphalt_material.metallic = 0.18 * wetness * (1.0 - cover)
	dirt_material.albedo_color = Color("a3855f").lerp(Color("6b563c"), wetness * 0.55).lerp(Color("ccd5df"), cover * 0.7)
	dirt_material.roughness = lerpf(lerpf(0.97, 0.6, wetness), 0.88, cover)
	shoulder_material.albedo_color = Color("8d8676").lerp(Color("5f5d58"), wetness * 0.5).lerp(Color("d0d8e2"), cover * 0.7)
	shoulder_material.roughness = lerpf(lerpf(0.95, 0.55, wetness), 0.9, cover)


func _surface_material(color: Color, roughness: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = 0.0
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _tool(material: Material) -> SurfaceTool:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(material)
	return st


func _hash01(value: float) -> float:
	var v: float = sin(value * 127.1 + 311.7) * 43758.5453
	return v - floorf(v)


func _add_up_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, collision: PackedVector3Array) -> void:
	# Vertices a-b-c-d run across the road: left, right, next right, next left.
	for tri: Array in [[a, b, c], [a, c, d]]:
		var p0: Vector3 = tri[0]
		var p1: Vector3 = tri[1]
		var p2: Vector3 = tri[2]
		var normal: Vector3 = (p1 - p0).cross(p2 - p0).normalized()
		if normal.y < 0.0:
			var tmp: Vector3 = p1
			p1 = p2
			p2 = tmp
			normal = -normal
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(p0)
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(p1)
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(p2)
		collision.append(p0)
		collision.append(p1)
		collision.append(p2)


func _add_flat_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	for tri: Array in [[a, b, c], [a, c, d]]:
		var p0: Vector3 = tri[0]
		var p1: Vector3 = tri[1]
		var p2: Vector3 = tri[2]
		var normal: Vector3 = (p1 - p0).cross(p2 - p0).normalized()
		if normal.y < 0.0:
			var tmp: Vector3 = p1
			p1 = p2
			p2 = tmp
			normal = -normal
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(p0)
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(p1)
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(p2)


func _add_mesh(parent: Node3D, node_name: String, st: SurfaceTool, material: Material) -> void:
	var mesh: ArrayMesh = st.commit()
	if mesh == null:
		return
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	parent.add_child(instance)
