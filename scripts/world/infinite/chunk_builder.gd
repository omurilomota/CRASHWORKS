class_name InfiniteChunkBuilder
extends RefCounted
## Builds one deterministic chunk (terrain, road ribbon and scenery) from its
## integer chunk coordinates. No RNG state outlives the call.

const ROAD_STEP: float = 4.0
const TERRAIN_SHADOW: float = 0.86
const MAX_TREES: int = 38
const MIN_TREES: int = 24

var world: Node3D
var _heights: PackedFloat32Array = PackedFloat32Array()
var _side: int = 17
var _grid_step: float = 6.0
var _grid_x0: float = 0.0
var _grid_z0: float = 0.0
var _corner_w: Array[Vector3] = []
var _pine_mesh: ArrayMesh
var _oak_mesh: ArrayMesh
var _bush_mesh: ArrayMesh
var _rock_mesh: ArrayMesh


func _init(p_world: Node3D) -> void:
	world = p_world
	_pine_mesh = _make_pine_mesh()
	_oak_mesh = _make_oak_mesh()
	_bush_mesh = _make_bush_mesh()
	_rock_mesh = _make_rock_mesh()


func build(key: Vector2i) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Chunk_%d_%d" % [key.x, key.y]
	_build_terrain(root, key)
	_build_road(root, key)
	_build_scenery(root, key)
	_build_landmarks(root, key)
	return root


func _build_landmarks(root: Node3D, key: Vector2i) -> void:
	var landmarks: InfiniteLandmarkField = world.landmarks
	if landmarks == null:
		return
	var size: float = float(world.chunk_size)
	var boxes: Array[AABB] = landmarks.build_chunk(root, Vector2(float(key.x) * size, float(key.y) * size), size, Callable(world, "height_at"), world.landmark_material)
	if boxes.is_empty():
		return
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "LandmarkBody"
	body.set_meta("surface", "dirt")
	body.set_meta("kind", "building")
	for box: AABB in boxes:
		var shape: CollisionShape3D = CollisionShape3D.new()
		var cuboid: BoxShape3D = BoxShape3D.new()
		cuboid.size = box.size
		shape.shape = cuboid
		shape.position = box.get_center()
		body.add_child(shape)
	root.add_child(body)


## Terrain ------------------------------------------------------------------

