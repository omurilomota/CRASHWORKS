class_name ImpactDirector
extends Node3D
## Pooled presentation effects. All nodes are allocated in setup(); impact and
## explosion callbacks only change transforms, amounts and material uniforms.

const ThemeFactory = preload("res://scripts/theme_factory.gd")

var world_ref: Node
var spark_pools: Dictionary = {}
var smoke_pool: Array[CPUParticles3D] = []
var dust_pool: Array[CPUParticles3D] = []
var ring_pool: Array[MeshInstance3D] = []
var skid_pool: Array[MeshInstance3D] = []
var skid_expiry: PackedFloat32Array = PackedFloat32Array()
var spark_cursor: Dictionary = {"high": 0, "medium": 0, "low": 0}
var smoke_cursor: int = 0
var dust_cursor: int = 0
var ring_cursor: int = 0
var skid_cursor: int = 0
var skid_cooldown: float = 0.0
var clock: float = 0.0
var trauma: float = 0.0
var fov_offset: float = 0.0
var last_normal: Vector3 = Vector3.UP
var reduced_motion: bool = false
var letterbox_enabled: bool = false
var canvas: CanvasLayer
var flash_rect: ColorRect
var vignette_rect: ColorRect
var letterbox_rect: ColorRect
var slowmo_rect: ColorRect
var flash_material: ShaderMaterial
var vignette_material: ShaderMaterial
var letterbox_material: ShaderMaterial
var slowmo_material: ShaderMaterial
var flash_strength: float = 0.0
var vignette_strength: float = 0.0
var letterbox_strength: float = 0.0
var slowmo_strength: float = 0.0


func setup(p_world: Node) -> void:
	world_ref = p_world
	name = "ImpactDirector"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_build_particle_pools()
	_build_quad_pools()
	_build_canvas_effects()
	skid_expiry.resize(64)
	skid_expiry.fill(0.0)


func _particle_material(color_value: Color, emission: float = 1.0) -> StandardMaterial3D:
	return ThemeFactory.unshaded_material(color_value, emission)


func _make_particle(parent_name: String, node_name: String, amount: int, lifetime: float, color_value: Color, size_value: float, gravity: Vector3) -> CPUParticles3D:
	var particles: CPUParticles3D = CPUParticles3D.new()
	particles.name = node_name
	particles.amount = amount
	particles.lifetime = lifetime
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.emitting = false
	particles.local_coords = false
	particles.direction = Vector3.UP
	particles.spread = 180.0
	particles.gravity = gravity
	particles.initial_velocity_min = 2.0
	particles.initial_velocity_max = 5.0
	particles.scale_amount_min = size_value * 0.65
	particles.scale_amount_max = size_value
	particles.color = color_value
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = size_value
	mesh.height = size_value * 2.0
	mesh.radial_segments = 6
	mesh.rings = 3
	particles.mesh = mesh
	particles.material_override = _particle_material(color_value, 1.2)
	add_child(particles)
	particles.set_meta("pool", parent_name)
	particles.set_meta("max_amount", amount)
	particles.set_meta("expires", 0.0)
	return particles


func _build_particle_pools() -> void:
	var definitions: Dictionary = {
		"high": [6, 24, 0.48, ThemeFactory.AMBER, 0.045],
		"medium": [4, 12, 0.44, ThemeFactory.AMBER, 0.04],
		"low": [3, 8, 0.40, ThemeFactory.AMBER, 0.035],
	}
	for tier: String in ["high", "medium", "low"]:
		var definition: Array = definitions[tier]
		var pool: Array[CPUParticles3D] = []
		for i: int in range(int(definition[0])):
			pool.append(_make_particle(tier, "Sparks_%s_%d" % [tier, i], int(definition[1]), float(definition[2]), definition[3], float(definition[4]), Vector3(0.0, -9.81, 0.0)))
		spark_pools[tier] = pool
	for i: int in range(4):
		smoke_pool.append(_make_particle("smoke", "Smoke_%d" % i, 10, 1.4, Color(0.35, 0.38, 0.42, 0.45), 0.12, Vector3(0.0, 0.35, 0.0)))
		dust_pool.append(_make_particle("dust", "Dust_%d" % i, 8, 0.9, Color(0.65, 0.7, 0.75, 0.35), 0.075, Vector3(0.0, -0.4, 0.0)))


