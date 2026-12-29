class_name QualityDirector
extends RefCounted
## Hysteretic auto-quality. It only chooses a tier; LabWorld owns the actual
## rendering/debris changes so manual quality remains deterministic in tests.

var tier: String = "high"
var bad_samples: int = 0
var good_samples: int = 0


func reset(value: String = "high") -> void:
	tier = value if value in ["low", "medium", "high"] else "high"
	bad_samples = 0
	good_samples = 0


func update(_delta: float, fps: float, draw_calls: float, active_bodies: int, body_budget: int = 70, draw_budget: float = 150.0) -> String:
	var bad: bool = fps < 42.0 or draw_calls > draw_budget or active_bodies > body_budget
	var good: bool = fps >= 57.0 and draw_calls <= 130.0 and active_bodies <= mini(body_budget, 60)
	if bad:
		bad_samples += 1
		good_samples = 0
	elif good:
		good_samples += 1
		bad_samples = 0
	else:
		bad_samples = 0
		good_samples = 0
	if bad_samples >= 2:
		if tier == "high":
			tier = "medium"
		elif tier == "medium":
			tier = "low"
		bad_samples = 0
	elif good_samples >= 4:
		if tier == "low":
			tier = "medium"
		elif tier == "medium":
			tier = "high"
		good_samples = 0
	return tier
