class_name CrashHUD
extends CanvasLayer

const ThemeFactory = preload("res://scripts/theme_factory.gd")
const ContractBook = preload("res://scripts/contract_book.gd")
const ReplayTimeline = preload("res://scripts/ui/replay_timeline.gd")
const Tutorial = preload("res://scripts/tutorial.gd")

## Telemetry-style UI. All game text goes through L10n; numeric readouts and
## units are locale-neutral. Containers keep the chamber visible between panels.

signal action_requested(action: String, value: String)

var controller: Node
var root: Control
var top_panel: PanelContainer
var bottom_panel: PanelContainer
var top_vertical: VBoxContainer
var bottom_vertical: VBoxContainer
var modal_panel: PanelContainer
var modal_scroll: ScrollContainer
var modal_box: VBoxContainer
var title_label: Label
var mode_label: Label
var money_label: Label
var mute_button: Button
var zen_button: Button
var daily_button: Button
var status_label: Label
var tutorial_row: HFlowContainer
var tutorial_label: Label
var tutorial_button: Button
var config_row: HFlowContainer
var obstacle_row: HFlowContainer
var launch_row: HFlowContainer
var replay_row: HFlowContainer
var angle_slider: HSlider
var position_slider: HSlider
var obstacle_label: Label
var power_bar: ProgressBar
var launch_button: Button
var camera_button: Button
var slowmo_button: Button
var replay_button: Button
var report_button: Button
var restart_button: Button
var replay_play_button: Button
var scrub_slider: HSlider
var speed_slider: HSlider
var replay_angle_slider: HSlider
var replay_angle_button: Button
var timeline: ReplayTimeline
var time_scale_slider: HSlider
var kmh_input: SpinBox
var angle_input: SpinBox
var position_input: SpinBox
var preset_name_input: LineEdit
var random_seed_input: SpinBox
var toast_label: Label
var toast_expiry: int = 0
var current_panel: String = ""
var state_name: String = "lab"
var report_data: Dictionary = {}
var comparison_data: Dictionary = {}


func setup(p_controller: Node) -> void:
	controller = p_controller
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.name = "HUDRoot"
	root.theme = ThemeFactory.make_theme(bool(GameState.get_setting("high_contrast")))
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_build_top()
	_build_bottom()
	_build_modal()
	_build_toast()
	_make_accessible_tree(root)
	refresh()


func _make_accessible_tree(node: Node) -> void:
	if node is Button or node is Slider or node is LineEdit or node is OptionButton or node is ScrollContainer:
		ThemeFactory.accessible(node as Control)
	for child: Node in node.get_children():
		_make_accessible_tree(child)


func _build_top() -> void:
	top_panel = ThemeFactory.panel(ThemeFactory.STEEL.darkened(0.2))
	top_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_panel.offset_left = 12
	top_panel.offset_top = 10
	top_panel.offset_right = -12
	top_panel.offset_bottom = 124
	root.add_child(top_panel)
	var vertical: VBoxContainer = VBoxContainer.new()
	top_vertical = vertical
	vertical.add_theme_constant_override("separation", 4)
	top_panel.add_child(vertical)
	var first_row: HBoxContainer = HBoxContainer.new()
	vertical.add_child(first_row)
	title_label = ThemeFactory.label("CRASHWORKS", 27, ThemeFactory.AMBER)
	first_row.add_child(title_label)
	mode_label = ThemeFactory.label("", 18, ThemeFactory.CYAN)
	first_row.add_child(mode_label)
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	first_row.add_child(spacer)
	money_label = ThemeFactory.label("", 21, ThemeFactory.SUCCESS)
	first_row.add_child(money_label)
	mute_button = ThemeFactory.button("", 140)
	mute_button.pressed.connect(_emit.bind("mute", ""))
	first_row.add_child(mute_button)
	var nav_row: HFlowContainer = HFlowContainer.new()
	nav_row.add_theme_constant_override("h_separation", 6)
	nav_row.add_theme_constant_override("v_separation", 6)
	vertical.add_child(nav_row)
	nav_row.add_child(_nav_button(L10n.tr_text("garage"), "garage", 125))
	nav_row.add_child(_nav_button(L10n.tr_text("contract"), "contracts", 125))
	nav_row.add_child(_nav_button(L10n.tr_text("settings"), "settings", 125))
	zen_button = _nav_button(L10n.tr_text("zen_off"), "zen", 125)
	nav_row.add_child(zen_button)
	daily_button = _nav_button(L10n.tr_text("daily"), "daily", 135)
	nav_row.add_child(daily_button)
	nav_row.add_child(_nav_button(L10n.tr_text("pause"), "pause", 105))
	nav_row.add_child(_nav_button(L10n.tr_text("vehicles"), "vehicles", 125))
	nav_row.add_child(_nav_button(L10n.tr_text("configurator"), "configurator", 135))


func _nav_button(text_value: String, action: String, width: float) -> Button:
	var button: Button = ThemeFactory.button(text_value, width)
	button.pressed.connect(_emit.bind(action, ""))
	return button


