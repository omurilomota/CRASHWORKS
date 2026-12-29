class_name DriveWorld
extends Node3D
## Compact valley: faceted terrain, spline roads, pond, scenery and reset
## points. Everything is generated deterministically on _ready().

const SIZE: float = 640.0
const GRID: int = 129
const POND: Vector2 = Vector2(212.0, -70.0)
const POND_RADIUS: float = 38.0
const SPAWN: Vector3 = Vector3(60.0, 0.0, 120.0)
const BOUNDARY: float = 312.0
const PAD_CENTER: Vector2 = Vector2(86.0, 142.0)
const PAD_HALF: Vector2 = Vector2(14.5, 10.5)
const PAD_MARGIN: float = 3.5

var network: RoadNetwork = RoadNetwork.new()
var heights: Array[PackedFloat32Array] = []
var pond_water_y: float = 0.0
var pad_ground_y: float = 0.0
var puddles: Array[Dictionary] = []
var grass_body: StaticBody3D
var sun: DirectionalLight3D
var environment: Environment
var atmosphere: DriveAtmosphere
var scenery: DriveScenery
var buildings: DriveBuildings
var props: DriveProps
var terrain_material: StandardMaterial3D
var terrain_faces: PackedVector3Array = PackedVector3Array()
var _built: bool = false
var _stream: Dictionary = {}
var _weather_wet: float = 0.0
var _weather_snow: float = 0.0
var _snow_cover: MeshInstance3D
var _snow_material: StandardMaterial3D
var region_id: String = DriveRegion.DEFAULT_ID


func _ready() -> void:
	build()


func build() -> void:
	if _built:
		return
	_built = true
	region_id = _pick_region()
	pond_water_y = _base_height(POND.x, POND.y) - 0.7
	network.build(Callable(self, "_base_height"))
	network.set_height_probe(Callable(self, "_height_sampled"))
	_stream = network.stream_spec()
	pad_ground_y = _height_core(PAD_CENTER.x, PAD_CENTER.y)
	_fill_heights()
	_build_terrain()
	var road_root: Node3D = Node3D.new()
	road_root.name = "Roads"
	add_child(road_root)
	network.build_visuals(road_root)
	_build_water()
	_build_boundary()
	_setup_environment()
	buildings = DriveBuildings.new()
	buildings.name = "Buildings"
	add_child(buildings)
	buildings.prepare(self)
	scenery = DriveScenery.new()
	scenery.name = "Scenery"
	add_child(scenery)
	scenery.build(self)
	buildings.build(self)
	props = DriveProps.new()
	props.name = "Props"
	add_child(props)
	props.build(self)
	atmosphere.apply_profile(DriveRegion.default_atmosphere(region_id), true)


func _pick_region() -> String:
	var cli: String = DriveRegion.cli_override()
	if cli != "":
		return cli
	var saved: String = str(Settings.region_id)
	if DriveRegion.PROFILES.has(DriveRegion.resolve(saved)):
		return DriveRegion.resolve(saved)
	return DriveRegion.DEFAULT_ID


func region_profile() -> Dictionary:
	return DriveRegion.profile(region_id)


## Analytic terrain before roads and pond are carved in.
func _base_height(x: float, z: float) -> float:
	var h: float = 2.0
	h += 3.2 * sin(x * 0.013 + 0.6) * cos(z * 0.011 - 0.4)
	h += 1.9 * sin((x + z) * 0.019 + 1.1)
	h += 1.1 * sin(x * 0.031 - z * 0.026 + 0.5)
	h += 17.0 * _gauss(x, z, -186.0, -146.0, 58.0)
	h += 5.5 * _gauss(x, z, 150.0, 150.0, 60.0)
	h += 9.0 * _gauss(x, z, 30.0, -30.0, 46.0)
	var edge: float = maxf(absf(x), absf(z))
	h += 26.0 * smoothstep(200.0, 320.0, edge)
	return h


