class_name RoadNetwork
extends RefCounted
## Spline roads sampled by arc length. The same samples feed terrain carving,
## road meshes, reset points and prop placement.

const SPACING: float = 2.5
const GRID_CELL: float = 12.0
const BLEND_START: float = 5.2
const BLEND_END: float = 15.0

const DECK_Y: float = 0.03
const CURB_Y: float = 0.10
const LINE_Y: float = 0.056
const PATCH_Y: float = 0.047
const CURB_WIDTH: float = 0.30

# Stream crossing under the loop (small stone culvert bridge).
const STREAM_FRACTION: float = 0.175
const STREAM_DROP: float = 0.85
const STREAM_SLOPE: float = 0.125
const STREAM_DEPTH: float = 1.15
const STREAM_HALF: float = 3.4

# Guardrail stretches [road index, first sample, last sample].
const GUARDRAILS: Array = [
	[1, 104, 128],
	[1, 144, 168],
	[2, 6, 36],
]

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
var sample_local: PackedInt32Array = PackedInt32Array()
var sample_half: PackedFloat32Array = PackedFloat32Array()
var _grid: Dictionary = {}
var _grid_rect: Rect2 = Rect2()
var _terrain_height_probe: Callable = Callable()
var asphalt_material: StandardMaterial3D
var dirt_material: StandardMaterial3D
var shoulder_material: StandardMaterial3D
var line_material: StandardMaterial3D


static func stream_water_offset(u: float) -> float:
	return -STREAM_DROP - STREAM_SLOPE * u


static func stream_bed_offset(u: float) -> float:
	return stream_water_offset(u) - STREAM_DEPTH


static func stream_half_width(u: float) -> float:
	return STREAM_HALF + 0.7 * sin(u * 0.21 + 0.5)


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
		var road: Dictionary = {
			"id": def["id"],
			"surface": def["surface"],
			"width": float(def["width"]),
			"shoulder": float(def["shoulder"]),
			"closed": bool(def["closed"]),
			"centers": centers,
			"rights": [],
			"arcs": PackedFloat32Array(),
			"length": 0.0,
		}
		_refresh_road(road)
		roads.append(road)
	_snap_open_ends()
	_build_grid()


## Recomputes tangents, right vectors and arc lengths after the centers move.
func _refresh_road(road: Dictionary) -> void:
	var centers: Array[Vector3] = road["centers"]
	var closed: bool = bool(road["closed"])
	var n: int = centers.size()
	var rights: Array[Vector3] = []
	var arcs: PackedFloat32Array = PackedFloat32Array()
	arcs.resize(n)
	var run: float = 0.0
	for i: int in range(n):
		var prev: Vector3 = centers[posmod(i - 1, n)] if closed else centers[maxi(i - 1, 0)]
		var next: Vector3 = centers[posmod(i + 1, n)] if closed else centers[mini(i + 1, n - 1)]
		var tangent: Vector3 = next - prev
		tangent.y = 0.0
		if tangent.length_squared() < 0.0001:
			tangent = Vector3(0.0, 0.0, -1.0)
		tangent = tangent.normalized()
		rights.append(tangent.cross(Vector3.UP).normalized())
		if i > 0:
			run += centers[i].distance_to(centers[i - 1])
		arcs[i] = run
	road["rights"] = rights
	road["arcs"] = arcs
	road["length"] = run


## Snaps the open ends of dirt roads onto the loop centerline so junctions meet
## flush in plan and elevation, then relaxes the neighbouring samples.
func _snap_open_ends() -> void:
	if roads.is_empty():
		return
	var loop: Dictionary = roads[0]
	var loop_centers: Array[Vector3] = loop["centers"]
	for r_index: int in range(1, roads.size()):
		var road: Dictionary = roads[r_index]
		var centers: Array[Vector3] = road["centers"]
		var n: int = centers.size()
		for end_index: int in [0, n - 1]:
			var p: Vector3 = centers[end_index]
			var snapped: Vector3 = _closest_on_road(loop_centers, bool(loop["closed"]), p)
			var delta: Vector3 = snapped - p
			if delta.length() > 4.0:
				continue
			centers[end_index] = snapped
			for k: int in range(1, 4):
				var idx: int = end_index + (k if end_index == 0 else -k)
				if idx < 0 or idx >= n:
					break
				var falloff: float = 1.0 - float(k) / 4.0
				centers[idx] = centers[idx] + delta * falloff
		_refresh_road(road)