func _build_bottom() -> void:
	bottom_panel = ThemeFactory.panel(ThemeFactory.AMBER.darkened(0.25))
	bottom_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_panel.offset_left = 12
	bottom_panel.offset_top = -290
	bottom_panel.offset_right = -12
	bottom_panel.offset_bottom = -12
	root.add_child(bottom_panel)
	var vertical: VBoxContainer = VBoxContainer.new()
	bottom_vertical = vertical
	vertical.add_theme_constant_override("separation", 5)
	bottom_panel.add_child(vertical)
	status_label = ThemeFactory.label("", 19, ThemeFactory.CYAN)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vertical.add_child(status_label)
	tutorial_row = HFlowContainer.new()
	tutorial_row.add_theme_constant_override("h_separation", 7)
	vertical.add_child(tutorial_row)
	tutorial_label = ThemeFactory.label("", 17, ThemeFactory.STEEL)
	tutorial_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tutorial_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tutorial_row.add_child(tutorial_label)
	tutorial_button = ThemeFactory.button(L10n.tr_text("tutorial_dismiss"), 110)
	tutorial_button.pressed.connect(_emit.bind("tutorial_dismiss", ""))
	tutorial_row.add_child(tutorial_button)
	config_row = HFlowContainer.new()
	config_row.add_theme_constant_override("h_separation", 8)
	config_row.add_theme_constant_override("v_separation", 6)
	vertical.add_child(config_row)
	config_row.add_child(ThemeFactory.label(L10n.tr_text("angle"), 18, ThemeFactory.BONE))
	angle_slider = HSlider.new()
	angle_slider.min_value = -10
	angle_slider.max_value = 35
	angle_slider.step = 1
	angle_slider.custom_minimum_size = Vector2(150, 34)
	angle_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	angle_slider.value_changed.connect(_on_slider.bind("angle"))
	config_row.add_child(angle_slider)
	config_row.add_child(ThemeFactory.label(L10n.tr_text("position"), 18, ThemeFactory.BONE))
	position_slider = HSlider.new()
	position_slider.min_value = -4
	position_slider.max_value = 4
	position_slider.step = 0.5
	position_slider.custom_minimum_size = Vector2(120, 34)
	position_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	position_slider.value_changed.connect(_on_slider.bind("position"))
	config_row.add_child(position_slider)
	obstacle_row = HFlowContainer.new()
	obstacle_row.add_theme_constant_override("h_separation", 5)
	obstacle_row.add_theme_constant_override("v_separation", 5)
	vertical.add_child(obstacle_row)
	obstacle_label = ThemeFactory.label("", 17, ThemeFactory.STEEL)
	obstacle_row.add_child(obstacle_label)
	for kind: String in ["bricks", "ramp", "concrete", "boxes", "barrel"]:
		obstacle_row.add_child(_nav_button(L10n.tr_text(kind), "place_" + kind, 145))
	obstacle_row.add_child(_nav_button(L10n.tr_text("clear_obstacles"), "clear_obstacles", 105))
	launch_row = HFlowContainer.new()
	launch_row.add_theme_constant_override("h_separation", 7)
	launch_row.add_theme_constant_override("v_separation", 7)
	vertical.add_child(launch_row)
	power_bar = ProgressBar.new()
	power_bar.min_value = 0
	power_bar.max_value = 100
	power_bar.show_percentage = false
	power_bar.custom_minimum_size = Vector2(180, 42)
	power_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	launch_row.add_child(power_bar)
	launch_row.add_child(ThemeFactory.label(L10n.tr_text("time_scale"), 17, ThemeFactory.CYAN))
	time_scale_slider = HSlider.new()
	time_scale_slider.min_value = 0.05
	time_scale_slider.max_value = 2.0
	time_scale_slider.step = 0.05
	time_scale_slider.custom_minimum_size = Vector2(120, 44)
	time_scale_slider.value_changed.connect(_on_slider.bind("time_scale"))
	launch_row.add_child(time_scale_slider)
	launch_button = ThemeFactory.button(L10n.tr_text("hold_launch"), 220)
	launch_button.button_down.connect(_emit.bind("charge_start", ""))
	launch_button.button_up.connect(_emit.bind("charge_release", ""))
	launch_row.add_child(launch_button)
	slowmo_button = _nav_button(L10n.tr_text("slowmo"), "slowmo", 125)
	launch_row.add_child(slowmo_button)
	camera_button = _nav_button(L10n.tr_text("camera"), "camera", 115)
	launch_row.add_child(camera_button)
	launch_row.add_child(_nav_button(L10n.tr_text("camera_free"), "camera_free", 125))
	launch_row.add_child(_nav_button(L10n.tr_text("camera_photo"), "camera_photo", 125))
	replay_button = _nav_button(L10n.tr_text("replay"), "replay", 115)
	launch_row.add_child(replay_button)
	report_button = _nav_button(L10n.tr_text("report_tab"), "report", 155)
	launch_row.add_child(report_button)
	restart_button = _nav_button(L10n.tr_text("restart"), "restart", 145)
	launch_row.add_child(restart_button)
	replay_row = HFlowContainer.new()
	replay_row.add_theme_constant_override("h_separation", 6)
	replay_row.add_theme_constant_override("v_separation", 6)
	vertical.add_child(replay_row)
	replay_play_button = _nav_button(L10n.tr_text("replay_pause"), "replay_play", 100)
	replay_row.add_child(replay_play_button)
	timeline = ReplayTimeline.new()
	timeline.seek_requested.connect(_on_timeline_seek)
	replay_row.add_child(timeline)
	replay_row.add_child(_nav_button(L10n.tr_text("frame_step"), "replay_frame_step", 125))
	replay_row.add_child(_nav_button(L10n.tr_text("loop_a"), "replay_loop_a", 105))
	replay_row.add_child(_nav_button(L10n.tr_text("loop_b"), "replay_loop_b", 105))
	replay_row.add_child(_nav_button(L10n.tr_text("loop_toggle"), "replay_loop", 105))
	replay_row.add_child(ThemeFactory.label(L10n.tr_text("scrub"), 17, ThemeFactory.CYAN))
	scrub_slider = HSlider.new()
	scrub_slider.min_value = 0
	scrub_slider.max_value = 1
	scrub_slider.step = 0.01
	scrub_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scrub_slider.custom_minimum_size = Vector2(150, 34)
	scrub_slider.value_changed.connect(_on_slider.bind("replay_seek"))
	replay_row.add_child(scrub_slider)
	replay_row.add_child(ThemeFactory.label(L10n.tr_text("replay_speed"), 17, ThemeFactory.CYAN))
	speed_slider = HSlider.new()
	speed_slider.min_value = 0.05
	speed_slider.max_value = 2.0
	speed_slider.step = 0.05
	speed_slider.custom_minimum_size = Vector2(110, 34)
	speed_slider.value_changed.connect(_on_slider.bind("replay_speed"))
	replay_row.add_child(speed_slider)
	replay_row.add_child(ThemeFactory.label(L10n.tr_text("replay_angle"), 17, ThemeFactory.CYAN))
	replay_angle_slider = HSlider.new()
	replay_angle_slider.min_value = -180
	replay_angle_slider.max_value = 180
	replay_angle_slider.step = 1
	replay_angle_slider.focus_mode = Control.FOCUS_ALL
	replay_angle_slider.custom_minimum_size = Vector2(120, 34)
	replay_angle_slider.value_changed.connect(_on_slider.bind("replay_angle"))
	replay_row.add_child(replay_angle_slider)
	replay_angle_button = _nav_button(L10n.tr_text("replay_angle_override"), "replay_angle_toggle", 155)
	replay_row.add_child(replay_angle_button)
	replay_row.add_child(_nav_button(L10n.tr_text("camera_orbit"), "camera_orbit", 100))
	replay_row.add_child(_nav_button(L10n.tr_text("camera_close"), "camera_close", 130))
	replay_row.add_child(_nav_button(L10n.tr_text("camera_chase"), "camera_chase", 110))


