extends Control

const ThemeFactory = preload("res://scripts/theme_factory.gd")

## One-input portal entry. This is also the browser audio unlock gesture.

var enter_button: Button
var title_label: Label
var subtitle_label: Label
var hint_label: Label
var loading: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = ThemeFactory.make_theme()
	var backdrop: ColorRect = ColorRect.new()
	backdrop.color = ThemeFactory.GRAPHITE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var stripe: ColorRect = ColorRect.new()
	stripe.color = ThemeFactory.AMBER
	stripe.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	stripe.offset_top = -18
	stripe.offset_bottom = 0
	add_child(stripe)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var card: PanelContainer = ThemeFactory.panel(ThemeFactory.AMBER)
	card.custom_minimum_size = Vector2(620, 360)
	center.add_child(card)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	card.add_child(box)
	title_label = ThemeFactory.label("CRASHWORKS", 48, ThemeFactory.AMBER)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title_label)
	subtitle_label = ThemeFactory.label(L10n.tr_text("app_tagline"), 24, ThemeFactory.CYAN)
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle_label)
	var hazard: Label = ThemeFactory.label("///  ///  ///  ///", 24, ThemeFactory.HAZARD)
	hazard.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hazard)
	enter_button = ThemeFactory.button(L10n.tr_text("enter"), 360)
	enter_button.custom_minimum_size = Vector2(360, 64)
	enter_button.add_theme_font_size_override("font_size", 26)
	enter_button.pressed.connect(_on_enter_pressed)
	box.add_child(enter_button)
	hint_label = ThemeFactory.label(L10n.tr_text("enter_hint"), 18, ThemeFactory.STEEL)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint_label)


func _on_enter_pressed() -> void:
	if loading:
		return
	loading = true
	AudioManager.unlock()
	AudioManager.play_sfx("click", -4.0, 1.0, "UI")
	enter_button.disabled = true
	enter_button.text = L10n.tr_text("loading")
	call_deferred("_enter_main")


func _enter_main() -> void:
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _input(event: InputEvent) -> void:
	if loading:
		return
	var pressed: bool = false
	if event is InputEventMouseButton:
		pressed = (event as InputEventMouseButton).pressed
	elif event is InputEventScreenTouch:
		pressed = (event as InputEventScreenTouch).pressed
	elif event is InputEventKey:
		var key_event: InputEventKey = event
		pressed = key_event.pressed and not key_event.echo
	elif event is InputEventJoypadButton:
		var joypad_event: InputEventJoypadButton = event
		pressed = joypad_event.pressed and (joypad_event.button_index == JOY_BUTTON_A or joypad_event.button_index == JOY_BUTTON_START)
	if pressed:
		_on_enter_pressed()
		get_viewport().set_input_as_handled()
