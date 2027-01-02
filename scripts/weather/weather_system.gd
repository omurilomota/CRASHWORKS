class_name DriveWeather
extends Node3D
## Lightweight weather for OPEN DRIVE (Compatibility / WebGL2): clear, rain and
## snow presets with smooth transitions. Streaks, flakes, splashes and tyre
## spray are CPUParticles3D that follow the player; sky, fog, road wetness,
## puddle size and the snow cover are blended on shared materials.
##
## Call set_weather("clear" | "rain" | "snow", strength, duration).
## Dev controls: user args --weather=<preset> [--weather-strength=0..1]
## [--weather-snap], or press F4 in game to cycle the presets.

const PRESETS: Array[String] = ["clear", "rain", "snow"]
const TRANSITION_TIME: float = 3.0

const LOOKS: Dictionary = {
	"clear": {
		"fog_density": 0.0011,
		"fog_color": Color("e9d3b4"),
		"fog_sky_affect": 0.25,
		"sky_top": Color("3d6ea6"),
		"sky_horizon": Color("f4cfa4"),
		"ground_bottom": Color("4b5a55"),
		"ground_horizon": Color("d9bf9b"),
		"sun_color": Color(1.0, 0.92, 0.78),
		"sun_energy": 1.08,
		"ambient_energy": 0.46,
		"exposure": 0.96,
	},
	"rain": {
		"fog_density": 0.0044,
		"fog_color": Color("8793a1"),
		"fog_sky_affect": 0.6,
		"sky_top": Color("44536a"),
		"sky_horizon": Color("7e8b99"),
		"ground_bottom": Color("39434d"),
		"ground_horizon": Color("74808d"),
		"sun_color": Color("a9b8cf"),
		"sun_energy": 0.42,
		"ambient_energy": 0.56,
		"exposure": 0.9,
	},
	"snow": {
		"fog_density": 0.0062,
		"fog_color": Color("d5dde7"),
		"fog_sky_affect": 0.78,
		"sky_top": Color("97a4b6"),
		"sky_horizon": Color("d7dfe8"),
		"ground_bottom": Color("b4bfcd"),
		"ground_horizon": Color("dde4ec"),
		"sun_color": Color("dde5f2"),
		"sun_energy": 0.58,
		"ambient_energy": 0.8,
		"exposure": 0.95,
	},
}

const RAIN_COLOR: Color = Color(0.74, 0.82, 0.94, 0.42)
const SNOW_COLOR: Color = Color(0.97, 0.98, 1.0, 0.92)
const SPLASH_COLOR: Color = Color(0.82, 0.9, 0.96, 0.62)
const SPRAY_COLOR: Color = Color(0.85, 0.9, 0.95, 0.34)
const SNOW_SPRAY_COLOR: Color = Color(0.94, 0.96, 1.0, 0.44)

var world: DriveWorld
var anchor: Node3D
var preset: String = "clear"
var strength: float = 1.0
var rain_level: float = 0.0
var snow_level: float = 0.0
var transition_time: float = TRANSITION_TIME

var rain_emitter: CPUParticles3D
var snow_emitter: CPUParticles3D
var splash_emitter: CPUParticles3D
var spray_emitters: Array[CPUParticles3D] = []

var _rain_material: StandardMaterial3D
var _snow_material: StandardMaterial3D
var _splash_material: StandardMaterial3D
var _spray_material: StandardMaterial3D

var _target_rain: float = 0.0
var _target_snow: float = 0.0
var _rate: float = 1.0 / TRANSITION_TIME
var _anchor_smooth: Vector3 = Vector3.ZERO
var _has_anchor: bool = false
var _base_look: Dictionary = {}
var _applied_rain: float = -1.0
var _flash_left: float = 0.0
var _flash_next: float = 4.0
var _applied_snow: float = -1.0
var _last_env: Dictionary = {}


func _ready() -> void:
	_build_emitters()


func setup(p_world: DriveWorld, p_anchor: Node3D) -> void:
	world = p_world
	anchor = p_anchor
	if _base_look.is_empty():
		_capture_base_look()
	if rain_emitter == null:
		_build_emitters()
	_has_anchor = false
	_apply_if_changed()


