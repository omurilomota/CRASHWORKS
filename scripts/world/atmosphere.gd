class_name DriveAtmosphere
extends Node
## Named atmosphere profiles (sky, sun, fog, tonemap, glow and screen grade)
## with smooth interpolation. Owned by DriveWorld; call apply_profile() by code
## or cycle manually with F4 while testing.

const DEFAULT_PROFILE: String = "golden"
const PROFILE_ORDER: Array[String] = ["morning", "golden", "overcast", "dusk", "night"]

const ALIASES: Dictionary = {
	"morning": "morning",
	"manha": "morning",
	"manhã": "morning",
	"golden": "golden",
	"dourada": "golden",
	"golden_hour": "golden",
	"overcast": "overcast",
	"nublado": "overcast",
	"dusk": "dusk",
	"sunset": "dusk",
	"crepusculo": "dusk",
	"crepúsculo": "dusk",
	"night": "night",
	"noite": "night",
}

# Mirrors the six village house specs in buildings.gd (fraction, offset, w, h, d)
# so the emissive window panes line up without touching the house mesh.
const VILLAGE_SPECS: Array = [
	[0.032, 15.0, 7.4, 3.2, 6.0],
	[0.072, -16.0, 6.4, 2.9, 5.6],
	[0.112, 15.5, 8.2, 3.4, 6.4],
	[0.865, 16.0, 6.8, 3.0, 5.8],
	[0.905, -15.5, 7.6, 3.2, 6.2],
	[0.945, 15.5, 6.2, 2.8, 5.4],
]

const DEFAULTS: Dictionary = {
	"sky_top": Color("3f79b8"),
	"sky_horizon": Color("ecd9c0"),
	"sky_curve": 0.12,
	"sky_energy": 1.0,
	"ground_bottom": Color("4b5a55"),
	"ground_horizon": Color("cdbb9c"),
	"ground_curve": 0.08,
	"background_energy": 1.0,
	"ambient_color": Color("a9bdd6"),
	"ambient_energy": 0.44,
	"tonemap_mode": Environment.TONE_MAPPER_ACES,
	"tonemap_exposure": 1.0,
	"tonemap_white": 6.0,
	"fog_color": Color("d9d2c2"),
	"fog_energy": 1.0,
	"fog_density": 0.0012,
	"fog_sky_affect": 0.35,
	"sun_pitch": -34.0,
	"sun_yaw": -52.0,
	"sun_color": Color(1.0, 0.94, 0.84),
	"sun_energy": 1.05,
	"shadow_distance": 170.0,
	"shadow_split_1": 0.2,
	"shadow_bias": 0.04,
	"shadow_normal_bias": 1.2,
	"glow_intensity": 0.0,
	"glow_bloom": 0.0,
	"glow_strength": 1.0,
	"glow_threshold": 0.85,
	"grade_contrast": 1.04,
	"grade_saturation": 1.05,
	"grade_vignette": 0.14,
	"grade_lift": Color(0.0, 0.0, 0.0),
	"grade_gain": Color(1.0, 1.0, 1.0),
	"window_glow": 0.0,
	"cloud_color": Color(1.0, 0.97, 0.92, 0.92),
}

