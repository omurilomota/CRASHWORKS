class_name InfiniteField
extends RefCounted
## Research prototype for the 0.4.0 infinite world: a deterministic height
## field with warped-lattice roads, plus chunk mesh/collider builders used by
## test/infinite_bench_runner.gd and test/infinite_capture_runner.gd.
## Every value is a pure function of world coordinates, so chunks generated
## independently share exact edges with no cross-chunk state.

const CHUNK_SIZE: float = 64.0
const DEFAULT_GRID: int = 33
const ROAD_SPACING: float = 220.0
const ROAD_HALF_WIDTH: float = 3.6
const ROAD_ASPHALT_HALF: float = 4.6
const ROAD_BLEND: float = 14.0

const GRASS_A: Color = Color("6f9c4b")
const GRASS_B: Color = Color("527f3e")
const GRASS_DRY: Color = Color("9aa55c")
const SLOPE: Color = Color("8f8877")
const HIGH: Color = Color("a3a085")
const ASPHALT: Color = Color("4c4f54")


static func chunk_origin(chunk: Vector2i, size: float = CHUNK_SIZE) -> Vector2:
	return Vector2(float(chunk.x) * size, float(chunk.y) * size)


static func chunk_of(position: Vector2, size: float = CHUNK_SIZE) -> Vector2i:
	return Vector2i(int(floor(position.x / size)), int(floor(position.y / size)))


static func _hash2(ix: int, iz: int) -> int:
	var n: int = (ix * 73856093) ^ (iz * 19349663)
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return n & 0x7fffffff


static func _rand(ix: int, iz: int) -> float:
	return float(_hash2(ix, iz)) / 2147483647.0


static func _smooth(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


static func _value_noise(x: float, z: float, cell: float) -> float:
	var fx: float = x / cell
	var fz: float = z / cell
	var ix: int = int(floor(fx))
	var iz: int = int(floor(fz))
	var tx: float = _smooth(fx - float(ix))
	var tz: float = _smooth(fz - float(iz))
	var a: float = _rand(ix, iz)
	var b: float = _rand(ix + 1, iz)
	var c: float = _rand(ix, iz + 1)
	var d: float = _rand(ix + 1, iz + 1)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz) * 2.0 - 1.0


static var _noise_ready: bool = false
static var _noise_base: FastNoiseLite
static var _noise_mid: FastNoiseLite
static var _noise_fine: FastNoiseLite
static var _noise_ridge: FastNoiseLite
static var _noise_color: FastNoiseLite


static func _ensure_noise() -> void:
	if _noise_ready:
		return
	_noise_ready = true
	_noise_base = FastNoiseLite.new()
	_noise_base.seed = 1337
	_noise_base.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_base.fractal_octaves = 1
	_noise_base.frequency = 1.0 / 180.0
	_noise_mid = FastNoiseLite.new()
	_noise_mid.seed = 2027
	_noise_mid.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_mid.fractal_octaves = 1
	_noise_mid.frequency = 1.0 / 70.0
	_noise_fine = FastNoiseLite.new()
	_noise_fine.seed = 4242
	_noise_fine.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_fine.fractal_octaves = 1
	_noise_fine.frequency = 1.0 / 26.0
	_noise_ridge = FastNoiseLite.new()
	_noise_ridge.seed = 9001
	_noise_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_ridge.fractal_octaves = 1
	_noise_ridge.frequency = 1.0 / 240.0
	_noise_color = FastNoiseLite.new()
	_noise_color.seed = 777
	_noise_color.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_color.fractal_octaves = 1
	_noise_color.frequency = 1.0 / 34.0


## Base terrain sampled from C++ FastNoiseLite (the GDScript hash variant above
## measured ~13 us/sample; see docs/INFINITE_WORLD_RESEARCH.md).
static func base_height(x: float, z: float) -> float:
	_ensure_noise()
	var h: float = 3.0
	h += 7.0 * _noise_base.get_noise_2d(x, z)
	h += 3.0 * _noise_mid.get_noise_2d(x + 311.0, z - 173.0)
	h += 1.0 * _noise_fine.get_noise_2d(x - 97.0, z + 43.0)
	h += 4.0 * (1.0 - absf(_noise_ridge.get_noise_2d(x * 0.8 + 50.0, z * 0.8 - 20.0)))
	return h