func _closest_on_road(centers: Array[Vector3], closed: bool, p: Vector3) -> Vector3:
	var n: int = centers.size()
	var segments: int = n if closed else n - 1
	var best: Vector3 = centers[0]
	var best_d2: float = INF
	for i: int in range(segments):
		var a: Vector3 = centers[i]
		var b: Vector3 = centers[(i + 1) % n]
		var abx: float = b.x - a.x
		var abz: float = b.z - a.z
		var apx: float = p.x - a.x
		var apz: float = p.z - a.z
		var len2: float = abx * abx + abz * abz
		var t: float = clampf((apx * abx + apz * abz) / maxf(len2, 0.0001), 0.0, 1.0)
		var qx: float = a.x + abx * t
		var qz: float = a.z + abz * t
		var dx: float = qx - p.x
		var dz: float = qz - p.z
		var d2: float = dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best = a.lerp(b, t)
	return best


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
	sample_local = PackedInt32Array()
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
			sample_local.append(i)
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
	var local: int = clampi(sample_local[index], 0, n - 1) if index < sample_local.size() else 0
	var prev: Vector3 = centers[posmod(local - 1, n)] if closed else centers[maxi(local - 1, 0)]
	var next: Vector3 = centers[posmod(local + 1, n)] if closed else centers[mini(local + 1, n - 1)]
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


## Position and axes of the stream crossing under the loop.
func stream_spec() -> Dictionary:
	if roads.is_empty():
		return {}
	var road: Dictionary = roads[0]
	var centers: Array[Vector3] = road["centers"]
	var rights: Array[Vector3] = road["rights"]
	var n: int = centers.size()
	var index: int = clampi(int(round(STREAM_FRACTION * float(n - 1))), 0, n - 1)
	var dir: Vector3 = rights[index].normalized()
	var normal: Vector3 = dir.cross(Vector3.UP).normalized()
	return {"center": centers[index], "dir": dir, "normal": normal, "index": index}


func _nearest_sample_index(road_index: int, point: Vector3) -> int:
	var centers: Array[Vector3] = roads[road_index]["centers"]
	var best: int = 0
	var best_d2: float = INF
	for i: int in range(centers.size()):
		var dx: float = centers[i].x - point.x
		var dz: float = centers[i].z - point.z
		var d2: float = dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best = i
	return best