func _gauss(x: float, z: float, cx: float, cz: float, sigma: float) -> float:
	var dx: float = x - cx
	var dz: float = z - cz
	return exp(-(dx * dx + dz * dz) / (2.0 * sigma * sigma))


## Final terrain height: base, pond bowl, road corridor and flat pad.
func height_at(x: float, z: float) -> float:
	var h: float = _height_core(x, z)
	var dx: float = absf(x - PAD_CENTER.x) - PAD_HALF.x
	var dz: float = absf(z - PAD_CENTER.y) - PAD_HALF.y
	var edge: float = maxf(dx, dz)
	if edge < PAD_MARGIN:
		h = lerpf(h, pad_ground_y, smoothstep(PAD_MARGIN, 0.0, edge))
	return h


func _height_core(x: float, z: float) -> float:
	var h: float = _base_height(x, z)
	var pond_d: float = Vector2(x, z).distance_to(POND)
	if pond_d < 48.0:
		var t: float = smoothstep(48.0, 24.0, pond_d)
		var bowl: float = pond_water_y - 1.5 + pow(minf(pond_d / POND_RADIUS, 1.5), 2.0) * 4.2
		h = lerpf(h, bowl, t)
	var near: Dictionary = network.nearest(x, z)
	if bool(near.get("valid", false)):
		var dist: float = float(near["dist"])
		if dist < RoadNetwork.BLEND_END:
			var blend: float = smoothstep(RoadNetwork.BLEND_END, RoadNetwork.BLEND_START, dist)
			h = lerpf(h, float(near["y"]) - 0.10, blend)
	return _carve_stream(x, z, h)


## Stream channel carved across the loop (outside the road corridor) so the
## small stone culvert bridge has a real gully on both sides.
func _carve_stream(x: float, z: float, h: float) -> float:
	if _stream.is_empty():
		return h
	var center: Vector3 = _stream["center"] as Vector3
	var dir: Vector3 = _stream["dir"] as Vector3
	var normal: Vector3 = _stream["normal"] as Vector3
	var rel: Vector3 = Vector3(x - center.x, 0.0, z - center.z)
	var u: float = rel.dot(dir)
	var au: float = absf(u)
	if au <= 5.3 or au >= 44.0:
		return h
	var v: float = rel.dot(normal)
	var half_w: float = RoadNetwork.stream_half_width(u)
	if absf(v) >= half_w + 2.6:
		return h
	var bank: float = smoothstep(half_w + 2.5, half_w * 0.35, absf(v))
	var gate: float = smoothstep(5.3, 7.9, au)
	var bed_target: float = center.y + RoadNetwork.stream_bed_offset(u)
	if u < 0.0:
		bed_target = h - 1.35
	return lerpf(h, minf(h, bed_target), bank * gate)


func _height_sampled(x: float, z: float) -> float:
	return height_at(x, z)


func _fill_heights() -> void:
	heights.clear()
	var half: float = SIZE * 0.5
	var step: float = SIZE / float(GRID - 1)
	for iz: int in range(GRID):
		var row: PackedFloat32Array = PackedFloat32Array()
		row.resize(GRID)
		var z: float = -half + float(iz) * step
		for ix: int in range(GRID):
			var x: float = -half + float(ix) * step
			row[ix] = height_at(x, z)
		heights.append(row)


## Height of the rendered (and colliding) terrain triangle under the point.
func terrain_height(x: float, z: float) -> float:
	var half: float = SIZE * 0.5
	var step: float = SIZE / float(GRID - 1)
	var fx: float = clampf((x + half) / step, 0.0, float(GRID - 1.0001))
	var fz: float = clampf((z + half) / step, 0.0, float(GRID - 1.0001))
	var ix: int = int(floorf(fx))
	var iz: int = int(floorf(fz))
	var tx: float = fx - float(ix)
	var tz: float = fz - float(iz)
	var h00: float = heights[iz][ix]
	var h10: float = heights[iz][ix + 1]
	var h01: float = heights[iz + 1][ix]
	var h11: float = heights[iz + 1][ix + 1]
	if absf(h00 - h11) <= absf(h10 - h01):
		if tx >= tz:
			return h00 + (h10 - h00) * tx + (h11 - h10) * tz
		return h00 + (h11 - h01) * tx + (h01 - h00) * tz
	if tx + tz <= 1.0:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz
	return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)


