@tool
class_name DriveWorld
extends Node3D
## Infinite procedural world for OPEN DRIVE. Chunks of terrain, road and scenery
## stream around the car (InfiniteWorld), an analytic road runs forever along Z
## and the chosen region defines the biome where the drive starts.

const SPAWN_LIFT: float = 0.62
const SPAWN_SEARCH_STEPS: int = 240
const SPAWN_SEARCH_STEP: float = 20.0
const WARM_CHUNKS: int = 26
const CLOUD_TILE: float = 1600.0
const CLOUD_COUNT: int = 120
const CLOUD_DRIFT: Vector2 = Vector2(1.6, 0.4)
const CLOUD_FADE_SPAN: float = 220.0

var infinite: InfiniteWorld
var network: InfiniteRoadProxy
var region_id: String = DriveRegion.DEFAULT_ID
var spawn_z: float = 0.0
var sun: DirectionalLight3D
var environment: Environment
var atmosphere: DriveAtmosphere
var props: DriveProps
var scenery: Node3D = null
var buildings: Node3D = null
var puddles: Array[Dictionary] = []
var terrain_material: ShaderMaterial
var _built: bool = false
var _weather_wet: float = 0.0
var _weather_snow: float = 0.0
var _clouds: MultiMeshInstance3D
var _cloud_bases: Array[Vector3] = []
var _cloud_yaws: Array[float] = []
var _cloud_scales: Array[float] = []
var _cloud_anchor: Vector2 = Vector2(INF, INF)
var _cloud_time: float = 0.0


func _ready() -> void:
	build()


func build() -> void:
	if _built:
		return
	_built = true
	region_id = _pick_region()
	infinite = InfiniteWorld.new()
	infinite.name = "Infinite"
	add_child(infinite)
	spawn_z = _pick_spawn_z(region_id)
	infinite.set_highway_anchor(spawn_z)
	terrain_material = infinite.terrain_material
	network = InfiniteRoadProxy.new()
	network.setup(infinite)
	_setup_environment()
	_build_clouds()
	atmosphere.apply_profile(DriveRegion.default_atmosphere(region_id), true)
	_warm_chunks()
	props = DriveProps.new()
	props.name = "Props"
	add_child(props)
	props.build(self)


func _pick_region() -> String:
	var cli: String = DriveRegion.cli_override()
	if cli != "":
		return cli
	var saved: String = str(Settings.region_id)
	if DriveRegion.PROFILES.has(DriveRegion.resolve(saved)):
		return DriveRegion.resolve(saved)
	return DriveRegion.DEFAULT_ID


func _pick_spawn_z(wanted: String) -> float:
	for i: int in range(SPAWN_SEARCH_STEPS):
		for sign_value: float in [1.0, -1.0]:
			var z: float = sign_value * float(i) * SPAWN_SEARCH_STEP
			if infinite.biome_at(infinite.road.road_x(z), z) == wanted:
				return z
	return 0.0


func _warm_chunks() -> void:
	var focus: Vector3 = spawn_position()
	for i: int in range(WARM_CHUNKS):
		infinite.stream_update(focus)


func stream_update(focus: Vector3, travel: Vector3 = Vector3.ZERO) -> void:
	if infinite != null:
		infinite.stream_update(focus, travel)
	if _clouds != null and Engine.is_editor_hint():
		_place_clouds(focus)
		return
	_cloud_anchor = Vector2(focus.x, focus.z)
	if _clouds != null:
		_place_clouds(focus)


func _process(delta: float) -> void:
	if _clouds == null or Engine.is_editor_hint():
		return
	if _cloud_anchor.x == INF:
		return
	_cloud_time += delta
	_place_clouds(Vector3(_cloud_anchor.x, 0.0, _cloud_anchor.y))


## A low-poly cloud layer that wraps around the focus, so the sky stays
## populated wherever the drive goes. Atmosphere binds its own tint material.
func _build_clouds() -> void:
	scenery = Node3D.new()
	scenery.name = "Scenery"
	add_child(scenery)
	scenery.set_meta("cloud_holder", scenery)
	_clouds = MultiMeshInstance3D.new()
	_clouds.name = "CloudInstances"
	_clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _cloud_mesh()
	multimesh.instance_count = CLOUD_COUNT
	_clouds.multimesh = multimesh
	scenery.add_child(_clouds)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4117
	for i: int in range(CLOUD_COUNT):
		_cloud_bases.append(Vector3(rng.randf() * CLOUD_TILE, 84.0 + rng.randf() * 26.0, rng.randf() * CLOUD_TILE))
		_cloud_yaws.append(rng.randf() * TAU)
		_cloud_scales.append(rng.randf_range(7.0, 15.0))
	_place_clouds(Vector3.ZERO)


