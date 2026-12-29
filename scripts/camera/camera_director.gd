class_name CameraDirector
extends Node
## Camera presentation director. Physics bodies are never changed here.
## The three original Camera3D nodes are reused for every shot.

const ThemeFactory = preload("res://scripts/theme_factory.gd")

var world_ref: Node
var modes: Array[String] = ["orbit", "close", "chase", "hood", "cockpit", "wheel", "side", "top", "free", "photo"]
var camera_mode: String = "orbit"
var auto_director: bool = true
var auto_override_until: float = 0.0
var shot_clock: float = 0.0
var last_shot_started: float = -10.0
var last_shot_mode: String = ""
var shot_count: int = 0
var distinct_shots: Dictionary = {}
var free_position: Vector3 = Vector3(8.0, 5.0, 14.0)
var free_yaw: float = 0.52
var free_pitch: float = -0.28
var free_speed: float = 8.0
var photo_active: bool = false
var photo_gallery: Array[ImageTexture] = []
var last_photo: ImageTexture
var touch_points: Dictionary = {}
var last_pinch_distance: float = 0.0
var last_pan_center: Vector2 = Vector2.ZERO
var telemetry_visible: bool = false
var replay_angle_override: bool = false
var replay_saved_yaw: float = 0.52
var replay_saved_pitch: float = 0.36


func setup(p_world: Node) -> void:
	world_ref = p_world
	name = "CameraDirector"
	process_mode = Node.PROCESS_MODE_ALWAYS
	camera_mode = str(world_ref.get("camera_mode"))
	if camera_mode.is_empty():
		camera_mode = "orbit"
	auto_director = bool(GameState.get_setting("auto_director"))


func active_camera() -> Camera3D:
	if world_ref == null or not is_instance_valid(world_ref):
		return null
	match camera_mode:
		"orbit":
			return world_ref.get("orbit_camera") as Camera3D
		"close", "hood", "cockpit", "wheel", "side", "top", "free", "photo":
			return world_ref.get("close_camera") as Camera3D
		"chase":
			return world_ref.get("chase_camera") as Camera3D
		_:
			return world_ref.get("orbit_camera") as Camera3D


func _set_current(camera: Camera3D) -> void:
	if camera == null:
		return
	camera.current = true
	for other_name: String in ["orbit_camera", "close_camera", "chase_camera"]:
		var other: Camera3D = world_ref.get(other_name) as Camera3D
		if other != null and other != camera:
			other.current = false


func set_camera_mode(mode: String, manual: bool = true) -> void:
	if mode not in modes:
		return
	if photo_active and mode != "photo":
		exit_photo_mode()
	camera_mode = mode
	world_ref.set("camera_mode", mode)
	auto_override_until = shot_clock + 2.0 if manual else auto_override_until
	last_shot_mode = mode
	last_shot_started = shot_clock
	shot_count += 1
	distinct_shots[mode] = true
	_set_current(active_camera())
	var camera: Camera3D = active_camera()
	if camera != null:
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL if mode == "top" else Camera3D.PROJECTION_PERSPECTIVE
		camera.size = 18.0 if mode == "top" else 1.0
		camera.fov = 55.0 if mode == "orbit" else (48.0 if mode == "close" else 58.0)
	update_camera(0.0)


func cycle_camera() -> String:
	var index: int = modes.find(camera_mode)
	set_camera_mode(modes[(index + 1) % modes.size()])
	return camera_mode


func select_mode_index(index: int) -> String:
	if index >= 0 and index < 9:
		set_camera_mode(modes[index])
	return camera_mode


func toggle_free_fly() -> void:
	set_camera_mode("free" if camera_mode != "free" else "orbit")


func orbit_by(yaw_delta: float, pitch_delta: float) -> void:
	world_ref.set("orbit_yaw", float(world_ref.get("orbit_yaw")) + yaw_delta)
	world_ref.set("orbit_pitch", clampf(float(world_ref.get("orbit_pitch")) + pitch_delta, 0.08, 1.18))
	if camera_mode == "orbit":
		update_camera(0.0)


func set_orbit_target(target: Vector3) -> void:
	world_ref.set("orbit_target", target)
	if camera_mode == "orbit":
		update_camera(0.0)


