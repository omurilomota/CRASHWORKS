@tool
extends Control
## Minimal driving HUD: speed, fading control hint, tiny top-right buttons,
## intro card and touch controls.

signal pause_pressed
signal camera_pressed
signal mute_pressed
signal weather_pressed
signal atmosphere_pressed
signal car_pressed
signal map_pressed

const TEXT_PRIMARY: Color = Color(0.98, 0.96, 0.92)
const TEXT_SOFT: Color = Color(0.98, 0.96, 0.92, 0.72)
const PANEL_BG: Color = Color(0.07, 0.08, 0.1, 0.42)
const PANEL_EDGE: Color = Color(1.0, 1.0, 1.0, 0.18)
const DAMAGE_GOOD: Color = Color(0.48, 0.80, 0.50)
const DAMAGE_WARN: Color = Color(0.96, 0.74, 0.30)
const DAMAGE_BAD: Color = Color(0.93, 0.35, 0.28)
const DAMAGE_BAR_LEFT: float = 28.0
const DAMAGE_BAR_WIDTH: float = 128.0

var touch_steer: float = 0.0
var touch_throttle: bool = false
var touch_brake: bool = false
var touch_handbrake: bool = false
var touch_boost: bool = false

var _speed_label: Label
var _speed_combo_label: Label
var _speed_combo_key: String = ""
var _unit_label: Label
var _hint_label: Label
var _toast_label: Label
var _police_label: Label
var _minimap: Minimap
var _mute_button: Button
var _camera_button: Button
var _weather_button: Button
var _atmosphere_button: Button
var _car_button: Button
var _map_button: Button
var _weather_state_key: String = ""
var _atmosphere_state_key: String = ""
var _car_state_key: String = ""
var _map_state_key: String = ""
var _touch_root: Control
var _intro: Control
var _intro_visible: bool = true
var _hint_timer: float = 9.0
var _toast_timer: float = 0.0
var _left_button: Button
var _right_button: Button
var _gas_button: Button
var _brake_button: Button
var _hand_button: Button
var _boost_button: Button
var race_gauge: RaceGauge
var _showing_touch: bool = false
var _damage_label: Label
var _damage_fill: ColorRect
var _damage_value: float = -1.0
var _drift_label: Label
var _drift_key: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_speed()
	_build_damage()
	_build_drift()
	_build_speed_combo()
	_build_race()
	_build_buttons()
	_build_quick_controls()
	_build_toast()
	_build_police()
	_build_minimap()
	_build_hint()
	_build_touch()
	_build_intro()
	if DisplayServer.is_touchscreen_available():
		_set_touch_visible(true)


func _label(text_value: String, size_px: int, color: Color = TEXT_PRIMARY) -> Label:
	var label: Label = Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 0.75))
	label.add_theme_constant_override("outline_size", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _flat_button(text_value: String, min_size: Vector2, font_size: int = 18) -> Button:
	var button: Button = Button.new()
	button.text = text_value
	button.custom_minimum_size = min_size
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", TEXT_PRIMARY)
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.88, 0.6))
	button.add_theme_color_override("font_pressed_color", Color(1.0, 0.8, 0.4))
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = Color(0.07, 0.08, 0.1, 0.5) if state == "normal" else Color(0.12, 0.13, 0.16, 0.7)
		style.border_color = PANEL_EDGE if state != "pressed" else Color(1.0, 0.8, 0.45, 0.8)
		style.set_border_width_all(1)
		style.set_corner_radius_all(10)
		style.content_margin_left = 10.0
		style.content_margin_right = 10.0
		button.add_theme_stylebox_override(state, style)
	return button


func _build_speed() -> void:
	_speed_label = _label("0", 32)
	_speed_label.visible = false
	_speed_label.anchor_left = 0.0
	_speed_label.anchor_top = 1.0
	_speed_label.anchor_right = 0.0
	_speed_label.anchor_bottom = 1.0
	_speed_label.offset_left = 28.0
	_speed_label.offset_top = -92.0
	_speed_label.offset_right = 200.0
	_speed_label.offset_bottom = -28.0
	add_child(_speed_label)
	_unit_label = _label("km/h", 17, TEXT_SOFT)
	_unit_label.visible = false
	_unit_label.anchor_left = 0.0
	_unit_label.anchor_top = 1.0
	_unit_label.anchor_right = 0.0
	_unit_label.anchor_bottom = 1.0
	_unit_label.offset_left = 116.0
	_unit_label.offset_top = -48.0
	_unit_label.offset_right = 190.0
	_unit_label.offset_bottom = -28.0
	add_child(_unit_label)