## Reference GDScript value-noise height kept only for the benchmark comparison.
static func height_hash(x: float, z: float) -> float:
	var base: float = 3.0
	base += 7.0 * _value_noise(x, z, 180.0)
	base += 3.0 * _value_noise(x + 311.0, z - 173.0, 70.0)
	base += 1.0 * _value_noise(x - 97.0, z + 43.0, 26.0)
	base += 4.0 * (1.0 - absf(_value_noise(x * 0.8 + 50.0, z * 0.8 - 20.0, 240.0)))
	return base


static func road_offset(s: float) -> float:
	return 26.0 * sin(s * 0.011 + 0.4) + 9.0 * sin(s * 0.027 + 1.3)


## Distance to the nearest warped-lattice road and the elevation of its
## centerline at that point (only evaluated when inside the blend band).
static func nearest_road(x: float, z: float) -> Dictionary:
	var best_dist: float = 1e9
	var best_x: float = x
	var best_z: float = z
	var k0: int = int(floor(z / ROAD_SPACING))
	for k: int in range(k0 - 1, k0 + 2):
		var zr: float = float(k) * ROAD_SPACING + road_offset(x)
		var d: float = absf(z - zr)
		if d < best_dist:
			best_dist = d
			best_x = x
			best_z = zr
	var m0: int = int(floor(x / ROAD_SPACING))
	for m: int in range(m0 - 1, m0 + 2):
		var xr: float = float(m) * ROAD_SPACING + road_offset(z)
		var d2: float = absf(x - xr)
		if d2 < best_dist:
			best_dist = d2
			best_x = xr
			best_z = z
	var road_y: float = 0.0
	if best_dist < ROAD_BLEND:
		road_y = base_height(best_x, best_z)
	return {"dist": best_dist, "y": road_y, "x": best_x, "z": best_z}


static func road_distance(x: float, z: float) -> float:
	var best_dist: float = 1e9
	var k0: int = int(floor(z / ROAD_SPACING))
	for k: int in range(k0 - 1, k0 + 2):
		var zr: float = float(k) * ROAD_SPACING + road_offset(x)
		best_dist = minf(best_dist, absf(z - zr))
	var m0: int = int(floor(x / ROAD_SPACING))
	for m: int in range(m0 - 1, m0 + 2):
		var xr: float = float(m) * ROAD_SPACING + road_offset(z)
		best_dist = minf(best_dist, absf(x - xr))
	return best_dist


static func _height_with_distance(x: float, z: float, dist: float) -> float:
	if dist >= ROAD_BLEND:
		return base_height(x, z)
	var base: float = base_height(x, z)
	var center_z: float = round((z - road_offset(x)) / ROAD_SPACING) * ROAD_SPACING + road_offset(x)
	var center_x: float = round((x - road_offset(z)) / ROAD_SPACING) * ROAD_SPACING + road_offset(z)
	var road_y: float = base
	if absf(z - center_z) <= absf(x - center_x):
		road_y = base_height(x, center_z)
	else:
		road_y = base_height(center_x, z)
	var t: float = smoothstep(ROAD_BLEND, ROAD_HALF_WIDTH, dist)
	return lerpf(base, road_y - 0.12, t)


## Final terrain height: rolling hills with the road corridor carved flat.
static func height(x: float, z: float) -> float:
	return _height_with_distance(x, z, road_distance(x, z))