func _build_terrain(root: Node3D, key: Vector2i) -> void:
	var n: int = int(world.cells)
	var size: float = float(world.chunk_size)
	var step: float = size / float(n)
	var x0: float = float(key.x) * size
	var z0: float = float(key.y) * size
	var side: int = n + 1
	_grid_step = step
	_grid_x0 = x0
	_grid_z0 = z0
	_side = side
	var biome: InfiniteBiomeField = world.biome_field
	_corner_w = [
		biome.weights(x0, z0), biome.weights(x0 + size, z0),
		biome.weights(x0, z0 + size), biome.weights(x0 + size, z0 + size),
	]
	var center_w: Vector3 = (_corner_w[0] + _corner_w[1] + _corner_w[2] + _corner_w[3]) * 0.25
	var pal: Dictionary = world.chunk_palette(center_w)
	var grass_a: Color = pal["grass_a"] as Color
	var grass_b: Color = pal["grass_b"] as Color
	var high: Color = pal["high"] as Color
	var slope: Color = pal["slope"] as Color

	# The base terrain is low-frequency (wavelengths >= 350 m), so sampling it
	# on a 5x5 coarse grid and interpolating is visually identical to exact
	# per-vertex evaluation and keeps chunk generation cheap.
	var g: int = 5
	var coarse_h: PackedFloat32Array = PackedFloat32Array()
	var coarse_noise: PackedFloat32Array = PackedFloat32Array()
	coarse_h.resize(g * g)
	coarse_noise.resize(g * g)
	for j: int in range(g):
		var zc: float = z0 + size * float(j) / float(g - 1)
		for i: int in range(g):
			var xc: float = x0 + size * float(i) / float(g - 1)
			coarse_h[j * g + i] = world._base_height(xc, zc)
			coarse_noise[j * g + i] = _color_noise(xc, zc)

	var road: InfiniteRoadField = world.road
	var road_x0: float = road.road_x(z0)
	var road_x1: float = road.road_x(z0 + size)
	var road_min: float = minf(road_x0, road_x1)
	var road_max: float = maxf(road_x0, road_x1)
	for k: int in range(1, 8):
		var rx: float = road.road_x(z0 + size * float(k) / 8.0)
		road_min = minf(road_min, rx)
		road_max = maxf(road_max, rx)
	var road_touch: float = 0.0
	for k: int in range(9):
		road_touch = maxf(road_touch, road.carve_end_at(z0 + size * float(k) / 8.0))
	road_touch += 1.0
	var has_road: bool = not (road_max + road_touch < x0 or road_min - road_touch > x0 + size)

	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(side * side)
	var colors: PackedColorArray = PackedColorArray()
	colors.resize(side * side)
	var inv_step_n: float = 1.0 / float(n)
	for iz: int in range(side):
		var tz: float = float(iz) * inv_step_n
		var z: float = z0 + float(iz) * step
		var rx_row: float = 0.0
		var ry_row: float = 0.0
		var inv_row: float = 1.0
		var carve_start_row: float = 0.0
		var carve_end_row: float = 0.0
		if has_road:
			rx_row = road.road_x(z)
			var rdx: float = road.road_dx(z)
			inv_row = 1.0 / sqrt(1.0 + rdx * rdx)
			ry_row = world._base_height(rx_row, z) - 0.16
			carve_start_row = road.carve_start_at(z)
			carve_end_row = road.carve_end_at(z)
		var fz: float = clampf(tz, 0.0, 0.9999) * float(g - 1)
		var iz0: int = floori(fz)
		var lz: float = fz - float(iz0)
		var row0: int = iz0 * g
		var row1: int = row0 + g
		for ix: int in range(side):
			var tx: float = float(ix) * inv_step_n
			var x: float = x0 + float(ix) * step
			var idx: int = iz * side + ix
			var fx: float = clampf(tx, 0.0, 0.9999) * float(g - 1)
			var ix0: int = floori(fx)
			var lx: float = fx - float(ix0)
			var h: float = lerpf(lerpf(coarse_h[row0 + ix0], coarse_h[row0 + ix0 + 1], lx), lerpf(coarse_h[row1 + ix0], coarse_h[row1 + ix0 + 1], lx), lz)
			if has_road:
				var lat: float = absf(x - rx_row) * inv_row
				if lat < carve_end_row:
					var blend: float = smoothstep(carve_end_row, carve_start_row, lat)
					h = lerpf(h, ry_row, blend)
			heights[idx] = h
			var noise: float = lerpf(lerpf(coarse_noise[row0 + ix0], coarse_noise[row0 + ix0 + 1], lx), lerpf(coarse_noise[row1 + ix0], coarse_noise[row1 + ix0 + 1], lx), lz)
			colors[idx] = grass_a.lerp(grass_b, noise).lerp(high, clampf((h - 8.0) * 0.125, 0.0, 1.0) * 0.65)
	_heights = heights

	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var vcolors: PackedColorArray = PackedColorArray()
	var faces: PackedVector3Array = PackedVector3Array()
	verts.resize(n * n * 6)
	normals.resize(n * n * 6)
	vcolors.resize(n * n * 6)
	faces.resize(n * n * 6)
	var cursor: int = 0
	for iz: int in range(n):
		var za: float = z0 + float(iz) * step
		var zb: float = za + step
		for ix: int in range(n):
			var xa: float = x0 + float(ix) * step
			var xb: float = xa + step
			var i00: int = iz * side + ix
			var i10: int = i00 + 1
			var i01: int = i00 + side
			var i11: int = i01 + 1
			var h00: float = heights[i00]
			var h10: float = heights[i10]
			var h01: float = heights[i01]
			var h11: float = heights[i11]
			var p00: Vector3 = Vector3(xa, h00, za)
			var p10: Vector3 = Vector3(xb, h10, za)
			var p01: Vector3 = Vector3(xa, h01, zb)
			var p11: Vector3 = Vector3(xb, h11, zb)
			if absf(h00 - h11) <= absf(h10 - h01):
				cursor = _terrain_tri(verts, normals, vcolors, faces, cursor, p00, p10, p11, colors[i00], colors[i10], colors[i11], slope)
				cursor = _terrain_tri(verts, normals, vcolors, faces, cursor, p00, p11, p01, colors[i00], colors[i11], colors[i01], slope)
			else:
				cursor = _terrain_tri(verts, normals, vcolors, faces, cursor, p00, p10, p01, colors[i00], colors[i10], colors[i01], slope)
				cursor = _terrain_tri(verts, normals, vcolors, faces, cursor, p10, p11, p01, colors[i10], colors[i11], colors[i01], slope)

	var mesh: ArrayMesh = ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = vcolors
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, world.terrain_material)
	var terrain: MeshInstance3D = MeshInstance3D.new()
	terrain.name = "Terrain"
	terrain.mesh = mesh
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(terrain)

	var body: StaticBody3D = StaticBody3D.new()
	body.name = "TerrainBody"
	body.set_meta("surface", "grass")
	body.set_meta("kind", "ground")
	var shape: CollisionShape3D = CollisionShape3D.new()
	var concave: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(faces)
	shape.shape = concave
	body.add_child(shape)
	root.add_child(body)


func _color_noise(x: float, z: float) -> float:
	return 0.5 + 0.5 * sin(x * 0.041 + sin(z * 0.037) * 2.0) * cos(z * 0.029 - x * 0.013)


func _grid_sample(values: PackedFloat32Array, g: int, tx: float, tz: float) -> float:
	var fx: float = clampf(tx, 0.0, 0.9999) * float(g - 1)
	var fz: float = clampf(tz, 0.0, 0.9999) * float(g - 1)
	var ix: int = floori(fx)
	var iz: int = floori(fz)
	var lx: float = fx - float(ix)
	var lz: float = fz - float(iz)
	var i00: int = iz * g + ix
	var a: float = values[i00]
	var b: float = values[i00 + 1]
	var c: float = values[i00 + g]
	var d: float = values[i00 + g + 1]
	return lerpf(lerpf(a, b, lx), lerpf(c, d, lx), lz)