func set_replay_angle_override(yaw_degrees: float, pitch_degrees: float = 20.0) -> void:
	if world_ref == null:
		return
	if not replay_angle_override:
		replay_saved_yaw = float(world_ref.get("orbit_yaw"))
		replay_saved_pitch = float(world_ref.get("orbit_pitch"))
	replay_angle_override = true
	var yaw: float = deg_to_rad(yaw_degrees)
	var pitch: float = clampf(deg_to_rad(pitch_degrees), 0.08, 1.18)
	world_ref.set("orbit_yaw", yaw)
	world_ref.set("orbit_pitch", pitch)
	if camera_mode == "orbit":
		update_camera(0.0)


func clear_replay_angle_override() -> void:
	if not replay_angle_override or world_ref == null:
		return
	replay_angle_override = false
	world_ref.set("orbit_yaw", replay_saved_yaw)
	world_ref.set("orbit_pitch", replay_saved_pitch)
	if camera_mode == "orbit":
		update_camera(0.0)


func _vehicle() -> Node:
	if world_ref == null or not is_instance_valid(world_ref):
		return null
	return world_ref.get("vehicle") as Node


func _chassis() -> RigidBody3D:
	var vehicle: Node = _vehicle()
	if vehicle == null:
		return null
	return vehicle.get("chassis") as RigidBody3D


func _vehicle_forward() -> Vector3:
	var chassis: RigidBody3D = _chassis()
	if chassis == null:
		return Vector3.FORWARD
	return (chassis.global_transform.basis * Vector3.FORWARD).normalized()


func _anti_clip(target: Vector3, desired: Vector3) -> Vector3:
	if world_ref == null or not is_instance_valid(world_ref):
		return desired
	var world_3d: World3D = world_ref.get_world_3d()
	if world_3d == null:
		return desired
	var space: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	if space == null:
		return desired
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(target, desired, 1)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return desired
	var hit_position: Vector3 = hit.get("position", desired)
	return hit_position - (desired - target).normalized() * 0.22


