extends Node3D
## Headless checks for drift scoring: a slide builds a combo with a rising
## multiplier, a short straight keeps it alive, the combo banks once the slide
## ends, the best score persists in Settings, collisions only shorten the
## grace and the HUD shows the running combo.
## Run: godot --headless --path . test/drift_runner.tscn

var failures: int = 0


func _ready() -> void:
	_run_logic()
	await _run_hud()
	print("DRIFT_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _run_logic() -> void:
	var saved_best: int = Settings.best_drift
	Settings.best_drift = 0
	var drift: DriftScore = DriftScore.new()
	add_child(drift)
	drift.best = 0
	var events: Array[Dictionary] = []
	drift.banked.connect(func(points: int, best: int, is_record: bool) -> void:
		events.append({"points": points, "best": best, "record": is_record})
	)

	# Slow or straight driving never scores.
	for i: int in range(60):
		drift._step(12.0, 20.0, 4, 1.0 / 60.0)
		drift._step(80.0, 2.0, 4, 1.0 / 60.0)
		drift._step(80.0, 20.0, 0, 1.0 / 60.0)
	_check("no_drift_no_score", not drift.active and drift.pending == 0.0 and drift.total == 0 and events.is_empty(), "pending=%.1f total=%d" % [drift.pending, drift.total])

	# One second of a 45 km/h, 20 degree slide builds a combo.
	for i: int in range(60):
		drift._step(45.0, 20.0, 4, 1.0 / 60.0)
	var one_second: float = drift.pending
	_check("slide_scores", drift.active and one_second > 20.0, "pending=%.1f after 1 s" % one_second)
	_check("multiplier_grows", drift.multiplier > 1.3 and drift.multiplier < 2.0, "x%.2f" % drift.multiplier)

	# A second slide second earns more per second (same speed and angle).
	var before: float = drift.pending
	for i: int in range(60):
		drift._step(45.0, 20.0, 4, 1.0 / 60.0)
	var second_second: float = drift.pending - before
	_check("combo_escalates", second_second > one_second * 1.2, "%.1f -> %.1f per second" % [one_second, second_second])

	# A slide to the other side (negative slip) scores the same way.
	var mirrored: DriftScore = DriftScore.new()
	add_child(mirrored)
	for i: int in range(60):
		mirrored._step(45.0, -20.0, 4, 1.0 / 60.0)
	_check("mirrored_slide_scores", mirrored.active and absf(mirrored.pending - one_second) < 1.0, "pending=%.1f vs %.1f" % [mirrored.pending, one_second])
	for i: int in range(90):
		mirrored._step(45.0, -20.0, 4, 1.0 / 60.0)
	_check("mirrored_slide_keeps_combo", mirrored.active and mirrored.multiplier > 2.5, "x%.2f" % mirrored.multiplier)
	mirrored.queue_free()

	# A quick correction inside the grace window keeps the combo alive.
	for i: int in range(30):
		drift._step(45.0, 1.0, 4, 1.0 / 60.0)
	_check("grace_keeps_combo", drift.active and drift.pending > before and events.is_empty(), "pending=%.1f active=%s" % [drift.pending, str(drift.active)])

	# Straight for longer than the grace window banks the combo.
	for i: int in range(90):
		drift._step(45.0, 0.0, 4, 1.0 / 60.0)
	_check("slide_banks", events.size() == 1 and drift.total > 0 and not drift.active and drift.pending == 0.0, "events=%d total=%d" % [events.size(), drift.total])
	var banked_points: int = int(events[0]["points"]) if events.size() > 0 else 0
	_check("bank_matches_combo", banked_points == drift.total, "banked=%d total=%d" % [banked_points, drift.total])
	_check("record_flagged", events.size() > 0 and bool(events[0]["record"]) and drift.best == drift.total, "best=%d" % drift.best)
	_check("best_persisted", Settings.best_drift == drift.total, "settings=%d" % Settings.best_drift)
	_check("best_saved_to_disk", _read_saved_best() == drift.total, "disk=%d" % _read_saved_best())

	# A second, smaller combo adds to the total without beating the record.
	for i: int in range(30):
		drift._step(30.0, 12.0, 4, 1.0 / 60.0)
	drift.bank_now()
	_check("total_accumulates", drift.total > banked_points and events.size() == 2, "total=%d events=%d" % [drift.total, events.size()])
	_check("record_announced_once", events.size() == 2 and not bool(events[1]["record"]) and drift.best == drift.total, "best=%d total=%d" % [drift.best, drift.total])

	# A collision ends the slide sooner than the full grace.
	for i: int in range(30):
		drift._step(50.0, 25.0, 4, 1.0 / 60.0)
	drift.on_collision(300.0)
	for i: int in range(20):
		drift._step(50.0, 0.0, 4, 1.0 / 60.0)
	_check("collision_ends_slide", events.size() == 3 and not drift.active, "events=%d active=%s" % [events.size(), str(drift.active)])

	# reset_run clears an un-banked combo without touching the total.
	var total_before: int = drift.total
	for i: int in range(30):
		drift._step(50.0, 25.0, 4, 1.0 / 60.0)
	drift.reset_run()
	_check("reset_clears_combo", not drift.active and drift.pending == 0.0 and drift.total == total_before, "total=%d" % drift.total)

	Settings.set_best_drift(saved_best)
	Settings.best_drift = saved_best
	Settings.save_settings()
	drift.queue_free()


func _read_saved_best() -> int:
	var config: ConfigFile = ConfigFile.new()
	if config.load(Settings.PATH) != OK:
		return -1
	return int(config.get_value("game", "best_drift", -1))


func _run_hud() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	var main: Node = scene.instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("main_has_drift", main.drift != null and main.drift is DriftScore, "present")
	main.hud.set_drift(false, 0.0, 1.0)
	_check("hud_hidden_cruising", main.hud.drift_text() == "", "text='%s'" % main.hud.drift_text())
	main.hud.set_drift(true, 128.0, 2.4)
	var shown: String = main.hud.drift_text()
	_check("hud_shows_combo", shown.contains("128") and shown.contains("2.4") and shown.contains(L10n.t("hud_drift")), "text='%s'" % shown)
	main.hud.set_drift(false, 0.0, 1.0)
	_check("hud_hides_again", main.hud.drift_text() == "", "text='%s'" % main.hud.drift_text())
	var previous_best: int = main.drift.best
	main._on_drift_banked(250, previous_best, false)
	_check("bank_toast", main.hud._toast_label.text == L10n.t("toast_drift_banked") % 250, "toast='%s'" % main.hud._toast_label.text)
	main._on_drift_banked(250, 999, true)
	_check("record_toast", main.hud._toast_label.text == L10n.t("toast_drift_record") % 999, "toast='%s'" % main.hud._toast_label.text)
	main.queue_free()