## Switches preset with a smooth fade. strength scales the weather (0..1);
## duration is the time to reach the target in seconds (0 snaps immediately).
func set_weather(preset_name: String, p_strength: float = 1.0, duration: float = TRANSITION_TIME, immediate: bool = false) -> void:
	var key: String = preset_name.to_lower()
	if not PRESETS.has(key):
		push_warning("DriveWeather: unknown preset '%s'" % preset_name)
		return
	preset = key
	strength = clampf(p_strength, 0.0, 1.0)
	transition_time = maxf(duration, 0.0)
	_rate = 1.0 / maxf(transition_time, 0.001)
	_target_rain = strength if key == "rain" else 0.0
	_target_snow = strength if key == "snow" else 0.0
	if immediate or transition_time <= 0.0:
		rain_level = _target_rain
		snow_level = _target_snow
		_has_anchor = false
		_update_emitters(0.0)
		_apply_if_changed()


func next_preset() -> String:
	var index: int = PRESETS.find(preset)
	return PRESETS[(index + 1) % PRESETS.size()]


func cycle_preset(duration: float = TRANSITION_TIME) -> String:
	var next: String = next_preset()
	set_weather(next, 1.0, duration)
	return next


func is_transitioning() -> bool:
	return not is_equal_approx(rain_level, _target_rain) or not is_equal_approx(snow_level, _target_snow)


func _process(delta: float) -> void:
	if rain_level != _target_rain:
		rain_level = move_toward(rain_level, _target_rain, _rate * delta)
	if snow_level != _target_snow:
		snow_level = move_toward(snow_level, _target_snow, _rate * delta)
	_update_emitters(delta)
	_update_lightning(delta)
	if _env_changed_externally():
		_capture_base_look()
		_applied_rain = -1.0
		_applied_snow = -1.0
	_apply_if_changed()


## Storm flashes: short double pulses of sun and ambient light while it rains.
func flash_now() -> void:
	_flash_left = 0.22


func _update_lightning(delta: float) -> void:
	if world == null or world.environment == null or world.sun == null:
		return
	if _flash_left > 0.0:
		_flash_left = maxf(0.0, _flash_left - delta)
		var pulse: float = 0.62 + 0.38 * sin(_flash_left * 68.0)
		var base_sun: float = _mix_float("sun_energy", _applied_rain, _applied_snow)
		var base_ambient: float = _mix_float("ambient_energy", _applied_rain, _applied_snow)
		world.sun.light_energy = base_sun + 2.4 * pulse
		world.environment.ambient_light_energy = base_ambient + 1.7 * pulse
		if _flash_left <= 0.0:
			_applied_rain = -1.0
		return
	if rain_level < 0.55:
		_flash_next = 3.5
		return
	_flash_next -= delta
	if _flash_next <= 0.0:
		_flash_next = randf_range(4.0, 9.0)
		_flash_left = 0.22