func _terrain_tri(verts: PackedVector3Array, normals: PackedVector3Array, vcolors: PackedColorArray, faces: PackedVector3Array, cursor: int, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, slope: Color) -> int:
	var normal: Vector3 = (b - a).cross(c - a).normalized()
	if normal.y < 0.0:
		var tmp: Vector3 = b
		b = c
		c = tmp
		normal = -normal
	var color: Color = ca
	if normal.y < TERRAIN_SHADOW:
		color = color.lerp(slope, clampf((TERRAIN_SHADOW - normal.y) / 0.25, 0.0, 1.0))
	verts[cursor] = a
	verts[cursor + 1] = b
	verts[cursor + 2] = c
	for k: int in range(3):
		normals[cursor + k] = normal
		vcolors[cursor + k] = color
		faces[cursor + k] = verts[cursor + k]
	return cursor + 3


## Road ---------------------------------------------------------------------

func _build_road(root: Node3D, key: Vector2i) -> void:
	var size: float = float(world.chunk_size)
	var x0: float = float(key.x) * size
	var z0: float = float(key.y) * size
	var road: InfiniteRoadField = world.road
	var margin: float = InfiniteRoadField.highway_max_half() + InfiniteRoadField.SHOULDER + 1.5
	var segments: int = int(round(size / ROAD_STEP))
	var min_x: float = INF
	var max_x: float = -INF
	for i: int in range(segments + 1):
		var rx: float = road.road_x(z0 + float(i) * ROAD_STEP)
		min_x = minf(min_x, rx)
		max_x = maxf(max_x, rx)
	if max_x + margin < x0 or min_x - margin > x0 + size:
		return

	var deck_v: PackedVector3Array = PackedVector3Array()
	var deck_n: PackedVector3Array = PackedVector3Array()
	var deck_uv: PackedVector2Array = PackedVector2Array()
	var deck_c: PackedColorArray = PackedColorArray()
	var deck_f: PackedVector3Array = PackedVector3Array()
	var sh_v: PackedVector3Array = PackedVector3Array()
	var sh_n: PackedVector3Array = PackedVector3Array()
	var sh_uv: PackedVector2Array = PackedVector2Array()
	var sh_c: PackedColorArray = PackedColorArray()
	var sh_f: PackedVector3Array = PackedVector3Array()
	var ln_v: PackedVector3Array = PackedVector3Array()
	var ln_n: PackedVector3Array = PackedVector3Array()
	var ln_c: PackedColorArray = PackedColorArray()
	var bar_v: PackedVector3Array = PackedVector3Array()
	var bar_n: PackedVector3Array = PackedVector3Array()
	var bar_c: PackedColorArray = PackedColorArray()
	var bar_f: PackedVector3Array = PackedVector3Array()
	var gr_v: PackedVector3Array = PackedVector3Array()
	var gr_n: PackedVector3Array = PackedVector3Array()
	var gr_c: PackedColorArray = PackedColorArray()
	var gr_f: PackedVector3Array = PackedVector3Array()
	var profile: Dictionary = world.map_profile

	var prev_l: Vector3 = Vector3.ZERO
	var prev_r: Vector3 = Vector3.ZERO
	var prev_sl: Vector3 = Vector3.ZERO
	var prev_sr: Vector3 = Vector3.ZERO
	var prev_cl: Vector3 = Vector3.ZERO
	var prev_cr: Vector3 = Vector3.ZERO
	var solid_prev: Dictionary = {}
	var dash_prev: Dictionary = {}
	var prev_bar: bool = false
	var prev_bl: Vector3 = Vector3.ZERO
	var prev_br: Vector3 = Vector3.ZERO
	var prev_tl: Vector3 = Vector3.ZERO
	var prev_tr: Vector3 = Vector3.ZERO
	var prev_gr: Dictionary = {}
	var concrete: Color = Color(0.76, 0.75, 0.71)
	var metal: Color = Color(0.74, 0.78, 0.81)
	for i: int in range(segments + 1):
		var zz: float = z0 + float(i) * ROAD_STEP
		var rx: float = road.road_x(zz)
		var rdx: float = road.road_dx(zz)
		var inv_len: float = 1.0 / sqrt(1.0 + rdx * rdx)
		var pos: Vector3 = Vector3(rx, world._base_height(rx, zz), zz)
		var right: Vector3 = Vector3(inv_len, 0.0, -rdx * inv_len)
		var tangent: Vector3 = Vector3(rdx * inv_len, 0.0, inv_len)
		var yaw: float = atan2(tangent.x, tangent.z)
		var hf: float = road.highway_factor(zz)
		var half: float = road.half_at(zz)
		var outer: float = half + InfiniteRoadField.SHOULDER
		var l: Vector3 = pos - right * half + Vector3(0.0, 0.04, 0.0)
		var r: Vector3 = pos + right * half + Vector3(0.0, 0.04, 0.0)
		var sl: Vector3 = pos - right * outer + Vector3(0.0, -0.10, 0.0)
		var sr: Vector3 = pos + right * outer + Vector3(0.0, -0.10, 0.0)
		var cl: Vector3 = pos - right * 0.07 + Vector3(0.0, 0.058, 0.0)
		var cr: Vector3 = pos + right * 0.07 + Vector3(0.0, 0.058, 0.0)
		var line_up: Vector3 = Vector3(0.0, 0.058, 0.0)
		var dash_on: bool = posmod(key.y * segments + i - 1, 4) < 2
		if i > 0:
			var tint: float = 0.93 + 0.07 * InfiniteBiomeField.hash01(key.x * 7 + key.y, i, 5)
			_quad_tex(deck_v, deck_n, deck_uv, deck_c, deck_f, prev_l, prev_r, r, l, Color(tint, tint, tint), true)
			_quad_tex(sh_v, sh_n, sh_uv, sh_c, sh_f, prev_sl, prev_l, l, sl, Color.WHITE, true)
			_quad_tex(sh_v, sh_n, sh_uv, sh_c, sh_f, prev_r, prev_sr, sr, r, Color.WHITE, true)
			if hf < 0.5 and dash_on:
				_quad_plain(ln_v, ln_n, ln_c, prev_cl, prev_cr, cr, cl, Color.WHITE)
			if hf > 0.35:
				var yellow: Color = Color(0.96, 0.82, 0.32)
				var white: Color = Color(0.96, 0.95, 0.90)
				var inner: float = InfiniteRoadField.MEDIAN_HALF + 0.10
				for side: float in [-1.0, 1.0]:
					var a0: Vector3 = pos + right * (side * inner - 0.065) + line_up
					var a1: Vector3 = pos + right * (side * inner + 0.065) + line_up
					_ribbon_line(ln_v, ln_n, ln_c, solid_prev, "inner_%d" % int(side), a0, a1, yellow)
					var edge: float = minf(InfiniteRoadField.LANE_OUTER, half - 0.14)
					var e0: Vector3 = pos + right * (side * edge - 0.065) + line_up
					var e1: Vector3 = pos + right * (side * edge + 0.065) + line_up
					_ribbon_line(ln_v, ln_n, ln_c, solid_prev, "edge_%d" % int(side), e0, e1, white)
					if half > InfiniteRoadField.LANE_DIVIDER + 0.3:
						var d0: Vector3 = pos + right * (side * InfiniteRoadField.LANE_DIVIDER - 0.065) + line_up
						var d1: Vector3 = pos + right * (side * InfiniteRoadField.LANE_DIVIDER + 0.065) + line_up
						_dash_stripe(ln_v, ln_n, ln_c, dash_prev, "div_%d" % int(side), d0, d1, white, dash_on)
			else:
				solid_prev.clear()
				dash_prev.clear()
		var bar_on: bool = hf > 0.62
		if bar_on:
			var bh: float = 0.82 * smoothstep(0.62, 0.86, hf)
			var base_up: Vector3 = Vector3(0.0, 0.04, 0.0)
			var bl: Vector3 = pos - right * 0.26 + base_up
			var br: Vector3 = pos + right * 0.26 + base_up
			var tl: Vector3 = pos - right * 0.13 + base_up + Vector3(0.0, bh, 0.0)
			var tr: Vector3 = pos + right * 0.13 + base_up + Vector3(0.0, bh, 0.0)
			if prev_bar and i > 0:
				_quad_plain(bar_v, bar_n, bar_c, prev_bl, prev_tl, tl, bl, concrete)
				_quad_plain(bar_v, bar_n, bar_c, prev_br, prev_tr, tr, br, concrete)
				_quad_plain(bar_v, bar_n, bar_c, prev_tl, prev_tr, tr, tl, concrete.lightened(0.06))
				_plain_faces(bar_f, prev_bl, prev_tl, tl, bl)
				_plain_faces(bar_f, prev_br, prev_tr, tr, br)
			prev_bl = bl
			prev_br = br
			prev_tl = tl
			prev_tr = tr
		prev_bar = bar_on and i > 0
		var gr_on: bool = hf > 0.62
		for side: float in [-1.0, 1.0]:
			var gkey: int = int(side)
			if gr_on:
				var off: float = half + 0.55
				var bot: Vector3 = pos + right * (side * off) + Vector3(0.0, 0.44, 0.0)
				var top: Vector3 = pos + right * (side * off) + Vector3(0.0, 0.76, 0.0)
				if prev_gr.has(gkey) and i > 0:
					var pv: Array = prev_gr[gkey] as Array
					_quad_plain(gr_v, gr_n, gr_c, pv[0] as Vector3, pv[1] as Vector3, top, bot, metal)
					_plain_faces(gr_f, pv[0] as Vector3, pv[1] as Vector3, top, bot)
				prev_gr[gkey] = [bot, top]
				if i % 2 == 0:
					var post_c: Vector3 = pos + right * (side * off) + Vector3(0.0, 0.40, 0.0)
					_plain_box(gr_v, gr_n, gr_c, post_c, Vector3(0.12, 0.80, 0.14), Basis(Vector3.UP, yaw), metal.darkened(0.22))
			else:
				prev_gr.erase(gkey)
		prev_l = l
		prev_r = r
		prev_sl = sl
		prev_sr = sr
		prev_cl = cl
		prev_cr = cr

	var paved: bool = str(profile.get("surface", "asphalt")) == "asphalt"
	_add_mesh(root, "RoadDeck", deck_v, deck_n, deck_uv, deck_c, world.asphalt_material if paved else world.dirt_material)
	_add_mesh(root, "RoadShoulder", sh_v, sh_n, sh_uv, sh_c, world.dirt_material)
	if bool(profile.get("lines", true)):
		_add_mesh(root, "RoadLines", ln_v, ln_n, PackedVector2Array(), ln_c, world.line_material)
	_add_mesh(root, "MedianBarrier", bar_v, bar_n, PackedVector2Array(), bar_c, world.scenery_material)
	_add_body(root, "MedianBarrierBody", bar_f, "dirt", "barrier")
	_add_mesh(root, "Guardrails", gr_v, gr_n, PackedVector2Array(), gr_c, world.scenery_material)
	_add_body(root, "GuardrailBody", gr_f, "dirt", "barrier")
	_add_body(root, "RoadBody", deck_f, str(profile.get("surface", "asphalt")), "road")
	_add_body(root, "ShoulderBody", sh_f, "dirt", "shoulder")


