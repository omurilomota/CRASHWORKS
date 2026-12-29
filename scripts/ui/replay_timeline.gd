class_name ReplayTimeline
extends Control
## Lightweight timeline with event markers. Drawing is presentation-only;
## seeking is emitted to the existing replay protocol.

signal seek_requested(value: float)

var duration: float = 1.0
var current_time: float = 0.0
var events: Array = []


func _ready() -> void:
	custom_minimum_size = Vector2(240.0, 44.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL


func set_timeline(p_duration: float, p_current: float, p_events: Array) -> void:
	duration = maxf(0.001, p_duration)
	current_time = clampf(p_current, 0.0, duration)
	events = p_events
	queue_redraw()


func _marker_color(kind: String) -> Color:
	match kind:
		"launch":
			return Color("2ee6ff")
		"impact":
			return Color("ffb020")
		"part_break":
			return Color("ff5a1f")
		"eject":
			return Color("3ddc7a")
		"explosion":
			return Color("ff2e4d")
		_:
			return Color("f4ead8")


func _draw() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color("14171c"), true)
	var progress: float = clampf(current_time / duration, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * progress, size.y)), Color(0.18, 0.35, 0.42, 0.65), true)
	for event: Dictionary in events:
		var event_time: float = float(event.get("time", 0.0))
		var x: float = clampf(event_time / duration, 0.0, 1.0) * size.x
		var color: Color = _marker_color(str(event.get("kind", "rest")))
		draw_rect(Rect2(Vector2(x - 2.0, 4.0), Vector2(4.0, size.y - 8.0)), color, true)
	draw_line(Vector2(size.x * progress, 0.0), Vector2(size.x * progress, size.y), Color("f4ead8"), 2.0)


func _seek_from_position(position_value: Vector2) -> void:
	if size.x <= 0.0:
		return
	var ratio: float = clampf(position_value.x / size.x, 0.0, 1.0)
	seek_requested.emit(ratio * duration)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event
		if mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed:
			_seek_from_position(mouse.position)
			accept_event()
	elif event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			_seek_from_position(touch.position)
			accept_event()
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		_seek_from_position(drag.position)
		accept_event()