func build_visuals(parent: Node3D) -> void:
	asphalt_material = _proc_material("asphalt")
	dirt_material = _proc_material("dirt")
	shoulder_material = _proc_material("concrete")
	line_material = _surface_material(Color("efe6cf"), 0.8)
	line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var asphalt_mat: StandardMaterial3D = asphalt_material
	var dirt_mat: StandardMaterial3D = dirt_material
	var shoulder_mat: StandardMaterial3D = shoulder_material
	var line_mat: StandardMaterial3D = line_material
	var concrete_mat: StandardMaterial3D = ProcTex.material("concrete")
	var stone_mat: StandardMaterial3D = ProcTex.material("stone")
	var wood_mat: StandardMaterial3D = ProcTex.material("wood")
	var water_mat: StandardMaterial3D = ProcTex.material("water")
	var detail_mat: StandardMaterial3D = MeshMerge.vertex_color_material(0.72)

	var tools: Dictionary = {
		"asphalt": _tool(asphalt_mat),
		"dirt": _tool(dirt_mat),
		"concrete": _tool(concrete_mat),
		"lines": _tool(line_mat),
		"detail": _tool(detail_mat),
		"wood": _tool(wood_mat),
		"stone": _tool(stone_mat),
		"water": _tool(water_mat),
	}
	var st_asphalt: SurfaceTool = tools["asphalt"] as SurfaceTool
	var st_dirt: SurfaceTool = tools["dirt"] as SurfaceTool
	var st_shoulder: SurfaceTool = _tool(shoulder_mat)
	var st_curb: SurfaceTool = _tool(concrete_mat)
	var st_lines: SurfaceTool = tools["lines"] as SurfaceTool
	var st_detail: SurfaceTool = tools["detail"] as SurfaceTool
	var st_wood: SurfaceTool = tools["wood"] as SurfaceTool
	var st_stone: SurfaceTool = tools["stone"] as SurfaceTool
	var st_water: SurfaceTool = tools["water"] as SurfaceTool

	var furniture: Node3D = Node3D.new()
	furniture.name = "RoadFurniture"
	parent.add_child(furniture)
	var furniture_body: StaticBody3D = StaticBody3D.new()
	furniture_body.name = "RoadFurnitureBody"
	furniture_body.set_meta("surface", "grass")
	furniture_body.set_meta("kind", "furniture")
	furniture.add_child(furniture_body)

	var stream_index: int = int(stream_spec().get("index", -1))
	var junction_marks: Array[int] = []
	for r_index: int in range(1, roads.size()):
		var open_centers: Array[Vector3] = roads[r_index]["centers"]
		junction_marks.append(_nearest_sample_index(0, open_centers[0]))
		junction_marks.append(_nearest_sample_index(0, open_centers[open_centers.size() - 1]))
	for road_index: int in range(roads.size()):
		var road: Dictionary = roads[road_index]
		var centers: Array[Vector3] = road["centers"]
		var rights: Array[Vector3] = road["rights"]
		var arcs: PackedFloat32Array = road["arcs"]
		var closed: bool = bool(road["closed"])
		var half: float = float(road["width"]) * 0.5
		var shoulder: float = float(road["shoulder"])
		var surface: String = str(road["surface"])
		var asphalt: bool = surface == "asphalt"
		var st_road: SurfaceTool = st_asphalt if asphalt else st_dirt
		var base_color: Color = Color(1.0, 0.995, 0.98)
		var shoulder_color: Color = Color(1.0, 1.0, 1.0)
		var collision_faces: PackedVector3Array = PackedVector3Array()
		var n: int = centers.size()
		var segment_count: int = n if closed else n - 1
		for i: int in range(segment_count):
			var j: int = (i + 1) % n
			var c0: Vector3 = centers[i]
			var c1: Vector3 = centers[j]
			var r0: Vector3 = rights[i]
			var r1: Vector3 = rights[j]
			var l0: Vector3 = c0 - r0 * half + Vector3.UP * DECK_Y
			var rr0: Vector3 = c0 + r0 * half + Vector3.UP * DECK_Y
			var l1: Vector3 = c1 - r1 * half + Vector3.UP * DECK_Y
			var rr1: Vector3 = c1 + r1 * half + Vector3.UP * DECK_Y
			var tint: float = 0.90 + 0.10 * _hash01(float(i) * 0.37 + float(road_index) * 5.1)
			var color: Color = Color(base_color.r * tint, base_color.g * tint, base_color.b * tint)
			_add_up_quad(st_road, l0, rr0, rr1, l1, color, collision_faces)
			# Shoulders blend the deck down to the terrain.
			var shore0_l: Vector3 = c0 - r0 * (half + shoulder)
			shore0_l.y = float(sample_y_at(Vector3(shore0_l.x, 0.0, shore0_l.z))) + 0.03
			var shore1_l: Vector3 = c1 - r1 * (half + shoulder)
			shore1_l.y = float(sample_y_at(Vector3(shore1_l.x, 0.0, shore1_l.z))) + 0.03
			var shore0_r: Vector3 = c0 + r0 * (half + shoulder)
			shore0_r.y = float(sample_y_at(Vector3(shore0_r.x, 0.0, shore0_r.z))) + 0.03
			var shore1_r: Vector3 = c1 + r1 * (half + shoulder)
			shore1_r.y = float(sample_y_at(Vector3(shore1_r.x, 0.0, shore1_r.z))) + 0.03
			var shore_color: Color = Color(shoulder_color.r * tint, shoulder_color.g * tint, shoulder_color.b * tint)
			_add_up_quad(st_shoulder, shore0_l, l0, l1, shore1_l, shore_color, collision_faces)
			_add_up_quad(st_shoulder, rr0, shore0_r, shore1_r, rr1, shore_color, collision_faces)
			if asphalt:
				# Curb strips (guias/sarjetas) along both asphalt edges.
				for side: float in [-1.0, 1.0]:
					var edge_out: float = half + CURB_WIDTH
					var top_in0: Vector3 = c0 + r0 * (side * half) + Vector3.UP * CURB_Y
					var top_out0: Vector3 = c0 + r0 * (side * edge_out) + Vector3.UP * CURB_Y
					var top_in1: Vector3 = c1 + r1 * (side * half) + Vector3.UP * CURB_Y
					var top_out1: Vector3 = c1 + r1 * (side * edge_out) + Vector3.UP * CURB_Y
					var curb_tint: float = 0.90 + 0.14 * _hash01(float(i) * 0.73 + side * 3.7 + 11.0)
					var curb_color: Color = Color(0.86 * curb_tint, 0.84 * curb_tint, 0.79 * curb_tint)
					_add_up_quad(st_curb, top_in0, top_out0, top_out1, top_in1, curb_color, collision_faces)
					var bot_out0: Vector3 = c0 + r0 * (side * edge_out)
					bot_out0.y = float(sample_y_at(Vector3(bot_out0.x, 0.0, bot_out0.z))) + 0.01
					var bot_out1: Vector3 = c1 + r1 * (side * edge_out)
					bot_out1.y = float(sample_y_at(Vector3(bot_out1.x, 0.0, bot_out1.z))) + 0.01
					MeshMerge.quad(st_curb, top_out0, top_out1, bot_out1, bot_out0, r0 * side, curb_color.darkened(0.08))
				# Continuous edge lines inside the curbs.
				for side: float in [-1.0, 1.0]:
					var line_in: float = half - 0.36
					var line_w: float = 0.075
					var e0: Vector3 = c0 + r0 * (side * line_in) + Vector3.UP * LINE_Y
					var e1: Vector3 = c0 + r0 * (side * (line_in + line_w)) + Vector3.UP * LINE_Y
					var e2: Vector3 = c1 + r1 * (side * (line_in + line_w)) + Vector3.UP * LINE_Y
					var e3: Vector3 = c1 + r1 * (side * line_in) + Vector3.UP * LINE_Y
					var wear: float = 0.80 + 0.2 * _hash01(float(i) * 0.91 + side * 3.0 + 17.0)
					_add_flat_quad(st_lines, e0, e1, e2, e3, Color(wear, wear, wear))
				# Asphalt wear: patched rectangles and dark tar strips.
				var patch_roll: float = _hash01(float(i) * 1.37 + float(road_index) * 9.7)
				if patch_roll > 0.78:
					var tangent: Vector3 = c1 - c0
					tangent.y = 0.0
					tangent = tangent.normalized() if tangent.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
					var patch_count: int = 2 if patch_roll > 0.93 else 1
					for p: int in range(patch_count):
						var hs: float = _hash01(float(i) * 3.1 + float(p) * 7.7 + 2.0)
						var hs2: float = _hash01(float(i) * 5.3 + float(p) * 2.9 + 4.0)
						var along: float = 0.7 + 1.7 * hs
						var across: float = 0.32 + 0.55 * hs2
						var lat: float = (half - across - 0.45) * (_hash01(float(i) * 2.3 + float(p) * 1.9) * 2.0 - 1.0)
						var pc: Vector3 = c0.lerp(c1, 0.5) + r0 * lat + Vector3.UP * PATCH_Y
						var patch_col: Color = Color(0.74, 0.74, 0.74) if hs2 > 0.30 else Color(0.95, 0.95, 0.95)
						MeshMerge.quad_ground(st_road,
							pc + tangent * along + r0 * across, pc + tangent * along - r0 * across,
							pc - tangent * along - r0 * across, pc - tangent * along + r0 * across, Vector3.UP, patch_col)
				# Dashed centre line and cat's-eye reflectors in the gaps.
				var a0: float = arcs[i]
				var a1: float = arcs[j] if j > i else float(road["length"])
				var dash_len: float = 3.0
				var gap_len: float = 3.4
				var period: float = dash_len + gap_len
				var cursor: float = ceilf(a0 / period) * period
				while cursor < a1:
					var t0: float = clampf((cursor - a0) / maxf(a1 - a0, 0.01), 0.0, 1.0)
					var t1: float = clampf((cursor + dash_len - a0) / maxf(a1 - a0, 0.01), 0.0, 1.0)
					var tangent_line: Vector3 = c1 - c0
					tangent_line.y = 0.0
					tangent_line = tangent_line.normalized() if tangent_line.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
					var width_dir: Vector3 = tangent_line.cross(Vector3.UP).normalized() * 0.085
					var p0: Vector3 = c0.lerp(c1, t0) + Vector3.UP * LINE_Y
					var p1: Vector3 = c0.lerp(c1, t1) + Vector3.UP * LINE_Y
					_add_flat_quad(st_lines, p0 - width_dir, p0 + width_dir, p1 + width_dir, p1 - width_dir, Color.WHITE)
					var gap_center: float = cursor + dash_len + gap_len * 0.5
					if gap_center < a1:
						var tg: float = clampf((gap_center - a0) / maxf(a1 - a0, 0.01), 0.0, 1.0)
						var gp: Vector3 = c0.lerp(c1, tg)
						var post_basis: Basis = Basis.looking_at(tangent_line, Vector3.UP)
						MeshMerge.box(st_detail, Vector3(0.16, 0.035, 0.19), Transform3D(post_basis, gp + Vector3.UP * 0.055), Color("e9e0c8"))
						MeshMerge.box(st_detail, Vector3(0.08, 0.05, 0.09), Transform3D(post_basis, gp + Vector3.UP * 0.062), Color("f0a234"))
					cursor += period
		if asphalt:
			# Roadside delineator posts (postes/marcos), skipping junctions and the bridge.
			for i: int in range(6, n - 3, 12):
				var skip: bool = false
				if stream_index >= 0 and absi(i - stream_index) <= 4:
					skip = true
				for mark: int in junction_marks:
					if absi(i - mark) <= 4:
						skip = true
				if skip:
					continue
				var side: float = 1.0 if ((i / 12) % 2) == 0 else -1.0
				var c: Vector3 = centers[i]
				var r: Vector3 = rights[i]
				var p: Vector3 = c + r * (side * (half + shoulder - 0.30))
				var gy: float = float(sample_y_at(Vector3(p.x, 0.0, p.z)))
				var tan: Vector3 = centers[i + 1] - centers[i - 1]
				tan.y = 0.0
				var pb: Basis = Basis.looking_at(tan.normalized(), Vector3.UP)
				var base: Vector3 = Vector3(p.x, gy, p.z)
				MeshMerge.box(st_detail, Vector3(0.10, 0.95, 0.07), Transform3D(pb, base + Vector3.UP * 0.475), Color("f1ead9"))
				MeshMerge.box(st_detail, Vector3(0.115, 0.15, 0.085), Transform3D(pb, base + Vector3.UP * 0.72), Color("d1492e"))
				MeshMerge.box(st_detail, Vector3(0.12, 0.05, 0.09), Transform3D(pb, base + Vector3.UP * 0.975), Color("3e4248"))
		if not closed:
			_add_apron(st_dirt, road, true)
			_add_apron(st_dirt, road, false)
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

	# Guardrails on the steep dirt stretches.
	for entry: Array in GUARDRAILS:
		_add_guardrail(st_wood, furniture_body, roads[int(entry[0])], int(entry[1]), int(entry[2]))
	_build_stream_bridge(st_stone, st_detail, st_water, furniture_body)

	_add_mesh(parent, "RoadAsphalt", st_asphalt, asphalt_mat, true)
	_add_mesh(parent, "RoadDirt", st_dirt, dirt_mat, true)
	_add_mesh(parent, "RoadShoulders", st_shoulder, shoulder_mat, true)
	_add_mesh(parent, "RoadCurbs", st_curb, concrete_mat, true)
	_add_mesh(parent, "RoadLines", st_lines, line_mat, false)
	_add_mesh(parent, "RoadDetails", st_detail, detail_mat, false)
	_add_mesh(parent, "RoadGuardrails", st_wood, wood_mat, true)
	_add_mesh(parent, "RoadBridge", st_stone, stone_mat, true)
	_add_mesh(parent, "RoadStream", st_water, water_mat, false)


