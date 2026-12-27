class_name ContractBook
extends RefCounted
## Sequential demo contracts. Evaluation lives in main.gd so the same metrics
## drive both the report and the verifiable objectives.

static func definitions() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	result.append({"id": 0, "title_key": "contract_1_title", "desc_key": "contract_1_desc", "short_key": "contract_1_short", "reward": 400})
	result.append({"id": 1, "title_key": "contract_2_title", "desc_key": "contract_2_desc", "short_key": "contract_2_short", "reward": 650})
	result.append({"id": 2, "title_key": "contract_3_title", "desc_key": "contract_3_desc", "short_key": "contract_3_short", "reward": 900})
	return result