const PROFILES: Dictionary = {
	"morning": {
		"sky_top": Color("3f7ec2"),
		"sky_horizon": Color("f1dcc2"),
		"sky_curve": 0.14,
		"ground_bottom": Color("4d5f58"),
		"ground_horizon": Color("d2c4ac"),
		"ambient_color": Color("a9bdd6"),
		"ambient_energy": 0.48,
		"fog_color": Color("dde4e6"),
		"fog_density": 0.0009,
		"fog_sky_affect": 0.28,
		"sun_pitch": -30.0,
		"sun_yaw": 62.0,
		"sun_color": Color(1.0, 0.95, 0.85),
		"sun_energy": 1.05,
		"grade_contrast": 1.05,
		"grade_saturation": 1.06,
		"grade_vignette": 0.14,
		"cloud_color": Color(1.0, 0.99, 0.97, 0.93),
	},
	"golden": {
		"sky_top": Color("4577a8"),
		"sky_horizon": Color("f6c286"),
		"sky_curve": 0.13,
		"sky_energy": 1.02,
		"ground_bottom": Color("4c5755"),
		"ground_horizon": Color("d7b083"),
		"ambient_color": Color("cdc9bd"),
		"ambient_energy": 0.56,
		"tonemap_exposure": 1.02,
		"fog_color": Color("eed2a8"),
		"fog_density": 0.0011,
		"fog_sky_affect": 0.28,
		"sun_pitch": -28.0,
		"sun_yaw": -42.0,
		"sun_color": Color(1.0, 0.87, 0.69),
		"sun_energy": 1.24,
		"grade_contrast": 1.05,
		"grade_saturation": 1.06,
		"grade_vignette": 0.14,
		"grade_lift": Color(0.006, 0.004, 0.0),
		"grade_gain": Color(1.02, 1.0, 0.97),
		"cloud_color": Color(1.0, 0.92, 0.82, 0.92),
	},
	"overcast": {
		"sky_top": Color("7f8b9b"),
		"sky_horizon": Color("c3ccd3"),
		"sky_curve": 0.16,
		"sky_energy": 0.95,
		"ground_bottom": Color("596263"),
		"ground_horizon": Color("b3b8b8"),
		"ambient_color": Color("b9c2cc"),
		"ambient_energy": 0.7,
		"fog_color": Color("c4ccd1"),
		"fog_density": 0.002,
		"fog_sky_affect": 0.55,
		"sun_pitch": -54.0,
		"sun_yaw": 24.0,
		"sun_color": Color(0.93, 0.96, 1.0),
		"sun_energy": 0.5,
		"shadow_distance": 150.0,
		"shadow_bias": 0.05,
		"shadow_normal_bias": 1.4,
		"grade_contrast": 1.02,
		"grade_saturation": 0.94,
		"grade_vignette": 0.12,
		"grade_gain": Color(0.99, 1.0, 1.02),
		"cloud_color": Color(0.78, 0.81, 0.85, 0.9),
	},
	"dusk": {
		"sky_top": Color("34406e"),
		"sky_horizon": Color("f09a62"),
		"sky_curve": 0.1,
		"ground_bottom": Color("333650"),
		"ground_horizon": Color("a8655a"),
		"ambient_color": Color("8f7388"),
		"ambient_energy": 0.46,
		"tonemap_exposure": 1.02,
		"fog_color": Color("cf7b57"),
		"fog_energy": 0.95,
		"fog_density": 0.0019,
		"fog_sky_affect": 0.45,
		"sun_pitch": -8.0,
		"sun_yaw": -64.0,
		"sun_color": Color(1.0, 0.64, 0.42),
		"sun_energy": 1.05,
		"glow_intensity": 0.35,
		"glow_bloom": 0.05,
		"glow_threshold": 0.8,
		"grade_contrast": 1.07,
		"grade_saturation": 1.08,
		"grade_vignette": 0.24,
		"grade_lift": Color(0.012, 0.004, 0.008),
		"grade_gain": Color(1.03, 0.99, 0.95),
		"window_glow": 0.6,
		"cloud_color": Color(0.96, 0.7, 0.6, 0.9),
	},
	"night": {
		"sky_top": Color("101a33"),
		"sky_horizon": Color("2c3a5c"),
		"sky_curve": 0.1,
		"sky_energy": 0.95,
		"ground_bottom": Color("0d1322"),
		"ground_horizon": Color("202b44"),
		"ambient_color": Color("3c4f78"),
		"ambient_energy": 0.82,
		"tonemap_exposure": 1.18,
		"fog_color": Color("222d4a"),
		"fog_energy": 0.95,
		"fog_density": 0.0016,
		"fog_sky_affect": 0.45,
		"sun_pitch": -58.0,
		"sun_yaw": 132.0,
		"sun_color": Color(0.66, 0.78, 1.0),
		"sun_energy": 0.62,
		"glow_intensity": 1.0,
		"glow_bloom": 0.12,
		"glow_strength": 1.1,
		"glow_threshold": 0.7,
		"grade_contrast": 1.06,
		"grade_saturation": 0.92,
		"grade_vignette": 0.3,
		"grade_lift": Color(0.0, 0.004, 0.014),
		"grade_gain": Color(0.95, 0.98, 1.05),
		"window_glow": 1.0,
		"cloud_color": Color(0.26, 0.33, 0.46, 0.8),
	},
}

@export var transition_seconds: float = 2.0

var world: DriveWorld
var sun: DirectionalLight3D
var environment: Environment
var sky_material: ProceduralSkyMaterial
var grade: DriveColorGrade
var window_glow_node: MeshInstance3D
var window_glow_material: StandardMaterial3D
var cloud_override: StandardMaterial3D
var current_profile: String = ""

var _current: Dictionary = {}
var _target: Dictionary = {}
var _from: Dictionary = {}
var _t: float = 1.0
var _transitioning: bool = false
var _initialized: bool = false
var _clouds_bound: bool = false