func _ribbon_line(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, prevs: Dictionary, key: String, a0: Vector3, a1: Vector3, color: Color) -> void:
	if prevs.has(key):
		var p: Array = prevs[key] as Array
		_quad_plain(v, n, c, p[0] as Vector3, p[1] as Vector3, a1, a0, color)
	prevs[key] = [a0, a1]


func _dash_stripe(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, prevs: Dictionary, key: String, a0: Vector3, a1: Vector3, color: Color, on_phase: bool) -> void:
	if on_phase:
		if prevs.has(key):
			var p: Array = prevs[key] as Array
			_quad_plain(v, n, c, p[0] as Vector3, p[1] as Vector3, a1, a0, color)
		prevs[key] = [a0, a1]
	else:
		prevs.erase(key)


func _plain_faces(faces: PackedVector3Array, a: Vector3, b: Vector3, c2: Vector3, d: Vector3) -> void:
	for tri: Array in [[a, b, c2], [a, c2, d]]:
		faces.append(tri[0] as Vector3)
		faces.append(tri[1] as Vector3)
		faces.append(tri[2] as Vector3)


func _plain_box(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, center: Vector3, size: Vector3, basis: Basis, color: Color) -> void:
	var rx: Vector3 = basis.x * size.x * 0.5
	var ry: Vector3 = basis.y * size.y * 0.5
	var rz: Vector3 = basis.z * size.z * 0.5
	var p000: Vector3 = center - rx - ry - rz
	var p100: Vector3 = center + rx - ry - rz
	var p110: Vector3 = center + rx + ry - rz
	var p010: Vector3 = center - rx + ry - rz
	var p001: Vector3 = center - rx - ry + rz
	var p101: Vector3 = center + rx - ry + rz
	var p111: Vector3 = center + rx + ry + rz
	var p011: Vector3 = center - rx + ry + rz
	_quad_plain(v, n, c, p000, p010, p110, p100, color)
	_quad_plain(v, n, c, p001, p101, p111, p011, color)
	_quad_plain(v, n, c, p000, p100, p101, p001, color)
	_quad_plain(v, n, c, p010, p011, p111, p110, color)
	_quad_plain(v, n, c, p000, p001, p011, p010, color)
	_quad_plain(v, n, c, p100, p110, p111, p101, color)


