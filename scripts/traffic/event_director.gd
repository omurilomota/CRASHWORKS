class_name TrafficEventDirector
extends RefCounted
## Random traffic event scheduling: every ~60-120 s of play it warns for a few
## seconds and then runs an event for ~18-25 s. Kept as pure scheduling so the
## traffic system and the HUD stay decoupled from the event choice.

signal event_warning(event_id: String, title: String, seconds: float)
signal event_started(event_id: String, title: String, duration: float)
signal event_ended(event_id: String)

const F1: String = "f1"
const DRIFT: String = "drift"
const IDS: Array[String] = [F1, DRIFT]
const TITLES: Dictionary = {
	F1: "TODO MUNDO DE F1",
	DRIFT: "TODO MUNDO NO DRIFT",
}
const DELAY_MIN: float = 60.0
const DELAY_MAX: float = 120.0
const DURATION_MIN: float = 18.0
const DURATION_MAX: float = 25.0
const WARNING_TIME: float = 3.5

var enabled: bool = true
var event_id: String = ""
var phase: String = "idle"
var time_left: float = 0.0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _next_delay: float = DELAY_MIN


func _init(seed_value: int = 0) -> void:
	if seed_value != 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()
	reset()


func reset() -> void:
	event_id = ""
	phase = "idle"
	time_left = 0.0
	_next_delay = _rng.randf_range(DELAY_MIN, DELAY_MAX)


func title() -> String:
	return str(TITLES.get(event_id, ""))


## Advances the schedule by one physics step, firing the phase signals.
## `enabled` only gates new random picks; a forced event still runs out.
func advance(delta: float) -> void:
	if phase == "idle":
		if not enabled:
			return
		_next_delay -= delta
		if _next_delay <= 0.0:
			event_id = IDS[_rng.randi_range(0, IDS.size() - 1)]
			phase = "warning"
			time_left = WARNING_TIME
			event_warning.emit(event_id, title(), time_left)
	elif phase == "warning":
		time_left -= delta
		if time_left <= 0.0:
			phase = "active"
			time_left = _rng.randf_range(DURATION_MIN, DURATION_MAX)
			event_started.emit(event_id, title(), time_left)
	elif phase == "active":
		time_left -= delta
		if time_left <= 0.0:
			var finished: String = event_id
			event_id = ""
			phase = "idle"
			time_left = 0.0
			_next_delay = _rng.randf_range(DELAY_MIN, DELAY_MAX)
			event_ended.emit(finished)


## Starts an event right away, skipping the warning; for tests and dev triggers.
func force(id: String, duration: float = 0.0) -> void:
	if not IDS.has(id):
		push_warning("TrafficEventDirector: unknown event '%s'" % id)
		return
	if phase == "active" and event_id != "":
		event_ended.emit(event_id)
	event_id = id
	phase = "active"
	time_left = duration if duration > 0.0 else _rng.randf_range(DURATION_MIN, DURATION_MAX)
	event_started.emit(event_id, title(), time_left)


func cancel() -> void:
	var had_active: bool = phase == "active" and event_id != ""
	var previous: String = event_id
	event_id = ""
	phase = "idle"
	time_left = 0.0
	_next_delay = _rng.randf_range(DELAY_MIN, DELAY_MAX)
	if had_active:
		event_ended.emit(previous)