func _build_modal() -> void:
	modal_panel = ThemeFactory.panel(ThemeFactory.CYAN.darkened(0.2))
	modal_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_panel.offset_left = 80
	modal_panel.offset_top = 190
	modal_panel.offset_right = -80
	modal_panel.offset_bottom = -20
	modal_panel.visible = false
	root.add_child(modal_panel)
	modal_scroll = ScrollContainer.new()
	modal_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_panel.add_child(modal_scroll)
	modal_box = VBoxContainer.new()
	modal_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_box.add_theme_constant_override("separation", 10)
	modal_scroll.add_child(modal_box)


func _build_toast() -> void:
	toast_label = ThemeFactory.label("", 21, ThemeFactory.AMBER)
	toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_label.offset_left = -330
	toast_label.offset_top = 136
	toast_label.offset_right = 330
	toast_label.offset_bottom = 182
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label.visible = false
	root.add_child(toast_label)


func _emit(action: String, value: String) -> void:
	AudioManager.play_ui("click")
	action_requested.emit(action, value)


func _on_slider(value: float, action: String) -> void:
	action_requested.emit(action, str(value))


func _on_timeline_seek(value: float) -> void:
	action_requested.emit("replay_seek", str(value))


func _on_bool_action(value: bool, action: String) -> void:
	_emit(action, "true" if value else "false")


func _on_option_selected(index: int, action: String) -> void:
	var values: Array[String] = []
	if action == "quality_set":
		values = ["auto", "low", "medium", "high"]
	else:
		values = ["en", "pt"]
	if index >= 0 and index < values.size():
		_emit(action, values[index])


func set_high_contrast(value: bool) -> void:
	if root != null:
		root.theme = ThemeFactory.make_theme(value)
	refresh()


func refresh() -> void:
	if controller == null or not is_instance_valid(controller):
		return
	var snapshot_value: Variant = controller.call("get_ui_snapshot")
	if typeof(snapshot_value) != TYPE_DICTIONARY:
		return
	var snap: Dictionary = snapshot_value
	state_name = str(snap.get("state", "lab"))
	money_label.text = "%s: $%d" % [L10n.tr_text("money"), int(snap.get("money", 0))]
	var zen_text: String = L10n.tr_text("zen_on") if bool(snap.get("zen", false)) else L10n.tr_text("zen_off")
	mode_label.text = L10n.tr_text("zen") if bool(snap.get("zen", false)) else L10n.tr_text(state_name)
	zen_button.text = zen_text
	if daily_button != null:
		daily_button.text = L10n.tr_text("daily_on") if bool(snap.get("daily", false)) else L10n.tr_text("daily_off")
	mute_button.text = L10n.tr_text("sound_off") if bool(snap.get("muted", false)) else L10n.tr_text("sound_on")
	status_label.text = _status_text(snap)
	var tutorial_context: String = Tutorial.context_for(state_name, current_panel)
	tutorial_row.visible = not GameState.is_tutorial_seen(tutorial_context)
	tutorial_label.text = L10n.tr_text(Tutorial.text_key(tutorial_context))
	power_bar.set_value_no_signal(float(snap.get("power", 0.0)) * 100.0)
	angle_slider.set_value_no_signal(float(snap.get("angle", 0.0)))
	position_slider.set_value_no_signal(float(snap.get("position", 0.0)))
	obstacle_label.text = "%s %d/8" % [L10n.tr_text("obstacle_count"), int(snap.get("obstacle_count", 0))]
	var lab: bool = state_name == "lab"
	var running: bool = state_name == "run"
	var replay: bool = state_name == "replay"
	config_row.visible = lab
	obstacle_row.visible = lab
	launch_button.visible = lab
	power_bar.visible = lab or running
	slowmo_button.visible = lab or running
	slowmo_button.text = L10n.tr_text("slowmo") + (" ✓" if bool(snap.get("slowmo", false)) else "")
	camera_button.visible = lab or running or replay
	replay_button.visible = running or replay
	replay_button.text = L10n.tr_text("replay_pause") if replay and bool(snap.get("replay_playing", false)) else L10n.tr_text("replay")
	report_button.visible = running or replay
	restart_button.visible = true
	replay_row.visible = replay
	replay_play_button.text = L10n.tr_text("replay_pause") if bool(snap.get("replay_playing", false)) else L10n.tr_text("replay_play")
	scrub_slider.max_value = maxf(0.01, float(snap.get("replay_duration", 1.0)))
	scrub_slider.set_value_no_signal(float(snap.get("replay_time", 0.0)))
	speed_slider.set_value_no_signal(float(snap.get("replay_speed", 0.35)))
	if replay_angle_slider != null and not replay_angle_slider.has_focus():
		replay_angle_slider.set_value_no_signal(float(snap.get("replay_angle_yaw", 30.0)))
	if replay_angle_button != null:
		replay_angle_button.text = L10n.tr_text("replay_angle_off") if bool(snap.get("replay_angle_override", false)) else L10n.tr_text("replay_angle_override")
	time_scale_slider.set_value_no_signal(float(snap.get("time_scale", 1.0)))
	var markers_value: Variant = snap.get("replay_markers", [])
	if typeof(markers_value) == TYPE_ARRAY:
		var markers: Array = markers_value
		timeline.set_timeline(float(snap.get("replay_duration", 1.0)), float(snap.get("replay_time", 0.0)), markers)
	if current_panel == "configurator":
		if kmh_input != null and not kmh_input.has_focus():
			kmh_input.set_value_no_signal(float(snap.get("launch_kmh", 0.0)))
		if angle_input != null and not angle_input.has_focus():
			angle_input.set_value_no_signal(float(snap.get("angle", 0.0)))
		if position_input != null and not position_input.has_focus():
			position_input.set_value_no_signal(float(snap.get("position", 0.0)))


