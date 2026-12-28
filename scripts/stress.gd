extends Node3D

const ThemeFactory = preload("res://scripts/theme_factory.gd")

## Deliberately configurable stress scene. Unlike the demo chamber, this scene
## allows more than 70 bodies so a device can be measured before content release.

@export_range(1, 300) var body_count: int = 120

var bodies: Array[RigidBody3D] = []
var camera: Camera3D
var count_input: SpinBox
var readout: Label
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var ui_layer: CanvasLayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.seed = 8128
	_build_world()
	_build_bodies()
	_build_ui()


func _build_world() -> void:
	var environment_node: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = ThemeFactory.GRAPHITE
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ThemeFactory.STEEL
	env.ambient_light_energy = 0.55
	environment_node.environment = env
	add_child(environment_node)
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-30), 0)
	light.shadow_enabled = true
	add_child(light)
	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.position = Vector3(0, -0.15, 0)
	floor_body.collision_layer = 1
	floor_body.collision_mask = 7
	add_child(floor_body)
	var floor_shape: BoxShape3D = BoxShape3D.new()
	floor_shape.size = Vector3(30, 0.3, 30)
	var floor_collision: CollisionShape3D = CollisionShape3D.new()
	floor_collision.shape = floor_shape
	floor_body.add_child(floor_collision)
	ThemeFactory.box(floor_body, "StressFloor", floor_shape.size, Vector3.ZERO, ThemeFactory.material(ThemeFactory.GRAPHITE.lightened(0.08)))
	camera = Camera3D.new()
	camera.position = Vector3(13, 11, 18)
	add_child(camera)
	camera.look_at(Vector3(0, 1, 0), Vector3.UP)
	camera.current = true


func _build_bodies() -> void:
	for body: RigidBody3D in bodies:
		if is_instance_valid(body):
			# Detach meshes before the nodes (and their mesh resources) are
			# destroyed; the dummy renderer otherwise queries a stale mesh RID.
			_clear_render_meshes(body)
			remove_child(body)
			body.queue_free()
	bodies.clear()
	var columns: int = maxi(1, int(ceil(sqrt(float(body_count)))))
	for i: int in range(body_count):
		var body: RigidBody3D = RigidBody3D.new()
		body.name = "StressBody_%03d" % i
		body.mass = 1.0 + float(i % 5)
		body.collision_layer = 1
		body.collision_mask = 7
		body.can_sleep = true
		body.add_to_group("crash_body")
		add_child(body)
		var side: float = 0.55 + float(i % 3) * 0.12
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = Vector3(side, side, side)
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)
		var color: Color = ThemeFactory.AMBER if i % 4 == 0 else (ThemeFactory.CYAN if i % 4 == 1 else ThemeFactory.STEEL)
		ThemeFactory.box(body, "StressMesh", shape.size, Vector3.ZERO, ThemeFactory.material(color, 0.25))
		var row: int = int(float(i) / float(columns))
		var column: int = i % columns
		body.position = Vector3((float(column) - float(columns) * 0.5) * 0.85, 1.0 + float(row) * 0.8, (float(i % 7) - 3.0) * 0.7)
		body.linear_velocity = Vector3(rng.randf_range(-2.0, 2.0), rng.randf_range(0.0, 2.0), rng.randf_range(-2.0, 2.0))
		bodies.append(body)


func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 20
	ui_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ui_layer)
	var root: Control = Control.new()
	root.theme = ThemeFactory.make_theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(root)
	var panel: PanelContainer = ThemeFactory.panel(ThemeFactory.CYAN)
	panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	panel.offset_left = 12
	panel.offset_top = 12
	panel.offset_right = -12
	panel.offset_bottom = 82
	root.add_child(panel)
	var row: HBoxContainer = HBoxContainer.new()
	panel.add_child(row)
	row.add_child(ThemeFactory.label(L10n.tr_text("stress_title"), 23, ThemeFactory.AMBER))
	row.add_child(ThemeFactory.label(L10n.tr_text("stress_count"), 19, ThemeFactory.BONE))
	count_input = SpinBox.new()
	count_input.min_value = 1
	count_input.max_value = 300
	count_input.step = 1
	count_input.value = body_count
	count_input.custom_minimum_size = Vector2(110, 42)
	row.add_child(count_input)
	var apply_button: Button = ThemeFactory.button(L10n.tr_text("stress_apply"), 120)
	apply_button.pressed.connect(_on_apply)
	row.add_child(apply_button)
	var reset_button: Button = ThemeFactory.button(L10n.tr_text("stress_restart"), 150)
	reset_button.pressed.connect(_on_reset)
	row.add_child(reset_button)
	var lab_button: Button = ThemeFactory.button(L10n.tr_text("lab"), 90)
	lab_button.pressed.connect(_on_lab)
	row.add_child(lab_button)
	readout = ThemeFactory.label("", 19, ThemeFactory.CYAN)
	readout.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	readout.offset_left = 18
	readout.offset_top = -92
	readout.offset_right = 700
	readout.offset_bottom = -48
	root.add_child(readout)
	var hint: Label = ThemeFactory.label(L10n.tr_text("stress_hint"), 18, ThemeFactory.STEEL)
	hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_left = 18
	hint.offset_top = -42
	hint.offset_right = -18
	hint.offset_bottom = -12
	root.add_child(hint)


func _on_apply() -> void:
	body_count = int(count_input.value)
	_build_bodies()


func _on_reset() -> void:
	count_input.set_value_no_signal(body_count)
	_build_bodies()


func _on_lab() -> void:
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _process(_delta: float) -> void:
	if readout == null:
		return
	var draws: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	readout.text = "%s: %d   |   %s: %d   |   %s: %d" % [L10n.tr_text("debug_fps"), Engine.get_frames_per_second(), L10n.tr_text("debug_bodies"), bodies.size(), L10n.tr_text("debug_draws"), draws]


func _clear_render_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).mesh = null
	elif node is CPUParticles3D:
		(node as CPUParticles3D).mesh = null
	for child: Node in node.get_children():
		_clear_render_meshes(child)


func _exit_tree() -> void:
	_clear_render_meshes(self)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event: InputEventKey = event
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_R:
			_build_bodies()