## Flared dirt mouth where a dirt road meets the loop: covers the curb, the
## edge line and the shoulder corner so the junction reads as one clean apron.
func _add_apron(st: SurfaceTool, road: Dictionary, at_start: bool) -> void:
	var centers: Array[Vector3] = road["centers"]
	var rights: Array[Vector3] = road["rights"]
	var n: int = centers.size()
	var half: float = float(road["width"]) * 0.5
	if n < 5:
		return
	var stations: Array[Dictionary] = []
	var steps: Array[float] = [0.0, 1.0, 2.0, 3.0]
	var lifts: Array[float] = [0.085, 0.080, 0.066, 0.056]
	var flares: Array[float] = [1.45, 1.40, 0.85, 0.18]
	for k: int in range(steps.size()):
		var idx: int = int(steps[k]) if at_start else n - 1 - int(steps[k])
		var c: Vector3 = centers[idx]
		var r: Vector3 = rights[idx]
		stations.append({
			"c": Vector3(c.x, c.y + lifts[k], c.z),
			"r": r,
			"half": half + flares[k],
		})
	for k: int in range(stations.size() - 1):
		var s0: Dictionary = stations[k]
		var s1: Dictionary = stations[k + 1]
		var c0: Vector3 = s0["c"] as Vector3
		var c1: Vector3 = s1["c"] as Vector3
		var r0: Vector3 = s0["r"] as Vector3
		var r1: Vector3 = s1["r"] as Vector3
		var h0: float = float(s0["half"])
		var h1: float = float(s1["half"])
		var shade: float = 0.97 - 0.03 * float(k)
		var col: Color = Color(0.69 * shade, 0.56 * shade, 0.40 * shade)
		_add_flat_quad(st, c0 - r0 * h0, c0 + r0 * h0, c1 + r1 * h1, c1 - r1 * h1, col)