static func _color_with_distance(x: float, z: float, h: float, dist: float) -> Color:
	_ensure_noise()
	var noise: float = 0.5 + 0.5 * _noise_color.get_noise_2d(x, z)
	var color: Color = GRASS_A.lerp(GRASS_B, noise)
	if h > 13.0:
		color = color.lerp(HIGH, smoothstep(13.0, 20.0, h) * 0.55)
	if dist < ROAD_ASPHALT_HALF:
		color = color.lerp(ASPHALT, 0.92)
	elif dist < ROAD_BLEND:
		var shoulder: float = smoothstep(ROAD_BLEND, ROAD_ASPHALT_HALF, dist)
		color = color.lerp(ASPHALT, shoulder * 0.55)
		color = color.lerp(GRASS_DRY, shoulder * 0.25)
	return color


static func terrain_color(x: float, z: float, h: float) -> Color:
	return _color_with_distance(x, z, h, road_distance(x, z))


## Builds an indexed chunk mesh (smooth normals, vertex colors). A one-sample
## halo feeds the border normals so independently built chunks share both
## exact edge vertices and identical normals there.
static func build_mesh_data(chunk: Vector2i, grid: int, size: float = CHUNK_SIZE) -> Dictionary:
	var step: float = size / float(grid - 1)
	var origin: Vector2 = chunk_origin(chunk, size)
	var n: int = grid + 2
	var halo: PackedFloat32Array = PackedFloat32Array()
	halo.resize(n * n)
	var distances: PackedFloat32Array = PackedFloat32Array()
	distances.resize(grid * grid)
	for hz: int in range(n):
		var z: float = origin.y + float(hz - 1) * step
		for hx: int in range(n):
			var x: float = origin.x + float(hx - 1) * step
			var dist: float = road_distance(x, z)
			halo[hz * n + hx] = _height_with_distance(x, z, dist)
			if hx >= 1 and hx <= grid and hz >= 1 and hz <= grid:
				distances[(hz - 1) * grid + (hx - 1)] = dist

	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	verts.resize(grid * grid)
	normals.resize(grid * grid)
	colors.resize(grid * grid)
	for iz: int in range(grid):
		var z2: float = origin.y + float(iz) * step
		for ix: int in range(grid):
			var x2: float = origin.x + float(ix) * step
			var h: float = halo[(iz + 1) * n + (ix + 1)]
			verts[iz * grid + ix] = Vector3(x2, h, z2)
			var dx: float = halo[(iz + 1) * n + (ix + 2)] - halo[(iz + 1) * n + ix]
			var dz: float = halo[(iz + 2) * n + (ix + 1)] - halo[iz * n + (ix + 1)]
			normals[iz * grid + ix] = Vector3(-dx, 2.0 * step, -dz).normalized()
			colors[iz * grid + ix] = _color_with_distance(x2, z2, h, distances[iz * grid + ix])

	var indices: PackedInt32Array = PackedInt32Array()
	indices.resize((grid - 1) * (grid - 1) * 6)
	var cursor: int = 0
	for iz: int in range(grid - 1):
		for ix: int in range(grid - 1):
			var a: int = iz * grid + ix
			var b: int = a + 1
			var c: int = (iz + 1) * grid + ix + 1
			var d: int = c - 1
			indices[cursor] = a
			indices[cursor + 1] = c
			indices[cursor + 2] = b
			indices[cursor + 3] = a
			indices[cursor + 4] = d
			indices[cursor + 5] = c
			cursor += 6

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return {
		"mesh": mesh,
		"verts": verts,
		"normals": normals,
		"indices": indices,
		"heights": halo,
		"grid": grid,
		"step": step,
		"origin": origin,
	}