func _terrain_color(x: float, z: float, h: float, ny: float) -> Color:
	var noise: float = 0.5 + 0.5 * sin(x * 0.041 + sin(z * 0.037) * 2.0) * cos(z * 0.029 - x * 0.013)
	var profile: Dictionary = region_profile()
	var lush: Color = (profile["grass_a"] as Color).lerp(profile["grass_b"] as Color, noise)
	var dry: Color = profile["dry"] as Color
	var sand: Color = profile["sand"] as Color
	var pond_d: float = Vector2(x, z).distance_to(POND)
	if pond_d < 46.0:
		var sand_amount: float = smoothstep(pond_water_y + 2.4, pond_water_y + 0.2, h)
		lush = lush.lerp(sand, sand_amount)
	if h > 24.0:
		var rock: float = smoothstep(24.0, 38.0, h)
		lush = lush.lerp(profile["high"] as Color, rock * 0.65)
	if x > 110.0 and z > 60.0 and z < 190.0:
		lush = lush.lerp(dry, 0.45)
	if ny < 0.84:
		lush = lush.lerp(profile["slope"] as Color, clampf((0.84 - ny) / 0.25, 0.0, 1.0))
	if not _stream.is_empty():
		var center: Vector3 = _stream["center"] as Vector3
		var dir: Vector3 = _stream["dir"] as Vector3
		var normal: Vector3 = _stream["normal"] as Vector3
		var rel: Vector3 = Vector3(x - center.x, 0.0, z - center.z)
		var u: float = rel.dot(dir)
		if absf(u) > 5.0 and absf(u) < 38.0:
			var v: float = rel.dot(normal)
			var half_w: float = RoadNetwork.stream_half_width(u) + 1.2
			var water_y: float = center.y + RoadNetwork.stream_water_offset(u)
			if absf(v) < half_w and h < water_y + 0.6:
				lush = lush.lerp(sand.darkened(0.3), 0.78)
				if h < water_y + 0.12:
					lush = lush.lerp(Color("66736b"), 0.55)
	return lush


func _build_terrain() -> void:
	var half: float = SIZE * 0.5
	var step: float = SIZE / float(GRID - 1)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.96
	material.metallic = 0.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(material)
	var faces: PackedVector3Array = PackedVector3Array()
	faces.resize(((GRID - 1) * (GRID - 1) * 2) * 3)
	var cursor: int = 0
	for iz: int in range(GRID - 1):
		var z0: float = -half + float(iz) * step
		var z1: float = z0 + step
		for ix: int in range(GRID - 1):
			var x0: float = -half + float(ix) * step
			var x1: float = x0 + step
			var h00: float = heights[iz][ix]
			var h10: float = heights[iz][ix + 1]
			var h01: float = heights[iz + 1][ix]
			var h11: float = heights[iz + 1][ix + 1]
			var p00: Vector3 = Vector3(x0, h00, z0)
			var p10: Vector3 = Vector3(x1, h10, z0)
			var p01: Vector3 = Vector3(x0, h01, z1)
			var p11: Vector3 = Vector3(x1, h11, z1)
			# Split along the shorter diagonal for cleaner slopes.
			var tris: Array = [[p00, p10, p11], [p00, p11, p01]] if absf(h00 - h11) <= absf(h10 - h01) else [[p00, p10, p01], [p10, p11, p01]]
			for tri: Array in tris:
				var a: Vector3 = tri[0]
				var b: Vector3 = tri[1]
				var c: Vector3 = tri[2]
				var normal: Vector3 = (b - a).cross(c - a).normalized()
				if normal.y < 0.0:
					var tmp: Vector3 = b
					b = c
					c = tmp
					normal = -normal
				var cx: float = (a.x + b.x + c.x) / 3.0
				var cz: float = (a.z + b.z + c.z) / 3.0
				var cy: float = (a.y + b.y + c.y) / 3.0
				var color: Color = _terrain_color(cx, cz, cy, normal.y)
				for point: Vector3 in [a, b, c]:
					st.set_normal(normal)
					st.set_color(color)
					st.add_vertex(point)
				faces[cursor] = a
				faces[cursor + 1] = b
				faces[cursor + 2] = c
				cursor += 3
	var mesh: ArrayMesh = st.commit()
	terrain_material = material
	terrain_faces = faces
	var terrain: MeshInstance3D = MeshInstance3D.new()
	terrain.name = "Terrain"
	terrain.mesh = mesh
	terrain.material_override = material
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(terrain)
	grass_body = StaticBody3D.new()
	grass_body.name = "TerrainBody"
	grass_body.set_meta("surface", "grass")
	grass_body.set_meta("kind", "ground")
	var shape: CollisionShape3D = CollisionShape3D.new()
	var concave: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(faces)
	shape.shape = concave
	grass_body.add_child(shape)
	add_child(grass_body)