func _quad_material(color_value: Color, additive: bool = false) -> StandardMaterial3D:
	var material: StandardMaterial3D = ThemeFactory.unshaded_material(color_value, 0.8)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = true
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if additive:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return material


func _make_quad_pool(count: int, prefix: String, size_value: Vector2, color_value: Color) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	for i: int in range(count):
		var quad: QuadMesh = QuadMesh.new()
		quad.size = size_value
		var instance: MeshInstance3D = MeshInstance3D.new()
		instance.name = "%s_%d" % [prefix, i]
		instance.mesh = quad
		instance.material_override = _quad_material(color_value, prefix == "Ring")
		instance.visible = false
		add_child(instance)
		result.append(instance)
	return result


func _build_quad_pools() -> void:
	ring_pool = _make_quad_pool(4, "Ring", Vector2(1.0, 1.0), ThemeFactory.AMBER)
	skid_pool = _make_quad_pool(64, "Skid", Vector2(0.18, 0.72), Color(0.015, 0.018, 0.022, 0.62))


func _canvas_shader() -> Shader:
	var shader: Shader = Shader.new()
	shader.code = """
shader_type canvas_item;
uniform vec4 tint : source_color = vec4(1.0);
uniform float strength = 0.0;
uniform int mode = 0;
void fragment() {
	float alpha = 0.0;
	if (mode == 0) {
		alpha = strength;
	} else if (mode == 1) {
		float d = distance(UV, vec2(0.5));
		alpha = smoothstep(0.22, 0.72, d) * strength;
	} else if (mode == 2) {
		float bar = clamp(step(UV.y, 0.12) + step(0.88, UV.y), 0.0, 1.0);
		alpha = bar * strength;
	} else {
		alpha = strength * 0.16;
	}
	COLOR = vec4(tint.rgb, alpha * tint.a);
}
"""
	return shader


func _make_canvas_effect(node_name: String, mode: int, color_value: Color) -> Dictionary:
	var rect: ColorRect = ColorRect.new()
	rect.name = node_name
	rect.color = Color.WHITE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.visible = false
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _canvas_shader()
	material.set_shader_parameter("mode", mode)
	material.set_shader_parameter("tint", color_value)
	material.set_shader_parameter("strength", 0.0)
	rect.material = material
	canvas.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return {"rect": rect, "material": material}


func _build_canvas_effects() -> void:
	canvas = CanvasLayer.new()
	canvas.name = "ImpactCanvas"
	canvas.layer = 15
	add_child(canvas)
	var flash: Dictionary = _make_canvas_effect("Flash", 0, ThemeFactory.AMBER)
	flash_rect = flash["rect"] as ColorRect
	flash_material = flash["material"] as ShaderMaterial
	var vignette: Dictionary = _make_canvas_effect("Vignette", 1, ThemeFactory.HAZARD)
	vignette_rect = vignette["rect"] as ColorRect
	vignette_material = vignette["material"] as ShaderMaterial
	var letterbox: Dictionary = _make_canvas_effect("Letterbox", 2, ThemeFactory.BLACK)
	letterbox_rect = letterbox["rect"] as ColorRect
	letterbox_material = letterbox["material"] as ShaderMaterial
	var slowmo: Dictionary = _make_canvas_effect("SlowmoTint", 3, ThemeFactory.CYAN)
	slowmo_rect = slowmo["rect"] as ColorRect
	slowmo_material = slowmo["material"] as ShaderMaterial


func _tier() -> String:
	if world_ref != null and is_instance_valid(world_ref):
		return str(world_ref.get("quality"))
	return "high"


