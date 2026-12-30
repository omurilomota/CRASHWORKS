extends Node
## Headless checks for the 0.8.0 features: speed scoring, garage tuning (paint,
## engine, turbo) through the pause menu and the roadside service bays that
## repair the car. Prints GARAGE_FAILURES=N and exits non-zero on failure.

var failures: int = 0
var main: Node


func _ready() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await _frames(6)
	await _run()
	print("GARAGE_FAILURES=%d" % failures)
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


func _wait(seconds: float) -> void:
	var frames: int = int(round(seconds * Engine.physics_ticks_per_second))
	for i: int in range(frames):
		await get_tree().physics_frame


func _run() -> void:
	var car: DriveCar = main.car as DriveCar
	var seed_before: int = Settings.best_speed
	# Speed scoring: above 95 km/h for a while banks points and a record.
	var score: SpeedScore = main.speed_score as SpeedScore
	score.reset_run()
	for i: int in range(20):
		score._step(130.0, 0.25)
	var active_now: bool = score.active
	var pending_now: float = score.pending
	var mult_now: float = score.multiplier
	_check("speed_builds_combo", active_now and pending_now > 1.0 and mult_now > 1.0, "pending=%.1f mult=%.2f" % [pending_now, mult_now])
	for i: int in range(6):
		score._step(60.0, 0.25)
	_check("speed_banks", not score.active and score.total > 0 and score.best >= score.total, "total=%d best=%d" % [score.total, score.best])
	_check("speed_record_saved", Settings.best_speed >= seed_before and Settings.best_speed == score.best, "saved=%d" % Settings.best_speed)
	main.hud.set_speed_combo(true, 42.0, 2.0)
	_check("hud_speed_combo", main.hud.speed_combo_text().contains("42"), "text=%s" % main.hud.speed_combo_text())

	# Garage tuning through the pause menu rows.
	Settings.set_tuning(-1, 1, 1)
	main._apply_tuning()
	var stock_power: float = car.tuning_power
	main._on_tuning_step("engine")
	_check("engine_steps", Settings.tuning_engine == 2 and car.tuning_power > stock_power, "engine=%d power=%.2f" % [Settings.tuning_engine, car.tuning_power])
	main._on_tuning_step("engine")
	_check("engine_wraps", Settings.tuning_engine == 0 and car.tuning_power < stock_power, "engine=%d power=%.2f" % [Settings.tuning_engine, car.tuning_power])
	main._on_tuning_step("turbo")
	_check("turbo_steps", Settings.tuning_turbo == 2 and is_equal_approx(car.tuning_boost, DriveCar.TURBO_BOOST[2]), "turbo=%d boost=%.2f" % [Settings.tuning_turbo, car.tuning_boost])
	main._on_tuning_step("paint")
	var model: CarModel = car.get_node("Model") as CarModel
	_check("paint_changes", Settings.tuning_paint == 0 and model.paint_color.is_equal_approx(Color(main.PAINT_OPTIONS[0])), "paint=%d color=%s" % [Settings.tuning_paint, model.paint_color.to_html(false)])
	_check("pause_rows_update", main.pause_menu._engine_button.text.contains(L10n.t("tuning_engine_0")), "text=%s" % main.pause_menu._engine_button.text)
	Settings.set_tuning(-1, 1, 1)
	main._apply_tuning()

	# Service bay: park on the shop pad with a damaged car and it gets repaired.
	main.damage.apply_hit(700.0, car.global_position + Vector3(0.0, 0.3, 0.0), "solid")
	var damaged: float = main.damage.health
	var site: Dictionary = main.world.infinite.landmarks.service_point(0)
	var pos: Vector3 = site["pos"] as Vector3
	main.car.global_transform = Transform3D(Basis.IDENTITY, pos + Vector3(0.0, 1.4, 0.0))
	main.car.linear_velocity = Vector3.ZERO
	await _wait(0.6)
	_check("service_repairs", damaged < 100.0 and is_equal_approx(main.damage.health, DriveDamage.MAX_HEALTH), "before=%.1f after=%.1f" % [damaged, main.damage.health])
	_check("service_toast", main.hud._toast_label.text == L10n.t("toast_serviced"), "toast=%s" % main.hud._toast_label.text)
