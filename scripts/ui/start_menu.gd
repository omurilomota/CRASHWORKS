@tool
extends Control
## Start overlay: pick the region, the weather and the time of day, then drive.
## It never pauses the tree, so the world stays live behind the card.

signal start_requested(region: String, weather: String, atmosphere: String, car_style: String, map_id: String)

const ATMOSPHERES: Array[String] = ["auto", "morning", "golden", "overcast", "dusk", "night"]
const WEATHERS: Array[String] = ["auto", "clear", "rain", "snow"]

var region_id: String = DriveRegion.DEFAULT_ID
var weather: String = "clear"
var atmosphere: String = "golden"
var car_style: String = "coupe"
var map_id: String = DriveMap.DEFAULT_ID

var _region_label: Label
var _weather_label: Label
var _atmosphere_label: Label
var _car_label: Label
var _map_label: Label
var _region_note: Label
var _start_button: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	visible = false


func open(p_region: String = "", p_weather: String = "", p_atmosphere: String = "", p_car: String = "coupe", p_map: String = "") -> void:
	map_id = DriveMap.resolve(p_map if p_map != "" else str(Settings.map_id))
	region_id = DriveRegion.resolve(p_region if p_region != "" else DriveRegion.DEFAULT_ID)
	weather = p_weather if WEATHERS.has(p_weather) else DriveRegion.default_weather(region_id)
	atmosphere = p_atmosphere if ATMOSPHERES.has(p_atmosphere) else DriveRegion.default_atmosphere(region_id)
	car_style = p_car if CarModel.STYLES.has(p_car) else "coupe"
	_refresh()
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	if _start_button != null:
		_start_button.grab_focus()


func dismiss() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _cycle_region(step: int) -> void:
	var index: int = DriveRegion.ORDER.find(region_id)
	region_id = DriveRegion.ORDER[(index + step + DriveRegion.ORDER.size()) % DriveRegion.ORDER.size()]
	weather = DriveRegion.default_weather(region_id)
	atmosphere = DriveRegion.default_atmosphere(region_id)
	_refresh()


func _cycle_weather(step: int) -> void:
	var index: int = WEATHERS.find(weather)
	weather = WEATHERS[(index + step + WEATHERS.size()) % WEATHERS.size()]
	_refresh()


func _cycle_atmosphere(step: int) -> void:
	var index: int = ATMOSPHERES.find(atmosphere)
	atmosphere = ATMOSPHERES[(index + step + ATMOSPHERES.size()) % ATMOSPHERES.size()]
	_refresh()


func _cycle_map(step: int) -> void:
	var index: int = DriveMap.ORDER.find(map_id)
	map_id = DriveMap.ORDER[(index + step + DriveMap.ORDER.size()) % DriveMap.ORDER.size()]
	_refresh()


func _cycle_car(step: int) -> void:
	var index: int = CarModel.STYLES.find(car_style)
	car_style = CarModel.STYLES[(index + step + CarModel.STYLES.size()) % CarModel.STYLES.size()]
	_refresh()


func _refresh() -> void:
	_region_label.text = L10n.t("region_%s" % region_id)
	_region_note.text = L10n.t("region_%s_desc" % region_id)
	_weather_label.text = L10n.t("weather_%s" % weather)
	_atmosphere_label.text = L10n.t("atm_%s" % atmosphere)
	_car_label.text = L10n.t("car_%s" % car_style)
	_map_label.text = L10n.t("map_%s" % map_id)