func _build_water() -> void:
	var water_mat: StandardMaterial3D = StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.24, 0.53, 0.58, 0.88)
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.roughness = 0.08
	water_mat.metallic = 0.25
	water_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(water_mat)
	var segments: int = 28
	var radius: float = POND_RADIUS + 9.0
	for i: int in range(segments):
		var a0: float = TAU * float(i) / float(segments)
		var a1: float = TAU * float(i + 1) / float(segments)
		var p0: Vector3 = Vector3(POND.x, pond_water_y, POND.y)
		var p1: Vector3 = Vector3(POND.x + cos(a0) * radius, pond_water_y, POND.y + sin(a0) * radius)
		var p2: Vector3 = Vector3(POND.x + cos(a1) * radius, pond_water_y, POND.y + sin(a1) * radius)
		for point: Vector3 in [p0, p2, p1]:
			st.set_normal(Vector3.UP)
			st.add_vertex(point)
	var mesh: ArrayMesh = st.commit()
	var water: MeshInstance3D = MeshInstance3D.new()
	water.name = "Pond"
	water.mesh = mesh
	water.material_override = water_mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


func _build_boundary() -> void:
	var boundary: StaticBody3D = StaticBody3D.new()
	boundary.name = "Boundary"
	boundary.set_meta("surface", "grass")
	boundary.set_meta("kind", "boundary")
	for side: int in range(4):
		var shape: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(4.0, 120.0, BOUNDARY * 2.0) if side < 2 else Vector3(BOUNDARY * 2.0, 120.0, 4.0)
		shape.shape = box
		var sign_value: float = 1.0 if side % 2 == 0 else -1.0
		shape.position = Vector3(sign_value * (BOUNDARY + 2.0), 30.0, 0.0) if side < 2 else Vector3(0.0, 30.0, sign_value * (BOUNDARY + 2.0))
		boundary.add_child(shape)
	add_child(boundary)


func _setup_environment() -> void:
	var sky_material: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_material.sun_angle_max = 22.0
	sky_material.sun_curve = 0.08
	var sky: Sky = Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.sky_material = sky_material
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_sky_contribution = 1.0
	environment.fog_enabled = true
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = environment
	add_child(world_env)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	add_child(sun)
	atmosphere = DriveAtmosphere.new()
	atmosphere.name = "Atmosphere"
	add_child(atmosphere)
	atmosphere.setup(self, sun, environment, sky_material)


## Applies a named atmosphere profile ("morning", "golden", "overcast", "dusk"
## or "night") with a smooth transition unless instant is true.
func set_atmosphere_profile(profile: String, instant: bool = false) -> bool:
	if atmosphere == null:
		return false
	return atmosphere.apply_profile(profile, instant)