func _cloud_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var puffs: Array = [
		[Vector3(0.0, 0.0, 0.0), Vector3(7.0, 1.1, 4.2)],
		[Vector3(4.4, -0.2, 1.2), Vector3(4.2, 0.8, 2.8)],
		[Vector3(-4.0, -0.2, -1.0), Vector3(3.8, 0.8, 2.6)],
		[Vector3(1.2, 0.6, -1.2), Vector3(3.2, 0.8, 2.4)],
		[Vector3(-1.6, 0.4, 2.2), Vector3(3.0, 0.7, 2.2)],
	]
	for puff: Array in puffs:
		MeshMerge.box(st, puff[1] as Vector3, Transform3D(Basis.IDENTITY, puff[0] as Vector3), Color(1.0, 1.0, 1.0, 0.92))
	return st.commit()


## Places every cloud on the nearest periodic copy of the sky tile around the
## focus. Clouds drift slowly with the wind and shrink out well beyond the fog
## before their tile wraps, so nothing ever jumps across the sky.
func _place_clouds(focus: Vector3) -> void:
	_cloud_anchor = Vector2(focus.x, focus.z)
	if _clouds == null:
		return
	var drift: Vector2 = CLOUD_DRIFT * _cloud_time
	for i: int in range(_cloud_bases.size()):
		var base: Vector3 = _cloud_bases[i]
		var bx: float = base.x + drift.x
		var bz: float = base.z + drift.y
		var x: float = bx + CLOUD_TILE * roundf((focus.x - bx) / CLOUD_TILE)
		var z: float = bz + CLOUD_TILE * roundf((focus.z - bz) / CLOUD_TILE)
		var flat: float = Vector2(x - focus.x, z - focus.z).length()
		var fade: float = clampf((CLOUD_TILE * 0.5 - flat) / CLOUD_FADE_SPAN, 0.0, 1.0)
		var scale: float = _cloud_scales[i] * fade
		var basis: Basis = Basis(Vector3.UP, _cloud_yaws[i]).scaled(Vector3(scale, scale * 0.8, scale) if scale > 0.001 else Vector3.ONE * 0.001)
		_clouds.multimesh.set_instance_transform(i, Transform3D(basis, Vector3(x, base.y, z)))


func region_profile() -> Dictionary:
	return DriveRegion.profile(region_id)


func spawn_position() -> Vector3:
	var point: Dictionary = infinite.road_point(spawn_z)
	return (point["pos"] as Vector3) + Vector3(0.0, SPAWN_LIFT, 0.0)


func spawn_transform() -> Transform3D:
	return _road_transform(infinite.road_point(spawn_z))


func reset_transform(position_value: Vector3) -> Transform3D:
	var near: Dictionary = infinite.nearest_road(position_value)
	if not bool(near.get("valid", false)):
		near = infinite.road_point(position_value.z)
	return _road_transform(near)


func _road_transform(point: Dictionary) -> Transform3D:
	var tangent: Vector3 = point["tangent"] as Vector3
	var pos: Vector3 = point["pos"] as Vector3
	var wide: float = infinite.highway_factor(pos.z)
	if wide > 0.0:
		var right: Vector3 = point["right"] as Vector3
		# Divided highway: keep the median on the driver's left, as on a real road.
		pos -= right * (InfiniteRoadField.LANE_CENTER * wide)
	var yaw: float = atan2(-tangent.x, -tangent.z)
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, pos.y + SPAWN_LIFT, pos.z))


func terrain_height(x: float, z: float) -> float:
	return infinite.height_at(x, z)


func height_at(x: float, z: float) -> float:
	return infinite.height_at(x, z)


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
	var surface: String = infinite.surface_at(world_position.x, world_position.z, base_surface)
	if _weather_snow >= 0.3 and (surface == "asphalt" or surface == "dirt" or surface == "grass"):
		return "snow"
	if _weather_wet >= 0.3:
		if surface == "asphalt":
			return "asphalt_wet"
		if surface == "dirt":
			return "mud"
	return surface


## Applies the weather look (0..1 wetness and snow cover) to roads, puddles,
## terrain cover and surface names. Both zero restores the dry look.
func set_lamp_glow(on: bool) -> void:
	if infinite != null:
		infinite.set_lamp_glow(on)


func set_weather(wet: float, snow: float) -> void:
	_weather_wet = clampf(wet, 0.0, 1.0)
	_weather_snow = clampf(snow, 0.0, 1.0)
	network.set_weather_look(_weather_wet, _weather_snow)
	if props != null:
		props.set_weather_puddles(_weather_wet, _weather_snow)
	if infinite != null:
		infinite.set_wet_level(_weather_wet)
		infinite.set_snow_level(_weather_snow)


func weather_levels() -> Vector2:
	return Vector2(_weather_wet, _weather_snow)


func register_puddle(center: Vector3, radii: Vector2, angle: float) -> void:
	puddles.append({
		"center": Vector2(center.x, center.z),
		"radii": radii,
		"angle": angle,
		"y": center.y,
	})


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
