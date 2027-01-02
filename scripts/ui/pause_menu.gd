@tool
extends Control
## Pause overlay with the handful of actions the sandbox needs.

signal resume_requested
signal reset_road_requested
signal restart_requested
signal restore_requested
signal sound_toggled
signal volume_changed(value: float)
signal tuning_step(kind: String)

var _panel: PanelContainer
var _sound_button: Button
var _volume: HSlider
var _first_button: Button
var _paint_button: Button
var _engine_button: Button
var _turbo_button: Button
var _rim_button: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	visible = false


func _style_button(button: Button, font_size: int = 20) -> void:
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2(300.0, 46.0)
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", Color(0.98, 0.96, 0.92))
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.9, 0.66))
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = Color(0.13, 0.15, 0.18, 0.92) if state != "hover" else Color(0.2, 0.22, 0.27, 0.95)
		style.border_color = Color(1.0, 1.0, 1.0, 0.16) if state != "focus" else Color(1.0, 0.82, 0.5, 0.9)
		style.set_border_width_all(1 if state != "focus" else 2)
		style.set_corner_radius_all(10)
		style.content_margin_left = 16.0
		style.content_margin_right = 16.0
		style.content_margin_top = 8.0
		style.content_margin_bottom = 8.0
		button.add_theme_stylebox_override(state, style)


func _build() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.04, 0.05, 0.07, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_panel = PanelContainer.new()
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.09, 0.1, 0.125, 0.96)
	panel_style.border_color = Color(1.0, 1.0, 1.0, 0.14)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(16)
	panel_style.content_margin_left = 32.0
	panel_style.content_margin_right = 32.0
	panel_style.content_margin_top = 26.0
	panel_style.content_margin_bottom = 26.0
	_panel.add_theme_stylebox_override("panel", panel_style)
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(box)
	var title: Label = Label.new()
	title.text = L10n.t("pause_title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.98, 0.96, 0.92))
	box.add_child(title)
	_first_button = _menu_button(L10n.t("pause_continue"), func() -> void: resume_requested.emit())
	box.add_child(_first_button)
	box.add_child(_menu_button(L10n.t("pause_reset_road"), func() -> void: reset_road_requested.emit()))
	box.add_child(_menu_button(L10n.t("pause_restart"), func() -> void: restart_requested.emit()))
	box.add_child(_menu_button(L10n.t("pause_restore"), func() -> void: restore_requested.emit()))
	_paint_button = _menu_button(L10n.t("tuning_paint"), func() -> void: tuning_step.emit("paint"))
	_engine_button = _menu_button(L10n.t("tuning_engine"), func() -> void: tuning_step.emit("engine"))
	_turbo_button = _menu_button(L10n.t("tuning_turbo"), func() -> void: tuning_step.emit("turbo"))
	_rim_button = _menu_button(L10n.t("tuning_rim"), func() -> void: tuning_step.emit("rim"))
	box.add_child(_paint_button)
	box.add_child(_engine_button)
	box.add_child(_turbo_button)
	box.add_child(_rim_button)
	refresh_tuning()
	_sound_button = _menu_button(L10n.t("pause_sound"), func() -> void: sound_toggled.emit())
	box.add_child(_sound_button)
	var volume_row: HBoxContainer = HBoxContainer.new()
	volume_row.add_theme_constant_override("separation", 12)
	box.add_child(volume_row)
	var volume_label: Label = Label.new()
	volume_label.text = L10n.t("pause_volume")
	volume_label.add_theme_font_size_override("font_size", 17)
	volume_label.add_theme_color_override("font_color", Color(0.98, 0.96, 0.92, 0.8))
	volume_row.add_child(volume_label)
	_volume = HSlider.new()
	_volume.min_value = 0.0
	_volume.max_value = 1.0
	_volume.step = 0.02
	_volume.value = Settings.volume
	_volume.custom_minimum_size = Vector2(190.0, 36.0)
	_volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_volume.value_changed.connect(func(value: float) -> void: volume_changed.emit(value))
	volume_row.add_child(_volume)
	var controls_title: Label = Label.new()
	controls_title.text = L10n.t("pause_controls")
	controls_title.add_theme_font_size_override("font_size", 16)
	controls_title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.6))
	box.add_child(controls_title)
	var controls: Label = Label.new()
	controls.text = L10n.t("pause_controls_text")
	controls.add_theme_font_size_override("font_size", 15)
	controls.add_theme_color_override("font_color", Color(0.98, 0.96, 0.92, 0.78))
	controls.add_theme_constant_override("line_spacing", 4)
	box.add_child(controls)


func _menu_button(text_value: String, callback: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text_value
	_style_button(button)
	button.pressed.connect(callback)
	return button


## Refreshes the tuning rows from Settings (paint, engine map, turbo level).
func refresh_tuning() -> void:
	if _paint_button == null:
		return
	var paint_index: int = Settings.tuning_paint
	var paint_key: String = "tuning_paint_stock" if paint_index < 0 else "tuning_paint_%d" % paint_index
	_paint_button.text = "%s: %s" % [L10n.t("tuning_paint"), L10n.t(paint_key)]
	_engine_button.text = "%s: %s" % [L10n.t("tuning_engine"), L10n.t("tuning_engine_%d" % Settings.tuning_engine)]
	_rim_button.text = "%s: %s" % [L10n.t("tuning_rim"), L10n.t("tuning_rim_%d" % Settings.tuning_rim)]
	_turbo_button.text = "%s: %s" % [L10n.t("tuning_turbo"), L10n.t("tuning_turbo_%d" % Settings.tuning_turbo)]


func open() -> void:
	refresh_tuning()
	visible = true
	_volume.value = Settings.volume
	if _first_button != null:
		_first_button.grab_focus()


func close() -> void:
	visible = false


func set_muted(muted: bool) -> void:
	_sound_button.text = L10n.t("pause_muted") if muted else L10n.t("pause_sound")