func _status_text(snap: Dictionary) -> String:
	match state_name:
		"lab":
			return "%s  |  %s  |  %s %d%%" % [L10n.tr_text("lab"), L10n.tr_text("hold_launch"), L10n.tr_text("power"), int(float(snap.get("power", 0.0)) * 100.0)]
		"run":
			if bool(snap.get("sim_paused", false)):
				return L10n.tr_text("pause_title")
			return "%s  |  %s %d%%  |  %s" % [L10n.tr_text("run"), L10n.tr_text("power"), int(float(snap.get("power", 0.0)) * 100.0), L10n.tr_text("camera")]
		"replay":
			return "%s  |  %s" % [L10n.tr_text("replay_state"), L10n.tr_text("replay_hint")]
		"report":
			return L10n.tr_text("report_title")
		"paused":
			return L10n.tr_text("pause_title")
		_:
			return L10n.tr_text("lab")


func show_toast(text_value: String) -> void:
	toast_label.text = text_value
	toast_label.visible = true
	toast_expiry = Time.get_ticks_msec() + 2400


func _process(_delta: float) -> void:
	_fit_panels()
	if toast_label.visible and Time.get_ticks_msec() >= toast_expiry:
		toast_label.visible = false


func _fit_panels() -> void:
	if top_panel == null or bottom_panel == null or top_vertical == null or bottom_vertical == null:
		return
	var viewport_height: float = maxf(360.0, root.size.y)
	var top_height: float = clampf(top_vertical.get_combined_minimum_size().y + 20.0, 90.0, viewport_height * 0.32)
	top_panel.offset_bottom = top_panel.offset_top + top_height
	var max_bottom: float = maxf(150.0, viewport_height * 0.58)
	var bottom_height: float = clampf(bottom_vertical.get_combined_minimum_size().y + 20.0, 150.0, max_bottom)
	bottom_panel.offset_top = -bottom_height - 12.0
	modal_panel.offset_top = maxf(150.0, top_panel.offset_bottom + 8.0)
	toast_label.offset_top = top_panel.offset_bottom + 8.0
	toast_label.offset_bottom = toast_label.offset_top + 46.0


func set_report_data(data: Dictionary) -> void:
	report_data = data.duplicate(true)


func set_comparison_data(data: Dictionary) -> void:
	comparison_data = data.duplicate(true)


func open_panel(kind: String) -> void:
	current_panel = kind
	modal_panel.visible = true
	bottom_panel.visible = false
	_clear_modal()
	match kind:
		"report":
			_build_report()
		"garage", "vehicles":
			_build_garage()
		"contracts":
			_build_contracts()
		"settings":
			_build_settings()
		"configurator":
			_build_configurator()
		"history_compare":
			_build_history_compare()
		"pause":
			_build_pause()
		_:
			_build_pause()


func close_panel() -> void:
	modal_panel.visible = false
	current_panel = ""
	bottom_panel.visible = true
	refresh()


func _clear_modal() -> void:
	for child: Node in modal_box.get_children():
		modal_box.remove_child(child)
		child.queue_free()


func _modal_title(text_value: String) -> void:
	var label_node: Label = ThemeFactory.label(text_value, 29, ThemeFactory.AMBER)
	modal_box.add_child(label_node)


func _modal_text(text_value: String, color: Color = ThemeFactory.BONE, size_value: int = 20) -> Label:
	var label_node: Label = ThemeFactory.label(text_value, size_value, color)
	label_node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal_box.add_child(label_node)
	return label_node


func _modal_button(text_value: String, action: String, value: String = "", width: float = 180.0) -> Button:
	var button: Button = ThemeFactory.button(text_value, width)
	button.pressed.connect(_emit.bind(action, value))
	modal_box.add_child(button)
	return button