func _build_emitters() -> void:
	if rain_emitter != null:
		return
	rain_emitter = _make_emitter(_rain_mesh(), 420, 0.7)
	_rain_material = _mesh_material(rain_emitter)
	rain_emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain_emitter.emission_box_extents = Vector3(17.0, 0.6, 17.0)
	rain_emitter.direction = Vector3(0.16, -1.0, 0.05).normalized()
	rain_emitter.spread = 2.5
	rain_emitter.initial_velocity_min = 19.0
	rain_emitter.initial_velocity_max = 25.0
	rain_emitter.gravity = Vector3(3.2, -5.0, 0.8)
	rain_emitter.particle_flag_align_y = true
	rain_emitter.scale_amount_min = 0.8
	rain_emitter.scale_amount_max = 1.35
	rain_emitter.color = Color.WHITE
	rain_emitter.preprocess = 0.7

	snow_emitter = _make_emitter(_snow_mesh(), 340, 5.5)
	_snow_material = _mesh_material(snow_emitter)
	snow_emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow_emitter.emission_box_extents = Vector3(17.0, 1.6, 17.0)
	snow_emitter.direction = Vector3(0.22, -1.0, 0.08).normalized()
	snow_emitter.spread = 32.0
	snow_emitter.initial_velocity_min = 0.9
	snow_emitter.initial_velocity_max = 2.2
	snow_emitter.gravity = Vector3(0.7, -1.35, 0.25)
	snow_emitter.damping_min = 0.15
	snow_emitter.damping_max = 0.45
	snow_emitter.angular_velocity_min = -70.0
	snow_emitter.angular_velocity_max = 70.0
	snow_emitter.angle_min = 0.0
	snow_emitter.angle_max = 360.0
	snow_emitter.color = Color.WHITE
	snow_emitter.preprocess = 5.5

	splash_emitter = _make_emitter(_splash_mesh(), 110, 0.42)
	_splash_material = _mesh_material(splash_emitter)
	splash_emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	splash_emitter.emission_box_extents = Vector3(13.0, 0.05, 13.0)
	splash_emitter.direction = Vector3.UP
	splash_emitter.spread = 35.0
	splash_emitter.initial_velocity_min = 0.7
	splash_emitter.initial_velocity_max = 1.8
	splash_emitter.gravity = Vector3(0.0, -6.5, 0.0)
	splash_emitter.color = Color.WHITE

	_spray_material = _particle_material(SPRAY_COLOR, false)
	for i: int in range(2):
		var spray_mesh: SphereMesh = _drop_mesh(0.13, 5)
		spray_mesh.material = _spray_material
		var spray: CPUParticles3D = _make_emitter(spray_mesh, 20, 0.55)
		spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		spray.emission_sphere_radius = 0.16
		spray.direction = Vector3(0.0, 0.55, 1.0).normalized()
		spray.spread = 38.0
		spray.initial_velocity_min = 1.2
		spray.initial_velocity_max = 2.8
		spray.gravity = Vector3(0.0, -2.6, 0.0)
		spray.scale_amount_min = 0.7
		spray.scale_amount_max = 1.5
		spray.color = SPRAY_COLOR
		spray_emitters.append(spray)


func _make_emitter(mesh: Mesh, amount: int, lifetime: float) -> CPUParticles3D:
	var emitter: CPUParticles3D = CPUParticles3D.new()
	emitter.amount = amount
	emitter.lifetime = lifetime
	emitter.local_coords = false
	emitter.emitting = false
	emitter.mesh = mesh
	emitter.fixed_fps = 30
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.visibility_aabb = AABB(Vector3(-35.0, -28.0, -35.0), Vector3(70.0, 58.0, 70.0))
	add_child(emitter)
	return emitter


func _particle_material(color: Color, billboard: bool) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_receive_shadows = true
	if billboard:
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.billboard_keep_scale = true
	return material


func _particle_mesh(size: Vector2, color: Color, billboard: bool) -> QuadMesh:
	var mesh: QuadMesh = QuadMesh.new()
	mesh.size = size
	mesh.material = _particle_material(color, billboard)
	return mesh


func _mesh_material(emitter: CPUParticles3D) -> StandardMaterial3D:
	return emitter.mesh.surface_get_material(0) as StandardMaterial3D


func _drop_mesh(radius: float, radial: int) -> SphereMesh:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = radial
	mesh.rings = maxi(2, radial - 2)
	return mesh


func _rain_mesh() -> QuadMesh:
	return _particle_mesh(Vector2(0.028, 0.62), RAIN_COLOR, false)


func _snow_mesh() -> QuadMesh:
	return _particle_mesh(Vector2(0.085, 0.085), SNOW_COLOR, true)


func _splash_mesh() -> SphereMesh:
	var mesh: SphereMesh = _drop_mesh(0.032, 4)
	mesh.material = _particle_material(SPLASH_COLOR, false)
	return mesh


func _anchor_position() -> Vector3:
	if anchor != null and is_instance_valid(anchor):
		return anchor.global_position
	if world != null and is_instance_valid(world):
		return world.global_position
	return global_position


