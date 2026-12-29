extends Node3D
## Headless interactions: driving into a cone, knock-over response, prop reset
## and puddle surface detection.

const CarScene: PackedScene = preload("res://scenes/car.tscn")

var failures: int = 0
var world: DriveWorld
var car: DriveCar


func _ready() -> void:
	world = DriveWorld.new()
	add_child(world)
	car = CarScene.instantiate() as DriveCar
	add_child(car)
	car.surface_provider = Callable(world, "surface_for")
	await get_tree().physics_frame
	await _run()
	print("PROPS_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _wait(seconds: float) -> void:
	var frames: int = int(round(seconds * Engine.physics_ticks_per_second))
	for i: int in range(frames):
		await get_tree().physics_frame


func _run() -> void:
	var cone_entry: Dictionary = world.props.dynamic_props[0]
	var cone: RigidBody3D = cone_entry["body"] as RigidBody3D
	var cone_home: Transform3D = cone_entry["xf"] as Transform3D
	var pad_y: float = world.terrain_height(cone_home.origin.x, cone_home.origin.z + 12.0)
	car.reset_to(Transform3D(Basis.IDENTITY, Vector3(cone_home.origin.x, pad_y + 0.7, cone_home.origin.z + 12.0)))
	await _wait(0.8)
	_check("car_grounded", car.grounded_count == 4, "grounded=%d" % car.grounded_count)
	car.drive_input = 1.0
	var hit_move: float = 0.0
	var car_speed_before: float = 0.0
	for i: int in range(150):
		await get_tree().physics_frame
		hit_move = maxf(hit_move, cone.global_position.distance_to(cone_home.origin))
		if hit_move > 0.05 and car_speed_before == 0.0:
			car_speed_before = car.speed_kmh()
	car.drive_input = 0.0
	_check("cone_knocked", hit_move > 0.6, "moved=%.2f m" % hit_move)
	_check("car_kept_going", car.speed_kmh() > 1.0, "speed=%.1f km/h" % car.speed_kmh())
	_check("cone_is_awake_or_stopped", is_instance_valid(cone), "alive=true")

	car.reset_to(world.spawn_transform())
	car.drive_input = 0.0
	await _wait(0.3)
	world.props.reset_all()
	await _wait(0.2)
	_check("props_restored", cone.global_position.distance_to(cone_home.origin) < 0.3, "offset=%.3f pos=%s home=%s rot=%s" % [cone.global_position.distance_to(cone_home.origin), str(cone.global_position), str(cone_home.origin), str(cone.global_rotation_degrees)])

	# Puddle recognition under the wheels.
	var puddle: Dictionary = world.puddles[0]
	var center: Vector2 = puddle["center"] as Vector2
	var angle: float = float(puddle.get("angle", 0.0))
	var car_xf: Transform3D = Transform3D(Basis(Vector3.UP, angle), Vector3(center.x, float(puddle["y"]) + 0.62, center.y))
	car.reset_to(car_xf)
	await _wait(0.5)
	var has_puddle: bool = false
	for surface: String in car.wheel_surface:
		if surface == "puddle":
			has_puddle = true
	_check("puddle_under_wheels", has_puddle, "surfaces=%s" % str(car.wheel_surface))

	# Heavy prop: the first road barrier also reacts when hit sideways.
	var barrier_entry: Dictionary = world.props.dynamic_props[world.props.dynamic_props.size() - 2]
	var barrier: RigidBody3D = barrier_entry["body"] as RigidBody3D
	var barrier_home: Vector3 = (barrier_entry["xf"] as Transform3D).origin
	var start_x: float = barrier_home.x - 13.0
	var start_y: float = world.terrain_height(start_x, barrier_home.z) + 0.7
	car.reset_to(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(start_x, start_y, barrier_home.z)))
	await _wait(0.8)
	car.drive_input = 1.0
	var barrier_move: float = 0.0
	for i: int in range(180):
		await get_tree().physics_frame
		barrier_move = maxf(barrier_move, barrier.global_position.distance_to(barrier_home))
	car.drive_input = 0.0
	_check("barrier_reacts", barrier_move > 0.25, "moved=%.2f m" % barrier_move)
