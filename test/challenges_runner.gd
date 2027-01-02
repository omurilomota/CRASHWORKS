extends Node
## Headless checks for the challenge stamps: a goal fires once when its
## statistic reaches the target and never repeats.

var failures: int = 0


func _ready() -> void:
	var before: String = Settings.challenges_done
	Settings.challenges_done = ""
	var challenges: DriveChallenges = DriveChallenges.new()
	var base: Dictionary = {"trip_km": 0.0, "stat_top_kmh": 0.0, "best_drift": 0.0, "stat_fines": 0.0, "stat_crashes": 0.0}
	var first: Array[String] = challenges.evaluate(base)
	_check("nothing_at_start", first.is_empty(), str(first))
	var stats: Dictionary = base.duplicate()
	stats["trip_km"] = 30.0
	var second: Array[String] = challenges.evaluate(stats)
	_check("km_goal_fires", second.has("km25") and second.size() == 1, str(second))
	var again: Array[String] = challenges.evaluate(stats)
	_check("goal_does_not_repeat", again.is_empty(), str(again))
	stats["stat_top_kmh"] = 210.0
	stats["stat_fines"] = 3.0
	var third: Array[String] = challenges.evaluate(stats)
	_check("multiple_goals", third.has("speed180") and third.has("fines3") and not third.has("drift5000"), str(third))
	_check("persisted", Settings.challenges_done.contains("km25") and Settings.challenges_done.contains("speed180"), Settings.challenges_done)
	var progress: Array[Dictionary] = challenges.progress()
	var done_count: int = 0
	for entry: Dictionary in progress:
		if bool(entry["done"]):
			done_count += 1
	_check("progress_list", progress.size() == DriveChallenges.GOALS.size() and done_count == 3, "done=%d" % done_count)
	Settings.challenges_done = before
	print("CHALLENGES_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])