func _build_damage() -> void:
	_damage_label = _label("", 15, TEXT_SOFT)
	_place(_damage_label, 0.0, 1.0, 0.0, 1.0, DAMAGE_BAR_LEFT, -134.0, DAMAGE_BAR_LEFT + 200.0, -112.0)
	add_child(_damage_label)
	var track: ColorRect = ColorRect.new()
	track.color = Color(0.07, 0.08, 0.1, 0.5)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(track, 0.0, 1.0, 0.0, 1.0, DAMAGE_BAR_LEFT, -108.0, DAMAGE_BAR_LEFT + DAMAGE_BAR_WIDTH, -101.0)
	add_child(track)
	_damage_fill = ColorRect.new()
	_damage_fill.color = DAMAGE_GOOD
	_damage_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_damage_fill, 0.0, 1.0, 0.0, 1.0, DAMAGE_BAR_LEFT, -108.0, DAMAGE_BAR_LEFT + DAMAGE_BAR_WIDTH, -101.0)
	add_child(_damage_fill)
	set_damage(100.0)


func _build_drift() -> void:
	_drift_label = _label("", 26, TEXT_PRIMARY)
	_drift_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drift_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_place(_drift_label, 0.5, 1.0, 0.5, 1.0, -220.0, -186.0, 220.0, -140.0)
	_drift_label.visible = false
	add_child(_drift_label)


func _build_speed_combo() -> void:
	_speed_combo_label = _label("", 24, Color(0.66, 0.9, 1.0))
	_speed_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speed_combo_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_place(_speed_combo_label, 0.5, 1.0, 0.5, 1.0, -220.0, -228.0, 220.0, -186.0)
	_speed_combo_label.visible = false
	add_child(_speed_combo_label)


func set_speed_combo(is_active: bool, pending_points: float, multiplier: float) -> void:
	if _speed_combo_label == null:
		return
	if not is_active or pending_points < 1.0:
		if _speed_combo_label.visible:
			_speed_combo_label.visible = false
			_speed_combo_key = ""
		return
	var key: String = "%s %d x%.1f" % [L10n.t("hud_speed_combo"), int(round(pending_points)), multiplier]
	if key == _speed_combo_key:
		return
	_speed_combo_key = key
	_speed_combo_label.text = key
	_speed_combo_label.visible = true


func speed_combo_text() -> String:
	return _speed_combo_label.text if _speed_combo_label != null and _speed_combo_label.visible else ""


func _build_race() -> void:
	race_gauge = RaceGauge.new()
	race_gauge.name = "RaceGauge"
	_place(race_gauge, 1.0, 1.0, 1.0, 1.0, -264.0, -204.0, -24.0, -24.0)
	add_child(race_gauge)


## RPM arc, speed, gear and boost bar, pushed from the car every frame.
func set_race(rpm_ratio: float, gear: int, speed_kmh: float, boost_amount: float, boost_active: bool) -> void:
	if race_gauge != null:
		race_gauge.set_state(rpm_ratio, gear, speed_kmh, boost_amount, boost_active)


func _build_buttons() -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.anchor_left = 1.0
	row.anchor_top = 0.0
	row.anchor_right = 1.0
	row.anchor_bottom = 0.0
	row.offset_left = -330.0
	row.offset_top = 14.0
	row.offset_right = -16.0
	row.offset_bottom = 58.0
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_camera_button = _flat_button(L10n.t("hud_camera"), Vector2(92.0, 42.0))
	_camera_button.pressed.connect(func() -> void: camera_pressed.emit())
	row.add_child(_camera_button)
	_mute_button = _flat_button(L10n.t("hud_sound_on"), Vector2(80.0, 42.0))
	_mute_button.pressed.connect(func() -> void: mute_pressed.emit())
	row.add_child(_mute_button)
	var pause_button: Button = _flat_button(L10n.t("hud_pause"), Vector2(84.0, 42.0))
	pause_button.pressed.connect(func() -> void: pause_pressed.emit())
	row.add_child(pause_button)


