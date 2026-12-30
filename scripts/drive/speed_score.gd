class_name SpeedScore
extends Node
## Speed scoring for OPEN DRIVE: holding a fast pace builds a combo that grows
## with speed and time above the threshold, and banks into the session total
## after a short grace window. Like drift, mistakes never subtract points.

signal banked(points: int, best: int, is_record: bool)

const MIN_SPEED_KMH: float = 95.0
const GRACE_SECONDS: float = 1.0
const MULTIPLIER_STEP: float = 2.4
const MAX_MULTIPLIER: float = 4.0
const POINTS_PER_SECOND: float = 1.6
const FULL_POINTS_SPEED: float = 60.0

var active: bool = false
var pending: float = 0.0
var total: int = 0
var best: int = 0
var multiplier: float = 1.0
var _grace: float = 0.0
var _hang: float = 0.0
var _record_announced: bool = false


func _ready() -> void:
	best = Settings.best_speed


func reset_run() -> void:
	active = false
	pending = 0.0
	multiplier = 1.0
	_grace = 0.0
	_hang = 0.0
	_record_announced = false


func update_state(car: DriveCar, delta: float) -> void:
	if car == null or delta <= 0.0:
		return
	var speed_kmh: float = absf(car.forward_speed()) * 3.6 if car.grounded_count >= 2 else 0.0
	_step(speed_kmh, delta)


func _step(speed_kmh: float, delta: float) -> void:
	if delta <= 0.0:
		return
	if speed_kmh >= MIN_SPEED_KMH:
		active = true
		_grace = GRACE_SECONDS
		_hang += delta
		multiplier = clampf(1.0 + _hang / MULTIPLIER_STEP, 1.0, MAX_MULTIPLIER)
		var over: float = clampf((speed_kmh - MIN_SPEED_KMH) / FULL_POINTS_SPEED, 0.0, 1.0)
		var factor: float = 0.35 + over * 1.2
		pending += speed_kmh * factor * POINTS_PER_SECOND * 0.1 * multiplier * delta
	elif active:
		_grace -= delta
		if _grace <= 0.0:
			_bank()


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
		Settings.set_best_speed(best)
	var is_record: bool = total > previous_best and not _record_announced
	if is_record:
		_record_announced = true
	banked.emit(points, best, is_record)