func _quad_tex(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, c: PackedColorArray, faces: PackedVector3Array, a: Vector3, b: Vector3, c2: Vector3, d: Vector3, color: Color, collide: bool) -> void:
	_tex_tri(v, n, uv, c, faces, a, b, c2, color, collide)
	_tex_tri(v, n, uv, c, faces, a, c2, d, color, collide)


func _tex_tri(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, c: PackedColorArray, faces: PackedVector3Array, p0: Vector3, p1: Vector3, p2: Vector3, color: Color, collide: bool) -> void:
	var normal: Vector3 = (p1 - p0).cross(p2 - p0).normalized()
	if normal.y < 0.0:
		var tmp: Vector3 = p1
		p1 = p2
		p2 = tmp
		normal = -normal
	for point: Vector3 in [p0, p1, p2]:
		v.append(point)
		n.append(normal)
		uv.append(MeshMerge.uv_ground(point))
		c.append(color)
	if collide:
		faces.append(p0)
		faces.append(p1)
		faces.append(p2)


func _quad_plain(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, a: Vector3, b: Vector3, c2: Vector3, d: Vector3, color: Color) -> void:
	for tri: Array in [[a, b, c2], [a, c2, d]]:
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
			v.append(point)
			n.append(normal)
			c.append(color)


func _add_mesh(root: Node3D, node_name: String, v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, c: PackedColorArray, material: Material) -> void:
	if v.is_empty():
		return
	var mesh: ArrayMesh = ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	if not uv.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = uv
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	root.add_child(node)


func _add_body(root: Node3D, node_name: String, faces: PackedVector3Array, surface: String, kind: String) -> void:
	if faces.is_empty():
		return
	var body: StaticBody3D = StaticBody3D.new()
	body.name = node_name
	body.set_meta("surface", surface)
	body.set_meta("kind", kind)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var concave: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(faces)
	shape.shape = concave
	body.add_child(shape)
	root.add_child(body)


## Scenery ------------------------------------------------------------------