func _fire_particle(particles: CPUParticles3D, at: Vector3, direction: Vector3, count: int, speed_value: float) -> void:
	if particles == null or not is_instance_valid(particles):
		return
	particles.position = at
	particles.direction = direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	var maximum: int = int(particles.get_meta("max_amount", 1))
	particles.amount = clampi(count, 1, maximum)
	particles.initial_velocity_min = maxf(0.5, speed_value * 0.08)
	particles.initial_velocity_max = maxf(1.0, speed_value * 0.16)
	particles.emitting = true
	particles.restart()
	particles.emitting = true
	particles.set_meta("expires", clock + particles.lifetime + 0.15)


func _fire_from_pool(pool: Array, cursor_name: String, at: Vector3, direction: Vector3, count: int, speed_value: float) -> void:
	if pool.is_empty():
		return
	var cursor: int = 0
	if cursor_name == "smoke":
		cursor = smoke_cursor % pool.size()
		smoke_cursor = (smoke_cursor + 1) % pool.size()
	elif cursor_name == "dust":
		cursor = dust_cursor % pool.size()
		dust_cursor = (dust_cursor + 1) % pool.size()
	else:
		cursor = int(spark_cursor.get(cursor_name, 0)) % pool.size()
		spark_cursor[cursor_name] = (cursor + 1) % pool.size()
	var particles: CPUParticles3D = pool[cursor] as CPUParticles3D
	_fire_particle(particles, at, direction, count, speed_value)


func _fire_ring(at: Vector3, color_value: Color, radius: float) -> void:
	if ring_pool.is_empty():
		return
	var ring: MeshInstance3D = ring_pool[ring_cursor % ring_pool.size()]
	ring_cursor = (ring_cursor + 1) % ring_pool.size()
	ring.visible = true
	ring.global_position = at + Vector3(0.0, 0.08, 0.0)
	ring.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	ring.scale = Vector3.ONE * 0.25
	var material: StandardMaterial3D = ring.material_override as StandardMaterial3D
	if material != null:
		material.albedo_color = Color(color_value, 0.72)
	ring.set_meta("age", 0.0)
	ring.set_meta("radius", radius)


func on_impact(point: Vector3, normal: Vector3, impulse: float, speed: float, kind: String = "metal") -> void:
	last_normal = normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	var strength: float = clampf(impulse / 900.0, 0.0, 1.0)
	trauma = minf(1.0, trauma + clampf(impulse / 1400.0, 0.08, 0.8))
	fov_offset = minf(12.0, fov_offset + clampf(impulse / 180.0, 0.0, 12.0))
	flash_strength = maxf(flash_strength, strength * 0.22)
	vignette_strength = maxf(vignette_strength, strength * 0.35)
	letterbox_strength = maxf(letterbox_strength, strength * 0.65)
	var tier: String = _tier()
	if tier not in spark_pools:
		tier = "high"
	var pool: Array = spark_pools[tier]
	var maximum: int = 24 if tier == "high" else (12 if tier == "medium" else 8)
	var count: int = clampi(4 + int(impulse / 180.0), 4, maximum)
	_fire_from_pool(pool, tier, point, last_normal, count, speed)
	_fire_from_pool(dust_pool, "dust", point, Vector3.UP, 4 + int(strength * 4.0), speed * 0.5)
	_fire_ring(point, ThemeFactory.AMBER if kind != "concrete" else ThemeFactory.STEEL, 1.0 + strength * 2.0)
	var sound_id: String = "crunch_a"
	if kind == "glass":
		sound_id = "glass"
	elif kind == "bricks":
		sound_id = "brick_crumble"
	elif kind == "metal":
		sound_id = "crunch_" + ("a" if int(point.x * 10.0) % 3 == 0 else ("b" if int(point.z * 10.0) % 3 == 0 else "c"))
	AudioManager.play_sfx(sound_id, lerpf(-10.0, -2.0, strength), clampf(0.75 + speed / 55.0, 0.65, 1.65))


func on_part_break(part: Node, point: Vector3) -> void:
	if part == null:
		return
	on_impact(point, Vector3.UP, 220.0, 12.0, "metal")