func spawn_transform() -> Transform3D:
	var near: Dictionary = network.nearest(SPAWN.x, SPAWN.z)
	var index: int = int(near.get("index", 0))
	return network.nearest_transform(network.sample_pos[index].x, network.sample_pos[index].z)


func reset_transform(position_value: Vector3) -> Transform3D:
	return network.nearest_transform(position_value.x, position_value.z)


func surface_for(world_position: Vector3, base_surface: String) -> String:
	for puddle: Dictionary in puddles:
		var center: Vector2 = puddle["center"] as Vector2
		var offset: Vector2 = Vector2(world_position.x, world_position.z) - center
		var angle: float = float(puddle.get("angle", 0.0))
		var cos_a: float = cos(-angle)
		var sin_a: float = sin(-angle)
		var local: Vector2 = Vector2(offset.x * cos_a - offset.y * sin_a, offset.x * sin_a + offset.y * cos_a)
		var radii: Vector2 = puddle["radii"] as Vector2
		if (local.x * local.x) / (radii.x * radii.x) + (local.y * local.y) / (radii.y * radii.y) < 1.0:
			return "puddle"
	if _weather_snow >= 0.3 and (base_surface == "asphalt" or base_surface == "dirt" or base_surface == "grass"):
		return "snow"
	if _weather_wet >= 0.3:
		if base_surface == "asphalt":
			return "asphalt_wet"
		if base_surface == "dirt":
			return "mud"
	return base_surface


## Applies the weather look (0..1 wetness and snow cover) to roads, puddles,
## terrain cover and surface names. Both zero restores the dry look.
func set_weather(wet: float, snow: float) -> void:
	_weather_wet = clampf(wet, 0.0, 1.0)
	_weather_snow = clampf(snow, 0.0, 1.0)
	network.set_weather_look(_weather_wet, _weather_snow)
	if props != null:
		props.set_weather_puddles(_weather_wet, _weather_snow)
	if terrain_material != null:
		terrain_material.roughness = lerpf(0.96, 0.68, _weather_wet)
	if _weather_snow > 0.002:
		_ensure_snow_cover()
		_snow_cover.visible = true
		_snow_material.albedo_color.a = _weather_snow * 0.92
	elif _snow_cover != null:
		_snow_cover.visible = false


func weather_levels() -> Vector2:
	return Vector2(_weather_wet, _weather_snow)


func _ensure_snow_cover() -> void:
	if _snow_cover != null:
		return
	_snow_material = StandardMaterial3D.new()
	_snow_material.albedo_color = Color(0.93, 0.95, 1.0, 0.0)
	_snow_material.roughness = 0.9
	_snow_material.metallic = 0.0
	_snow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_snow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_snow_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lift: Vector3 = Vector3(0.0, 0.055, 0.0)
	var index: int = 0
	while index + 2 < terrain_faces.size():
		var a: Vector3 = terrain_faces[index] + lift
		var b: Vector3 = terrain_faces[index + 1] + lift
		var c: Vector3 = terrain_faces[index + 2] + lift
		var normal: Vector3 = (b - a).cross(c - a).normalized()
		if normal.y < 0.0:
			normal = -normal
		st.set_normal(normal)
		st.set_color(Color.WHITE)
		st.add_vertex(a)
		st.set_normal(normal)
		st.set_color(Color.WHITE)
		st.add_vertex(b)
		st.set_normal(normal)
		st.set_color(Color.WHITE)
		st.add_vertex(c)
		index += 3
	_snow_cover = MeshInstance3D.new()
	_snow_cover.name = "SnowCover"
	_snow_cover.mesh = st.commit()
	_snow_cover.material_override = _snow_material
	_snow_cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_snow_cover.visible = false
	add_child(_snow_cover)


func register_puddle(center: Vector3, radii: Vector2, angle: float) -> void:
	puddles.append({"center": Vector2(center.x, center.z), "y": center.y, "radii": radii, "angle": angle})
