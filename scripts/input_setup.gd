class_name InputSetup
extends RefCounted
## Runtime InputMap setup keeps keyboard and gamepad support available in Web
## exports without relying on editor-only input configuration.

static func _key(keycode: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = keycode
	return event


static func _button(button: JoyButton) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	return event


static func _add(action: String, events: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.25)
	for event: Variant in events:
		if event is InputEvent and not InputMap.action_has_event(action, event as InputEvent):
			InputMap.action_add_event(action, event as InputEvent)


static func ensure_actions() -> void:
	_add("cw_launch", [_key(KEY_SPACE), _button(JOY_BUTTON_A)])
	_add("cw_restart", [_key(KEY_R), _button(JOY_BUTTON_Y)])
	_add("cw_camera", [_key(KEY_C), _button(JOY_BUTTON_X)])
	_add("cw_pause", [_key(KEY_ESCAPE), _key(KEY_P), _button(JOY_BUTTON_B), _button(JOY_BUTTON_START)])
	_add("cw_step", [_key(KEY_PERIOD), _button(JOY_BUTTON_LEFT_SHOULDER)])
	_add("cw_free", [_key(KEY_F), _button(JOY_BUTTON_RIGHT_SHOULDER)])
	_add("cw_photo", [_key(KEY_F2), _button(JOY_BUTTON_BACK)])
	_add("cw_slowmo", [_key(KEY_V), _button(JOY_BUTTON_DPAD_UP)])
	_add("cw_replay", [_key(KEY_TAB), _button(JOY_BUTTON_DPAD_DOWN)])
	# GUI navigation remains available to focused buttons and sliders.
	_add("ui_accept", [_button(JOY_BUTTON_A)])
	_add("ui_cancel", [_button(JOY_BUTTON_B)])
