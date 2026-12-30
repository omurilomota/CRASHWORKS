class_name RaceGauge
extends Control
## Racing-style instrument cluster drawn in code: a tachometer arc with a
## needle, the speed in the middle, a padded gear pill in the top-right corner
## and the boost bar along the bottom with a TURBO caption. Font sizes and
## offsets scale with the control so nothing clips on smaller windows.

const START_ANGLE: float = deg_to_rad(140.0)
const SWEEP: float = deg_to_rad(260.0)
const TRACK_COLOR: Color = Color(1.0, 1.0, 1.0, 0.16)
const LOW_COLOR: Color = Color(0.94, 0.91, 0.84)
const MID_COLOR: Color = Color(0.98, 0.71, 0.28)
const HIGH_COLOR: Color = Color(0.93, 0.33, 0.24)
const BOOST_COLOR: Color = Color(0.33, 0.78, 0.98)
const BOOST_ACTIVE_COLOR: Color = Color(0.78, 0.96, 1.0)
const TEXT_COLOR: Color = Color(0.98, 0.96, 0.92)
const PILL_BG: Color = Color(0.07, 0.08, 0.1, 0.82)
const PILL_BORDER: Color = Color(1.0, 1.0, 1.0, 0.28)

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
	var scale: float = clampf(minf(size.x / 240.0, size.y / 180.0), 0.6, 1.6)
	var radius: float = 58.0 * scale
	var center: Vector2 = Vector2(size.x * 0.5 - 18.0 * scale, size.y - 78.0 * scale)
	# Tachometer track, swept fill and redline ticks.
	draw_arc(center, radius, START_ANGLE, START_ANGLE + SWEEP, 56, TRACK_COLOR, 8.0 * scale, true)
	if rpm_ratio > 0.005:
		var hot: float = clampf((rpm_ratio - 0.72) / 0.28, 0.0, 1.0)
		var mid_t: float = clampf(rpm_ratio * 1.4, 0.0, 1.0)
		var color: Color = LOW_COLOR.lerp(MID_COLOR, mid_t).lerp(HIGH_COLOR, hot)
		draw_arc(center, radius, START_ANGLE, START_ANGLE + SWEEP * rpm_ratio, 44, color, 8.0 * scale, true)
	for i: int in range(8):
		var angle: float = START_ANGLE + SWEEP * float(i) / 7.0
		var dir: Vector2 = Vector2(cos(angle), sin(angle))
		var tick_color: Color = Color(0.93, 0.33, 0.24, 0.8) if i >= 6 else Color(1.0, 1.0, 1.0, 0.35)
		draw_line(center + dir * (radius - 7.0 * scale), center + dir * (radius - 13.0 * scale), tick_color, 2.0 * scale, true)
	var needle_angle: float = START_ANGLE + SWEEP * clampf(rpm_ratio, 0.0, 1.0)
	var needle_dir: Vector2 = Vector2(cos(needle_angle), sin(needle_angle))
	var needle_color: Color = HIGH_COLOR if rpm_ratio > 0.86 else Color(0.98, 0.96, 0.92, 0.92)
	draw_line(center + needle_dir * (radius - 16.0 * scale), center + needle_dir * (radius + 3.0 * scale), needle_color, 3.0 * scale, true)
	# Speed readout in the dial.
	var speed_size: int = int(round(40.0 * scale))
	var speed_text: String = str(int(round(speed_kmh)))
	draw_string(font, Vector2(center.x - radius, center.y + speed_size * 0.20), speed_text, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, speed_size, TEXT_COLOR)
	var unit_size: int = int(round(11.0 * scale))
	draw_string(font, Vector2(center.x - radius, center.y + speed_size * 0.20 + unit_size + 4.0 * scale), "km/h", HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, unit_size, Color(0.98, 0.96, 0.92, 0.72))
	# Gear pill: its own box, sized to its content with padding.
	var pill_w: float = 66.0 * scale
	var pill_h: float = 50.0 * scale
	var pill: Rect2 = Rect2(size.x - pill_w - 2.0 * scale, 2.0 * scale, pill_w, pill_h)
	var pill_style: StyleBoxFlat = StyleBoxFlat.new()
	pill_style.bg_color = PILL_BG
	pill_style.border_color = PILL_BORDER
	pill_style.set_border_width_all(1)
	pill_style.set_corner_radius_all(int(8.0 * scale))
	draw_style_box(pill_style, pill)
	var caption_size: int = int(round(9.0 * scale))
	draw_string(font, Vector2(pill.position.x, pill.position.y + caption_size + 5.0 * scale), "MARCHA", HORIZONTAL_ALIGNMENT_CENTER, pill_w, caption_size, Color(0.98, 0.96, 0.92, 0.62))
	var gear_size: int = int(round(23.0 * scale))
	var gear_text: String = "N" if gear <= 0 else str(gear)
	draw_string(font, Vector2(pill.position.x, pill.position.y + pill_h - 7.0 * scale), gear_text, HORIZONTAL_ALIGNMENT_CENTER, pill_w, gear_size, TEXT_COLOR)
	# Boost bar with caption and segment marks.
	var bar_w: float = size.x - 12.0 * scale
	var bar: Rect2 = Rect2(6.0 * scale, size.y - 16.0 * scale, bar_w, 8.0 * scale)
	var caption_y: float = bar.position.y - 5.0 * scale
	var caption_color: Color = Color(0.78, 0.96, 1.0, 0.95 if boost_active else 0.55)
	draw_string(font, Vector2(bar.position.x, caption_y), "TURBO", HORIZONTAL_ALIGNMENT_LEFT, bar_w, int(round(9.0 * scale)), caption_color)
	if boost_active:
		draw_string(font, Vector2(bar.position.x, caption_y), "TURBO ATIVO", HORIZONTAL_ALIGNMENT_RIGHT, bar_w, int(round(9.0 * scale)), caption_color)
	draw_rect(bar, Color(0.07, 0.08, 0.1, 0.55), true)
	var fill_color: Color = BOOST_ACTIVE_COLOR if boost_active else BOOST_COLOR
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * boost_amount, bar.size.y)), fill_color, true)
	for i: int in range(1, 4):
		var x: float = bar.position.x + bar.size.x * float(i) / 4.0
		draw_line(Vector2(x, bar.position.y), Vector2(x, bar.position.y + bar.size.y), Color(0.05, 0.06, 0.08, 0.55), 1.0)
	if boost_active:
		draw_rect(bar.grow(2.0), Color(0.78, 0.96, 1.0, 0.65), false, 1.5)
