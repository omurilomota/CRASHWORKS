class_name ContractBook
extends RefCounted
## Six sequential, deterministic contracts. Evaluation uses only CrashMetrics
## fields so the same rules drive the report, runners and HUD.

const MAX_CONTRACTS: int = 6


static func definitions() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	result.append({"id": 0, "title_key": "contract_1_title", "desc_key": "contract_1_desc", "short_key": "contract_1_short", "reward": 400})
	result.append({"id": 1, "title_key": "contract_2_title", "desc_key": "contract_2_desc", "short_key": "contract_2_short", "reward": 650})
	result.append({"id": 2, "title_key": "contract_3_title", "desc_key": "contract_3_desc", "short_key": "contract_3_short", "reward": 900})
	result.append({"id": 3, "title_key": "contract_4_title", "desc_key": "contract_4_desc", "short_key": "contract_4_short", "reward": 1100})
	result.append({"id": 4, "title_key": "contract_5_title", "desc_key": "contract_5_desc", "short_key": "contract_5_short", "reward": 1400})
	result.append({"id": 5, "title_key": "contract_6_title", "desc_key": "contract_6_desc", "short_key": "contract_6_short", "reward": 1800})
	return result


static func is_satisfied(index: int, metrics: Dictionary) -> bool:
	match index:
		0:
			return float(metrics.get("impact_speed_kmh", 0.0)) >= 60.0 and float(metrics.get("frontal", 0.0)) >= 0.65
		1:
			return bool(metrics.get("robot_ejected", false)) and float(metrics.get("damage", 0.0)) >= 800.0
		2:
			return int(metrics.get("obstacles_destroyed", 0)) >= 2
		3:
			return float(metrics.get("peak_g", 0.0)) >= 6.0 and float(metrics.get("crush_depth", 0.0)) >= 0.12
		4:
			return int(metrics.get("obstacles_destroyed", 0)) >= 4 and float(metrics.get("damage", 0.0)) >= 1200.0
		5:
			return int(metrics.get("stars", 1)) >= 4 and bool(metrics.get("robot_ejected", false)) and int(metrics.get("score", 0)) >= 2500
		_:
			return false
