extends CanvasLayer

const ThemeFactory = preload("res://scripts/theme_factory.gd")

## F3 telemetry overlay. It is intentionally independent of the game HUD.

var panel: PanelContainer
var readout: Label
var visible_enabled: bool = false
var update_accumulator: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 50
	panel = ThemeFactory.panel(ThemeFactory.CYAN)
	panel.visible = false
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	panel.offset_left = -370
	panel.offset_top = -75
	panel.offset_right = -12
	panel.offset_bottom = 75
	add_child(panel)
	readout = ThemeFactory.label("", 18, ThemeFactory.CYAN)
	readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(readout)


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event: InputEventKey = event
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_F3:
			toggle_overlay()
			get_viewport().set_input_as_handled()


func toggle_overlay() -> void:
	visible_enabled = not visible_enabled
	panel.visible = visible_enabled
	update_readout()


func _process(delta: float) -> void:
	if not visible_enabled:
		return
	update_accumulator += delta
	if update_accumulator >= 0.25:
		update_accumulator = 0.0
		update_readout()


func update_readout() -> void:
	if readout == null:
		return
	var active_bodies: int = 0
	for node: Node in get_tree().get_nodes_in_group("crash_body"):
		if node is RigidBody3D:
			var body: RigidBody3D = node
			if body.visible and not body.freeze:
				active_bodies += 1
	var fps: float = Engine.get_frames_per_second()
	var draws: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var physics_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	readout.text = "%s\n%s: %d\n%s: %d\n%s: %.0f\n%s: %.2f ms\n%s: %d" % [
		L10n.tr_text("debug_title"), L10n.tr_text("debug_fps"), int(fps),
		L10n.tr_text("debug_bodies"), active_bodies, L10n.tr_text("debug_draws"), int(draws),
		L10n.tr_text("debug_physics"), physics_ms, L10n.tr_text("debug_nodes"), int(nodes),
	]