func _grid_height(x: float, z: float) -> float:
	var lim: float = float(_side - 1) - 0.0001
	var fx: float = clampf((x - _grid_x0) / _grid_step, 0.0, lim)
	var fz: float = clampf((z - _grid_z0) / _grid_step, 0.0, lim)
	var ix: int = floori(fx)
	var iz: int = floori(fz)
	var tx: float = fx - float(ix)
	var tz: float = fz - float(iz)
	var i00: int = iz * _side + ix
	var h00: float = _heights[i00]
	var h10: float = _heights[i00 + 1]
	var h01: float = _heights[i00 + _side]
	var h11: float = _heights[i00 + _side + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func _weights_at(x: float, z: float) -> Vector3:
	var tx: float = clampf((x - _grid_x0) / (_grid_step * float(_side - 1)), 0.0, 1.0)
	var tz: float = clampf((z - _grid_z0) / (_grid_step * float(_side - 1)), 0.0, 1.0)
	var left_w: Vector3 = _corner_w[0].lerp(_corner_w[2], tz)
	var right_w: Vector3 = _corner_w[1].lerp(_corner_w[3], tz)
	return left_w.lerp(right_w, tx)

func _build_scenery(root: Node3D, key: Vector2i) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = InfiniteBiomeField.hash_int(key.x, key.y, 77)
	var size: float = float(world.chunk_size)
	var x0: float = float(key.x) * size
	var z0: float = float(key.y) * size
	var road: InfiniteRoadField = world.road
	var trees: int = MIN_TREES + int(InfiniteBiomeField.hash01(key.x, key.y, 78) * float(MAX_TREES - MIN_TREES))
	var pine_xf: Array[Transform3D] = []
	var pine_col: Array[Color] = []
	var oak_xf: Array[Transform3D] = []
	var oak_col: Array[Color] = []
	var placed: int = 0
	var attempts: int = 0
	while placed < trees and attempts < trees * 4:
		attempts += 1
		var x: float = x0 + 3.0 + rng.randf() * (size - 6.0)
		var z: float = z0 + 3.0 + rng.randf() * (size - 6.0)
		if road.lateral(x, z) < road.half_at(z) + InfiniteRoadField.SHOULDER + 2.4:
			continue
		var h: float = _grid_height(x, z)
		if absf(_grid_height(x + 2.5, z) - h) > 1.1 or absf(_grid_height(x, z + 2.5) - h) > 1.1:
			continue
		var w: Vector3 = _weights_at(x, z)
		var biome_index: int = _dominant(w)
		var pal: Dictionary = world.palette(biome_index)
		var pine_prob: float = 0.35 + w.y * 0.5
		var s: float = 0.8 + rng.randf() * 0.8
		var basis: Basis = Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * (0.85 + rng.randf() * 0.3), s))
		var xf: Transform3D = Transform3D(basis, Vector3(x, h - 0.05, z))
		var brightness: float = 0.86 + rng.randf() * 0.18
		if rng.randf() < pine_prob:
			var pine_colors: Array = pal["pine"] as Array
			var tint: Color = pine_colors[rng.randi_range(0, pine_colors.size() - 1)] as Color
			pine_xf.append(xf)
			pine_col.append(tint * brightness)
		else:
			var oak_colors: Array = pal["oak"] as Array
			var tint2: Color = oak_colors[rng.randi_range(0, oak_colors.size() - 1)] as Color
			oak_xf.append(xf)
			oak_col.append(tint2 * brightness)
		placed += 1

	var bush_xf: Array[Transform3D] = []
	var bush_col: Array[Color] = []
	var bushes: int = 6 + int(InfiniteBiomeField.hash01(key.x, key.y, 79) * 8.0)
	var rock_xf: Array[Transform3D] = []
	var rock_col: Array[Color] = []
	var rocks: int = 2 + int(InfiniteBiomeField.hash01(key.x, key.y, 80) * 4.0)
	attempts = 0
	var placed_bush: int = 0
	while placed_bush < bushes and attempts < bushes * 8:
		attempts += 1
		var x2: float = x0 + 2.0 + rng.randf() * (size - 4.0)
		var z2: float = z0 + 2.0 + rng.randf() * (size - 4.0)
		if road.lateral(x2, z2) < road.half_at(z2) + InfiniteRoadField.SHOULDER + 1.6:
			continue
		var s2: float = 0.6 + rng.randf() * 0.7
		bush_xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s2, s2, s2)), Vector3(x2, _grid_height(x2, z2) - 0.05, z2)))
		bush_col.append(Color(0.42, 0.58, 0.30) * (0.85 + rng.randf() * 0.25))
		placed_bush += 1
	attempts = 0
	var placed_rock: int = 0
	while placed_rock < rocks and attempts < rocks * 8:
		attempts += 1
		var x3: float = x0 + 2.0 + rng.randf() * (size - 4.0)
		var z3: float = z0 + 2.0 + rng.randf() * (size - 4.0)
		if road.lateral(x3, z3) < road.half_at(z3) + InfiniteRoadField.SHOULDER + 1.2:
			continue
		var s3: float = 0.5 + rng.randf() * 0.9
		rock_xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s3, s3 * (0.6 + rng.randf() * 0.4), s3)), Vector3(x3, _grid_height(x3, z3) - 0.08, z3)))
		rock_col.append(Color(0.9 + rng.randf() * 0.15, 0.9 + rng.randf() * 0.15, 0.9 + rng.randf() * 0.15))
		placed_rock += 1

	_add_multimesh(root, "Pines", _pine_mesh, pine_xf, pine_col, true)
	_add_multimesh(root, "Oaks", _oak_mesh, oak_xf, oak_col, true)
	_add_multimesh(root, "Bushes", _bush_mesh, bush_xf, bush_col, false)
	_add_multimesh(root, "Rocks", _rock_mesh, rock_xf, rock_col, false)
	var tuft_xf: Array[Transform3D] = []
	var tuft_col: Array[Color] = []
	for i: int in range(26):
		var tx: float = x0 + 1.5 + rng.randf() * (size - 3.0)
		var tz: float = z0 + 1.5 + rng.randf() * (size - 3.0)
		var lat: float = road.lateral(tx, tz)
		if lat < road.half_at(tz) + InfiniteRoadField.SHOULDER + 0.6:
			continue
		var ts: float = 0.7 + rng.randf() * 0.8
		tuft_xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(ts, ts * (0.8 + rng.randf() * 0.5), ts)), Vector3(tx, _grid_height(tx, tz) - 0.02, tz)))
		tuft_col.append(Color(0.9, 1.0, 0.85) * (0.8 + rng.randf() * 0.3))
	_add_multimesh(root, "Tufts", _make_tuft_mesh(), tuft_xf, tuft_col, false)
	_build_poles(root, key)