func _button_row() -> HFlowContainer:
	var row: HFlowContainer = HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 7)
	row.add_theme_constant_override("v_separation", 7)
	modal_box.add_child(row)
	return row


func _row_button(row: HFlowContainer, text_value: String, action: String, value: String = "", width: float = 160.0) -> Button:
	var button: Button = ThemeFactory.button(text_value, width)
	button.pressed.connect(_emit.bind(action, value))
	row.add_child(button)
	return button


func _build_history_compare() -> void:
	_modal_title(L10n.tr_text("history_compare_title"))
	if comparison_data.is_empty():
		_modal_text(L10n.tr_text("comparison_unavailable"), ThemeFactory.STEEL, 20)
		return
	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	modal_box.add_child(columns)
	for side: String in ["first", "second"]:
		var entry: Dictionary = comparison_data.get(side, {})
		var column: VBoxContainer = VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		columns.add_child(column)
		var texture: ImageTexture = GameState.get_thumbnail(int(entry.get("id", -1)))
		if texture != null:
			var image: TextureRect = TextureRect.new()
			image.texture = texture
			image.custom_minimum_size = Vector2(240, 135)
			image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			column.add_child(image)
		column.add_child(ThemeFactory.label("%s #%d" % [L10n.tr_text("run_number"), int(entry.get("id", 0))], 22, ThemeFactory.CYAN))
		column.add_child(ThemeFactory.label("%s: %.1f km/h" % [L10n.tr_text("impact_speed"), float(entry.get("speed", 0.0))], 19, ThemeFactory.BONE))
		column.add_child(ThemeFactory.label("%s: $%d" % [L10n.tr_text("total_damage"), int(entry.get("damage", 0.0))], 19, ThemeFactory.BONE))
		column.add_child(ThemeFactory.label("%s: %d" % [L10n.tr_text("score"), int(entry.get("score", 0))], 19, ThemeFactory.BONE))
	_modal_text("%s: %+d" % [L10n.tr_text("score"), int(comparison_data.get("score_delta", 0))], ThemeFactory.AMBER, 23)
	_modal_button(L10n.tr_text("close"), "close_panel", "", 150)


func _build_report() -> void:
	var data: Dictionary = report_data
	if data.is_empty() and controller != null:
		var value: Variant = controller.call("get_report_data")
		if typeof(value) == TYPE_DICTIONARY:
			data = value
	_modal_title(L10n.tr_text("report_title"))
	var stars: int = clampi(int(data.get("stars", 1)), 1, 5)
	var star_text: String = ""
	for i: int in range(5):
		star_text += "★" if i < stars else "☆"
	_modal_text(star_text + "  " + L10n.tr_text("safety_rating"), ThemeFactory.AMBER, 30)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 7)
	modal_box.add_child(grid)
	_add_report_pair(grid, L10n.tr_text("impact_speed"), "%.1f %s" % [float(data.get("impact_speed_kmh", 0.0)), L10n.tr_text("units_kmh")])
	_add_report_pair(grid, L10n.tr_text("peak_g"), "%.1f G" % float(data.get("peak_g", 0.0)))
	_add_report_pair(grid, L10n.tr_text("crush_depth"), "%.2f %s" % [float(data.get("crush_depth", 0.0)), L10n.tr_text("units_m")])
	_add_report_pair(grid, L10n.tr_text("parts_lost"), str(int(data.get("pieces_lost", 0))))
	_add_report_pair(grid, L10n.tr_text("robot_ejected"), L10n.tr_text("yes") if bool(data.get("robot_ejected", false)) else L10n.tr_text("no"))
	_add_report_pair(grid, L10n.tr_text("total_damage"), "$%d" % int(data.get("damage", 0.0)))
	_add_report_pair(grid, L10n.tr_text("score"), str(int(data.get("score", 0))))
	_add_report_pair(grid, L10n.tr_text("report_compare_best"), str(int(data.get("best_score", 0))))
	if bool(data.get("new_best", false)):
		_modal_text(L10n.tr_text("new_best"), ThemeFactory.SUCCESS, 22)
	_modal_text("%s: $%d   |   %s: $%d   |   %s: $%d" % [L10n.tr_text("base_reward"), int(data.get("base_reward", 0)), L10n.tr_text("contract_reward_earned"), int(data.get("contract_reward", 0)), L10n.tr_text("total_reward"), int(data.get("total_reward", 0))], ThemeFactory.CYAN, 20)
	if bool(data.get("contract_completed", false)):
		_modal_text(L10n.tr_text("contract_complete") + " — " + L10n.tr_text("contract_unlocked"), ThemeFactory.SUCCESS, 22)
	elif not bool(data.get("zen", false)):
		_modal_text(L10n.tr_text("contract_failed"), ThemeFactory.STEEL, 18)
	_modal_text(L10n.tr_text("history"), ThemeFactory.AMBER, 23)
	if GameState.history.is_empty():
		_modal_text(L10n.tr_text("no_history"), ThemeFactory.STEEL, 18)
	else:
		for entry: Dictionary in GameState.history:
			var history_row: HFlowContainer = _button_row()
			var entry_id: int = int(entry.get("id", -1))
			var texture: ImageTexture = GameState.get_thumbnail(entry_id)
			if texture != null:
				var thumbnail: TextureRect = TextureRect.new()
				thumbnail.texture = texture
				thumbnail.custom_minimum_size = Vector2(120, 68)
				thumbnail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				thumbnail.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				history_row.add_child(thumbnail)
			_row_button(history_row, "%s #%d  |  %.1f km/h  |  $%d  |  %d ★" % [L10n.tr_text("run_number"), entry_id, float(entry.get("speed", 0.0)), int(entry.get("damage", 0.0)), int(entry.get("stars", 1))], "history_replay", str(entry_id), 300)
			_row_button(history_row, L10n.tr_text("favorite"), "history_favorite", str(entry_id), 110)
			_row_button(history_row, L10n.tr_text("export_setup"), "history_export", str(entry_id), 130)
		if GameState.history.size() >= 2:
			var compare_ids: String = "%d,%d" % [int(GameState.history[0].get("id", 0)), int(GameState.history[1].get("id", 0))]
			_row_button(_button_row(), L10n.tr_text("compare"), "history_compare", compare_ids, 180)
	var actions: HFlowContainer = _button_row()
	_row_button(actions, L10n.tr_text("replay"), "report_replay", "", 140)
	_row_button(actions, L10n.tr_text("garage"), "garage", "", 140)
	var reward_button: Button = _row_button(actions, L10n.tr_text("rewarded_used") if bool(data.get("rewarded_used", false)) else L10n.tr_text("reward_2x"), "reward_2x", "", 210)
	reward_button.disabled = bool(data.get("rewarded_used", false))
	_row_button(actions, L10n.tr_text("back_lab"), "back_lab", "", 160)
	_modal_text(L10n.tr_text("reward_demo_note"), ThemeFactory.STEEL, 17)
	_modal_text(L10n.tr_text("replay_return_note"), ThemeFactory.STEEL, 17)