func on_eject(point: Vector3) -> void:
	_fire_from_pool(dust_pool, "dust", point, Vector3.UP, 10, 10.0)
	_fire_ring(point, ThemeFactory.CYAN, 2.0)
	AudioManager.play_sfx("eject_whoosh", -3.0, 1.0)
	trauma = minf(1.0, trauma + 0.3)


func on_explosion(point: Vector3, radius: float) -> void:
	var pool: Array = spark_pools["high"]
	_fire_from_pool(pool, "high", point, Vector3.UP, 24, 24.0)
	_fire_from_pool(smoke_pool, "smoke", point + Vector3(0.0, 0.5, 0.0), Vector3.UP, 10, 5.0)
	_fire_ring(point, ThemeFactory.HAZARD, radius)
	flash_strength = 0.85 if not reduced_motion else 0.0
	vignette_strength = 0.8 if not reduced_motion else 0.0
	letterbox_strength = 0.9
	trauma = minf(1.0, trauma + 0.85)
	AudioManager.play_sfx("explosion_boost", -1.0, 0.85)


func on_launch(speed: float) -> void:
	_fire_from_pool(dust_pool, "dust", Vector3(0.0, 0.15, 10.0), Vector3.UP, 8, speed)
	AudioManager.play_sfx("whoosh", -4.0, clampf(0.8 + speed / 60.0, 0.7, 1.5))


func on_rest() -> void:
	trauma = 0.0
	fov_offset = 0.0
	flash_strength = 0.0
	vignette_strength = 0.0
	letterbox_strength = 0.0 if not letterbox_enabled else 0.65
	slowmo_strength = 0.0


func on_skid(point: Vector3, forward: Vector3, slip: float) -> void:
	if skid_pool.is_empty() or slip < 2.2 or skid_cooldown > 0.0:
		return
	var mark_index: int = skid_cursor % skid_pool.size()
	var mark: MeshInstance3D = skid_pool[mark_index]
	skid_cursor = (skid_cursor + 1) % skid_pool.size()
	mark.visible = true
	mark.global_position = point + Vector3(0.0, 0.035, 0.0)
	var direction: Vector3 = forward.normalized() if forward.length_squared() > 0.001 else Vector3.FORWARD
	var up_axis: Vector3 = Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	mark.look_at(mark.global_position + direction, up_axis)
	mark.rotate_object_local(Vector3.RIGHT, -PI * 0.5)
	mark.set_meta("age", 0.0)
	skid_expiry[mark_index] = clock + 6.0
	skid_cooldown = 0.075


func update_vehicle(vehicle: Node, delta: float) -> void:
	skid_cooldown = maxf(0.0, skid_cooldown - delta)
	if vehicle == null or not is_instance_valid(vehicle):
		return
	var chassis: RigidBody3D = vehicle.get("chassis") as RigidBody3D
	if chassis == null or not is_instance_valid(chassis) or chassis.freeze:
		return
	var forward: Vector3 = (chassis.global_transform.basis * Vector3.FORWARD).normalized()
	var velocity: Vector3 = chassis.linear_velocity
	var lateral: float = absf(velocity.dot(forward.cross(Vector3.UP).normalized()))
	if lateral > 2.2 and velocity.length() > 4.0:
		on_skid(chassis.global_position + Vector3(0.0, -0.8, 0.0), forward, lateral)
	var damage_ratio: float = float(vehicle.get("damage_accum")) / maxf(chassis.mass, 1.0)
	if damage_ratio > 0.6 and int(clock * 8.0) % 2 == 0:
		_fire_from_pool(smoke_pool, "smoke", chassis.global_position + Vector3(0.0, 0.5, 0.0), Vector3.UP, 4, 2.0)


func get_shake_offset() -> Vector3:
	if reduced_motion or trauma <= 0.001:
		return Vector3.ZERO
	var shake: float = trauma * trauma
	var directional: Vector3 = last_normal * sin(clock * 31.0) * shake * 0.12
	var noise: Vector3 = Vector3(sin(clock * 47.0), sin(clock * 39.0 + 1.7), sin(clock * 53.0 + 3.1)) * shake * 0.055
	return directional + noise


func get_fov_offset() -> float:
	return fov_offset


