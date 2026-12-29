class_name DriveFX
extends Node3D
## Pooled wheel dust, tyre smoke, water splashes and skid marks.

const SKID_COUNT: int = 64
const DUST_DIRT: Color = Color(0.78, 0.66, 0.48, 0.42)
const DUST_GRASS: Color = Color(0.62, 0.69, 0.47, 0.36)
const SMOKE_ASPHALT: Color = Color(0.74, 0.75, 0.78, 0.38)
const SPLASH: Color = Color(0.8, 0.92, 0.96, 0.8)
const SNOW_SPRAY: Color = Color(0.93, 0.96, 1.0, 0.66)

var car: DriveCar
var world: DriveWorld
var dust_emitters: Array[CPUParticles3D] = []
var splash_emitter: CPUParticles3D
var burst_emitter: CPUParticles3D
var skid_quads: Array[MeshInstance3D] = []
var skid_index: int = 0
var skid_timer: float = 0.0
var _puddle_was_active: bool = false
var _rear_indices: Array[int] = [2, 3]
var _last_dust_color: Color = DUST_DIRT
var _particle_mesh: SphereMesh
var _particle_material: StandardMaterial3D


func setup(p_car: DriveCar, p_world: DriveWorld) -> void:
	car = p_car
	world = p_world
	_particle_material = StandardMaterial3D.new()
	_particle_material.vertex_color_use_as_albedo = true
	_particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_particle_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_particle_mesh = SphereMesh.new()
	_particle_mesh.radius = 0.17
	_particle_mesh.height = 0.34
	_particle_mesh.radial_segments = 5
	_particle_mesh.rings = 3
	_particle_mesh.material = _particle_material
	for i: int in range(2):
		var emitter: CPUParticles3D = _make_emitter(16, 0.85, 0.6, 1.9, 26.0)
		dust_emitters.append(emitter)
	splash_emitter = _make_emitter(14, 0.5, 1.6, 3.2, 38.0)
	splash_emitter.gravity = Vector3(0.0, -7.5, 0.0)
	splash_emitter.color = SPLASH
	burst_emitter = _make_emitter(18, 1.1, 0.8, 3.4, 70.0)
	burst_emitter.one_shot = true
	burst_emitter.explosiveness = 0.92
	burst_emitter.emitting = false
	burst_emitter.color = Color(0.86, 0.82, 0.72, 0.55)
	_make_skids()


func _make_emitter(amount: int, lifetime: float, velocity_min: float, velocity_max: float, spread: float) -> CPUParticles3D:
	var emitter: CPUParticles3D = CPUParticles3D.new()
	emitter.emitting = false
	emitter.amount = amount
	emitter.lifetime = lifetime
	emitter.local_coords = false
	emitter.mesh = _particle_mesh
	emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	emitter.emission_sphere_radius = 0.16
	emitter.direction = Vector3(0.0, 1.0, 0.0)
	emitter.spread = spread
	emitter.initial_velocity_min = velocity_min
	emitter.initial_velocity_max = velocity_max
	emitter.gravity = Vector3(0.0, 0.9, 0.0)
	emitter.scale_amount_min = 0.7
	emitter.scale_amount_max = 1.5
	emitter.angular_velocity_min = -40.0
	emitter.angular_velocity_max = 40.0
	emitter.color = DUST_DIRT
	var ramp: Gradient = Gradient.new()
	ramp.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	ramp.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	emitter.color_ramp = ramp
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(emitter)
	return emitter


func _make_skids() -> void:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.27, 0.8)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(0.09, 0.09, 0.1, 0.55)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = material
	for i: int in range(SKID_COUNT):
		var instance: MeshInstance3D = MeshInstance3D.new()
		instance.mesh = quad
		instance.visible = false
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		skid_quads.append(instance)


func burst(world_position: Vector3, color: Color = Color(0.86, 0.82, 0.72, 0.55)) -> void:
	if burst_emitter == null:
		return
	burst_emitter.color = color
	burst_emitter.global_position = world_position
	burst_emitter.restart()
	burst_emitter.emitting = true