func _add_guardrail(st: SurfaceTool, body: StaticBody3D, road: Dictionary, from_index: int, to_index: int) -> void:
	var centers: Array[Vector3] = road["centers"]
	var rights: Array[Vector3] = road["rights"]
	var half: float = float(road["width"]) * 0.5
	var shoulder: float = float(road["shoulder"])
	var off: float = half + shoulder - 0.18
	var n: int = centers.size()
	var last: int = mini(to_index, n - 1)
	for side: float in [-1.0, 1.0]:
		var i: int = clampi(from_index, 0, last)
		while i < last:
			var i2: int = mini(i + 2, last)
			var p0: Vector3 = centers[i] + rights[i] * (side * off)
			var p1: Vector3 = centers[i2] + rights[i2] * (side * off)
			p0.y -= 0.05
			p1.y -= 0.05
			var flat: Vector3 = Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
			var length: float = flat.length()
			if length < 0.5:
				break
			var basis: Basis = Basis.looking_at(flat.normalized(), Vector3.UP)
			MeshMerge.box(st, Vector3(0.08, 0.15, length + 0.12), Transform3D(basis, (p0 + p1) * 0.5 + Vector3.UP * 0.52), Color("8a6c4e"))
			MeshMerge.box(st, Vector3(0.08, 0.15, length + 0.12), Transform3D(basis, (p0 + p1) * 0.5 + Vector3.UP * 0.90), Color("7d6247"))
			MeshMerge.box(st, Vector3(0.17, 1.05, 0.17), Transform3D(basis, p0 + Vector3.UP * 0.50), Color("5f4a36"))
			if i2 == last:
				MeshMerge.box(st, Vector3(0.17, 1.05, 0.17), Transform3D(basis, p1 + Vector3.UP * 0.50), Color("5f4a36"))
			var shape: CollisionShape3D = CollisionShape3D.new()
			var box: BoxShape3D = BoxShape3D.new()
			box.size = Vector3(0.22, 1.15, length)
			shape.shape = box
			shape.transform = Transform3D(basis, (p0 + p1) * 0.5 + Vector3.UP * 0.55)
			body.add_child(shape)
			i = i2


