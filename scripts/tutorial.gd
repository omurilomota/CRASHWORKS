class_name Tutorial
extends RefCounted
## Contextual, dismissible hints. The context is persisted so a player is not
## shown the same onboarding message after every restart.

static func context_for(state_name: String, panel_name: String = "") -> String:
	if panel_name == "configurator":
		return "configurator"
	match state_name:
		"run":
			return "run"
		"replay":
			return "replay"
		_:
			return "lab"


static func text_key(context: String) -> String:
	return "tutorial_" + context
