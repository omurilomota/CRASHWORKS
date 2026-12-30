extends Node3D
## Headless checks for DriveWeather: presets and smooth transitions, wet/snow
## surfaces, puddle growth, road materials, snow cover, fog/sky blending,
## CPU particle emitters that follow the car, audio loops and wet/snow grip.

const CarScene: PackedScene = preload("res://scenes/car.tscn")

var failures: int = 0
var world: DriveWorld
var car: DriveCar
var weather: DriveWeather
var base_radii: Vector2 = Vector2.ZERO
var dry_roughness: float = 0.0
var dry_asphalt: Color = Color.BLACK
var dry_fog: float = 0.0
var dry_sun: float = 0.0


func _ready() -> void:
	world = DriveWorld.new()
	add_child(world)
	car = CarScene.instantiate() as DriveCar
	add_child(car)
	weather = DriveWeather.new()
	add_child(weather)
	weather.setup(world, car)
	_build_test_track()
	await get_tree().process_frame
	await get_tree().process_frame
	await _run()
	print("WEATHER_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _frames(count: int) -> void:
	for i: int in range(count):
		await get_tree().process_frame


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _wait_physics(seconds: float) -> void:
	var frames: int = int(round(seconds * Engine.physics_ticks_per_second))
	for i: int in range(frames):
		await get_tree().physics_frame


func _build_test_track() -> void:
	var slab: StaticBody3D = StaticBody3D.new()
	slab.position = Vector3(1400.0, 199.5, 1400.0)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 900.0)
	shape.shape = box
	slab.add_child(shape)
	slab.set_meta("surface", "asphalt")
	slab.set_meta("kind", "ground")
	add_child(slab)


func _drive_on_slab(seconds: float) -> float:
	car.reset_to(Transform3D(Basis.IDENTITY, Vector3(1400.0, 200.9, 1500.0)))
	await _wait_physics(0.3)
	car.drive_input = 1.0
	await _wait_physics(seconds)
	var speed: float = car.speed_kmh()
	car.drive_input = 0.0
	return speed


func _steer_on_slab(seconds: float) -> float:
	car.reset_to(Transform3D(Basis.IDENTITY, Vector3(1400.0, 200.9, 1500.0)))
	await _wait_physics(0.3)
	car.drive_input = 1.0
	await _wait_physics(1.4)
	var before_yaw: float = car.global_rotation.y
	car.steer_input = 1.0
	await _wait_physics(seconds)
	car.steer_input = 0.0
	car.drive_input = 0.0
	return absf(wrapf(car.global_rotation.y - before_yaw, -PI, PI))