func _process(delta: float) -> void:
	if car == null or not is_instance_valid(car):
		return
	if get_tree().paused:
		return
	_update_dust(delta)
	_update_skids(delta)


func _rear_contact(index: int) -> Dictionary:
	var up_car: Vector3 = car.global_transform.basis.y
	if not car.wheel_grounded[index]:
		return {"hit": false}
	var mount: Vector3 = car.global_transform * car.wheel_mounts[index]
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(mount, mount - up_car * 1.1, 1)
	query.exclude = [car.get_rid()]
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return {"hit": false}
	return {"hit": true, "position": hit["position"] as Vector3, "normal": hit["normal"] as Vector3, "collider": hit["collider"]}


func _update_dust(_delta: float) -> void:
	var speed: float = car.linear_velocity.length()
	var skid: float = car.skid_level
	var puddle_active: bool = false
	var surface: String = car.wheel_surface[2] if car.grounded_count > 0 else "asphalt"
	for i: int in range(_rear_indices.size()):
		var wheel_index: int = _rear_indices[i]
		var grounded: bool = car.wheel_grounded[wheel_index]
		var emitter: CPUParticles3D = dust_emitters[i]
		if not grounded:
			emitter.emitting = false
			continue
		var wheel_surface: String = car.wheel_surface[wheel_index]
		if wheel_surface == "puddle" or wheel_surface == "asphalt_wet":
			puddle_active = true
		var offroad: bool = wheel_surface == "dirt" or wheel_surface == "grass" or wheel_surface == "mud"
		var intensity: float = 0.0
		var color: Color = DUST_DIRT
		if offroad and speed > 3.5:
			intensity = clampf(speed / 22.0, 0.2, 1.0)
			color = DUST_DIRT if wheel_surface != "grass" else DUST_GRASS
		if wheel_surface == "snow" and speed > 2.5:
			intensity = maxf(intensity, clampf(speed / 20.0, 0.25, 0.85))
			color = SNOW_SPRAY
		if skid > 0.35 and speed > 2.0:
			intensity = maxf(intensity, skid)
			color = SMOKE_ASPHALT if wheel_surface == "asphalt" else Color(0.72, 0.64, 0.5, 0.42)
		emitter.emitting = intensity > 0.12
		if emitter.emitting:
			emitter.global_position = car.global_position + car.global_transform.basis.y * -0.5 + car.global_transform.basis.z * 1.3
			emitter.color = color
			emitter.initial_velocity_max = 1.2 + intensity * 2.2
			emitter.scale_amount_max = 0.9 + intensity * 0.9
	if puddle_active and speed > 2.5:
		if splash_emitter != null and not splash_emitter.emitting:
			splash_emitter.global_position = car.global_position + Vector3(0.0, -0.35, 0.0) - car.global_transform.basis.z * 1.1
			splash_emitter.emitting = true
	elif splash_emitter != null:
		splash_emitter.emitting = false
	_puddle_was_active = puddle_active
	_last_dust_color = DUST_DIRT if surface == "dirt" else DUST_GRASS


func _update_skids(delta: float) -> void:
	skid_timer -= delta
	if skid_timer > 0.0:
		return
	skid_timer = 0.028
	var skid: float = car.skid_level
	if skid < 0.42 or car.linear_velocity.length() < 2.2:
		return
	var fwd: Vector3 = -car.global_transform.basis.z
	var yaw: float = atan2(fwd.x, fwd.z)
	for wheel_index: int in _rear_indices:
		var contact: Dictionary = _rear_contact(wheel_index)
		if not bool(contact.get("hit", false)):
			continue
		var pos: Vector3 = contact["position"] as Vector3
		var instance: MeshInstance3D = skid_quads[skid_index]
		skid_index = (skid_index + 1) % skid_quads.size()
		instance.visible = true
		instance.global_position = pos + Vector3(0.0, 0.035, 0.0)
		instance.rotation = Vector3(-PI * 0.5, yaw, 0.0)