func _build() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.04, 0.05, 0.07, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel: PanelContainer = PanelContainer.new()
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.08, 0.095, 0.12, 0.94)
	panel_style.border_color = Color(1.0, 1.0, 1.0, 0.14)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(18)
	panel_style.content_margin_left = 38.0
	panel_style.content_margin_right = 38.0
	panel_style.content_margin_top = 28.0
	panel_style.content_margin_bottom = 28.0
	panel.add_theme_stylebox_override("panel", panel_style)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	var title: Label = Label.new()
	title.text = "OPEN DRIVE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color(0.99, 0.95, 0.86))
	box.add_child(title)
	var subtitle: Label = Label.new()
	subtitle.text = L10n.t("start_subtitle")
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 17)
	subtitle.add_theme_color_override("font_color", Color(0.82, 0.84, 0.86))
	box.add_child(subtitle)

	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	box.add_child(rows)
	_map_label = _selector_row(rows, L10n.t("start_map"), func() -> void: _cycle_map(-1), func() -> void: _cycle_map(1))
	_region_label = _selector_row(rows, L10n.t("start_region"), func() -> void: _cycle_region(-1), func() -> void: _cycle_region(1))
	_weather_label = _selector_row(rows, L10n.t("start_weather"), func() -> void: _cycle_weather(-1), func() -> void: _cycle_weather(1))
	_atmosphere_label = _selector_row(rows, L10n.t("start_time"), func() -> void: _cycle_atmosphere(-1), func() -> void: _cycle_atmosphere(1))
	_car_label = _selector_row(rows, L10n.t("start_car"), func() -> void: _cycle_car(-1), func() -> void: _cycle_car(1))

	_region_note = Label.new()
	_region_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_region_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_region_note.custom_minimum_size = Vector2(430.0, 0.0)
	_region_note.add_theme_font_size_override("font_size", 15)
	_region_note.add_theme_color_override("font_color", Color(0.8, 0.83, 0.86))
	box.add_child(_region_note)

	_start_button = Button.new()
	_start_button.text = L10n.t("start_go")
	_style_button(_start_button, 24)
	_start_button.custom_minimum_size = Vector2(0.0, 52.0)
	_start_button.pressed.connect(_on_start_pressed)
	box.add_child(_start_button)

	var hint: Label = Label.new()
	hint.text = L10n.t("start_hint")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.66, 0.69, 0.72))
	box.add_child(hint)


func _selector_row(parent: Node, caption: String, on_prev: Callable, on_next: Callable) -> Label:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var name_label: Label = Label.new()
	name_label.text = caption
	name_label.custom_minimum_size = Vector2(150.0, 0.0)
	name_label.add_theme_font_size_override("font_size", 19)
	name_label.add_theme_color_override("font_color", Color(0.8, 0.83, 0.86))
	row.add_child(name_label)
	var prev: Button = Button.new()
	prev.text = "<"
	_style_button(prev, 20)
	prev.custom_minimum_size = Vector2(52.0, 44.0)
	prev.pressed.connect(on_prev)
	row.add_child(prev)
	var value: Label = Label.new()
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.custom_minimum_size = Vector2(230.0, 0.0)
	value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	value.add_theme_font_size_override("font_size", 21)
	value.add_theme_color_override("font_color", Color(1.0, 0.93, 0.78))
	row.add_child(value)
	var next: Button = Button.new()
	next.text = ">"
	_style_button(next, 20)
	next.custom_minimum_size = Vector2(52.0, 44.0)
	next.pressed.connect(on_next)
	row.add_child(next)
	return value


func _style_button(button: Button, font_size: int) -> void:
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2(52.0, 44.0)
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", Color(0.98, 0.96, 0.92))
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.9, 0.66))
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = Color(0.14, 0.16, 0.2, 0.94) if state != "hover" else Color(0.22, 0.24, 0.29, 0.96)
		style.border_color = Color(1.0, 1.0, 1.0, 0.16) if state != "focus" else Color(1.0, 0.82, 0.5, 0.9)
		style.set_border_width_all(1 if state != "focus" else 2)
		style.set_corner_radius_all(10)
		style.content_margin_left = 12.0
		style.content_margin_right = 12.0
		style.content_margin_top = 6.0
		style.content_margin_bottom = 6.0
		button.add_theme_stylebox_override(state, style)


func _on_start_pressed() -> void:
	start_requested.emit(region_id, weather, atmosphere, car_style, map_id)