## Flat-shaded SurfaceTool mesh, mirroring the current DriveWorld terrain
## style, for the classic vs indexed comparison.
static func build_surface_tool_mesh(chunk: Vector2i, grid: int, size: float = CHUNK_SIZE) -> ArrayMesh:
	var step: float = size / float(grid - 1)
	var origin: Vector2 = chunk_origin(chunk, size)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.96
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(material)
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(grid * grid)
	for iz: int in range(grid):
		for ix: int in range(grid):
			heights[iz * grid + ix] = height(origin.x + float(ix) * step, origin.y + float(iz) * step)
	for iz: int in range(grid - 1):
		for ix: int in range(grid - 1):
			var x0: float = origin.x + float(ix) * step
			var x1: float = x0 + step
			var z0: float = origin.y + float(iz) * step
			var z1: float = z0 + step
			var p00: Vector3 = Vector3(x0, heights[iz * grid + ix], z0)
			var p10: Vector3 = Vector3(x1, heights[iz * grid + ix + 1], z0)
			var p01: Vector3 = Vector3(x0, heights[(iz + 1) * grid + ix], z1)
			var p11: Vector3 = Vector3(x1, heights[(iz + 1) * grid + ix + 1], z1)
			for tri: Array in [[p00, p11, p10], [p00, p01, p11]]:
				var a: Vector3 = tri[0]
				var b: Vector3 = tri[1]
				var c: Vector3 = tri[2]
				var normal: Vector3 = (b - a).cross(c - a).normalized()
				if normal.y < 0.0:
					normal = -normal
				var color: Color = terrain_color((a.x + b.x + c.x) / 3.0, (a.z + b.z + c.z) / 3.0, (a.y + b.y + c.y) / 3.0)
				for point: Vector3 in [a, b, c]:
					st.set_normal(normal)
					st.set_color(color)
					st.add_vertex(point)
	return st.commit()


## Triangle soup in the same winding as the indexed mesh (fixed diagonal),
## ready for ConcavePolygonShape3D.set_faces().
static func build_faces(data: Dictionary) -> PackedVector3Array:
	var verts: PackedVector3Array = data["verts"] as PackedVector3Array
	var indices: PackedInt32Array = data["indices"] as PackedInt32Array
	var faces: PackedVector3Array = PackedVector3Array()
	faces.resize(indices.size())
	for i: int in range(indices.size()):
		faces[i] = verts[indices[i]]
	return faces


static func build_concave(faces: PackedVector3Array) -> ConcavePolygonShape3D:
	var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	return shape


## Grid-corner heights extracted from a built chunk (row-major, z then x).
static func grid_heights(data: Dictionary) -> PackedFloat32Array:
	var verts: PackedVector3Array = data["verts"] as PackedVector3Array
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(verts.size())
	for i: int in range(verts.size()):
		out[i] = verts[i].y
	return out


## HeightMapShape3D data in grid units (uniformly scaled by the chunk step on
## the body). Compare build cost and memory against the concave shape.
static func build_heightmap(heights: PackedFloat32Array, grid: int, step: float) -> HeightMapShape3D:
	var shape: HeightMapShape3D = HeightMapShape3D.new()
	shape.map_width = grid
	shape.map_depth = grid
	var data: PackedFloat32Array = PackedFloat32Array()
	data.resize(grid * grid)
	for iz: int in range(grid):
		for ix: int in range(grid):
			data[iz * grid + ix] = heights[iz * grid + ix] / step
	shape.map_data = data
	return shape

## Fast seeded 2D value noise in pure GDScript (bit-mask hash, no
## allocations). Reference implementation for the research note.
static func fast_value_noise(x: float, z: float, seed: int) -> float:
	var ix: int = int(floor(x))
	var iz: int = int(floor(z))
	var fx: float = x - float(ix)
	var fz: float = z - float(iz)
	var ux: float = fx * fx * (3.0 - 2.0 * fx)
	var uz: float = fz * fz * (3.0 - 2.0 * fz)
	var kx: int = ix * 374761393
	var kz: int = iz * 668265263
	var sd: int = seed * 144665
	var h00: int = (kx + kz + sd) & 0x7fffffff
	h00 = ((h00 ^ (h00 >> 13)) * 1274126177) & 0x7fffffff
	var h10: int = (kx + 374761393 + kz + sd) & 0x7fffffff
	h10 = ((h10 ^ (h10 >> 13)) * 1274126177) & 0x7fffffff
	var h01: int = (kx + kz + 668265263 + sd) & 0x7fffffff
	h01 = ((h01 ^ (h01 >> 13)) * 1274126177) & 0x7fffffff
	var h11: int = (kx + 374761393 + kz + 668265263 + sd) & 0x7fffffff
	h11 = ((h11 ^ (h11 >> 13)) * 1274126177) & 0x7fffffff
	var a: float = float(h00 & 0xffffff) / 16777215.0
	var b: float = float(h10 & 0xffffff) / 16777215.0
	var c: float = float(h01 & 0xffffff) / 16777215.0
	var d: float = float(h11 & 0xffffff) / 16777215.0
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uz) * 2.0 - 1.0