func _place(camera: Camera3D, desired: Vector3, target: Vector3, delta: float, damping: float = 8.0) -> void:
	if camera == null:
		return
	var safe_desired: Vector3 = _anti_clip(target, desired)
	var weight: float = 1.0 if delta <= 0.0 else clampf(delta * damping, 0.0, 1.0)
	camera.position = camera.position.lerp(safe_desired, weight) if camera.position.length_squared() > 0.001 else safe_desired
	var direction: Vector3 = target - camera.position
	if direction.length_squared() > 0.001:
		var up_axis: Vector3 = Vector3.UP if absf(direction.normalized().dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
		camera.look_at(target, up_axis)


func _update_orbit(delta: float) -> void:
	var camera: Camera3D = world_ref.get("orbit_camera") as Camera3D
	var target: Vector3 = world_ref.get("orbit_target")
	var yaw: float = float(world_ref.get("orbit_yaw"))
	var pitch: float = float(world_ref.get("orbit_pitch"))
	var distance: float = float(world_ref.get("orbit_distance"))
	var horizontal: float = cos(pitch) * distance
	var desired: Vector3 = target + Vector3(sin(yaw) * horizontal, sin(pitch) * distance, cos(yaw) * horizontal)
	_place(camera, desired, target, delta, 10.0)


func _update_close(delta: float) -> void:
	var camera: Camera3D = world_ref.get("close_camera") as Camera3D
	var point: Vector3 = world_ref.get("current_impact_point")
	var vehicle: Node = _vehicle()
	if vehicle != null:
		var velocity: Vector3 = vehicle.get("launch_velocity")
		point += velocity * 0.08
	var desired: Vector3 = point + Vector3(3.2, 2.0, 4.0)
	_place(camera, desired, point, delta, 12.0)


func _update_chase(delta: float) -> void:
	var camera: Camera3D = world_ref.get("chase_camera") as Camera3D
	var chassis: RigidBody3D = _chassis()
	if chassis == null:
		_update_orbit(delta)
		return
	var target: Vector3 = chassis.global_position
	var basis: Basis = chassis.global_transform.basis
	var desired: Vector3 = target + basis * Vector3(0.0, 3.4, 7.0)
	_place(camera, desired, target, delta, 5.0)
	var speed: float = chassis.linear_velocity.length()
	camera.fov = 58.0 + clampf(speed * 0.22, 0.0, 12.0)


func _update_hood(delta: float, cockpit: bool) -> void:
	var camera: Camera3D = world_ref.get("close_camera") as Camera3D
	var chassis: RigidBody3D = _chassis()
	if chassis == null:
		_update_orbit(delta)
		return
	var basis: Basis = chassis.global_transform.basis
	var offset: Vector3 = Vector3(0.0, 0.92 if cockpit else 0.62, -0.15 if cockpit else -0.72)
	var desired: Vector3 = chassis.global_position + basis * offset
	var target: Vector3 = desired + basis * Vector3.FORWARD * 12.0
	_place(camera, desired, target, delta, 18.0)
	camera.near = 0.025


func _update_wheel(delta: float) -> void:
	var camera: Camera3D = world_ref.get("close_camera") as Camera3D
	var vehicle: Node = _vehicle()
	if vehicle == null:
		_update_orbit(delta)
		return
	var target: Vector3 = Vector3.ZERO
	var found: bool = false
	var parts: Array = vehicle.get("parts")
	for value: Variant in parts:
		var part: RigidBody3D = value as RigidBody3D
		if part != null and String(part.name).begins_with("WheelF"):
			target = part.global_position
			found = true
			break
	if not found:
		var chassis: RigidBody3D = _chassis()
		if chassis == null:
			return
		target = chassis.global_position
	var desired: Vector3 = target + Vector3(2.2, 0.65, 2.8)
	_place(camera, desired, target, delta, 10.0)


func _update_side(delta: float) -> void:
	var camera: Camera3D = world_ref.get("close_camera") as Camera3D
	var chassis: RigidBody3D = _chassis()
	if chassis == null:
		_update_orbit(delta)
		return
	var target: Vector3 = chassis.global_position
	var desired: Vector3 = target + Vector3(7.0, 2.2, 0.0)
	_place(camera, desired, target, delta, 6.0)


func _update_top(delta: float) -> void:
	var camera: Camera3D = world_ref.get("close_camera") as Camera3D
	var chassis: RigidBody3D = _chassis()
	var target: Vector3 = chassis.global_position if chassis != null else world_ref.get("orbit_target")
	var desired: Vector3 = target + Vector3(0.0, 24.0, 0.01)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 18.0
	_place(camera, desired, target, delta, 8.0)


func _update_free(delta: float) -> void:
	var camera: Camera3D = world_ref.get("close_camera") as Camera3D
	if camera == null:
		return
	var forward: Vector3 = Vector3(cos(free_yaw) * cos(free_pitch), sin(free_pitch), sin(free_yaw) * cos(free_pitch)).normalized()
	var right: Vector3 = forward.cross(Vector3.UP).normalized()
	var movement: Vector3 = Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W):
		movement += forward
	if Input.is_physical_key_pressed(KEY_S):
		movement -= forward
	if Input.is_physical_key_pressed(KEY_D):
		movement += right
	if Input.is_physical_key_pressed(KEY_A):
		movement -= right
	if Input.is_physical_key_pressed(KEY_E):
		movement += Vector3.UP
	if Input.is_physical_key_pressed(KEY_Q):
		movement -= Vector3.UP
	free_position += movement.normalized() * free_speed * delta
	camera.position = free_position
	camera.look_at(free_position + forward, Vector3.UP)


func update_camera(delta: float) -> void:
	if world_ref == null or not is_instance_valid(world_ref):
		return
	shot_clock += delta
	if auto_director and shot_clock >= auto_override_until and not photo_active:
		_update_auto_director()
	_set_current(active_camera())
	match camera_mode:
		"orbit":
			_update_orbit(delta)
		"close":
			_update_close(delta)
		"chase":
			_update_chase(delta)
		"hood":
			_update_hood(delta, false)
		"cockpit":
			_update_hood(delta, true)
		"wheel":
			_update_wheel(delta)
		"side":
			_update_side(delta)
		"top":
			_update_top(delta)
		"free":
			_update_free(delta)
		"photo":
			_update_close(delta)
	var camera: Camera3D = active_camera()
	if camera != null:
		var base_fov: float = 55.0
		match camera_mode:
			"close", "hood", "cockpit", "wheel", "side", "top", "photo":
				base_fov = 48.0
			"chase":
				var chassis: RigidBody3D = _chassis()
				base_fov = 58.0 + (clampf(chassis.linear_velocity.length() * 0.22, 0.0, 12.0) if chassis != null else 0.0)
		if world_ref.get("impact_director") != null:
			var director: Node = world_ref.get("impact_director") as Node
			base_fov += float(director.call("get_fov_offset"))
		camera.fov = base_fov


