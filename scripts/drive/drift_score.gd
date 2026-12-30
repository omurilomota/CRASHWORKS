class_name DriftScore
extends Node
## Light drift scoring for OPEN DRIVE: a combo builds while the car slides
## sideways at speed and banks into the session total after a short grace
## window. Mistakes never subtract points, so the drive stays relaxing.

signal banked(points: int, best: int, is_record: bool)

const MIN_SPEED_KMH: float = 22.0
const MIN_SLIP_DEG: float = 9.0
const GRACE_SECONDS: float = 1.1
const MULTIPLIER_STEP: float = 1.6
const MAX_MULTIPLIER: float = 5.0
const POINTS_PER_SECOND: float = 6.0
const SLIP_FOR_FULL_POINTS: float = 30.0

var active: bool = false
var pending: float = 0.0
var total: int = 0
var best: int = 0
var multiplier: float = 1.0
var _grace: float = 0.0
var _hang: float = 0.0
var _record_announced: bool = false


func _ready() -> void:
	best = Settings.best_drift


## Clears the current combo (used when the session or the car resets).
func reset_run() -> void:
	active = false
	pending = 0.0
	multiplier = 1.0
	_grace = 0.0
	_hang = 0.0
	_record_announced = false


## Feeds one frame of car state; banks the combo when the slide ends.
func update_state(car: DriveCar, delta: float) -> void:
	if car == null or delta <= 0.0:
		return
	var slip_deg: float = rad_to_deg(absf(car.slip_angle)) if car.grounded_count > 0 else 0.0
	_step(absf(car.forward_speed()) * 3.6, slip_deg, car.grounded_count, delta)


## Scoring step for one frame: `speed_kmh`, slip angle in degrees and how many
## wheels are on the ground.
func _step(speed_kmh: float, slip_deg: float, grounded: int, delta: float) -> void:
	if delta <= 0.0:
		return
	var slip: float = absf(slip_deg)
	var drifting: bool = grounded >= 2 and speed_kmh >= MIN_SPEED_KMH and slip >= MIN_SLIP_DEG
	if drifting:
		active = true
		_grace = GRACE_SECONDS
		_hang += delta
		multiplier = clampf(1.0 + _hang / MULTIPLIER_STEP, 1.0, MAX_MULTIPLIER)
		var slip_factor: float = clampf(slip / SLIP_FOR_FULL_POINTS, 0.0, 1.6)
		pending += speed_kmh * slip_factor * POINTS_PER_SECOND * 0.1 * multiplier * delta
	elif active:
		_grace -= delta
		if _grace <= 0.0:
			_bank()


## A collision ends the current slide quickly instead of punishing it.
func on_collision(strength: float) -> void:
	if active and strength > 40.0:
		_grace = minf(_grace, 0.2)


func bank_now() -> void:
	if active or pending > 0.0:
		_bank()


func _bank() -> void:
	var points: int = int(round(pending))
	active = false
	pending = 0.0
	multiplier = 1.0
	_grace = 0.0
	_hang = 0.0
	if points <= 0:
		return
	total += points
	var previous_best: int = best
	if total > best:
		best = total
		Settings.set_best_drift(best)
	var is_record: bool = total > previous_best and not _record_announced
	if is_record:
		_record_announced = true
	banked.emit(points, best, is_record)