func _dominant(w: Vector3) -> int:
	if w.y >= w.x and w.y >= w.z:
		return InfiniteBiomeField.ALPINE
	if w.z >= w.x:
		return InfiniteBiomeField.COAST
	return InfiniteBiomeField.VALE


func _build_poles(root: Node3D, key: Vector2i) -> void:
	var size: float = float(world.chunk_size)
	var road: InfiniteRoadField = world.road
	var spacing: float = 46.0
	var pole_xf: Array[Transform3D] = []
	var pole_col: Array[Color] = []
	var z_start: float = floorf(float(key.y) * size / spacing) * spacing
	var z: float = z_start
	while z < float(key.y) * size + size:
		if road.highway_factor(z) < 0.5:
			var index: int = int(round(z / spacing))
			var side: float = 1.0 if posmod(index, 2) == 0 else -1.0
			var point: Dictionary = road.road_point(z)
			var pos: Vector3 = point["pos"] as Vector3
			var right: Vector3 = point["right"] as Vector3
			var tangent: Vector3 = point["tangent"] as Vector3
			var offset: float = road.half_at(z) + InfiniteRoadField.SHOULDER + 1.5
			var base: Vector3 = pos + right * side * offset
			base.y = _grid_height(base.x, base.z) - 0.1
			var yaw: float = atan2(tangent.x, tangent.z)
			pole_xf.append(Transform3D(Basis(Vector3.UP, yaw), base))
			pole_col.append(Color(1.0, 1.0, 1.0))
		z += spacing
	_add_multimesh(root, "Poles", _make_pole_mesh(), pole_xf, pole_col, false)
	var lamp_spacing: float = 64.0
	var lamp_xf: Array[Transform3D] = []
	var lamp_col: Array[Color] = []
	var lz: float = floorf(float(key.y) * size / lamp_spacing) * lamp_spacing
	while lz < float(key.y) * size + size:
		if road.highway_factor(lz) >= 0.5:
			var index2: int = int(round(lz / lamp_spacing))
			var side2: float = 1.0 if posmod(index2, 2) == 0 else -1.0
			var point2: Dictionary = road.road_point(lz)
			var pos2: Vector3 = point2["pos"] as Vector3
			var right2: Vector3 = point2["right"] as Vector3
			var tangent2: Vector3 = point2["tangent"] as Vector3
			var base2: Vector3 = pos2 + right2 * (side2 * (road.half_at(lz) + InfiniteRoadField.SHOULDER + 0.5))
			base2.y = _grid_height(base2.x, base2.z) - 0.05
			var basis: Basis = Basis(-right2 * side2, Vector3.UP, -tangent2 * side2)
			lamp_xf.append(Transform3D(basis, base2))
			lamp_col.append(Color(1.0, 1.0, 1.0))
		lz += lamp_spacing
	_add_multimesh(root, "LampPosts", _make_lamp_mesh(), lamp_xf, lamp_col, false)
	_add_lamp_glow(root, lamp_xf)


func _add_multimesh(root: Node3D, node_name: String, mesh: ArrayMesh, transforms: Array[Transform3D], colors: Array[Color], shadows: bool) -> void:
	if transforms.is_empty():
		return
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i: int in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, colors[i])
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.material_override = world.scenery_material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)


func _make_pine_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark: Color = Color(0.40, 0.31, 0.23)
	MeshMerge.cylinder(st, 0.16, 0.34, 6.4, 6, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.2, 0.0)), bark)
	var tiers: Array = [
		[2.10, 2.6, 2.0, Color(0.70, 0.84, 0.76)],
		[1.72, 2.3, 3.75, Color(0.78, 0.90, 0.82)],
		[1.32, 2.0, 5.25, Color(0.84, 0.94, 0.86)],
		[0.86, 1.7, 6.65, Color(0.90, 0.97, 0.90)],
	]
	for tier: Array in tiers:
		MeshMerge.cylinder(st, 0.0, float(tier[0]), float(tier[1]), 8, Transform3D(Basis.IDENTITY, Vector3(0.0, float(tier[2]), 0.0)), tier[3] as Color)
	return MeshMerge.finish(st, world.scenery_material)


