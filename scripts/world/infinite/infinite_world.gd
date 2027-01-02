@tool
class_name InfiniteWorld
extends Node3D
## Core of the infinite procedural world: an endless serpentine road, biome
## blending and a deterministic chunk ring streamed around a focus. The ring is
## 5x5 and one extra strip is pre-built ahead of the direction of travel, so the
## road pops in further down the view instead of at the ring edge.

const BIOME_COUNT: int = 3
const TERRAIN_SHADER: Shader = preload("res://scripts/world/infinite/terrain_snow.gdshader")

var chunk_size: float = 96.0
var cells: int = 16
var load_radius: int = 2
var ahead_radius: int = 3
var snow_level: float = 0.0

var road: InfiniteRoadField = InfiniteRoadField.new()
var biome_field: InfiniteBiomeField = InfiniteBiomeField.new()
var landmarks: InfiniteLandmarkField = InfiniteLandmarkField.new()

var terrain_material: ShaderMaterial
var landmark_material: ShaderMaterial
var map_id: String = DriveMap.DEFAULT_ID
var map_profile: Dictionary = {}
var asphalt_material: StandardMaterial3D
var dirt_material: StandardMaterial3D
var line_material: StandardMaterial3D
var scenery_material: StandardMaterial3D
var lamp_material: StandardMaterial3D

var build_count: int = 0
var build_ms_total: float = 0.0
var build_ms_max: float = 0.0
var build_times: Array[float] = []
var last_build_ms: float = 0.0

var _loaded: Dictionary = {}
var _queue: Array[Vector2i] = []
var _travel: Vector2 = Vector2.ZERO
var _center: Vector2i = Vector2i(2147483, 2147483)
var _root: Node3D
var _builder: InfiniteChunkBuilder
var _palettes: Array[Dictionary] = []


func _ready() -> void:
	if _builder == null:
		_setup()


func _setup() -> void:
	map_id = DriveMap.cli_override()
	if map_id == "":
		map_id = DriveMap.resolve(str(Settings.map_id))
	map_profile = DriveMap.profile(map_id)
	InfiniteRoadField.configure(
		float(map_profile["road_half"]),
		bool(map_profile.get("highway_always", false)),
		bool(map_profile.get("highway_stretch", false))
	)
	road.base_height = Callable(self, "_base_height")
	_palettes.clear()
	for biome_id: String in InfiniteBiomeField.IDS:
		var profile: Dictionary = DriveRegion.profile(biome_id)
		_palettes.append({
			"grass_a": profile["grass_a"] as Color,
			"grass_b": profile["grass_b"] as Color,
			"dry": profile["dry"] as Color,
			"sand": profile["sand"] as Color,
			"slope": profile["slope"] as Color,
			"high": profile["high"] as Color,
			"pine": DriveRegion.colors(biome_id, "pine_foliage"),
			"oak": DriveRegion.colors(biome_id, "oak_foliage"),
		})
	terrain_material = ShaderMaterial.new()
	terrain_material.shader = TERRAIN_SHADER
	terrain_material.set_shader_parameter("snow_level", 0.0)
	terrain_material.set_shader_parameter("wet_level", 0.0)
	asphalt_material = ProcTex.material("asphalt").duplicate() as StandardMaterial3D
	asphalt_material.albedo_color = Color("69707a")
	dirt_material = ProcTex.material("dirt").duplicate() as StandardMaterial3D
	dirt_material.albedo_color = Color("a3855f")
	line_material = StandardMaterial3D.new()
	line_material.albedo_color = Color("efe6cf")
	line_material.vertex_color_use_as_albedo = true
	line_material.roughness = 0.8
	line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	scenery_material = StandardMaterial3D.new()
	scenery_material.vertex_color_use_as_albedo = true
	scenery_material.roughness = 0.9
	scenery_material.metallic = 0.0
	scenery_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	lamp_material = StandardMaterial3D.new()
	lamp_material.vertex_color_use_as_albedo = true
	lamp_material.roughness = 0.35
	lamp_material.emission_enabled = true
	lamp_material.emission = Color(1.0, 0.88, 0.62)
	lamp_material.emission_energy_multiplier = 0.0
	landmark_material = ShaderMaterial.new()
	landmark_material.shader = Shader.new()
	landmark_material.shader.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 glow_color : source_color = vec3(1.0, 0.82, 0.52);