func _build_stream_bridge(st_stone: SurfaceTool, st_detail: SurfaceTool, st_water: SurfaceTool, body: StaticBody3D) -> void:
	var spec: Dictionary = stream_spec()
	if spec.is_empty():
		return
	var c: Vector3 = spec["center"] as Vector3
	var dir: Vector3 = spec["dir"] as Vector3
	var normal: Vector3 = spec["normal"] as Vector3
	var half: float = float(roads[0]["width"]) * 0.5
	var shoulder: float = float(roads[0]["shoulder"])
	var road_basis: Basis = Basis(dir, Vector3.UP, normal)
	var stone_c: Color = Color("a9a397")
	var stone_light: Color = Color("c6c0b2")
	# Stone parapets along both edges of the deck.
	for s: float in [-1.0, 1.0]:
		var lat: float = s * (half + 0.12)
		MeshMerge.box(st_stone, Vector3(0.34, 0.98, 10.6), Transform3D(road_basis, c + dir * lat + Vector3.UP * 0.44), stone_c)
		MeshMerge.box(st_stone, Vector3(0.44, 0.12, 10.72), Transform3D(road_basis, c + dir * lat + Vector3.UP * 0.99), stone_light)
		for end_v: float in [-5.42, 5.42]:
			MeshMerge.box(st_stone, Vector3(0.50, 0.34, 0.50), Transform3D(road_basis, c + dir * lat + normal * end_v + Vector3.UP * 1.17), stone_light)
		var shape: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(0.44, 1.15, 10.8)
		shape.shape = box
		shape.transform = Transform3D(road_basis, c + dir * lat + Vector3.UP * 0.54)
		body.add_child(shape)
	# Headwalls with framed culvert mouths on both sides.
	var face_u: float = half + shoulder + 0.55
	for s: float in [-1.0, 1.0]:
		var top_y: float = c.y - 0.10
		var wall_h: float = 3.1
		var wall_c: Vector3 = Vector3(c.x, top_y - wall_h * 0.5, c.z) + dir * (s * face_u)
		MeshMerge.box(st_stone, Vector3(0.52, wall_h, 8.8), Transform3D(road_basis, wall_c), stone_c.darkened(0.05))
		var cap_c: Vector3 = Vector3(c.x, top_y + 0.05, c.z) + dir * (s * face_u)
		MeshMerge.box(st_stone, Vector3(0.70, 0.14, 9.0), Transform3D(road_basis, cap_c), stone_light)
		var open_y: float = c.y - 1.05
		var open_h: float = 1.35
		if s > 0.0:
			open_y = c.y + stream_water_offset(face_u) + 0.22
			open_h = 1.55
		var mouth_c: Vector3 = Vector3(c.x, open_y, c.z) + dir * (s * (face_u + 0.27))
		MeshMerge.box(st_detail, Vector3(0.16, open_h, 1.85), Transform3D(road_basis, mouth_c), Color("1d2428"))
		MeshMerge.box(st_stone, Vector3(0.36, 0.24, 2.5), Transform3D(road_basis, mouth_c + Vector3.UP * (open_h * 0.5 + 0.14)), stone_light)
		for jamb: float in [-1.06, 1.06]:
			MeshMerge.box(st_stone, Vector3(0.36, open_h + 0.1, 0.30), Transform3D(road_basis, mouth_c + normal * jamb), stone_light)
		for e: float in [-1.0, 1.0]:
			var wdir: Vector3 = (dir * s * 0.93 + normal * e * 0.37).normalized()
			var wb: Basis = Basis.looking_at(wdir, Vector3.UP)
			var wc: Vector3 = Vector3(c.x, top_y - 1.0, c.z) + dir * (s * (face_u + 0.5)) + normal * (e * 4.9)
			MeshMerge.box(st_stone, Vector3(0.34, 1.9, 2.0), Transform3D(wb, wc), stone_c.darkened(0.05))
	# Stream ribbon flowing out on the downstream side.
	var axis: Vector3 = Vector3(c.x, 0.0, c.z)
	var u: float = face_u + 0.35
	while u < 36.0:
		var u1: float = u + 3.0
		var w0: float = 1.85
		var w1: float = 1.85
		var a0: Vector3 = axis + dir * u - normal * w0
		var b0: Vector3 = axis + dir * u + normal * w0
		var b1: Vector3 = axis + dir * u1 + normal * w1
		var a1: Vector3 = axis + dir * u1 - normal * w1
		a0.y = c.y + stream_water_offset(u) + 0.03
		b0.y = a0.y
		b1.y = c.y + stream_water_offset(u1) + 0.03
		a1.y = b1.y
		MeshMerge.quad_ground(st_water, a0, b0, b1, a1, Vector3.UP, Color(1.0, 1.0, 1.0))
		u = u1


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
	asphalt_material.albedo_color = Color("69707a").lerp(Color("3f4550"), wetness * 0.6).lerp(Color("c4cdd8"), cover * 0.6)
	asphalt_material.roughness = lerpf(lerpf(0.92, 0.28, wetness), 0.78, cover)
	asphalt_material.metallic = 0.18 * wetness * (1.0 - cover)
	dirt_material.albedo_color = Color("a3855f").lerp(Color("6b563c"), wetness * 0.55).lerp(Color("ccd5df"), cover * 0.7)
	dirt_material.roughness = lerpf(lerpf(0.97, 0.6, wetness), 0.88, cover)
	shoulder_material.albedo_color = Color("8d8676").lerp(Color("5f5d58"), wetness * 0.5).lerp(Color("d0d8e2"), cover * 0.7)
	shoulder_material.roughness = lerpf(lerpf(0.95, 0.55, wetness), 0.9, cover)


func _proc_material(key: String) -> StandardMaterial3D:
	var mat: StandardMaterial3D = ProcTex.material(key).duplicate() as StandardMaterial3D
	match key:
		"asphalt":
			mat.albedo_color = Color("69707a")
		"dirt":
			mat.albedo_color = Color("a3855f")
		"concrete":
			mat.albedo_color = Color("8d8676")
	return mat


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
	st.set_meta("material", material)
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
		for point: Vector3 in [p0, p1, p2]:
			st.set_normal(normal)
			st.set_uv(MeshMerge.uv_ground(point))
			st.set_color(color)
			st.add_vertex(point)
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
		for point: Vector3 in [p0, p1, p2]:
			st.set_normal(normal)
			st.set_uv(MeshMerge.uv_ground(point))
			st.set_color(color)
			st.add_vertex(point)


func _add_mesh(parent: Node3D, node_name: String, st: SurfaceTool, material: Material, shadows: bool = true) -> void:
	var mesh: ArrayMesh = st.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	if material != null:
		mesh.surface_set_material(0, material)
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