func _add_report_pair(grid: GridContainer, key_text: String, value_text: String) -> void:
	grid.add_child(ThemeFactory.label(key_text, 19, ThemeFactory.STEEL))
	grid.add_child(ThemeFactory.label(value_text, 21, ThemeFactory.BONE))


func _build_garage() -> void:
	_modal_title(L10n.tr_text("garage"))
	_modal_text("%s: $%d" % [L10n.tr_text("money"), GameState.money], ThemeFactory.SUCCESS, 24)
	_modal_text(L10n.tr_text("select_vehicle"), ThemeFactory.CYAN, 22)
	var vehicle_row: HFlowContainer = _button_row()
	var specs: Array[Dictionary] = []
	if controller != null:
		var specs_value: Variant = controller.call("vehicle_specs")
		if typeof(specs_value) == TYPE_ARRAY:
			for spec_value: Variant in specs_value:
				if typeof(spec_value) == TYPE_DICTIONARY:
					var spec_dict: Dictionary = spec_value
					specs.append(spec_dict)
	for i: int in range(specs.size()):
		var spec: Dictionary = specs[i]
		var text_value: String = L10n.tr_text(str(spec.get("name_key", "buggy")))
		if i == GameState.selected_vehicle:
			text_value += " ✓"
		_row_button(vehicle_row, text_value, "select_vehicle", str(i), 190)
	_modal_text(L10n.tr_text("upgrade_prompt"), ThemeFactory.STEEL, 18)
	_add_upgrade_row("power", L10n.tr_text("upgrade_power"), L10n.tr_text("upgrade_power_desc"))
	_add_upgrade_row("rigidity", L10n.tr_text("upgrade_rigidity"), L10n.tr_text("upgrade_rigidity_desc"))
	_add_upgrade_row("mass", L10n.tr_text("upgrade_mass"), L10n.tr_text("upgrade_mass_desc"))
	_add_upgrade_row("ejector", L10n.tr_text("upgrade_ejector"), L10n.tr_text("upgrade_ejector_desc"))
	_modal_text(L10n.tr_text("paint"), ThemeFactory.CYAN, 22)
	var paint_row: HFlowContainer = _button_row()
	var paint_names: Array[String] = [L10n.tr_text("paint_amber"), L10n.tr_text("paint_cyan"), L10n.tr_text("paint_bone")]
	for i: int in range(3):
		var paint_text: String = paint_names[i]
		if GameState.owned_paints.has(i):
			paint_text += " ✓"
		else:
			paint_text += "  $%d" % GameState.PAINT_COSTS[i]
		_row_button(paint_row, paint_text, "paint", str(i), 210)
	_modal_text(L10n.tr_text("cosmetics"), ThemeFactory.CYAN, 22)
	var cosmetic_row: HFlowContainer = _button_row()
	for cosmetic_id: String in ["roof_decal", "wheel_style"]:
		var owned: bool = GameState.owned_cosmetics.has(cosmetic_id)
		var cosmetic_text: String = L10n.tr_text(cosmetic_id) + (" ✓" if owned else "  $%d" % int(GameState.COSMETIC_COSTS[cosmetic_id]))
		_row_button(cosmetic_row, cosmetic_text, "cosmetic", cosmetic_id, 230)
	_modal_button(L10n.tr_text("close"), "close_panel", "", 150)


func _add_upgrade_row(id: String, title_text: String, description: String) -> void:
	var level: int = GameState.get_upgrade_level(id)
	var maxed: bool = GameState.is_upgrade_maxed(id)
	_modal_text("%s  [%d/%d]\n%s" % [title_text, level, 1 if id == "ejector" else GameState.MAX_UPGRADE_LEVEL, description], ThemeFactory.BONE, 19)
	var row: HFlowContainer = _button_row()
	if id == "ejector" and not maxed:
		_row_button(row, "%s  $%d" % [L10n.tr_text("buy_ejector"), GameState.get_upgrade_cost(id)], "buy_upgrade", id, 220)
	elif id == "ejector":
		_row_button(row, L10n.tr_text("ejector_on") if GameState.ejector_enabled else L10n.tr_text("ejector_off"), "toggle_ejector", "", 220)
	elif maxed:
		var max_button: Button = _row_button(row, L10n.tr_text("maxed"), "close_panel", "", 160)
		max_button.disabled = true
	else:
		_row_button(row, "%s  $%d" % [L10n.tr_text("buy"), GameState.get_upgrade_cost(id)], "buy_upgrade", id, 180)