func _update_auto_director() -> void:
	if shot_clock - last_shot_started < 1.2:
		return
	var vehicle: Node = _vehicle()
	var chassis: RigidBody3D = _chassis()
	if chassis == null or vehicle == null:
		return
	var phase: int = int(world_ref.get("controller").get("phase")) if world_ref.get("controller") != null else 0
	if phase == 2 or phase == 3 or phase == 4:
		return
	var speed: float = chassis.linear_velocity.length()
	var next_mode: String = "chase" if speed > 5.0 else "orbit"
	if speed > 18.0:
		next_mode = "close"
	if shot_count % 4 == 3:
		next_mode = "side"
	if next_mode != camera_mode:
		set_camera_mode(next_mode, false)


func on_event(event_name: String, point: Vector3, impulse: float = 0.0) -> void:
	if not auto_director or photo_active:
		return
	var next_mode: String = camera_mode
	match event_name:
		"launch":
			next_mode = "chase"
		"impact":
			next_mode = "close" if impulse > 500.0 else "chase"
		"part_break":
			next_mode = "close"
		"eject":
			next_mode = "wheel"
		"explosion":
			next_mode = "close"
		"rest":
			next_mode = "orbit"
		"ramp":
			next_mode = "side"
	if next_mode != camera_mode and shot_clock - last_shot_started >= 1.2:
		set_camera_mode(next_mode, false)
		world_ref.set("orbit_target", point)


func _unhandled_input(event: InputEvent) -> void:
	if camera_mode == "free" and event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		if (motion.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0:
			free_yaw -= motion.relative.x * 0.006
			free_pitch = clampf(free_pitch - motion.relative.y * 0.006, -1.35, 1.35)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			touch_points[touch.index] = touch.position
		else:
			touch_points.erase(touch.index)
		last_pinch_distance = 0.0
		return
	if event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		touch_points[drag.index] = drag.position
		if touch_points.size() == 1 and camera_mode == "orbit":
			orbit_by(-drag.relative.x * 0.008, drag.relative.y * 0.006)
		elif touch_points.size() >= 2:
			_handle_pinch_pan()
		get_viewport().set_input_as_handled()


func _handle_pinch_pan() -> void:
	var values: Array = touch_points.values()
	if values.size() < 2:
		return
	var first: Vector2 = values[0]
	var second: Vector2 = values[1]
	var distance: float = first.distance_to(second)
	var center: Vector2 = (first + second) * 0.5
	if last_pinch_distance > 0.0:
		world_ref.set("orbit_distance", clampf(float(world_ref.get("orbit_distance")) * last_pinch_distance / maxf(distance, 1.0), 5.0, 42.0))
		var camera: Camera3D = active_camera()
		if camera != null:
			var delta_screen: Vector2 = center - last_pan_center
			var right: Vector3 = camera.global_transform.basis.x
			var up: Vector3 = camera.global_transform.basis.y
			world_ref.set("orbit_target", world_ref.get("orbit_target") - right * delta_screen.x * 0.012 + up * delta_screen.y * 0.012)
	last_pinch_distance = distance
	last_pan_center = center


func enter_photo_mode() -> void:
	if photo_active:
		return
	photo_active = true
	set_camera_mode("photo", false)
	if world_ref.get("controller") != null:
		var controller: Node = world_ref.get("controller") as Node
		var hud: CanvasLayer = controller.get("hud") as CanvasLayer
		if hud != null:
			hud.visible = false
	get_tree().paused = true


func capture_photo() -> ImageTexture:
	if not photo_active:
		return null
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return null
	last_photo = ImageTexture.create_from_image(image)
	photo_gallery.append(last_photo)
	if photo_gallery.size() > 6:
		photo_gallery.pop_front()
	return last_photo


func exit_photo_mode() -> void:
	if not photo_active:
		return
	photo_active = false
	get_tree().paused = false
	if world_ref.get("controller") != null:
		var controller: Node = world_ref.get("controller") as Node
		var hud: CanvasLayer = controller.get("hud") as CanvasLayer
		if hud != null:
			hud.visible = true
	set_camera_mode("orbit", false)
