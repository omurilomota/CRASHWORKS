extends CanvasLayer

const ThemeFactory = preload("res://scripts/theme_factory.gd")

## F3 telemetry overlay. It is intentionally independent of the game HUD.

var panel: PanelContainer
var readout: Label
var visible_enabled: bool = false
var telemetry_enabled: bool = true
var update_accumulator: float = 0.0
var frame_times: PackedFloat32Array = PackedFloat32Array()
var frame_index: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 50
	frame_times.resize(60)
	frame_times.fill(0.0)
	telemetry_enabled = bool(GameState.get_setting("telemetry"))
	panel = ThemeFactory.panel(ThemeFactory.CYAN)
	panel.visible = false
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	panel.offset_left = -450
	panel.offset_top = -145
	panel.offset_right = -12
	panel.offset_bottom = 145
	add_child(panel)
	readout = ThemeFactory.label("", 16, ThemeFactory.CYAN)
	readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(readout)


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event: InputEventKey = event
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_F3 and telemetry_enabled:
			toggle_overlay()
			get_viewport().set_input_as_handled()


func set_telemetry_enabled(value: bool) -> void:
	telemetry_enabled = value
	if not value:
		visible_enabled = false
		if panel != null:
			panel.visible = false


func toggle_overlay() -> void:
	if not telemetry_enabled:
		return
	visible_enabled = not visible_enabled
	panel.visible = visible_enabled
	update_readout()


func _process(delta: float) -> void:
	if not visible_enabled:
		return
	if frame_times.size() == 60:
		frame_times[frame_index] = delta * 1000.0
		frame_index = (frame_index + 1) % 60
	update_accumulator += delta
	if update_accumulator >= 0.25:
		update_accumulator = 0.0
		update_readout()


func _particle_amount(node: Node) -> int:
	var result: int = 0
	if node is CPUParticles3D:
		var particles: CPUParticles3D = node
		if particles.emitting:
			result += particles.amount
	for child: Node in node.get_children():
		result += _particle_amount(child)
	return result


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
	var process_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var particles: int = _particle_amount(get_tree().root)
	var phase_name: String = "lab"
	var camera_name: String = "orbit"
	var quality_name: String = "high"
	var trauma: float = 0.0
	var controller: Node = get_tree().current_scene
	if controller != null and controller.has_method("get_ui_snapshot"):
		var snapshot: Dictionary = controller.call("get_ui_snapshot")
		phase_name = str(snapshot.get("state", phase_name))
		camera_name = str(snapshot.get("camera_mode", camera_name))
		quality_name = str(snapshot.get("resolved_quality", quality_name))
		if controller.get("world") != null:
			var world: Node = controller.get("world") as Node
			if world.get("impact_director") != null:
				trauma = float((world.get("impact_director") as Node).get("trauma"))
	var frame_average: float = 0.0
	var frame_peak: float = 0.0
	for value: float in frame_times:
		frame_average += value
		frame_peak = maxf(frame_peak, value)
	if not frame_times.is_empty():
		frame_average /= float(frame_times.size())
	readout.text = "%s\n%s: %d  |  %s: %.1f ms  |  %s: %.1f/%.1f ms\n%s: %d  |  %s: %d  |  %s: %d\n%s: %s  |  %s: %s\n%s: %s  |  %s: %.2f\n%s: %d  |  %s: %d\n%s: %d" % [
		L10n.tr_text("debug_title"), L10n.tr_text("debug_fps"), int(fps),
		L10n.tr_text("debug_physics"), physics_ms, L10n.tr_text("debug_frame"), frame_average, frame_peak,
		L10n.tr_text("debug_bodies"), active_bodies, L10n.tr_text("debug_draws"), int(draws), L10n.tr_text("debug_nodes"), nodes,
		L10n.tr_text("debug_phase"), phase_name, L10n.tr_text("debug_camera"), camera_name,
		L10n.tr_text("debug_quality"), quality_name, L10n.tr_text("debug_trauma"), trauma,
		L10n.tr_text("debug_particles"), particles, L10n.tr_text("debug_process"), int(process_ms),
		L10n.tr_text("debug_budget"), active_bodies,
	]
