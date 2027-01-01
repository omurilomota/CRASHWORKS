class_name CarFX
extends Node3D
## Rear tyre smoke, exhaust puffs and nitro flames for the player car. Built
## from CPUParticles3D and an omni light so it runs on the Compatibility
## (WebGL2) renderer.

const REAR_WHEELS: Array[int] = [2, 3]
## Exhaust tip per body style (Coupe, Pickup, Hatch, Van), in car space.
const EXHAUST_LOCAL: Array[Vector3] = [
	Vector3(0.46, -0.40, 2.38),
	Vector3(0.52, -0.29, 2.47),
	Vector3(0.52, -0.33, 2.16),
	Vector3(0.52, -0.37, 2.10),
]
const TYRE_SMOKE: Color = Color(0.86, 0.87, 0.9, 0.5)
const EXHAUST_PUFF: Color = Color(0.72, 0.73, 0.76, 0.34)
const FLAME_OUTER: Color = Color(1.0, 0.58, 0.16, 0.95)
const FLAME_CORE: Color = Color(0.55, 0.8, 1.0, 0.95)

var car: DriveCar
var wheel_smoke: Array[CPUParticles3D] = []
var exhaust_smoke: CPUParticles3D
var engine_smoke: CPUParticles3D
var flame_outer: CPUParticles3D
var flame_core: CPUParticles3D
var boost_light: OmniLight3D
var smoke_level: float = 0.0
var _smoke_mesh: SphereMesh
var _flame_mesh: QuadMesh
var _exhaust_at: Vector3 = Vector3(0.46, -0.40, 2.38)
var _clock: float = 0.0


func setup(target: DriveCar) -> void:
	car = target
	_smoke_mesh = _make_smoke_mesh()
	_flame_mesh = _make_flame_mesh()
	_exhaust_at = _resolve_exhaust()
	for i: int in range(REAR_WHEELS.size()):
		var wheel: int = REAR_WHEELS[i]
		var emitter: CPUParticles3D = _make_smoke_emitter(14, 0.8, _smoke_mesh)
		emitter.position = Vector3(car.wheel_mounts[wheel].x, -0.56, car.wheel_mounts[wheel].z + 0.04)
		emitter.direction = Vector3(0.0, 1.0, 0.35)
		emitter.spread = 28.0
		emitter.initial_velocity_min = 0.4
		emitter.initial_velocity_max = 1.6
		emitter.scale_amount_min = 0.7
		emitter.scale_amount_max = 1.5
		wheel_smoke.append(emitter)
	exhaust_smoke = _make_smoke_emitter(12, 0.95, _smoke_mesh)
	exhaust_smoke.position = _exhaust_at
	if engine_smoke != null:
		var wear: float = car.damage_smoke
		engine_smoke.emitting = wear > 0.02
		if engine_smoke.emitting:
			engine_smoke.color = Color(0.58, 0.58, 0.6, 0.22 + wear * 0.34)
			engine_smoke.initial_velocity_max = 0.5 + wear * 1.9
			engine_smoke.scale_amount_max = 1.2 + wear * 1.2
	exhaust_smoke.direction = Vector3(0.0, 0.35, 1.0)
	exhaust_smoke.spread = 14.0
	exhaust_smoke.initial_velocity_min = 0.25
	exhaust_smoke.initial_velocity_max = 0.7
	exhaust_smoke.scale_amount_min = 0.4
	exhaust_smoke.scale_amount_max = 0.9
	exhaust_smoke.color = EXHAUST_PUFF
	exhaust_smoke.emitting = true
	engine_smoke = _make_smoke_emitter(16, 1.4, _smoke_mesh)
	engine_smoke.position = Vector3(0.0, 0.68, -1.20)
	engine_smoke.direction = Vector3(0.0, 1.0, 0.18)
	engine_smoke.spread = 20.0
	engine_smoke.initial_velocity_min = 0.35
	engine_smoke.initial_velocity_max = 1.1
	engine_smoke.scale_amount_min = 0.7
	engine_smoke.scale_amount_max = 1.6
	engine_smoke.color = Color(0.6, 0.6, 0.62, 0.4)
	engine_smoke.emitting = false
	flame_outer = _make_flame_emitter(22, 0.24, 0.42, FLAME_OUTER)
	flame_outer.position = _exhaust_at + Vector3(0.0, 0.0, 0.06)
	flame_core = _make_flame_emitter(14, 0.16, 0.24, FLAME_CORE)
	flame_core.position = _exhaust_at + Vector3(0.0, 0.0, 0.08)
	boost_light = OmniLight3D.new()
	boost_light.position = _exhaust_at + Vector3(0.0, 0.05, 0.18)
	boost_light.light_color = Color(1.0, 0.56, 0.22)
	boost_light.omni_range = 5.5
	boost_light.light_energy = 0.0
	boost_light.shadow_enabled = false
	add_child(boost_light)


func _resolve_exhaust() -> Vector3:
	var model: Node = car.get_node_or_null("Model") if car != null else null
	if model != null:
		var style: Variant = model.get("body_style")
		if style != null:
			var index: int = clampi(int(style), 0, EXHAUST_LOCAL.size() - 1)
			return EXHAUST_LOCAL[index]
	return EXHAUST_LOCAL[0]


func _make_smoke_mesh() -> SphereMesh:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 0.16
	mesh.height = 0.32
	mesh.radial_segments = 5
	mesh.rings = 3
	mesh.material = material
	return mesh