## Analytic infinite road centreline x = line_x(z): seeded sums of sines with
## gentle curvature (max slope ~0.28 rad, min radius ~250 m).
static func line_x(z: float) -> float:
	return 18.0 * sin(z * 0.008 + 0.4) + 6.0 * sin(z * 0.017 + 1.3) + 1.0 * sin(z * 0.033 + 2.1)


static func line_slope(z: float) -> float:
	return 18.0 * 0.008 * cos(z * 0.008 + 0.4) + 6.0 * 0.017 * cos(z * 0.017 + 1.3) + 1.0 * 0.033 * cos(z * 0.033 + 2.1)


## Perpendicular distance approximation to the analytic road (slope-corrected
## |x - f(z)|). O(1), one line_x + one line_slope call.
static func line_distance(x: float, z: float) -> float:
	var slope: float = line_slope(z)
	return absf(x - line_x(z)) / sqrt(1.0 + slope * slope)


## Elevation of the road centreline, smoothed over a 16 m window of the base
## terrain so the ribbon rolls gently.
static func line_y(z: float) -> float:
	var y0: float = base_height(line_x(z - 8.0), z - 8.0)
	var y1: float = base_height(line_x(z), z)
	var y2: float = base_height(line_x(z + 8.0), z + 8.0)
	return (y0 + 2.0 * y1 + y2) / 4.0


## Builds one road ribbon segment aligned to the z chunk grid (no seam gap:
## endpoints are sampled from the same analytic functions on both chunks).
## Returns an indexed ArrayMesh with asphalt + center stripe vertex colors.
static func build_road_ribbon(z_start: float, length: float, segments: int, half_width: float = 4.2) -> ArrayMesh:
	var step: float = length / float(segments)
	var rows: int = segments + 1
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()
	var tile_verts: int = 4 * rows
	verts.resize(tile_verts)
	normals.resize(tile_verts)
	colors.resize(tile_verts)
	var stripe_half: float = 0.14
	for i: int in range(rows):
		var z: float = z_start + float(i) * step
		var cx: float = line_x(z)
		var slope: float = line_slope(z)
		var nx: float = 1.0 / sqrt(1.0 + slope * slope)
		var nz: float = -slope * nx
		var y: float = line_y(z) + 0.07
		var normal: Vector3 = Vector3(-slope, 1.0, 0.0).normalized()
		var base: int = i * 4
		var xl: float = cx - nx * half_width
		var xr: float = cx + nx * half_width
		var zl: float = z - nz * half_width
		var zr: float = z + nz * half_width
		verts[base] = Vector3(xl, y, zl)
		verts[base + 1] = Vector3(cx - nx * stripe_half, y + 0.02, z - nz * stripe_half)
		verts[base + 2] = Vector3(cx + nx * stripe_half, y + 0.02, z + nz * stripe_half)
		verts[base + 3] = Vector3(xr, y, zr)
		for k: int in range(4):
			normals[base + k] = normal
		colors[base] = ASPHALT
		colors[base + 1] = Color("d9d2b8")
		colors[base + 2] = Color("d9d2b8")
		colors[base + 3] = ASPHALT
	indices.resize(segments * 6 * 3)
	var cursor: int = 0
	for i: int in range(segments):
		var r0: int = i * 4
		var r1: int = (i + 1) * 4
		for lane: int in range(3):
			var a: int = r0 + lane
			var b: int = a + 1
			var c: int = r1 + lane + 1
			var d: int = r1 + lane
			indices[cursor] = a
			indices[cursor + 1] = c
			indices[cursor + 2] = b
			indices[cursor + 3] = a
			indices[cursor + 4] = d
			indices[cursor + 5] = c
			cursor += 6
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