func _make_oak_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark: Color = Color(0.42, 0.32, 0.24)
	MeshMerge.cylinder(st, 0.22, 0.42, 2.4, 6, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.2, 0.0)), bark)
	for i: int in range(3):
		var ang: float = TAU * float(i) / 3.0 + 0.4
		var tilt: Basis = Basis(Vector3(1.0, 0.0, 0.0), 0.62).rotated(Vector3.UP, ang)
		MeshMerge.cylinder(st, 0.09, 0.16, 1.7, 5, Transform3D(tilt, Vector3(cos(ang) * 0.55, 2.9, sin(ang) * 0.55)), bark)
	var blob: SphereMesh = SphereMesh.new()
	blob.radius = 1.0
	blob.height = 2.0
	blob.radial_segments = 8
	blob.rings = 5
	var greens: Array[Color] = [Color(0.86, 0.95, 0.82), Color(0.78, 0.90, 0.78), Color(0.92, 1.0, 0.88)]
	var blobs: Array = [
		[Vector3(0.0, 4.3, 0.0), 2.25, 0],
		[Vector3(1.55, 3.6, 0.4), 1.60, 1],
		[Vector3(-1.45, 3.7, -0.45), 1.55, 2],
		[Vector3(0.35, 3.5, 1.55), 1.45, 1],
		[Vector3(-0.25, 5.25, -0.5), 1.35, 0],
	]
	for b: Array in blobs:
		var size: float = float(b[1])
		var bs: Basis = Basis.IDENTITY.scaled(Vector3(size, size * 0.82, size))
		MeshMerge.append(st, blob, Transform3D(bs, b[0] as Vector3), greens[int(b[2])])
	return MeshMerge.finish(st, world.scenery_material)


func _make_bush_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blob: SphereMesh = SphereMesh.new()
	blob.radius = 1.0
	blob.height = 2.0
	blob.radial_segments = 7
	blob.rings = 4
	var parts: Array = [
		[Vector3(0.0, 0.55, 0.0), 0.95, Color(0.95, 1.0, 0.9)],
		[Vector3(0.62, 0.42, 0.2), 0.62, Color(0.82, 0.92, 0.8)],
		[Vector3(-0.5, 0.4, -0.3), 0.58, Color(0.88, 0.96, 0.84)],
	]
	for part: Array in parts:
		var size: float = float(part[1])
		MeshMerge.append(st, blob, Transform3D(Basis.IDENTITY.scaled(Vector3(size, size * 0.75, size)), part[0] as Vector3), part[2] as Color)
	return MeshMerge.finish(st, world.scenery_material)


func _make_tuft_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blade: Color = Color(0.72, 0.86, 0.52)
	for i: int in range(5):
		var ang: float = TAU * float(i) / 5.0
		var base: Vector3 = Vector3(cos(ang) * 0.12, 0.0, sin(ang) * 0.12)
		var tip: Vector3 = Vector3(cos(ang) * 0.34, 0.52 + 0.1 * float(i % 2), sin(ang) * 0.34)
		var side: Vector3 = Vector3(-sin(ang), 0.0, cos(ang)) * 0.06
		MeshMerge.quad(st, base - side, base + side, tip + side * 0.3, tip - side * 0.3, Vector3.UP, blade)
	return MeshMerge.finish(st, world.scenery_material)


func _make_pole_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood: Color = Color(0.30, 0.24, 0.18)
	MeshMerge.cylinder(st, 0.09, 0.13, 7.4, 6, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.7, 0.0)), wood)
	MeshMerge.box(st, Vector3(1.5, 0.10, 0.10), Transform3D(Basis.IDENTITY, Vector3(0.0, 6.9, 0.0)), wood)
	for side: float in [-1.0, 1.0]:
		MeshMerge.cylinder(st, 0.05, 0.05, 0.16, 5, Transform3D(Basis.IDENTITY, Vector3(side * 0.58, 7.02, 0.0)), Color(0.78, 0.82, 0.86))
	return MeshMerge.finish(st, world.scenery_material)


func _make_lamp_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel: Color = Color(0.55, 0.59, 0.63)
	MeshMerge.cylinder(st, 0.10, 0.17, 8.4, 7, Transform3D(Basis.IDENTITY, Vector3(0.0, 4.2, 0.0)), steel)
	MeshMerge.box(st, Vector3(2.7, 0.11, 0.12), Transform3D(Basis.IDENTITY, Vector3(1.3, 8.28, 0.0)), steel)
	MeshMerge.box(st, Vector3(0.85, 0.17, 0.32), Transform3D(Basis.IDENTITY, Vector3(2.45, 8.16, 0.0)), Color(0.30, 0.33, 0.36))
	MeshMerge.box(st, Vector3(0.62, 0.05, 0.24), Transform3D(Basis.IDENTITY, Vector3(2.45, 8.06, 0.0)), Color(1.0, 0.92, 0.70))
	return MeshMerge.finish(st, world.scenery_material)


## Emissive heads over every lamp so the highway reads at night.
func _add_lamp_glow(root: Node3D, lamp_xf: Array[Transform3D]) -> void:
	if lamp_xf.is_empty() or world.lamp_material == null:
		return
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	MeshMerge.box(st, Vector3(0.6, 0.05, 0.24), Transform3D(Basis.IDENTITY, Vector3(2.45, 8.0, 0.0)), Color(1.0, 0.93, 0.74))
	var mesh: ArrayMesh = MeshMerge.finish(st, world.lamp_material)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = lamp_xf.size()
	for i: int in range(lamp_xf.size()):
		mm.set_instance_transform(i, lamp_xf[i])
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = "LampGlow"
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)


func _make_rock_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	MeshMerge.cylinder(st, 0.25, 1.0, 0.75, 6, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.35, 0.0)), Color(0.62, 0.60, 0.56))
	MeshMerge.cylinder(st, 0.0, 0.85, 0.6, 6, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.0, 0.0)), Color(0.72, 0.70, 0.66))
	return MeshMerge.finish(st, world.scenery_material)