func _build_quick_controls() -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.anchor_left = 0.0
	row.anchor_top = 0.0
	row.anchor_right = 0.0
	row.anchor_bottom = 0.0
	row.offset_left = 16.0
	row.offset_top = 14.0
	row.offset_right = 760.0
	row.offset_bottom = 54.0
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_weather_button = _flat_button(L10n.t("hud_weather"), Vector2(0.0, 38.0), 15)
	_weather_button.pressed.connect(func() -> void: weather_pressed.emit())
	row.add_child(_weather_button)
	_atmosphere_button = _flat_button(L10n.t("hud_time"), Vector2(0.0, 38.0), 15)
	_atmosphere_button.pressed.connect(func() -> void: atmosphere_pressed.emit())
	row.add_child(_atmosphere_button)
	_car_button = _flat_button(L10n.t("hud_car"), Vector2(0.0, 38.0), 15)
	_car_button.pressed.connect(func() -> void: car_pressed.emit())
	row.add_child(_car_button)
	_map_button = _flat_button(L10n.t("hud_map"), Vector2(0.0, 38.0), 15)
	_map_button.pressed.connect(func() -> void: map_pressed.emit())
	row.add_child(_map_button)


func _quick_text(caption_key: String, mode: String, active: String, prefix: String) -> String:
	if mode == "auto":
		return "%s: %s · %s" % [L10n.t(caption_key), L10n.t("mode_auto"), L10n.t("%s_%s" % [prefix, active])]
	return "%s: %s" % [L10n.t(caption_key), L10n.t("%s_%s" % [prefix, mode])]


func set_weather_state(mode: String, active: String = "") -> void:
	if _weather_button == null:
		return
	var shown: String = active if active != "" else mode
	var key: String = "%s|%s" % [mode, shown]
	if key == _weather_state_key:
		return
	_weather_state_key = key
	_weather_button.text = _quick_text("hud_weather", mode, shown, "weather")


func set_atmosphere_state(mode: String, active: String = "") -> void:
	if _atmosphere_button == null:
		return
	var shown: String = active if active != "" else mode
	var key: String = "%s|%s" % [mode, shown]
	if key == _atmosphere_state_key:
		return
	_atmosphere_state_key = key
	_atmosphere_button.text = _quick_text("hud_time", mode, shown, "atm")


func set_car_state(car_id: String) -> void:
	if _car_button == null or car_id == _car_state_key:
		return
	_car_state_key = car_id
	_car_button.text = "%s: %s" % [L10n.t("hud_car"), L10n.t("car_%s" % car_id)]


func set_map_state(map_id: String) -> void:
	if _map_button == null or map_id == _map_state_key:
		return
	_map_state_key = map_id
	_map_button.text = "%s: %s" % [L10n.t("hud_map"), L10n.t("map_%s" % map_id)]


func _build_toast() -> void:
	_toast_label = _label("", 20, TEXT_PRIMARY)
	_toast_label.anchor_left = 0.5
	_toast_label.anchor_top = 0.0
	_toast_label.anchor_right = 0.5
	_toast_label.anchor_bottom = 0.0
	_toast_label.offset_left = -320.0
	_toast_label.offset_top = 72.0
	_toast_label.offset_right = 320.0
	_toast_label.offset_bottom = 108.0
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.modulate.a = 0.0
	add_child(_toast_label)


func _build_hint() -> void:
	_hint_label = _label(L10n.t("hud_hint"), 17, TEXT_SOFT)
	_hint_label.anchor_left = 0.5
	_hint_label.anchor_top = 1.0
	_hint_label.anchor_right = 0.5
	_hint_label.anchor_bottom = 1.0
	_hint_label.offset_left = -460.0
	_hint_label.offset_top = -66.0
	_hint_label.offset_right = 460.0
	_hint_label.offset_bottom = -30.0
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_hint_label)