func _update_emitters(delta: float) -> void:
	if rain_emitter == null:
		return
	var target: Vector3 = _anchor_position()
	if not _has_anchor or delta <= 0.0 or _anchor_smooth.distance_to(target) > 30.0:
		_anchor_smooth = target
		_has_anchor = true
	else:
		_anchor_smooth = _anchor_smooth.lerp(target, clampf(delta * 9.0, 0.0, 1.0))

	var rain_amount: float = clampf(rain_level, 0.0, 1.0)
	var snow_amount: float = clampf(snow_level, 0.0, 1.0)
	rain_emitter.global_position = _anchor_smooth + Vector3(0.0, 11.0, 0.0)
	rain_emitter.emitting = rain_amount > 0.005
	rain_emitter.speed_scale = 1.0 + 0.15 * rain_amount
	_rain_material.albedo_color.a = RAIN_COLOR.a * rain_amount

	snow_emitter.global_position = _anchor_smooth + Vector3(0.0, 9.5, 0.0)
	snow_emitter.emitting = snow_amount > 0.005
	snow_emitter.speed_scale = 1.0 + 0.1 * snow_amount
	_snow_material.albedo_color.a = SNOW_COLOR.a * snow_amount

	var ground_y: float = _anchor_smooth.y - 1.0
	if world != null and is_instance_valid(world):
		ground_y = world.terrain_height(_anchor_smooth.x, _anchor_smooth.z) + 0.12
	splash_emitter.global_position = Vector3(_anchor_smooth.x, ground_y, _anchor_smooth.z)
	var splash_amount: float = clampf(rain_amount * (1.0 - snow_amount), 0.0, 1.0)
	splash_emitter.emitting = splash_amount > 0.05
	_splash_material.albedo_color.a = SPLASH_COLOR.a * splash_amount

	_update_spray(ground_y)


func _update_spray(ground_y: float) -> void:
	var active_level: float = maxf(rain_level, snow_level * 0.85)
	if anchor == null or not is_instance_valid(anchor):
		for spray: CPUParticles3D in spray_emitters:
			spray.emitting = false
		return
	if not (anchor is DriveCar):
		for spray: CPUParticles3D in spray_emitters:
			spray.emitting = false
		return
	var car: DriveCar = anchor as DriveCar
	var speed: float = car.linear_velocity.length()
	var intensity: float = clampf(speed / 30.0, 0.0, 1.0) * active_level
	var spray_color: Color = SNOW_SPRAY_COLOR if snow_level > rain_level else SPRAY_COLOR
	_spray_material.albedo_color = Color(spray_color.r, spray_color.g, spray_color.b, spray_color.a * clampf(intensity, 0.0, 1.0))
	var backward: Vector3 = car.global_transform.basis.z
	for i: int in range(spray_emitters.size()):
		var spray: CPUParticles3D = spray_emitters[i]
		var wheel_index: int = 2 + i
		var grounded: bool = wheel_index < car.wheel_grounded.size() and car.wheel_grounded[wheel_index]
		var surface: String = car.wheel_surface[wheel_index] if wheel_index < car.wheel_surface.size() else ""
		var asphalty: bool = surface == "asphalt" or surface == "asphalt_wet" or surface == "snow" or surface == "puddle"
		spray.emitting = grounded and asphalty and intensity > 0.06
		if not spray.emitting:
			continue
		var wheel_pos: Vector3 = car.global_transform * car.wheel_mounts[wheel_index]
		spray.global_position = Vector3(wheel_pos.x, maxf(ground_y - 0.02, wheel_pos.y - 0.34), wheel_pos.z)
		spray.direction = (backward * 0.8 + Vector3.UP * 0.5).normalized()
		spray.initial_velocity_max = 1.8 + intensity * 2.6
		spray.scale_amount_max = 0.9 + intensity * 1.1


func _capture_base_look() -> void:
	var clear: Dictionary = LOOKS["clear"] as Dictionary
	_base_look = clear.duplicate()
	if world == null or world.environment == null:
		return
	var env: Environment = world.environment
	_base_look["fog_density"] = env.fog_density
	_base_look["fog_color"] = env.fog_light_color
	_base_look["fog_sky_affect"] = env.fog_sky_affect
	_base_look["ambient_energy"] = env.ambient_light_energy
	_base_look["exposure"] = env.tonemap_exposure
	if world.sun != null:
		_base_look["sun_color"] = world.sun.light_color
		_base_look["sun_energy"] = world.sun.light_energy
	var sky_mat: ProceduralSkyMaterial = _sky_material()
	if sky_mat != null:
		_base_look["sky_top"] = sky_mat.sky_top_color
		_base_look["sky_horizon"] = sky_mat.sky_horizon_color
		_base_look["ground_bottom"] = sky_mat.ground_bottom_color
		_base_look["ground_horizon"] = sky_mat.ground_horizon_color


func _sky_material() -> ProceduralSkyMaterial:
	if world == null or world.environment == null or world.environment.sky == null:
		return null
	return world.environment.sky.sky_material as ProceduralSkyMaterial


