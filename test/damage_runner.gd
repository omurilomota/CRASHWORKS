extends Node3D
## Headless checks for progressive damage: impact thresholds, parts falling
## off with debris, handling penalties, repair, R-reset and the HUD indicator.
## Prints DAMAGE_FAILURES=N and exits non-zero on failure.

const CarScene: PackedScene = preload("res://scenes/car.tscn")
const SPAWN: Vector3 = Vector3(0.0, 0.9, 0.0)
var all_parts: Array[String] = []
const NEUTRAL_EPS: float = 0.000001

var failures: int = 0
var car: DriveCar
var model: CarModel
var damage: DriveDamage
var ground: StaticBody3D
var main: Node
var healthy_speed: float = 0.0
var capture_path: String = ""
var capture_index: int = 0


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture_path = arg.substr(10)
	_build_ground()
	car = CarScene.instantiate() as DriveCar
	add_child(car)
	model = car.get_node("Model") as CarModel
	damage = DriveDamage.new()
	add_child(damage)
	damage.setup(car)
	all_parts = model.part_ids()
	car.reset_to(Transform3D(Basis.IDENTITY, SPAWN))
	await get_tree().physics_frame
	await _run()
	print("DAMAGE_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _build_ground() -> void:
	ground = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 4000.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position = Vector3(0.0, -0.5, -1000.0)
	ground.set_meta("surface", "asphalt")
	ground.set_meta("kind", "ground")
	add_child(ground)


func _frames(count: int) -> void:
	for i: int in range(count):
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	var frames: int = int(round(seconds * Engine.physics_ticks_per_second))
	for i: int in range(frames):
		await get_tree().physics_frame


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _idle() -> void:
	car.drive_input = 0.0
	car.brake_input = 0.0
	car.steer_input = 0.0
	car.handbrake = false


func _yaw() -> float:
	var forward: Vector3 = -car.global_transform.basis.z
	return atan2(forward.x, -forward.z)


func _neutral() -> bool:
	return is_equal_approx(car.damage_power_scale, 1.0) and is_equal_approx(car.damage_grip_scale, 1.0) and is_equal_approx(car.damage_front_grip, 1.0) and absf(car.damage_steer_pull) < NEUTRAL_EPS and is_equal_approx(car.damage_speed_cap, 1.0)


func _debris_nodes() -> Array[Node]:
	var nodes: Array[Node] = []
	for child: Node in damage.get_children():
		if child is RigidBody3D:
			nodes.append(child)
	return nodes


func _drive_from_spawn(seconds: float) -> float:
	_idle()
	car.reset_to(Transform3D(Basis.IDENTITY, SPAWN))
	await _wait(0.6)
	car.drive_input = 1.0
	await _wait(seconds)
	var speed: float = car.speed_kmh()
	_idle()
	return speed


func _hit(strength: float) -> void:
	await _hit_at(strength, Vector3(0.0, 0.2, -2.0))


func _hit_at(strength: float, offset: Vector3) -> void:
	await _wait(DriveDamage.HIT_COOLDOWN + 0.05)
	damage.apply_hit(strength, car.global_position + offset, "solid")


func _hull_covers(point: Vector3) -> bool:
	for child: Node in car.get_children():
		if not (child is CollisionShape3D):
			continue
		var node: CollisionShape3D = child as CollisionShape3D
		if node.shape is BoxShape3D and not node.disabled:
			var local: Vector3 = node.global_transform.affine_inverse() * point
			var half: Vector3 = (node.shape as BoxShape3D).size * 0.5
			if absf(local.x) <= half.x and absf(local.y) <= half.y and absf(local.z) <= half.z:
				return true
	return false


func _check_collision_hull() -> void:
	var shapes: int = 0
	for child: Node in car.get_children():
		if child is CollisionShape3D and (child as CollisionShape3D).shape != null:
			shapes += 1
	var body: MeshInstance3D = model.get_node_or_null("Body") as MeshInstance3D
	var top: float = 0.7
	if body != null and body.mesh != null:
		top = (body.transform * body.mesh.get_aabb()).end.y
	var roof_point: Vector3 = car.global_transform * Vector3(0.0, top - 0.02, 0.0)
	var cabin_point: Vector3 = car.global_transform * Vector3(0.0, 0.45, 0.0)
	var floor_point: Vector3 = car.global_transform * Vector3(0.0, -0.15, 0.0)
	_check("hull_closed", shapes >= 2 and _hull_covers(roof_point) and _hull_covers(cabin_point) and _hull_covers(floor_point), "shapes=%d roof=%s cabin=%s floor=%s top=%.2f" % [shapes, str(_hull_covers(roof_point)), str(_hull_covers(cabin_point)), str(_hull_covers(floor_point)), top])


func _run() -> void:
	await _check_neutral_and_baseline()
	await _check_impacts_and_parts()
	await _check_wrecked_handling()
	await _check_repair()
	_release_world()
	await _frames(3)
	await _check_main_reset()


func _check_neutral_and_baseline() -> void:
	await _wait(0.8)
	_check("health_starts_full", damage.health == 100.0 and damage.damage_ratio() == 0.0, "health=%.1f" % damage.health)
	_check("no_parts_broken_initially", damage.broken_parts().is_empty() and damage.debris_count() == 0 and model.detached_parts().is_empty(), "broken=%s" % str(damage.broken_parts()))
	_check("neutral_penalties", _neutral(), "power=%.2f grip=%.2f front=%.2f pull=%.3f cap=%.2f" % [car.damage_power_scale, car.damage_grip_scale, car.damage_front_grip, car.damage_steer_pull, car.damage_speed_cap])
	_check("spawn_grounded", car.grounded_count == 4 and absf(car.steer_angle) < NEUTRAL_EPS, "grounded=%d steer=%.4f" % [car.grounded_count, car.steer_angle])
	_check_collision_hull()
	healthy_speed = await _drive_from_spawn(4.0)
	_check("healthy_accelerates", healthy_speed > 45.0, "speed=%.1f km/h" % healthy_speed)


func _check_impacts_and_parts() -> void:
	var origin: Vector3 = car.global_position + Vector3(0.0, 0.2, -2.0)
	damage.apply_hit(120.0, origin, "solid")
	damage.apply_hit(159.9, origin, "solid")
	_check("light_hits_ignored", damage.health == 100.0 and damage.broken_parts().is_empty() and damage.debris_count() == 0, "health=%.1f debris=%d" % [damage.health, damage.debris_count()])
	damage.apply_hit(700.0, origin, "solid")
	var weight: float = (700.0 - DriveDamage.MIN_HIT) / (DriveDamage.HEAVY_HIT - DriveDamage.MIN_HIT)
	var expected: float = 100.0 - lerpf(DriveDamage.MIN_HIT_DAMAGE, DriveDamage.MAX_HIT_DAMAGE, weight)
	_check("hard_hit_damages", absf(damage.health - expected) < 0.01 and damage.health < 100.0, "health=%.2f expected=%.2f" % [damage.health, expected])
	_check("one_hit_only_dents", damage.broken_parts().is_empty() and model.detached_parts().is_empty() and model.dented_surfaces() > 0, "broken=%s dented=%d" % [str(damage.broken_parts()), model.dented_surfaces()])
	await _hit_at(820.0, Vector3(0.0, 0.15, -2.0))
	_check("strong_hit_rips_nearby_panel", damage.broken_parts().size() == 1 and model.is_part_detached(damage.broken_parts()[0]) and model.dented_surfaces() > 0, "broken=%s dented=%d" % [str(damage.broken_parts()), model.dented_surfaces()])
	var debris: Array[Node] = _debris_nodes()
	var debris_ok: bool = debris.size() == 1 and damage.debris_count() == 1
	if debris_ok:
		var body: RigidBody3D = debris[0] as RigidBody3D
		var has_mesh: bool = false
		var has_shape: bool = false
		for child: Node in body.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
				has_mesh = true
			if child is CollisionShape3D and (child as CollisionShape3D).shape != null:
				has_shape = true
		debris_ok = has_mesh and has_shape and body.mass > 0.0 and str(body.get_meta("kind", "")) == "debris"
	_check("debris_spawned", debris_ok, "debris=%d" % debris.size())
	_check("penalties_grow", car.damage_power_scale < 1.0 and car.damage_grip_scale < 1.0 and car.damage_front_grip < 1.0 and car.damage_steer_pull > 0.0 and car.damage_speed_cap < 1.0, "power=%.2f grip=%.2f front=%.2f pull=%.3f cap=%.2f" % [car.damage_power_scale, car.damage_grip_scale, car.damage_front_grip, car.damage_steer_pull, car.damage_speed_cap])

	var spots: Array[Vector3] = [Vector3(0.0, 0.15, 1.9), Vector3(-0.95, 0.25, 0.0), Vector3(0.95, 0.25, 0.0), Vector3(0.0, 0.55, 0.0)]
	var guard: int = 0
	while damage.broken_parts().size() < all_parts.size() and guard < 12:
		await _hit_at(820.0, spots[guard % spots.size()])
		guard += 1
	var all_broken: bool = true
	for id: String in all_parts:
		if not damage.broken_parts().has(id) or not model.is_part_detached(id):
			all_broken = false
	_check("all_parts_detach_under_wreck", all_broken and damage.broken_parts().size() == all_parts.size(), "broken=%s hits=%d" % [str(damage.broken_parts()), guard])
	_check("debris_capped", damage.debris_count() == DriveDamage.MAX_DEBRIS and _debris_nodes().size() == DriveDamage.MAX_DEBRIS, "broken=%d debris=%d cap=%d" % [damage.broken_parts().size(), damage.debris_count(), DriveDamage.MAX_DEBRIS])
	await _hit(820.0)
	_check("health_floors_at_zero", damage.health == 0.0 and damage.is_wrecked() and damage.damage_ratio() == 1.0, "health=%.2f" % damage.health)
	await _hit(820.0)
	_check("no_negative_health", damage.health == 0.0 and damage.broken_parts().size() == all_parts.size(), "health=%.2f" % damage.health)
	var body_mesh: MeshInstance3D = model.get_node_or_null("Body") as MeshInstance3D
	# The body may carry the small visual pitch/roll pose (see apply_body_pose),
	# so only check that the rebuild keeps it at the origin within that range.
	var body_centred: bool = body_mesh != null and body_mesh.position.length() < 0.12
	_check("body_survives_rebuilds", body_mesh != null and body_mesh.mesh != null and body_mesh.mesh.get_surface_count() > 0 and body_centred, "surfaces=%d pos=%s" % [(body_mesh.mesh.get_surface_count() if body_mesh != null and body_mesh.mesh != null else 0), str(body_mesh.position if body_mesh != null else Vector3.ZERO)])

	_check("deep_damage_smoke", car.damage_smoke > 0.9, "smoke=%.2f" % car.damage_smoke)
	_check("deep_damage_lights", car.lights_broken, "headlights dead at wreck")
	var glass_mesh: MeshInstance3D = model.get_node_or_null("Glass") as MeshInstance3D
	var glass_mat: StandardMaterial3D = (glass_mesh.get_active_material(0) as StandardMaterial3D) if glass_mesh != null else null
	_check("deep_damage_glass", glass_mat != null and glass_mat.albedo_color.v < 0.25, "glass=%s" % (str(glass_mat.albedo_color) if glass_mat != null else "none"))

	damage._debris[0]["age"] = DriveDamage.DEBRIS_LIFETIME - 0.05
	await _wait(0.2)
	_check("debris_expires", damage.debris_count() == DriveDamage.MAX_DEBRIS - 1, "debris=%d" % damage.debris_count())


func _check_wrecked_handling() -> void:
	_check("wrecked_penalties", is_equal_approx(car.damage_power_scale, DriveDamage.WRECK_POWER) and is_equal_approx(car.damage_grip_scale, DriveDamage.WRECK_GRIP) and is_equal_approx(car.damage_front_grip, DriveDamage.WRECK_FRONT_GRIP) and is_equal_approx(car.damage_steer_pull, DriveDamage.WRECK_STEER_PULL) and is_equal_approx(car.damage_speed_cap, DriveDamage.WRECK_SPEED_CAP), "power=%.2f grip=%.2f front=%.2f pull=%.2f cap=%.2f" % [car.damage_power_scale, car.damage_grip_scale, car.damage_front_grip, car.damage_steer_pull, car.damage_speed_cap])
	_idle()
	car.reset_to(Transform3D(Basis.IDENTITY, SPAWN))
	await _wait(0.6)
	car.drive_input = 1.0
	await _wait(4.0)
	var wrecked_speed: float = car.speed_kmh()
	_check("wrecked_accelerates_slowly", wrecked_speed > 8.0 and wrecked_speed < healthy_speed * 0.7, "wrecked=%.1f healthy=%.1f km/h" % [wrecked_speed, healthy_speed])
	_check("wrecked_pulls_steering", car.steer_angle > 0.02, "steer=%.3f rad" % car.steer_angle)
	var yaw_start: float = _yaw()
	car.steer_input = -1.0
	await _wait(1.0)
	var yaw_left: float = absf(wrapf(_yaw() - yaw_start, -PI, PI))
	_check("wrecked_still_steers", yaw_left > 0.12 and car.steer_angle > 0.05, "yaw=%.2f rad steer=%.2f" % [yaw_left, car.steer_angle])
	car.steer_input = 1.0
	await _wait(1.0)
	_check("wrecked_steers_against_pull", car.steer_angle < -0.02, "steer=%.3f rad" % car.steer_angle)
	_idle()


func _check_repair() -> void:
	damage.repair()
	_check("repair_restores_health", damage.health == 100.0 and damage.damage_ratio() == 0.0 and not damage.is_wrecked(), "health=%.1f" % damage.health)
	_check("repair_restores_parts", damage.broken_parts().is_empty() and model.detached_parts().is_empty(), "broken=%d detached=%d" % [damage.broken_parts().size(), model.detached_parts().size()])
	_check("repair_resets_penalties", _neutral(), "power=%.2f pull=%.3f cap=%.2f" % [car.damage_power_scale, car.damage_steer_pull, car.damage_speed_cap])
	_check("repair_clears_wear", car.damage_smoke == 0.0 and not car.lights_broken, "smoke=%.2f lights_broken=%s" % [car.damage_smoke, str(car.lights_broken)])
	await _frames(2)
	await _wait(0.05)
	_check("repair_clears_debris", damage.debris_count() == 0 and _debris_nodes().is_empty() and damage.get_child_count() == 0, "debris=%d children=%d" % [damage.debris_count(), damage.get_child_count()])
	var body_mesh: MeshInstance3D = model.get_node_or_null("Body") as MeshInstance3D
	_check("repair_restores_body", body_mesh != null and body_mesh.mesh != null and body_mesh.mesh.get_surface_count() > 0 and model.dented_surfaces() == 0, "surfaces=%d dented=%d" % [(body_mesh.mesh.get_surface_count() if body_mesh != null and body_mesh.mesh != null else 0), model.dented_surfaces()])
	var repaired_speed: float = await _drive_from_spawn(4.0)
	_check("repaired_matches_baseline", absf(repaired_speed - healthy_speed) < 2.0, "repaired=%.1f healthy=%.1f km/h" % [repaired_speed, healthy_speed])


func _release_world() -> void:
	_idle()
	damage.queue_free()
	car.queue_free()
	ground.queue_free()


func _press_key(key: int) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = key as Key
	event.pressed = true
	Input.parse_input_event(event)
	await _frames(3)
	var release: InputEventKey = InputEventKey.new()
	release.physical_keycode = key as Key
	release.pressed = false
	Input.parse_input_event(release)


func _screen_shot() -> void:
	if capture_path == "":
		return
	await _frames(2)
	var image: Image = get_viewport().get_texture().get_image()
	var path: String = capture_path.replace("%d", str(capture_index))
	image.save_png(path)
	print("CAPTURE %s" % path)
	capture_index += 1


func _check_main_reset() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	main = scene.instantiate()
	add_child(main)
	await _frames(5)
	await _press_key(KEY_F24)
	await _wait(0.6)
	var main_damage: DriveDamage = main.damage as DriveDamage
	var main_car: DriveCar = main.car as DriveCar
	_check("main_damage_ready", main_damage != null and main_damage.health == 100.0 and main_car != null, "health=%.1f" % main_damage.health)
	_check("hud_shows_damage", main.hud.damage_text().contains("100"), "text=%s" % main.hud.damage_text())
	var hit_point: Vector3 = main_car.global_position + Vector3(0.0, 0.2, -2.0)
	main_damage.apply_hit(820.0, hit_point, "solid")
	await _frames(3)
	var broken: Array[String] = main_damage.broken_parts()
	var last_part: String = broken[broken.size() - 1] if broken.size() > 0 else ""
	var part_toast: String = L10n.t("toast_part_lost") % L10n.t("part_%s" % last_part)
	_check("main_hit_damages_car", main_damage.health < 100.0 and broken.size() == 1 and main_damage.debris_count() == 1, "health=%.1f broken=%s debris=%d" % [main_damage.health, str(broken), main_damage.debris_count()])
	_check("hud_damage_updates", main.hud.damage_text().contains(str(int(round(main_damage.health)))), "text=%s health=%.1f" % [main.hud.damage_text(), main_damage.health])
	_check("toast_on_part_lost", main.hud._toast_label.text == part_toast, "toast=%s" % main.hud._toast_label.text)
	if capture_path != "":
		await _wait(DriveDamage.HIT_COOLDOWN + 0.1)
		main_damage.apply_hit(900.0, hit_point, "solid")
		await _wait(0.45)
		await _screen_shot()
		await _wait(1.2)
		await _screen_shot()

	await _press_key(KEY_R)
	await _wait(0.1)
	var near: Dictionary = main.world.network.nearest(main_car.global_position.x, main_car.global_position.z)
	_check("r_key_repairs_and_resets", main_damage.health == 100.0 and main_damage.broken_parts().is_empty() and main_damage.debris_count() == 0 and float(near["dist"]) < 0.7, "health=%.1f road_dist=%.2f debris=%d" % [main_damage.health, float(near["dist"]), main_damage.debris_count()])
	_check("toast_on_repair", main.hud._toast_label.text == L10n.t("toast_repaired"), "toast=%s" % main.hud._toast_label.text)
	_check("hud_after_repair", main.hud.damage_text().contains("100") and (main_car.get_node("Model") as CarModel).detached_parts().is_empty(), "text=%s" % main.hud.damage_text())

	await _wait(DriveDamage.HIT_COOLDOWN + 0.05)
	main_damage.apply_hit(820.0, main_car.global_position + Vector3(0.0, 0.2, -2.0), "solid")
	await _frames(2)
	main.restart_at_start()
	await _frames(2)
	var spawn_distance: float = main_car.global_position.distance_to(main.world.spawn_transform().origin)
	_check("restart_repairs_and_cleans", main_damage.health == 100.0 and main_damage.broken_parts().is_empty() and main_damage.debris_count() == 0 and main_damage.get_child_count() == 0 and spawn_distance < 1.0, "health=%.1f debris=%d dist=%.2f" % [main_damage.health, main_damage.debris_count(), spawn_distance])