func _build_contracts() -> void:
	_modal_title(L10n.tr_text("contract"))
	if GameState.zen_mode:
		_modal_text(L10n.tr_text("zen_contract_off"), ThemeFactory.CYAN, 20)
	var definitions: Array[Dictionary] = ContractBook.definitions()
	for i: int in range(definitions.size()):
		var definition: Dictionary = definitions[i]
		var status: String = L10n.tr_text("contract_done") if i < GameState.completed_contracts else (L10n.tr_text("contract_active") if i == GameState.completed_contracts else L10n.tr_text("contract_locked"))
		_modal_text("%s  |  %s\n%s\n%s: $%d" % [L10n.tr_text(str(definition.get("title_key", ""))), status, L10n.tr_text(str(definition.get("desc_key", ""))), L10n.tr_text("contract_reward"), int(definition.get("reward", 0))], ThemeFactory.SUCCESS if i < GameState.completed_contracts else ThemeFactory.BONE, 20)
	if GameState.completed_contracts >= GameState.MAX_CONTRACTS:
		_modal_text(L10n.tr_text("all_contracts_done"), ThemeFactory.SUCCESS, 23)
	_modal_text("%s: %d runs  |  %s: $%.0f  |  %s: %d" % [L10n.tr_text("zen_stats"), int(GameState.zen_stats.get("runs", 0)), L10n.tr_text("total_damage"), float(GameState.zen_stats.get("damage", 0.0)), L10n.tr_text("best_score"), int(GameState.zen_stats.get("best_score", 0))], ThemeFactory.CYAN, 19)
	var daily: Dictionary = GameState.ensure_daily_challenge()
	_modal_text("%s: %s  |  %s: %d  |  %s: %d" % [L10n.tr_text("daily"), L10n.tr_text("daily_on") if GameState.daily_mode else L10n.tr_text("daily_off"), L10n.tr_text("daily_seed"), int(daily.get("seed", 0)), L10n.tr_text("daily_best"), int(daily.get("best", 0))], ThemeFactory.AMBER, 19)
	_modal_button(L10n.tr_text("close"), "close_panel", "", 150)


func _make_spin(minimum: float, maximum: float, step_value: float, action: String) -> SpinBox:
	var input: SpinBox = SpinBox.new()
	input.min_value = minimum
	input.max_value = maximum
	input.step = step_value
	input.custom_minimum_size = Vector2(150, 44)
	input.focus_mode = Control.FOCUS_ALL
	input.value_changed.connect(_on_slider.bind(action))
	modal_box.add_child(input)
	return input


func _emit_preset(action: String) -> void:
	var preset_name: String = preset_name_input.text if preset_name_input != null else ""
	_emit(action, preset_name)


func _emit_randomize() -> void:
	var seed_value: int = int(random_seed_input.value) if random_seed_input != null else 0
	_emit("randomize", str(seed_value))


func _build_configurator() -> void:
	_modal_title(L10n.tr_text("configurator"))
	if not GameState.is_tutorial_seen("configurator"):
		_modal_text(L10n.tr_text("tutorial_configurator"), ThemeFactory.STEEL, 18)
		_modal_button(L10n.tr_text("tutorial_dismiss"), "tutorial_dismiss", "", 130)
	_modal_text(L10n.tr_text("launch_kmh"), ThemeFactory.CYAN, 20)
	kmh_input = _make_spin(0.0, 220.0, 1.0, "launch_kmh")
	_modal_text(L10n.tr_text("angle"), ThemeFactory.CYAN, 20)
	angle_input = _make_spin(-10.0, 35.0, 1.0, "angle")
	_modal_text(L10n.tr_text("position"), ThemeFactory.CYAN, 20)
	position_input = _make_spin(-4.0, 4.0, 0.5, "position")
	var edit_actions: HFlowContainer = _button_row()
	_row_button(edit_actions, L10n.tr_text("rotate_obstacle"), "rotate_obstacle", "15", 170)
	_row_button(edit_actions, L10n.tr_text("duplicate_obstacle"), "duplicate_obstacle", "", 190)
	_row_button(edit_actions, L10n.tr_text("delete_obstacle"), "delete_obstacle", "", 170)
	_row_button(edit_actions, L10n.tr_text("undo"), "undo", "", 110)
	_row_button(edit_actions, L10n.tr_text("redo"), "redo", "", 110)
	_row_button(edit_actions, L10n.tr_text("clear_obstacles"), "clear_obstacles", "", 150)
	_modal_text(L10n.tr_text("player_obstacles"), ThemeFactory.CYAN, 20)
	var world: Node = controller.get("world") as Node
	if world != null:
		var selection_row: HFlowContainer = _button_row()
		for value: Variant in world.call("get_player_obstacles"):
			var obstacle: Node3D = value as Node3D
			if obstacle == null:
				continue
			var uid: int = int(obstacle.get_meta("config_uid", -1))
			_row_button(selection_row, "%s #%d" % [L10n.tr_text(str(obstacle.get("kind"))), uid], "select_obstacle", str(uid), 150)
	_modal_text(L10n.tr_text("presets"), ThemeFactory.CYAN, 20)
	preset_name_input = LineEdit.new()
	preset_name_input.placeholder_text = L10n.tr_text("preset_name")
	preset_name_input.custom_minimum_size = Vector2(260, 44)
	preset_name_input.focus_mode = Control.FOCUS_ALL
	modal_box.add_child(preset_name_input)
	var preset_actions: HFlowContainer = _button_row()
	var save_button: Button = ThemeFactory.button(L10n.tr_text("save_preset"), 150)
	save_button.pressed.connect(_emit_preset.bind("save_preset"))
	preset_actions.add_child(save_button)
	var load_button: Button = ThemeFactory.button(L10n.tr_text("load_preset"), 150)
	load_button.pressed.connect(_emit_preset.bind("load_preset"))
	preset_actions.add_child(load_button)
	random_seed_input = SpinBox.new()
	random_seed_input.min_value = 0
	random_seed_input.max_value = 2147483647
	random_seed_input.custom_minimum_size = Vector2(190, 44)
	random_seed_input.focus_mode = Control.FOCUS_ALL
	modal_box.add_child(random_seed_input)
	var random_button: Button = ThemeFactory.button(L10n.tr_text("randomize"), 150)
	random_button.pressed.connect(_emit_randomize)
	preset_actions.add_child(random_button)
	_modal_button(L10n.tr_text("close"), "close_panel", "", 150)