func _build_touch() -> void:
	_touch_root = Control.new()
	_touch_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_touch_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_root.visible = false
	add_child(_touch_root)
	_left_button = _flat_button("<", Vector2(92.0, 92.0), 34)
	_place(_left_button, 0.0, 1.0, 0.0, 1.0, 24.0, -136.0, 116.0, -44.0)
	_left_button.button_down.connect(func() -> void: touch_steer = -1.0)
	_left_button.button_up.connect(func() -> void: touch_steer = maxf(touch_steer, 0.0) if touch_steer < 0.0 else touch_steer)
	_touch_root.add_child(_left_button)
	_right_button = _flat_button(">", Vector2(92.0, 92.0), 34)
	_place(_right_button, 0.0, 1.0, 0.0, 1.0, 124.0, -136.0, 216.0, -44.0)
	_right_button.button_down.connect(func() -> void: touch_steer = 1.0)
	_right_button.button_up.connect(func() -> void: touch_steer = 0.0 if touch_steer > 0.0 else touch_steer)
	_touch_root.add_child(_right_button)
	_brake_button = _flat_button(L10n.t("touch_brake"), Vector2(86.0, 86.0), 15)
	_place(_brake_button, 1.0, 1.0, 1.0, 1.0, -210.0, -130.0, -124.0, -44.0)
	_brake_button.button_down.connect(func() -> void: touch_brake = true)
	_brake_button.button_up.connect(func() -> void: touch_brake = false)
	_touch_root.add_child(_brake_button)
	_gas_button = _flat_button(L10n.t("touch_gas"), Vector2(104.0, 104.0), 18)
	_place(_gas_button, 1.0, 1.0, 1.0, 1.0, -116.0, -148.0, -12.0, -44.0)
	_gas_button.button_down.connect(func() -> void: touch_throttle = true)
	_gas_button.button_up.connect(func() -> void: touch_throttle = false)
	_touch_root.add_child(_gas_button)
	_hand_button = _flat_button(L10n.t("touch_hand"), Vector2(104.0, 50.0), 14)
	_place(_hand_button, 1.0, 1.0, 1.0, 1.0, -116.0, -206.0, -12.0, -156.0)
	_hand_button.button_down.connect(func() -> void: touch_handbrake = true)
	_hand_button.button_up.connect(func() -> void: touch_handbrake = false)
	_touch_root.add_child(_hand_button)
	_boost_button = _flat_button(L10n.t("touch_boost"), Vector2(104.0, 50.0), 14)
	_place(_boost_button, 1.0, 1.0, 1.0, 1.0, -116.0, -264.0, -12.0, -214.0)
	_boost_button.button_down.connect(func() -> void: touch_boost = true)
	_boost_button.button_up.connect(func() -> void: touch_boost = false)
	_touch_root.add_child(_boost_button)


func _place(control: Control, l: float, t: float, r: float, b: float, ol: float, ot: float, or_: float, ob: float) -> void:
	control.anchor_left = l
	control.anchor_top = t
	control.anchor_right = r
	control.anchor_bottom = b
	control.offset_left = ol
	control.offset_top = ot
	control.offset_right = or_
	control.offset_bottom = ob


func _build_intro() -> void:
	_intro = ColorRect.new()
	_intro.color = Color(0.055, 0.065, 0.08, 0.6)
	_intro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_intro.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_intro)
	var box: VBoxContainer = VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_intro.add_child(box)
	var title: Label = _label("OPEN DRIVE", 76, TEXT_PRIMARY)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var subtitle: Label = _label(L10n.t("intro_subtitle"), 20, TEXT_SOFT)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle)
	var prompt: Label = _label(L10n.t("intro_prompt"), 22, Color(1.0, 0.9, 0.72))
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(prompt)


func _input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if event is InputEventScreenTouch:
		if (event as InputEventScreenTouch).pressed:
			if not _showing_touch:
				_set_touch_visible(true)
	if not _intro_visible:
		return
	var dismissed: bool = false
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		dismissed = true
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		dismissed = true
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		dismissed = true
	if dismissed:
		dismiss_intro()


func dismiss_intro() -> void:
	if not _intro_visible:
		return
	_intro_visible = false
	if _intro != null:
		_intro.visible = false


func intro_visible() -> bool:
	return _intro_visible


func _set_touch_visible(value: bool) -> void:
	_showing_touch = value
	_touch_root.visible = value


func set_speed(kmh: float) -> void:
	_speed_label.text = str(int(round(kmh)))