uniform float glow_energy = 0.0;
void fragment() {
	bool pane = COLOR.a < 0.9;
	ALBEDO = pane ? vec3(0.33, 0.43, 0.52) : COLOR.rgb;
	ROUGHNESS = pane ? 0.2 : 0.9;
	METALLIC = pane ? 0.2 : 0.0;
	EMISSION = pane ? glow_color * glow_energy : vec3(0.0);
}
"""
	_root = Node3D.new()
	_root.name = "Chunks"
	add_child(_root)
	_builder = InfiniteChunkBuilder.new(self)


## Public API ---------------------------------------------------------------

## Streams the chunk ring around `focus_pos`. `travel` is the direction of
## travel (world XZ, any length); the strip one ring further along it is built
## ahead of everything else so the world appears before the player reaches it.
func stream_update(focus_pos: Vector3, travel: Vector3 = Vector3.ZERO) -> void:
	if _builder == null:
		_setup()
	var center: Vector2i = Vector2i(floori(focus_pos.x / chunk_size), floori(focus_pos.z / chunk_size))
	var next_travel: Vector2 = Vector2(travel.x, travel.z)
	if next_travel.length_squared() > 0.0001:
		next_travel = next_travel.normalized()
		if _travel.dot(next_travel) < 0.7:
			_travel = next_travel
			_free_outside()
			_rebuild_queue()
	elif _travel != Vector2.ZERO:
		_travel = Vector2.ZERO
		_free_outside()
		_rebuild_queue()
	if center != _center:
		_center = center
		_free_outside()
		_rebuild_queue()
	if _queue.is_empty():
		return
	_build_next()


func height_at(x: float, z: float) -> float:
	return _height_with_weights(x, z, biome_field.weights(x, z))


## Anchors the highway stretch a fixed distance after the spawn (no-op on the
## highway map, which is highway from end to end).
func set_highway_anchor(spawn_z: float) -> void:
	InfiniteRoadField.anchor_highway(spawn_z)


func highway_factor(z: float) -> float:
	return road.highway_factor(z)


func half_at(z: float) -> float:
	return road.half_at(z)


func surface_at(x: float, z: float, base_surface: String = "grass") -> String:
	var lat: float = road.lateral(x, z)
	var half: float = road.half_at(z)
	if lat <= half:
		return str(map_profile.get("surface", "asphalt"))
	if lat <= half + InfiniteRoadField.SHOULDER + 0.35:
		return "dirt"
	return base_surface


func road_point(z: float) -> Dictionary:
	return road.road_point(z)


func nearest_road(pos: Vector3) -> Dictionary:
	return road.nearest_road(pos)


func biome_at(x: float, z: float) -> String:
	return biome_field.biome_at(x, z)


func loaded_chunk_count() -> int:
	return _loaded.size()


func is_chunk_loaded(c: Vector2i) -> bool:
	return _loaded.has(c)


func chunk_node(c: Vector2i) -> Node3D:
	return _loaded.get(c) as Node3D


func set_snow_level(level: float) -> void:
	snow_level = clampf(level, 0.0, 1.0)
	if terrain_material != null:
		terrain_material.set_shader_parameter("snow_level", snow_level)


## Rain darkens and glosses the ground; snow takes over the top of the blend.
func set_wet_level(level: float) -> void:
	if terrain_material != null:
		terrain_material.set_shader_parameter("wet_level", clampf(level, 0.0, 1.0))


## Terrain math -------------------------------------------------------------

func _base_height(x: float, z: float) -> float:
	var w: Vector3 = biome_field.weights(x, z)
	var amp: float = w.x * 1.0 + w.y * 1.7 + w.z * 0.55
	var h: float = 3.4 * sin(x * 0.0082 + 0.4) * cos(z * 0.0071 - 0.7)
	h += 1.8 * sin((x * 0.62 + z * 0.78) * 0.0115 + 1.2)
	h += 0.8 * sin((-x * 0.55 + z * 0.83) * 0.020 + 0.3)
	var ridge: float = absf(sin(x * 0.021 + 1.4) * cos(z * 0.019 - 0.6)) * 5.0 * w.y
	return h * amp + ridge


func _height_with_weights(x: float, z: float, w: Vector3) -> float:
	var amp: float = w.x * 1.0 + w.y * 1.7 + w.z * 0.55
	var h: float = 3.4 * sin(x * 0.0082 + 0.4) * cos(z * 0.0071 - 0.7)
	h += 1.8 * sin((x * 0.62 + z * 0.78) * 0.0115 + 1.2)
	h += 0.8 * sin((-x * 0.55 + z * 0.83) * 0.020 + 0.3)
	var ridge: float = absf(sin(x * 0.021 + 1.4) * cos(z * 0.019 - 0.6)) * 5.0 * w.y
	var base: float = h * amp + ridge
	var lat: float = road.lateral(x, z)
	var carve_end: float = road.carve_end_at(z)
	if lat < carve_end:
		var blend: float = smoothstep(carve_end, road.carve_start_at(z), lat)
		base = lerpf(base, road.road_y(z) - 0.16, blend)
	return base


func ground_color(x: float, z: float, h: float, w: Vector3) -> Color:
	var noise: float = 0.5 + 0.5 * sin(x * 0.041 + sin(z * 0.037) * 2.0) * cos(z * 0.029 - x * 0.013)
	var high_t: float = smoothstep(8.0, 16.0, h) * 0.65
	var result: Color = Color(0.0, 0.0, 0.0)
	for i: int in range(BIOME_COUNT):
		var wi: float = w[i]
		if wi <= 0.001:
			continue
		var pal: Dictionary = _palettes[i]
		var lush: Color = (pal["grass_a"] as Color).lerp(pal["grass_b"] as Color, noise)
		lush = lush.lerp(pal["high"] as Color, high_t)
		result += lush * wi
	return result


func slope_color(w: Vector3) -> Color:
	var result: Color = Color(0.0, 0.0, 0.0)
	for i: int in range(BIOME_COUNT):
		var wi: float = w[i]
		if wi <= 0.001:
			continue
		result += (_palettes[i]["slope"] as Color) * wi
	return result


## Blended chunk palette for a (roughly constant) biome weight vector.
func chunk_palette(w: Vector3) -> Dictionary:
	var result: Dictionary = {}
	for key: String in ["grass_a", "grass_b", "high", "slope"]:
		var c: Color = Color(0.0, 0.0, 0.0)
		for i: int in range(BIOME_COUNT):
			var wi: float = w[i]
			if wi > 0.001:
				c += (_palettes[i][key] as Color) * wi
		result[key] = c
	return result


func palette(index: int) -> Dictionary:
	return _palettes[index]


## Streaming internals ------------------------------------------------------

## True when a chunk belongs to the live set: the square ring around the focus
## plus the pre-built strip along the direction of travel.
func _wanted(key: Vector2i) -> bool:
	var dx: int = key.x - _center.x
	var dz: int = key.y - _center.y
	var ring: int = maxi(absi(dx), absi(dz))
	if ring <= load_radius:
		return true
	if ring > ahead_radius or _travel == Vector2.ZERO:
		return false
	if ahead_radius <= load_radius:
		return false
	var length: float = sqrt(float(dx * dx + dz * dz))
	return (float(dx) * _travel.x + float(dz) * _travel.y) / maxf(length, 0.001) > 0.55


func _free_outside() -> void:
	var remove: Array[Vector2i] = []
	for key: Vector2i in _loaded.keys():
		if not _wanted(key):
			remove.append(key)
	for key: Vector2i in remove:
		var node: Node3D = _loaded.get(key) as Node3D
		_loaded.erase(key)
		if node != null and is_instance_valid(node):
			node.queue_free()


func _rebuild_queue() -> void:
	_queue.clear()
	var extent: int = maxi(load_radius, ahead_radius)
	for dz: int in range(-extent, extent + 1):
		for dx: int in range(-extent, extent + 1):
			var key: Vector2i = Vector2i(_center.x + dx, _center.y + dz)
			if not _loaded.has(key) and _wanted(key):
				_queue.append(key)
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _queue_score(a) < _queue_score(b)
	)


## Ordering score: nearest ring first, and within a ring the chunks ahead of the
## direction of travel come before the ones behind.
func _queue_score(key: Vector2i) -> float:
	var dx: float = float(key.x - _center.x)
	var dz: float = float(key.y - _center.y)
	var ring: float = maxf(absf(dx), absf(dz))
	var ahead: float = 0.0
	var length: float = sqrt(dx * dx + dz * dz)
	if _travel != Vector2.ZERO and length > 0.001:
		ahead = (dx * _travel.x + dz * _travel.y) / length
	return ring - 0.4 * ahead


func _build_next() -> void:
	while not _queue.is_empty():
		var key: Vector2i = _queue.pop_front()
		if _loaded.has(key):
			continue
		if not _wanted(key):
			continue
		var t0: int = Time.get_ticks_usec()
		var node: Node3D = _builder.build(key)
		var elapsed: float = float(Time.get_ticks_usec() - t0) / 1000.0
		node.position = Vector3.ZERO
		_root.add_child(node)
		_loaded[key] = node
		build_count += 1
		build_ms_total += elapsed
		build_times.append(elapsed)
		last_build_ms = elapsed
		build_ms_max = maxf(build_ms_max, elapsed)
		return


## Night look for the street lamps: the lamp heads glow while this is on.
func set_lamp_glow(on: bool) -> void:
	if lamp_material != null:
		lamp_material.emission_energy_multiplier = 2.6 if on else 0.0