func _add_bool_setting(text_value: String, setting_id: String, action: String) -> void:
	var check: CheckButton = CheckButton.new()
	check.text = text_value
	check.button_pressed = bool(GameState.get_setting(setting_id))
	ThemeFactory.accessible(check)
	check.toggled.connect(_on_bool_action.bind(action))
	modal_box.add_child(check)


func _add_volume_setting(text_value: String, setting_id: String, action: String) -> void:
	_modal_text(text_value, ThemeFactory.CYAN, 19)
	var slider: HSlider = HSlider.new()
	slider.min_value = -80.0
	slider.max_value = 6.0
	slider.step = 1.0
	slider.value = float(GameState.get_setting(setting_id))
	ThemeFactory.accessible(slider)
	slider.value_changed.connect(_on_slider.bind(action))
	modal_box.add_child(slider)


func _build_settings() -> void:
	_modal_title(L10n.tr_text("settings"))
	var audio_check: CheckButton = CheckButton.new()
	audio_check.text = L10n.tr_text("audio")
	audio_check.button_pressed = not bool(GameState.get_setting("muted"))
	ThemeFactory.accessible(audio_check)
	audio_check.toggled.connect(_on_bool_action.bind("mute_set"))
	modal_box.add_child(audio_check)
	var shake_check: CheckButton = CheckButton.new()
	shake_check.text = L10n.tr_text("camera_shake")
	shake_check.button_pressed = bool(GameState.get_setting("shake"))
	ThemeFactory.accessible(shake_check)
	shake_check.toggled.connect(_on_bool_action.bind("shake_set"))
	modal_box.add_child(shake_check)
	_add_bool_setting(L10n.tr_text("reduced_motion"), "reduced_motion", "reduced_motion_set")
	_add_bool_setting(L10n.tr_text("letterbox"), "letterbox", "letterbox_set")
	_add_bool_setting(L10n.tr_text("auto_director"), "auto_director", "auto_director_set")
	_add_bool_setting(L10n.tr_text("high_contrast"), "high_contrast", "high_contrast_set")
	_add_bool_setting(L10n.tr_text("telemetry"), "telemetry", "telemetry_set")
	_add_volume_setting(L10n.tr_text("sfx_volume"), "sfx_volume", "volume_sfx")
	_add_volume_setting(L10n.tr_text("ui_volume"), "ui_volume", "volume_ui")
	_add_volume_setting(L10n.tr_text("ambient_volume"), "ambient_volume", "volume_ambient")
	_modal_text(L10n.tr_text("quality"), ThemeFactory.CYAN, 21)
	var quality_option: OptionButton = OptionButton.new()
	quality_option.add_item(L10n.tr_text("auto"), 0)
	quality_option.add_item(L10n.tr_text("low"), 1)
	quality_option.add_item(L10n.tr_text("medium"), 2)
	quality_option.add_item(L10n.tr_text("high"), 3)
	quality_option.selected = maxi(0, ["auto", "low", "medium", "high"].find(str(GameState.get_setting("quality"))))
	ThemeFactory.accessible(quality_option)
	quality_option.item_selected.connect(_on_option_selected.bind("quality_set"))
	modal_box.add_child(quality_option)
	_modal_text(L10n.tr_text("quality_note"), ThemeFactory.STEEL, 18)
	_modal_text(L10n.tr_text("language"), ThemeFactory.CYAN, 21)
	var language_option: OptionButton = OptionButton.new()
	language_option.add_item("English", 0)
	language_option.add_item("Português (BR)", 1)
	language_option.selected = 0 if L10n.language == "en" else 1
	ThemeFactory.accessible(language_option)
	language_option.item_selected.connect(_on_option_selected.bind("language_set"))
	modal_box.add_child(language_option)
	_modal_text(L10n.tr_text("web_audio_hint"), ThemeFactory.STEEL, 18)
	_modal_text(L10n.tr_text("save_note"), ThemeFactory.STEEL, 18)
	_modal_button(L10n.tr_text("close"), "close_panel", "", 150)


func _build_pause() -> void:
	_modal_title(L10n.tr_text("pause_title"))
	_modal_text(L10n.tr_text("pause_hint"), ThemeFactory.CYAN, 21)
	_modal_button(L10n.tr_text("report_tab"), "report", "", 180)
	_modal_button(L10n.tr_text("resume"), "resume", "", 180)
	_modal_button(L10n.tr_text("restart"), "restart", "", 180)
	_modal_button(L10n.tr_text("settings"), "settings", "", 180)