func _run() -> void:
	base_radii = world.puddles[0]["radii"] as Vector2
	dry_roughness = world.network.asphalt_material.roughness
	dry_asphalt = world.network.asphalt_material.albedo_color
	dry_fog = world.environment.fog_density
	dry_sun = world.sun.light_energy

	_check("presets", DriveWeather.PRESETS == ["clear", "rain", "snow"], "presets=%s" % str(DriveWeather.PRESETS))
	_check("starts_clear", weather.preset == "clear" and weather.rain_level == 0.0 and weather.snow_level == 0.0, "preset=%s" % weather.preset)
	_check("clear_surface", world.surface_for(Vector3(-20.0, 0.0, 40.0), "asphalt") == "asphalt", "surface=asphalt")
	_check("grip_table", car.SURFACE_GRIP.has("asphalt_wet") and car.SURFACE_GRIP.has("snow") and float(car.SURFACE_GRIP["asphalt_wet"]) < float(car.SURFACE_GRIP["asphalt"]) and float(car.SURFACE_GRIP["snow"]) < float(car.SURFACE_GRIP["asphalt_wet"]) and float(car.SURFACE_ROLL["snow"]) > float(car.SURFACE_ROLL["asphalt"]), "wet=%.2f snow=%.2f" % [float(car.SURFACE_GRIP["asphalt_wet"]), float(car.SURFACE_GRIP["snow"])])
	_check("emitters_are_cpu", weather.rain_emitter is CPUParticles3D and weather.snow_emitter is CPUParticles3D and weather.splash_emitter is CPUParticles3D and weather.spray_emitters.size() == 2, "rain=%d snow=%d" % [weather.rain_emitter.amount, weather.snow_emitter.amount])
	_check("emitters_idle_clear", not weather.rain_emitter.emitting and not weather.snow_emitter.emitting and not weather.splash_emitter.emitting, "emitting=false")

	# Smooth transition into rain (1.2 s fade).
	weather.set_weather("rain", 1.0, 1.2)
	await _seconds(0.3)
	var mid_rain: float = weather.rain_level
	_check("rain_fades_in", mid_rain > 0.05 and mid_rain < 0.85 and weather.is_transitioning(), "rain=%.2f after 0.3 s" % mid_rain)
	await _seconds(1.21)
	_check("rain_reached", weather.rain_level >= 0.99 and weather.snow_level == 0.0, "rain=%.2f snow=%.2f" % [weather.rain_level, weather.snow_level])
	_check("rain_surfaces", world.surface_for(Vector3(-20.0, 0.0, 40.0), "asphalt") == "asphalt_wet" and world.surface_for(Vector3(-20.0, 0.0, 40.0), "dirt") == "mud", "asphalt=asphalt_wet dirt=mud")
	var rain_radii: Vector2 = world.puddles[0]["radii"] as Vector2
	_check("rain_puddles_grow", rain_radii.x > base_radii.x * 1.25, "x %.2f -> %.2f" % [base_radii.x, rain_radii.x])
	_check("rain_road_wet", world.network.asphalt_material.roughness < 0.4 and world.network.asphalt_material.albedo_color.v < dry_asphalt.v, "rough=%.2f albedo_v=%.2f" % [world.network.asphalt_material.roughness, world.network.asphalt_material.albedo_color.v])
	_check("rain_fog_closed", world.environment.fog_density > dry_fog * 2.5 and world.sun.light_energy < dry_sun * 0.6, "fog=%.4f sun=%.2f" % [world.environment.fog_density, world.sun.light_energy])
	_check("rain_emitters_on", weather.rain_emitter.emitting and weather._rain_material.albedo_color.a > 0.35 and weather.splash_emitter.emitting and not weather.snow_emitter.emitting, "rain_alpha=%.2f" % weather._rain_material.albedo_color.a)
	_check("rain_snow_cover_off", is_zero_approx(float(world.infinite.terrain_material.get_shader_parameter("snow_level"))), "terrain snow=0.00")

	# Emitters follow the car anywhere in the world.
	car.reset_to(Transform3D(Basis.IDENTITY, Vector3(150.0, 30.0, -80.0)))
	await _frames(12)
	var above: Vector3 = car.global_position + Vector3(0.0, 11.0, 0.0)
	_check("rain_follows_car", weather.rain_emitter.global_position.distance_to(above) < 2.5, "dist=%.2f" % weather.rain_emitter.global_position.distance_to(above))
	_check("splash_at_ground", absf(weather.splash_emitter.global_position.y - (world.terrain_height(150.0, -80.0) + 0.12)) < 0.05, "y=%.2f" % weather.splash_emitter.global_position.y)

	# Transition into snow.
	weather.set_weather("snow", 1.0, 0.5)
	await _seconds(0.2)
	var mid_snow: float = weather.snow_level
	_check("snow_fades_in", mid_snow > 0.05 and mid_snow < 0.9, "snow=%.2f after 0.2 s" % mid_snow)
	await _seconds(0.7)
	_check("snow_reached", weather.snow_level >= 0.99 and weather.rain_level == 0.0, "snow=%.2f rain=%.2f" % [weather.snow_level, weather.rain_level])
	_check("snow_surfaces", world.surface_for(Vector3(-20.0, 0.0, 40.0), "asphalt") == "snow" and world.surface_for(Vector3(-20.0, 0.0, 40.0), "grass") == "snow" and world.surface_for(Vector3(-20.0, 0.0, 40.0), "dirt") == "snow", "surfaces=snow")
	var snow_radii: Vector2 = world.puddles[0]["radii"] as Vector2
	_check("snow_puddles_shrink", snow_radii.x < base_radii.x * 0.8, "x %.2f -> %.2f" % [base_radii.x, snow_radii.x])
	var ground_snow: float = float(world.infinite.terrain_material.get_shader_parameter("snow_level"))
	_check("snow_cover_visible", world.infinite.snow_level > 0.85 and ground_snow > 0.85, "terrain snow=%.2f" % ground_snow)
	_check("snow_road_bright", world.network.asphalt_material.albedo_color.v > dry_asphalt.v + 0.2, "albedo_v=%.2f" % world.network.asphalt_material.albedo_color.v)
	_check("snow_fog_cold", world.environment.fog_density > dry_fog * 4.0 and world.environment.fog_light_color.b > world.environment.fog_light_color.r * 0.85, "fog=%.4f color=%s" % [world.environment.fog_density, str(world.environment.fog_light_color)])
	_check("snow_emitters_on", weather.snow_emitter.emitting and weather._snow_material.albedo_color.a > 0.8 and not weather.rain_emitter.emitting and not weather.splash_emitter.emitting, "snow_alpha=%.2f" % weather._snow_material.albedo_color.a)

	# Back to clear snaps everything to the dry baseline.
	weather.set_weather("clear", 1.0, 0.0, true)
	await _frames(3)
	_check("clear_snaps", weather.rain_level == 0.0 and weather.snow_level == 0.0 and not weather.rain_emitter.emitting and not weather.snow_emitter.emitting, "levels=0")
	_check("clear_surfaces_restored", world.surface_for(Vector3(-20.0, 0.0, 40.0), "asphalt") == "asphalt" and world.surface_for(Vector3(-20.0, 0.0, 40.0), "grass") == "grass", "surfaces=restored")
	var cleared_radii: Vector2 = world.puddles[0]["radii"] as Vector2
	_check("clear_puddles_restored", absf(cleared_radii.x - base_radii.x) < 0.02 and absf(cleared_radii.y - base_radii.y) < 0.02, "x=%.2f" % cleared_radii.x)
	_check("clear_look_restored", absf(world.network.asphalt_material.roughness - dry_roughness) < 0.01 and absf(world.environment.fog_density - dry_fog) < 0.0002 and absf(world.sun.light_energy - dry_sun) < 0.01 and is_zero_approx(float(world.infinite.terrain_material.get_shader_parameter("snow_level"))), "rough=%.2f fog=%.4f sun=%.2f" % [world.network.asphalt_material.roughness, world.environment.fog_density, world.sun.light_energy])
	_check("cycle_presets", weather.next_preset() == "rain", "next=%s" % weather.next_preset())

	# Audio: rain/snow loops are loaded, looping and respond to weather levels.
	var rain_wav: AudioStreamWAV = AudioManager.streams.get("rain") as AudioStreamWAV
	var snow_wav: AudioStreamWAV = AudioManager.streams.get("snow") as AudioStreamWAV
	_check("audio_loops_loaded", rain_wav != null and snow_wav != null and rain_wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and snow_wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, "rain=%s snow=%s" % [str(rain_wav != null), str(snow_wav != null)])
	AudioManager.unlock()
	for i: int in range(30):
		AudioManager.update_weather(1.0, 0.0, 0.05)
	_check("audio_rain_audible", AudioManager._rain_db > -12.0 and AudioManager._snow_db < -40.0, "rain_db=%.1f snow_db=%.1f" % [AudioManager._rain_db, AudioManager._snow_db])
	for i: int in range(30):
		AudioManager.update_weather(0.0, 1.0, 0.05)
	_check("audio_snow_muffles", AudioManager._snow_db > -18.0 and AudioManager._weather_muffle_db < -4.0, "snow_db=%.1f muffle=%.1f" % [AudioManager._snow_db, AudioManager._weather_muffle_db])
	AudioManager.update_weather(0.0, 0.0, 0.05)

	# Real driving on the test slab: wet and snow reduce acceleration grip.
	car.surface_provider = Callable(world, "surface_for")
	weather.set_weather("clear", 1.0, 0.0, true)
	var dry_speed: float = await _drive_on_slab(2.0)
	weather.set_weather("rain", 1.0, 0.0, true)
	var wet_speed: float = await _drive_on_slab(2.0)
	weather.set_weather("snow", 1.0, 0.0, true)
	var snow_speed: float = await _drive_on_slab(2.0)
	_check("wet_grip_lower", wet_speed < dry_speed - 0.5, "dry=%.1f wet=%.1f km/h" % [dry_speed, wet_speed])
	_check("snow_grip_lower", snow_speed < wet_speed - 0.5, "wet=%.1f snow=%.1f km/h" % [wet_speed, snow_speed])
	_check("surfaces_mapped", car.wheel_surface[2] == "snow" or car.wheel_surface[0] == "snow", "surfaces=%s" % str(car.wheel_surface))
	var snow_turn: float = await _steer_on_slab(1.0)
	_check("snow_still_steers", snow_turn > 0.25 and car.speed_kmh() > 5.0, "yaw=%.2f rad speed=%.1f" % [snow_turn, car.speed_kmh()])
	car.reset_to(world.spawn_transform())
	weather.set_weather("clear", 1.0, 0.0, true)