func setup(p_world: DriveWorld, p_sun: DirectionalLight3D, p_environment: Environment, p_sky: ProceduralSkyMaterial) -> void:
	world = p_world
	sun = p_sun
	environment = p_environment
	sky_material = p_sky
	_build_window_glow()
	grade = DriveColorGrade.new()
	grade.name = "ColorGrade"
	add_child(grade)


func profile_names() -> Array[String]:
	return PROFILE_ORDER.duplicate()


func has_profile(name: String) -> bool:
	return ALIASES.has(name.strip_edges().to_lower())


func resolve(name: String) -> String:
	var key: String = name.strip_edges().to_lower()
	return str(ALIASES.get(key, key))


func profile_params(name: String) -> Dictionary:
	var key: String = resolve(name)
	if not PROFILES.has(key):
		return {}
	var merged: Dictionary = DEFAULTS.duplicate(true)
	var overrides: Dictionary = PROFILES[key] as Dictionary
	for param: String in overrides.keys():
		merged[param] = overrides[param]
	return merged


func apply_profile(name: String, instant: bool = false) -> bool:
	var key: String = resolve(name)
	if not PROFILES.has(key):
		push_warning("DriveAtmosphere: unknown profile '%s'" % name)
		return false
	var target: Dictionary = profile_params(key)
	current_profile = key
	if instant or not _initialized or transition_seconds <= 0.0:
		_current = target
		_target = target.duplicate(true)
		_from = target.duplicate(true)
		_t = 1.0
		_transitioning = false
		_initialized = true
		_apply()
		return true
	_from = _current.duplicate(true)
	_target = target
	_t = 0.0
	_transitioning = true
	return true


func cycle_profile() -> String:
	var index: int = PROFILE_ORDER.find(current_profile)
	var next: String = PROFILE_ORDER[(index + 1) % PROFILE_ORDER.size()]
	apply_profile(next, false)
	return next


func is_transitioning() -> bool:
	return _transitioning


func advance(delta: float) -> void:
	if not _transitioning:
		return
	_t = minf(1.0, _t + delta / maxf(transition_seconds, 0.001))
	var w: float = _t * _t * (3.0 - 2.0 * _t)
	for key: String in _target.keys():
		var a: Variant = _from.get(key, _target[key])
		var b: Variant = _target[key]
		if b is Color:
			_current[key] = (a as Color).lerp(b as Color, w)
		else:
			_current[key] = lerpf(float(a), float(b), w)
	_apply()
	if _t >= 1.0:
		_transitioning = false


func _process(delta: float) -> void:
	advance(delta)


func _apply() -> void:
	if sun == null or environment == null or sky_material == null or _current.is_empty():
		return
	var p: Dictionary = _current
	sky_material.sky_top_color = p["sky_top"] as Color
	sky_material.sky_horizon_color = p["sky_horizon"] as Color
	sky_material.sky_curve = float(p["sky_curve"])
	sky_material.sky_energy_multiplier = float(p["sky_energy"])
	sky_material.ground_bottom_color = p["ground_bottom"] as Color
	sky_material.ground_horizon_color = p["ground_horizon"] as Color
	sky_material.ground_curve = float(p["ground_curve"])
	environment.background_energy_multiplier = float(p["background_energy"])
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = p["ambient_color"] as Color
	environment.ambient_light_energy = float(p["ambient_energy"])
	environment.ambient_light_sky_contribution = 0.0
	environment.tonemap_mode = int(p["tonemap_mode"]) as Environment.ToneMapper
	environment.tonemap_exposure = float(p["tonemap_exposure"])
	environment.tonemap_white = float(p["tonemap_white"])
	environment.fog_enabled = true
	environment.fog_light_color = p["fog_color"] as Color
	environment.fog_light_energy = float(p["fog_energy"])
	environment.fog_density = float(p["fog_density"])
	environment.fog_sky_affect = float(p["fog_sky_affect"])
	var glow_level: float = float(p["glow_intensity"])
	environment.glow_enabled = glow_level > 0.01
	environment.glow_intensity = glow_level
	environment.glow_bloom = float(p["glow_bloom"])
	environment.glow_strength = float(p["glow_strength"])
	environment.glow_hdr_threshold = float(p["glow_threshold"])
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	sun.rotation_degrees = Vector3(float(p["sun_pitch"]), float(p["sun_yaw"]), 0.0)
	sun.light_color = p["sun_color"] as Color
	sun.light_energy = float(p["sun_energy"])
	sun.shadow_enabled = true
	# Four cascades render fine in Compatibility but add ~155 draw calls and
	# push the frame past the 420 budget, so the shipped look uses two crisp
	# splits biased towards the camera.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = float(p["shadow_distance"])
	sun.directional_shadow_split_1 = float(p["shadow_split_1"])
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = float(p["shadow_bias"])
	sun.shadow_normal_bias = float(p["shadow_normal_bias"])
	if grade != null and grade.material != null:
		grade.set_params(
			float(p["grade_contrast"]),
			float(p["grade_saturation"]),
			float(p["grade_vignette"]),
			p["grade_lift"] as Color,
			p["grade_gain"] as Color
		)
	_apply_window_glow(float(p["window_glow"]))
	_apply_clouds(p["cloud_color"] as Color)


