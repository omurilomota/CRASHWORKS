class_name RaceGauge
extends Control
## Racing-style instrument cluster drawn in code: a tachometer arc with a
## needle, the speed in the middle, a gear pill in its own corner and the boost
## bar along the bottom with a TURBO caption. Values are pushed by the HUD
## every frame; drawing is cached by Godot until the control is redrawn.

const START_ANGLE: float = deg_to_rad(140.0)
const SWEEP: float = deg_to_rad(260.0)
const RADIUS: float = 62.0
const TRACK_COLOR: Color = Color(1.0, 1.0, 1.0, 0.16)
const LOW_COLOR: Color = Color(0.94, 0.91, 0.84)
const MID_COLOR: Color = Color(0.98, 0.71, 0.28)
const HIGH_COLOR: Color = Color(0.93, 0.33, 0.24)
const BOOST_COLOR: Color = Color(0.33, 0.78, 0.98)
const BOOST_ACTIVE_COLOR: Color = Color(0.78, 0.96, 1.0)
const TEXT_COLOR: Color = Color(0.98, 0.96, 0.92)
const PILL_BG: Color = Color(0.07, 0.08, 0.1, 0.72)

var rpm_ratio: float = 0.0
var gear: int = 1
var speed_kmh: float = 0.0
var boost_amount: float = 1.0
var boost_active: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_state(p_rpm: float, p_gear: int, p_speed: float, p_boost: float, p_active: bool) -> void:
	rpm_ratio = clampf(p_rpm, 0.0, 1.0)
	gear = p_gear
	speed_kmh = p_speed
	boost_amount = clampf(p_boost, 0.0, 1.0)
	boost_active = p_active
	queue_redraw()


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var center: Vector2 = Vector2(size.x * 0.5 - 14.0, size.y - 70.0)
	draw_arc(center, RADIUS, START_ANGLE, START_ANGLE + SWEEP, 56, TRACK_COLOR, 8.0, true)
	if rpm_ratio > 0.005:
		var hot: float = clampf((rpm_ratio - 0.72) / 0.28, 0.0, 1.0)
		var mid_t: float = clampf(rpm_ratio * 1.4, 0.0, 1.0)
		var color: Color = LOW_COLOR.lerp(MID_COLOR, mid_t).lerp(HIGH_COLOR, hot)
		draw_arc(center, RADIUS, START_ANGLE, START_ANGLE + SWEEP * rpm_ratio, 44, color, 8.0, true)
	for i: int in range(8):
		var angle: float = START_ANGLE + SWEEP * float(i) / 7.0
		var dir: Vector2 = Vector2(cos(angle), sin(angle))
		draw_line(center + dir * (RADIUS - 7.0), center + dir * (RADIUS - 13.0), Color(1.0, 1.0, 1.0, 0.35), 2.0, true)
	var needle_angle: float = START_ANGLE + SWEEP * clampf(rpm_ratio, 0.0, 1.0)
	var needle_dir: Vector2 = Vector2(cos(needle_angle), sin(needle_angle))
	var needle_color: Color = HIGH_COLOR if rpm_ratio > 0.86 else Color(0.98, 0.96, 0.92, 0.9)
	draw_line(center + needle_dir * (RADIUS - 16.0), center + needle_dir * (RADIUS + 3.0), needle_color, 3.0, true)
	# Speed in the dial.
	var speed_text: String = str(int(round(speed_kmh)))
	draw_string(font, Vector2(center.x - 56.0, center.y + 6.0), speed_text, HORIZONTAL_ALIGNMENT_CENTER, 112.0, 38, TEXT_COLOR)
	draw_string(font, Vector2(center.x - 56.0, center.y + 22.0), "km/h", HORIZONTAL_ALIGNMENT_CENTER, 112.0, 11, Color(0.98, 0.96, 0.92, 0.7))
	# Gear pill in its own corner, clear of the dial and the boost bar.
	var pill: Rect2 = Rect2(size.x - 46.0, 4.0, 42.0, 24.0)
	draw_rect(pill, PILL_BG, true)
	draw_rect(pill, Color(1.0, 1.0, 1.0, 0.22), false, 1.0)
	draw_string(font, Vector2(pill.position.x, pill.position.y + 9.0), "MARCHA", HORIZONTAL_ALIGNMENT_CENTER, 42.0, 7, Color(0.98, 0.96, 0.92, 0.55))
	var gear_text: String = "N" if gear <= 0 else str(gear)
	draw_string(font, Vector2(pill.position.x, pill.position.y + 23.0), gear_text, HORIZONTAL_ALIGNMENT_CENTER, 42.0, 15, TEXT_COLOR)
	# Boost bar with its own caption.
	var bar: Rect2 = Rect2(8.0, size.y - 22.0, size.x - 16.0, 9.0)
	draw_string(font, Vector2(bar.position.x, bar.position.y - 4.0), "TURBO", HORIZONTAL_ALIGNMENT_LEFT, 80.0, 9, Color(0.78, 0.96, 1.0, 0.75 if boost_active else 0.45))
	draw_rect(bar, Color(0.07, 0.08, 0.1, 0.55), true)
	var fill_color: Color = BOOST_ACTIVE_COLOR if boost_active else BOOST_COLOR
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * boost_amount, bar.size.y)), fill_color, true)
	if boost_active:
		draw_rect(bar.grow(2.0), Color(0.78, 0.96, 1.0, 0.55), false, 1.5)