func _mix_float(key: String, rain: float, snow: float) -> float:
	var base: float = float(_base_look.get(key, LOOKS["clear"][key]))
	var rain_value: float = float((LOOKS["rain"] as Dictionary)[key])
	var snow_value: float = float((LOOKS["snow"] as Dictionary)[key])
	return lerpf(lerpf(base, rain_value, rain), snow_value, snow)


func _mix_color(key: String, rain: float, snow: float) -> Color:
	var base: Color = _base_look.get(key, LOOKS["clear"][key]) as Color
	var rain_value: Color = (LOOKS["rain"] as Dictionary)[key] as Color
	var snow_value: Color = (LOOKS["snow"] as Dictionary)[key] as Color
	return base.lerp(rain_value, rain).lerp(snow_value, snow)


func _apply_if_changed() -> void:
	if is_equal_approx(rain_level, _applied_rain) and is_equal_approx(snow_level, _applied_snow):
		return
	_applied_rain = rain_level
	_applied_snow = snow_level
	_apply_look(rain_level, snow_level)


func _apply_look(rain: float, snow: float) -> void:
	if world == null or not is_instance_valid(world):
		return
	world.set_weather(rain, snow)
	var env: Environment = world.environment
	if env == null:
		return
	env.fog_density = _mix_float("fog_density", rain, snow)
	env.fog_light_color = _mix_color("fog_color", rain, snow)
	env.fog_sky_affect = _mix_float("fog_sky_affect", rain, snow)
	env.ambient_light_energy = _mix_float("ambient_energy", rain, snow)
	env.tonemap_exposure = _mix_float("exposure", rain, snow)
	if world.sun != null:
		world.sun.light_color = _mix_color("sun_color", rain, snow)
		world.sun.light_energy = _mix_float("sun_energy", rain, snow)
	var sky_mat: ProceduralSkyMaterial = _sky_material()
	if sky_mat != null:
		sky_mat.sky_top_color = _mix_color("sky_top", rain, snow)
		sky_mat.sky_horizon_color = _mix_color("sky_horizon", rain, snow)
		sky_mat.ground_bottom_color = _mix_color("ground_bottom", rain, snow)
		sky_mat.ground_horizon_color = _mix_color("ground_horizon", rain, snow)
	_last_env = {
		"fog_density": env.fog_density,
		"fog_color": env.fog_light_color,
		"ambient_energy": env.ambient_light_energy,
		"exposure": env.tonemap_exposure,
		"sun_color": world.sun.light_color if world.sun != null else Color.WHITE,
		"sun_energy": world.sun.light_energy if world.sun != null else 1.0,
		"sky_top": sky_mat.sky_top_color if sky_mat != null else Color.WHITE,
		"sky_horizon": sky_mat.sky_horizon_color if sky_mat != null else Color.WHITE,
	}


## True when something else (the atmosphere profiles) rewrote the sky, sun or
## fog since our last blend, so the weather base has to follow the new look.
func _env_changed_externally() -> bool:
	if _last_env.is_empty() or world == null or not is_instance_valid(world) or world.environment == null:
		return false
	var env: Environment = world.environment
	if absf(env.fog_density - float(_last_env["fog_density"])) > 0.00002:
		return true
	if _color_differs(env.fog_light_color, _last_env["fog_color"] as Color):
		return true
	if absf(env.ambient_light_energy - float(_last_env["ambient_energy"])) > 0.002:
		return true
	if absf(env.tonemap_exposure - float(_last_env["exposure"])) > 0.002:
		return true
	if world.sun != null:
		if _color_differs(world.sun.light_color, _last_env["sun_color"] as Color):
			return true
		if absf(world.sun.light_energy - float(_last_env["sun_energy"])) > 0.002:
			return true
	var sky_mat: ProceduralSkyMaterial = _sky_material()
	if sky_mat != null:
		if _color_differs(sky_mat.sky_top_color, _last_env["sky_top"] as Color):
			return true
		if _color_differs(sky_mat.sky_horizon_color, _last_env["sky_horizon"] as Color):
			return true
	return false


func _color_differs(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) > 0.002 or absf(a.g - b.g) > 0.002 or absf(a.b - b.b) > 0.002
