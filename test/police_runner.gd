extends Node3D
## Headless checks for the highway patrol unit: holding a very high speed on the
## highway starts a chase, slowing down pays the fine, cooldown blocks a new
## chase, and leaving the highway ends the pursuit without a fine.
## Run: godot --headless --path . test/police_runner.tscn

var failures: int = 0
var main: Node
var car: DriveCar
var police: PoliceUnit
var started: int = 0
var fines: Array[bool] = []


func _ready() -> void:
	Settings.set_world_choice("vale_sereno", "clear", "golden", "highway")
	var scene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	main = scene.instantiate()
	add_child(main)
	await get_tree().physics_frame
	await get_tree().physics_frame
	car = main.car as DriveCar
	police = main.police as PoliceUnit
	police.chase_started.connect(func() -> void: started += 1)
	police.chase_ended.connect(func(fined: bool) -> void: fines.append(fined))
	await _run()
	print("POLICE_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _set_speed(kmh: float) -> void:
	var forward: Vector3 = -car.global_transform.basis.z
	car.linear_velocity = forward * (kmh / 3.6)


func _drive(kmh: float, seconds: float) -> void:
	var frames: int = int(round(seconds * Engine.physics_ticks_per_second))
	for i: int in range(frames):
		_set_speed(kmh)
		await get_tree().physics_frame


func _run() -> void:
	_check("starts_idle", police.state == PoliceUnit.State.IDLE and not police.is_chasing(), "state=%d" % police.state)
	_check("cruiser_hidden", police.cruiser != null and not (police.cruiser as Node3D).visible, "cruiser built and hidden")
	await _drive(120.0, 2.2)
	_check("below_limit_idle", not police.is_chasing(), "no chase at 120 km/h")
	await _drive(220.0, 2.6)
	_check("chase_starts", police.is_chasing() and started == 1, "state=%d started=%d" % [police.state, started])
	_check("cruiser_visible", (police.cruiser as Node3D).visible, "cruiser visible while chasing")
	var cruiser_z: float = (police.cruiser as Node3D).global_position.z
	var gap: float = car.global_position.z - cruiser_z
	_check("cruiser_behind", gap > 5.0 and gap < 60.0, "gap=%.1f m" % gap)
	await _drive(20.0, 2.4)
	_check("fine_on_slow", fines.size() == 1 and fines[0], str(fines))
	_check("hidden_after_fine", not (police.cruiser as Node3D).visible, "cruiser hidden")
	_check("cooldown_set", police.state == PoliceUnit.State.COOLDOWN and police.cooldown_left() > 30.0, "cooldown=%.1f s" % police.cooldown_left())
	await _drive(220.0, 2.6)
	_check("cooldown_blocks", not police.is_chasing() and fines.size() == 1, "still cooling down")
	police._cooldown = 0.0
	police.state = PoliceUnit.State.IDLE
	await _drive(220.0, 2.6)
	_check("chase_restarts", police.is_chasing(), "state=%d" % police.state)
	# Leaving the highway ends the chase without a fine.
	var point: Dictionary = main.world.infinite.road_point(InfiniteRoadField.HIGHWAY_START_Z - 400.0)
	car.reset_to(main.world.reset_transform(point["pos"] as Vector3))
	await _drive(220.0, 8.6)
	_check("leaving_ends_chase", not police.is_chasing() and fines.size() == 2 and not fines[1], str(fines))
	Settings.set_world_choice("vale_sereno", "clear", "golden", "open")