func set_damage(health: float) -> void:
	var value: float = clampf(health, 0.0, 100.0)
	if is_equal_approx(value, _damage_value):
		return
	_damage_value = value
	_damage_label.text = L10n.t("hud_damage") % int(round(value))
	_damage_fill.offset_right = DAMAGE_BAR_LEFT + DAMAGE_BAR_WIDTH * value / 100.0
	var tint: Color = DAMAGE_GOOD
	if value < 30.0:
		tint = DAMAGE_BAD
	elif value < 70.0:
		tint = DAMAGE_WARN
	_damage_fill.color = tint
	_damage_label.add_theme_color_override("font_color", TEXT_SOFT if value >= 70.0 else tint)


func damage_text() -> String:
	return _damage_label.text


## Live drift readout: hidden while cruising, shows the running combo and
## multiplier while sliding.
func set_drift(is_active: bool, pending_points: float, multiplier: float) -> void:
	if _drift_label == null:
		return
	if not is_active or pending_points < 1.0:
		if _drift_label.visible:
			_drift_label.visible = false
			_drift_key = ""
		return
	var key: String = "%s %d x%.1f" % [L10n.t("hud_drift"), int(round(pending_points)), multiplier]
	if key == _drift_key:
		return
	_drift_key = key
	_drift_label.text = key
	_drift_label.visible = true


func drift_text() -> String:
	return _drift_label.text if _drift_label != null and _drift_label.visible else ""


func set_muted(muted: bool) -> void:
	_mute_button.text = L10n.t("hud_sound_off") if muted else L10n.t("hud_sound_on")


func set_camera_mode(mode: String) -> void:
	match mode:
		"chase":
			_camera_button.text = L10n.t("cam_chase")
		"wide":
			_camera_button.text = L10n.t("cam_wide")
		"hood":
			_camera_button.text = L10n.t("cam_hood")


class Minimap:
	extends Control
	var points: PackedVector2Array = PackedVector2Array()
	var marks: Array = []
	var car_x: float = 0.0

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.10, 0.72), true)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.36, 0.42, 0.50, 0.85), false, 1.5)
		if points.size() >= 2:
			draw_polyline(points, Color(0.86, 0.88, 0.92, 0.92), 3.0, true)
		for mark: Dictionary in marks:
			draw_circle(mark["p"] as Vector2, 3.5, mark["color"] as Color)
		draw_circle(Vector2(size.x * 0.5 + car_x, size.y * 0.80), 3.4, Color(1.0, 0.48, 0.22))


func _build_minimap() -> void:
	_minimap = Minimap.new()
	_minimap.name = "Minimap"
	_minimap.anchor_left = 1.0
	_minimap.anchor_top = 1.0
	_minimap.anchor_right = 1.0
	_minimap.anchor_bottom = 1.0
	_minimap.offset_left = -176.0
	_minimap.offset_top = -348.0
	_minimap.offset_right = -16.0
	_minimap.offset_bottom = -218.0
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap.visible = false
	add_child(_minimap)


func set_minimap(points: PackedVector2Array, marks: Array, car_x: float) -> void:
	if _minimap == null:
		return
	_minimap.points = points
	_minimap.marks = marks
	_minimap.car_x = car_x
	_minimap.visible = points.size() >= 2
	_minimap.queue_redraw()


func _build_police() -> void:
	_police_label = _label("", 18, Color(1.0, 0.36, 0.30))
	_police_label.anchor_left = 0.5
	_police_label.anchor_top = 0.0
	_police_label.anchor_right = 0.5
	_police_label.anchor_bottom = 0.0
	_police_label.offset_left = -320.0
	_police_label.offset_top = 34.0
	_police_label.offset_right = 320.0
	_police_label.offset_bottom = 62.0
	_police_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_police_label.modulate.a = 0.0
	add_child(_police_label)


func set_police_state(active: bool, text_value: String = "") -> void:
	if _police_label == null:
		return
	_police_label.text = text_value
	_police_label.modulate.a = 1.0 if active else 0.0


func show_toast(text_value: String) -> void:
	_toast_label.text = text_value
	_toast_timer = 2.2


func show_hint_again() -> void:
	_hint_timer = 7.0
	_hint_label.visible = true
	_hint_label.modulate.a = 1.0


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		_toast_label.modulate.a = clampf(_toast_timer / 0.5, 0.0, 1.0)
	else:
		_toast_label.modulate.a = 0.0
	if _hint_timer > 0.0:
		_hint_timer -= delta
		_hint_label.modulate.a = clampf(_hint_timer / 1.5, 0.0, 1.0)
	elif _hint_label.visible:
		_hint_label.visible = false