func _make_flame_mesh() -> QuadMesh:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh: QuadMesh = QuadMesh.new()
	mesh.size = Vector2(0.34, 0.34)
	mesh.material = material
	return mesh


func _make_smoke_emitter(amount: int, lifetime: float, mesh: Mesh) -> CPUParticles3D:
	var emitter: CPUParticles3D = CPUParticles3D.new()
	emitter.emitting = false
	emitter.amount = amount
	emitter.lifetime = lifetime
	emitter.local_coords = false
	emitter.mesh = mesh
	emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	emitter.emission_sphere_radius = 0.14
	emitter.gravity = Vector3(0.0, 0.85, 0.0)
	emitter.damping_min = 0.8
	emitter.damping_max = 1.8
	emitter.angular_velocity_min = -35.0
	emitter.angular_velocity_max = 35.0
	emitter.angle_min = -180.0
	emitter.angle_max = 180.0
	emitter.color = TYRE_SMOKE
	var grow: Curve = Curve.new()
	grow.add_point(Vector2(0.0, 0.55))
	grow.add_point(Vector2(1.0, 1.7))
	emitter.scale_amount_curve = grow
	var fade: Gradient = Gradient.new()
	fade.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	fade.add_point(0.18, Color(1.0, 1.0, 1.0, 1.0))
	fade.set_color(fade.get_point_count() - 1, Color(1.0, 1.0, 1.0, 0.0))
	emitter.color_ramp = fade
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(emitter)
	return emitter


func _make_flame_emitter(amount: int, lifetime: float, size: float, color: Color) -> CPUParticles3D:
	var emitter: CPUParticles3D = CPUParticles3D.new()
	emitter.emitting = false
	emitter.amount = amount
	emitter.lifetime = lifetime
	emitter.local_coords = true
	emitter.mesh = _flame_mesh
	emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	emitter.emission_sphere_radius = 0.04
	emitter.direction = Vector3(0.0, 0.0, 1.0)
	emitter.spread = 12.0
	emitter.initial_velocity_min = 5.5
	emitter.initial_velocity_max = 10.5
	emitter.gravity = Vector3(0.0, 0.7, 0.0)
	emitter.damping_min = 2.0
	emitter.damping_max = 4.0
	emitter.scale_amount_min = size * 0.75
	emitter.scale_amount_max = size * 1.25
	emitter.color = color
	var shrink: Curve = Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.25))
	emitter.scale_amount_curve = shrink
	var fade: Gradient = Gradient.new()
	fade.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	emitter.color_ramp = fade
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(emitter)
	return emitter


func _process(delta: float) -> void:
	if car == null or not is_instance_valid(car) or get_tree().paused:
		return
	_clock += delta
	_update_wheel_smoke()
	_update_exhaust(delta)
	_update_boost()


func _update_wheel_smoke() -> void:
	var speed: float = car.linear_velocity.length()
	var skid: float = car.skid_level
	var wheelspin: float = 0.0
	var forward: float = absf(car.forward_speed())
	if car.grounded_count > 0 and car.throttle_pedal > 0.55 and forward < 10.0:
		wheelspin = clampf((car.throttle_pedal - 0.55) * 2.2, 0.0, 1.0) * clampf(1.0 - forward / 10.0, 0.0, 1.0)
		if car.boost_active:
			wheelspin = maxf(wheelspin, 0.7 * clampf(1.0 - forward / 22.0, 0.35, 1.0))
	smoke_level = clampf(maxf(skid if speed > 2.0 else 0.0, wheelspin), 0.0, 1.0)
	var active: bool = smoke_level > 0.14 and car.grounded_count > 0
	for i: int in range(wheel_smoke.size()):
		var emitter: CPUParticles3D = wheel_smoke[i]
		var wheel_index: int = REAR_WHEELS[i]
		var grounded: bool = car.wheel_grounded[wheel_index]
		emitter.emitting = active and grounded
		if emitter.emitting:
			emitter.initial_velocity_max = 1.0 + smoke_level * 2.6
			emitter.scale_amount_max = 0.9 + smoke_level * 1.1
			emitter.color = Color(TYRE_SMOKE.r, TYRE_SMOKE.g, TYRE_SMOKE.b, 0.28 + smoke_level * 0.34)


func _update_exhaust(_delta: float) -> void:
	if exhaust_smoke == null:
		return
	var load: float = car.engine_load
	var boosting: bool = car.boost_active
	exhaust_smoke.emitting = not boosting
	if exhaust_smoke.emitting:
		exhaust_smoke.initial_velocity_max = 0.45 + load * 1.5
		exhaust_smoke.scale_amount_max = 0.75 + load * 0.8
		exhaust_smoke.color = Color(EXHAUST_PUFF.r, EXHAUST_PUFF.g, EXHAUST_PUFF.b, 0.2 + load * 0.2)
	exhaust_smoke.position = _exhaust_at


func _update_boost() -> void:
	var boosting: bool = car.boost_active
	if flame_outer != null:
		flame_outer.emitting = boosting
	if flame_core != null:
		flame_core.emitting = boosting
	if boost_light != null:
		var flicker: float = 0.82 + 0.18 * sin(_clock * 43.0)
		boost_light.light_energy = (3.2 * flicker) if boosting else 0.0
		boost_light.visible = boosting


## True while the nitro flames are firing (used by the headless checks).
func boost_fx_active() -> bool:
	return flame_outer != null and flame_outer.emitting


## True while the rear tyre smoke is active.
func smoke_fx_active() -> bool:
	for emitter: CPUParticles3D in wheel_smoke:
		if emitter.emitting:
			return true
	return false