func _apply_window_glow(level: float) -> void:
	if window_glow_material == null or window_glow_node == null:
		return
	var clamped: float = clampf(level, 0.0, 1.0)
	var color: Color = window_glow_material.albedo_color
	color.a = clamped * 0.94
	window_glow_material.albedo_color = color
	window_glow_node.visible = clamped > 0.01


func _apply_clouds(color: Color) -> void:
	if not _clouds_bound:
		_bind_clouds()
	if cloud_override != null:
		cloud_override.albedo_color = color


func _bind_clouds() -> void:
	if world == null or world.scenery == null or not world.scenery.has_meta("cloud_holder"):
		return
	var holder: Node3D = world.scenery.get_meta("cloud_holder") as Node3D
	if holder == null:
		return
	var cloud: MultiMeshInstance3D = holder.get_node_or_null("CloudInstances") as MultiMeshInstance3D
	if cloud == null:
		return
	cloud_override = StandardMaterial3D.new()
	cloud_override.vertex_color_use_as_albedo = true
	cloud_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cloud_override.albedo_color = DEFAULTS["cloud_color"] as Color
	cloud.material_override = cloud_override
	_clouds_bound = true


func _build_window_glow() -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for spec: Array in VILLAGE_SPECS:
		var fraction: float = float(spec[0])
		var offset: float = float(spec[1])
		var w: float = float(spec[2])
		var h: float = float(spec[3])
		var d: float = float(spec[4])
		var sample: Dictionary = world.network.sample_at(0, fraction)
		var road_pos: Vector3 = sample["pos"] as Vector3
		var right: Vector3 = sample["right"] as Vector3
		var spot: Vector3 = road_pos + right * offset
		var ground: Vector3 = Vector3(spot.x, world.terrain_height(spot.x, spot.z), spot.z)
		var face_dir: Vector3 = -right * signf(offset)
		var yaw: float = atan2(face_dir.x, face_dir.z)
		var basis: Basis = Basis(Vector3.UP, yaw)
		var front_z: float = d * 0.5 + 0.105
		for side: float in [-1.0, 1.0]:
			var wx: float = side * w * 0.31
			var wy: float = 0.45 + h * 0.6
			_pane(st, basis, ground, Vector3(wx - 0.43, wy - 0.43, front_z), Vector3(0.86, 0.0, 0.0), Vector3(0.0, 0.86, 0.0), basis * Vector3(0.0, 0.0, 1.0))
			var sx: float = side * (w * 0.5 + 0.095)
			var sz: float = side * d * 0.18
			var sy: float = 0.45 + h * 0.58
			_pane(st, basis, ground, Vector3(sx, sy - 0.46, sz - 0.46), Vector3(0.0, 0.0, 0.92), Vector3(0.0, 0.92, 0.0), basis * Vector3(side, 0.0, 0.0))
	var mesh: ArrayMesh = st.commit()
	window_glow_material = StandardMaterial3D.new()
	window_glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	window_glow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	window_glow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	window_glow_material.albedo_color = Color(1.0, 0.8, 0.46, 0.0)
	if mesh != null and mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, window_glow_material)
	window_glow_node = MeshInstance3D.new()
	window_glow_node.name = "WindowGlow"
	window_glow_node.mesh = mesh
	window_glow_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	window_glow_node.visible = false
	add_child(window_glow_node)


func _pane(st: SurfaceTool, basis: Basis, origin: Vector3, corner: Vector3, edge_a: Vector3, edge_b: Vector3, hint: Vector3) -> void:
	var a: Vector3 = origin + basis * corner
	var b: Vector3 = origin + basis * (corner + edge_a)
	var c: Vector3 = origin + basis * (corner + edge_a + edge_b)
	var d: Vector3 = origin + basis * (corner + edge_b)
	var normal: Vector3 = (b - a).cross(c - a)
	var points: Array[Vector3] = []
	if normal.dot(hint) > 0.0:
		points.assign([a, c, b, a, d, c])
	else:
		points.assign([a, b, c, a, c, d])
	var facing: Vector3 = hint.normalized()
	for point: Vector3 in points:
		st.set_normal(facing)
		st.set_color(Color.WHITE)
		st.add_vertex(point)
