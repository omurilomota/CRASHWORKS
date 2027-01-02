class_name DriveChallenges
extends RefCounted
## Small set of long-term goals ("stamps") evaluated from the saved statistics.
## Each goal is written into Settings.challenges_done once so it never fires twice.

const GOALS: Array[Dictionary] = [
	{"id": "km25", "field": "trip_km", "target": 25.0},
	{"id": "speed180", "field": "stat_top_kmh", "target": 180.0},
	{"id": "drift5000", "field": "best_drift", "target": 5000.0},
	{"id": "fines3", "field": "stat_fines", "target": 3.0},
	{"id": "crash50", "field": "stat_crashes", "target": 50.0},
]


## Returns the ids completed for the first time with these statistics.
func evaluate(stats: Dictionary) -> Array[String]:
	var done: Array[String] = []
	var already: PackedStringArray = Settings.challenges_done.split(",", false)
	for goal: Dictionary in GOALS:
		var id: String = str(goal["id"])
		if already.has(id):
			continue
		var value: float = float(stats.get(str(goal["field"]), 0.0))
		if value >= float(goal["target"]):
			done.append(id)
			Settings.challenges_done = (Settings.challenges_done + "," + id).lstrip(",") if Settings.challenges_done != "" else id
	if not done.is_empty():
		Settings.save_settings()
	return done


## Current statistics snapshot used by evaluate().
static func current_stats() -> Dictionary:
	return {
		"trip_km": Settings.trip_km,
		"stat_top_kmh": float(Settings.stat_top_kmh),
		"best_drift": float(Settings.best_drift),
		"stat_fines": float(Settings.stat_fines),
		"stat_crashes": float(Settings.stat_crashes),
	}


## Progress list for the pause menu: each goal with done flag and value/target.
func progress() -> Array[Dictionary]:
	var already: PackedStringArray = Settings.challenges_done.split(",", false)
	var stats: Dictionary = current_stats()
	var out: Array[Dictionary] = []
	for goal: Dictionary in GOALS:
		var id: String = str(goal["id"])
		out.append({
			"id": id,
			"done": already.has(id),
			"value": float(stats.get(str(goal["field"]), 0.0)),
			"target": float(goal["target"]),
		})
	return out