func set_reduced_motion(value: bool) -> void:
	reduced_motion = value
	if value:
		trauma = 0.0
		flash_strength = 0.0
		vignette_strength = 0.0


func set_letterbox(value: bool) -> void:
	letterbox_enabled = value
	letterbox_strength = 0.65 if value else 0.0


func set_slowmo_visual(value: bool) -> void:
	slowmo_strength = 0.6 if value else 0.0


func reset() -> void:
	for pool_value: Variant in spark_pools.values():
		var pool: Array = pool_value
		for particles: CPUParticles3D in pool:
			particles.emitting = false
	for particles: CPUParticles3D in smoke_pool:
		particles.emitting = false
	for particles: CPUParticles3D in dust_pool:
		particles.emitting = false
	for ring: MeshInstance3D in ring_pool:
		ring.visible = false
	for mark: MeshInstance3D in skid_pool:
		mark.visible = false
	skid_expiry.fill(0.0)
	trauma = 0.0
	fov_offset = 0.0
	flash_strength = 0.0
	vignette_strength = 0.0
	slowmo_strength = 0.0
	letterbox_strength = 0.65 if letterbox_enabled else 0.0


func _process(delta: float) -> void:
	clock += delta
	trauma = maxf(0.0, trauma - delta * 2.5)
	fov_offset *= exp(-delta * 5.0)
	flash_strength = maxf(0.0, flash_strength - delta * 4.5)
	vignette_strength = maxf(0.0, vignette_strength - delta * 2.2)
	letterbox_strength = maxf(0.0, letterbox_strength - delta * 1.8) if not letterbox_enabled else 0.65
	slowmo_strength = maxf(0.0, slowmo_strength - delta * 1.5)
	for pool_value: Variant in spark_pools.values():
		var pool: Array = pool_value
		for particles: CPUParticles3D in pool:
			if particles.emitting and clock >= float(particles.get_meta("expires", 0.0)):
				particles.emitting = false
	for particles: CPUParticles3D in smoke_pool:
		if particles.emitting and clock >= float(particles.get_meta("expires", 0.0)):
			particles.emitting = false
	for particles: CPUParticles3D in dust_pool:
		if particles.emitting and clock >= float(particles.get_meta("expires", 0.0)):
			particles.emitting = false
	for ring: MeshInstance3D in ring_pool:
		if not ring.visible:
			continue
		var age: float = float(ring.get_meta("age", 0.0)) + delta
		ring.set_meta("age", age)
		var radius: float = float(ring.get_meta("radius", 1.0))
		ring.scale = Vector3.ONE * (0.25 + age * radius * 2.0)
		var material: StandardMaterial3D = ring.material_override as StandardMaterial3D
		if material != null:
			var ring_color: Color = material.albedo_color
			ring_color.a = clampf(0.72 * (1.0 - age / 0.55), 0.0, 0.72)
			material.albedo_color = ring_color
		if age > 0.55:
			ring.visible = false
	for i: int in range(skid_pool.size()):
		var mark: MeshInstance3D = skid_pool[i]
		if not mark.visible:
			continue
		var age: float = float(mark.get_meta("age", 0.0)) + delta
		mark.set_meta("age", age)
		var material: StandardMaterial3D = mark.material_override as StandardMaterial3D
		if material != null:
			var skid_color: Color = material.albedo_color
			skid_color.a = clampf(0.62 * (1.0 - age / 6.0), 0.0, 0.62)
			material.albedo_color = skid_color
		if age >= 6.0:
			mark.visible = false
	_update_canvas_effect(flash_rect, flash_material, flash_strength)
	_update_canvas_effect(vignette_rect, vignette_material, vignette_strength)
	_update_canvas_effect(letterbox_rect, letterbox_material, letterbox_strength)
	_update_canvas_effect(slowmo_rect, slowmo_material, slowmo_strength)


func _update_canvas_effect(rect: ColorRect, material: ShaderMaterial, strength: float) -> void:
	if rect == null or material == null:
		return
	rect.visible = strength > 0.001
	material.set_shader_parameter("strength", strength)
