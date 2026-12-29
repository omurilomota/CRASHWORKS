class_name CarModel
extends Node3D
## Procedural low-poly car bodies for OPEN DRIVE: a terracotta coupe, a
## two-tone pickup, a compact hatchback and a delivery van sharing the same
## wheel plant. Geometry is merged per material into a few meshes (chamfered
## boxes cached by MeshKit), wheels spin and steer through apply_wheels(), and
## the lamps are separate named nodes (HeadlightL/R, TailLightL/R) driven by
## set_lights() / set_brake_lights(). Origin sits at axle-mount height: the
## ground is 0.64 m below the root.

const MeshKit = preload("res://scripts/art/mesh_kit.gd")
const MeshMerge = preload("res://scripts/art/mesh_merge.gd")

const WHEEL_MOUNTS: Array[Vector3] = [
	Vector3(0.80, 0.0, -1.34),
	Vector3(-0.80, 0.0, -1.34),
	Vector3(0.80, 0.0, 1.36),
	Vector3(-0.80, 0.0, 1.36),
]
const REST_LENGTH: float = 0.30
const WHEEL_RADIUS: float = 0.34
const WHEEL_WIDTH: float = 0.24

const BODY_HALF_WIDTH: float = 0.84
const ARCH_CENTER_Y: float = -0.27
const HEADLIGHT_OFF: float = 0.05
const HEADLIGHT_ON: float = 2.2
const TAIL_OFF: float = 0.08
const TAIL_ON: float = 1.0
const TAIL_BRAKE: float = 2.9

enum BodyStyle { COUPE, PICKUP, HATCH, VAN }

## Stable ids for the available bodies, indexed like BodyStyle.
const STYLES: Array[String] = ["coupe", "pickup", "hatch", "van"]
const STYLE_LABELS: Array[String] = ["Coupe", "Pickup", "Hatch", "Van"]

## Body batches; the detachable pieces share them, so dropping a part never
## adds draw surfaces: the Body mesh is simply rebuilt without it.
const BODY_BATCHES: Array[String] = ["paint", "accent", "trim", "chrome", "plate", "amber", "dark_glass"]
## Pieces that can fall off, with the mass of the debris they become.
const PART_MASS: Dictionary = {
	"mirror_left": 1.4,
	"mirror_right": 1.4,
	"roof_item": 3.2,
	"bumper_front": 5.2,
	"exhaust": 3.0,
	"bumper_rear": 5.2,
}
const PART_IDS: Array[String] = ["mirror_left", "mirror_right", "roof_item", "bumper_front", "exhaust", "bumper_rear"]

@export var paint_color: Color = Color("e0653f")
@export var roof_color: Color = Color("f2e5cb")
@export_enum("Coupe", "Pickup", "Hatch", "Van") var body_style: int = BodyStyle.COUPE
@export var lights_on: bool = false
@export var brake_lights: bool = false

static var _material_cache: Dictionary = {}

var _wheel_roots: Array[Node3D] = []
var _wheel_spinners: Array[Node3D] = []
var _mats: Dictionary = {}
var _headlight_material: StandardMaterial3D
var _taillight_material: StandardMaterial3D
var _built: bool = false
var _detached: Dictionary = {}


func _ready() -> void:
	build()


func build() -> void:
	if _built:
		return
	_built = true
	_create_materials()
	var b: Builder = Builder.new()
	match body_style:
		BodyStyle.PICKUP:
			_build_pickup(b)
		BodyStyle.HATCH:
			_build_hatch(b)
		BodyStyle.VAN:
			_build_van(b)
		_:
			_build_coupe(b)
	b.instance(self, "Body", BODY_BATCHES)
	b.instance(self, "Glass", ["glass"])
	b.instance(self, "Interior", ["interior", "seat", "interior_chrome", "interior_plate"])
	_build_wheels()
	_build_lamps()
	_apply_light_state()


## Rebuilds the model with another body; safe to call at runtime.
func set_body_style(style: int) -> void:
	var clamped: int = clampi(style, 0, BodyStyle.size() - 1)
	if clamped == body_style and _built:
		return
	body_style = clamped
	rebuild()


## Selects a body by its stable id from STYLES; unknown ids keep the coupe.
func set_body_style_id(id: String) -> void:
	set_body_style(style_from_id(id))


static func style_from_id(id: String) -> int:
	return maxi(STYLES.find(id.to_lower()), 0)


static func style_label(style: int) -> String:
	return STYLE_LABELS[clampi(style, 0, STYLE_LABELS.size() - 1)]


func set_paint_color(color: Color) -> void:
	if color == paint_color and _built:
		return
	paint_color = color
	rebuild()


func rebuild() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.free()
	_wheel_roots.clear()
	_wheel_spinners.clear()
	_built = false
	if is_inside_tree():
		build()


## Removes one detachable piece from the body and returns the debris recipe:
## world transform, mesh centred on its own bounds, box size and mass.
## Unknown or already detached ids return an empty dictionary.
func detach_part(id: String) -> Dictionary:
	if not _built or not PART_IDS.has(id) or _detached.has(id):
		return {}
	_detached[id] = true
	_rebuild_body()
	var probe: Builder = Builder.new()
	_build_part_geometry(probe, id, Vector3.ZERO)
	var center: Vector3 = probe.commit(BODY_BATCHES).get_aabb().get_center()
	var debris_builder: Builder = Builder.new()
	_build_part_geometry(debris_builder, id, -center)
	var mesh: ArrayMesh = debris_builder.commit(BODY_BATCHES)
	var bounds: AABB = mesh.get_aabb()
	return {
		"id": id,
		"mesh": mesh,
		"transform": global_transform * Transform3D(Basis.IDENTITY, center),
		"size": Vector3(maxf(bounds.size.x, 0.12), maxf(bounds.size.y, 0.12), maxf(bounds.size.z, 0.12)),
		"mass": float(PART_MASS.get(id, 3.0)),
	}


## Puts every detached piece back on the body.
func restore_parts() -> void:
	if _detached.is_empty():
		return
	_detached.clear()
	_rebuild_body()


func is_part_detached(id: String) -> bool:
	return _detached.has(id)


func detached_parts() -> Array[String]:
	var broken: Array[String] = []
	for id: String in PART_IDS:
		if _detached.has(id):
			broken.append(id)
	return broken


func _rebuild_body() -> void:
	if not _built:
		return
	var previous: Node = get_node_or_null("Body")
	if previous != null:
		remove_child(previous)
		previous.free()
	var b: Builder = Builder.new()
	match body_style:
		BodyStyle.PICKUP:
			_build_pickup(b)
		BodyStyle.HATCH:
			_build_hatch(b)
		BodyStyle.VAN:
			_build_van(b)
		_:
			_build_coupe(b)
	var body: MeshInstance3D = b.instance(self, "Body", BODY_BATCHES)
	move_child(body, 0)


func set_lights(enabled: bool) -> void:
	lights_on = enabled
	_apply_light_state()


func set_headlights(enabled: bool) -> void:
	lights_on = enabled
	_apply_light_state()


func set_brake_lights(enabled: bool) -> void:
	brake_lights = enabled
	_apply_light_state()


func _apply_light_state() -> void:
	if _headlight_material != null:
		_headlight_material.emission_energy_multiplier = HEADLIGHT_ON if lights_on else HEADLIGHT_OFF
	if _taillight_material != null:
		var tail_energy: float = TAIL_OFF
		if brake_lights:
			tail_energy = TAIL_BRAKE
		elif lights_on:
			tail_energy = TAIL_ON
		_taillight_material.emission_energy_multiplier = tail_energy


# --- Materials -------------------------------------------------------------

static func _material(key: String, color: Color, metallic: float, roughness: float, emission: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	var cache_key: String = "%s|%s|%.2f|%.2f|%.2f|%.2f" % [key, color.to_html(true), metallic, roughness, emission, alpha]
	if _material_cache.has(cache_key):
		return _material_cache[cache_key] as StandardMaterial3D
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.resource_name = key
	material.albedo_color = Color(color.r, color.g, color.b, alpha)
	material.metallic = metallic
	material.roughness = roughness
	if emission > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission
	if alpha < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material_cache[cache_key] = material
	return material


func _create_materials() -> void:
	_mats = {
		"paint": _material("paint", paint_color, 0.32, 0.34),
		"accent": _material("accent", roof_color, 0.12, 0.50),
		"trim": _material("trim", Color("24282d"), 0.15, 0.72),
		"chrome": _material("chrome", Color("d8d4ca"), 0.88, 0.20),
		"glass": _material("glass", Color("2b4a58"), 0.45, 0.05, 0.0, 0.50),
		"dark_glass": _material("dark_glass", Color("16262e"), 0.55, 0.08),
		"interior": _material("interior", Color("3b3e45"), 0.0, 0.85),
		"seat": _material("seat", Color("c8b38f"), 0.0, 0.80),
		"plate": _material("plate", Color("ece4d0"), 0.10, 0.55),
		"amber": _material("amber", Color("e39a2d"), 0.05, 0.35, 0.20),
		"rubber": _material("rubber", Color("16181b"), 0.0, 0.92),
		"rim": _material("rim", Color("cfc9ba"), 0.72, 0.28),
		"rim_dark": _material("rim_dark", Color("2b2e33"), 0.45, 0.50),
	}
	_headlight_material = _glow_material("headlight_lens", Color("fff2cf"), 0.12)
	_taillight_material = _glow_material("taillight_lens", Color("e2352b"), 0.15)


static func _glow_material(key: String, color: Color, metallic: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.resource_name = key
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = 0.2
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 0.0
	return material


func _mat(key: String) -> Material:
	return _mats[key] as Material


# --- Shared body geometry --------------------------------------------------

func _lower_body(b: Builder, belt: float, arch_r: float, flare_r: float) -> void:
	var paint: Material = _mat("paint")
	var trim: Material = _mat("trim")
	# Underbody tub and beltline slab.
	b.box("trim", trim, Vector3(1.36, 0.50, 3.80), Vector3(0.0, -0.085, 0.0), Vector3.ZERO, 0.05)
	b.box("paint", paint, Vector3(1.68, 0.22, 3.86), Vector3(0.0, belt + 0.11, 0.0), Vector3.ZERO, 0.07)
	# Rocker between the wheels with a dark sill.
	var rocker_h: float = belt + 0.14
	b.box("paint", paint, Vector3(1.70, rocker_h, 1.82), Vector3(0.0, belt - rocker_h * 0.5, 0.0), Vector3.ZERO, 0.05)
	b.box("trim", trim, Vector3(1.72, 0.06, 1.72), Vector3(0.0, -0.155, 0.0), Vector3.ZERO, 0.02)
	# Nose and tail panels close the ends between the fenders.
	var nose_h: float = belt + 0.15
	for z_sign: float in [-1.0, 1.0]:
		b.box("paint", paint, Vector3(1.64, nose_h, 0.10), Vector3(0.0, (belt + 0.01 - 0.14) * 0.5, z_sign * 1.90), Vector3.ZERO, 0.04)
	# Fender panels with circular wheel-arch cutouts plus arch flares.
	for side: float in [-1.0, 1.0]:
		_fender_panel(b, side, -1.93, -0.90, -0.135, belt, -1.34, ARCH_CENTER_Y, arch_r, paint)
		_fender_panel(b, side, 0.90, 1.93, -0.135, belt, 1.36, ARCH_CENTER_Y, arch_r, paint)
		_arch_flare(b, side, -1.34, ARCH_CENTER_Y, arch_r, flare_r, BODY_HALF_WIDTH, 0.935, paint)
		_arch_flare(b, side, 1.36, ARCH_CENTER_Y, arch_r, flare_r, BODY_HALF_WIDTH, 0.935, paint)


func _arch_half(y: float, cy: float, radius: float) -> float:
	var dy: float = y - cy
	if absf(dy) >= radius:
		return 0.0
	return sqrt(radius * radius - dy * dy)


func _fender_panel(b: Builder, side: float, z_lo: float, z_hi: float, y_bot: float, y_top: float, cz: float, cy: float, radius: float, mat: Material) -> void:
	var x: float = side * BODY_HALF_WIDTH
	var steps: int = 10
	for i: int in range(steps):
		var y0: float = lerpf(y_bot, y_top, float(i) / float(steps))
		var y1: float = lerpf(y_bot, y_top, float(i + 1) / float(steps))
		var h0: float = _arch_half(y0, cy, radius)
		var h1: float = _arch_half(y1, cy, radius)
		b.panel("paint", mat, side, x, y0, y1, z_lo, clampf(cz - h0, z_lo, z_hi), z_lo, clampf(cz - h1, z_lo, z_hi))
		b.panel("paint", mat, side, x, y0, y1, clampf(cz + h0, z_lo, z_hi), z_hi, clampf(cz + h1, z_lo, z_hi), z_hi)


func _arch_flare(b: Builder, side: float, cz: float, cy: float, r_in: float, r_out: float, x_in: float, x_out: float, mat: Material) -> void:
	var steps: int = 12
	var xi: float = side * x_in
	var xo: float = side * x_out
	var center: Vector3 = Vector3(0.0, cy, cz)
	for i: int in range(steps):
		var t0: float = PI * float(i) / float(steps)
		var t1: float = PI * float(i + 1) / float(steps)
		var d0: Vector3 = Vector3(0.0, sin(t0), cos(t0))
		var d1: Vector3 = Vector3(0.0, sin(t1), cos(t1))
		var mid: Vector3 = (d0 + d1).normalized()
		var i0: Vector3 = center + d0 * r_in
		var i1: Vector3 = center + d1 * r_in
		var o0: Vector3 = center + d0 * r_out
		var o1: Vector3 = center + d1 * r_out
		b.quad("paint", mat, Vector3(xi, o0.y, o0.z), Vector3(xo, o0.y, o0.z), Vector3(xo, o1.y, o1.z), Vector3(xi, o1.y, o1.z), mid)
		b.quad("paint", mat, Vector3(xi, i0.y, i0.z), Vector3(xo, i0.y, i0.z), Vector3(xo, i1.y, i1.z), Vector3(xi, i1.y, i1.z), -mid)
		b.quad("paint", mat, Vector3(xo, i0.y, i0.z), Vector3(xo, i1.y, i1.z), Vector3(xo, o1.y, o1.z), Vector3(xo, o0.y, o0.z), Vector3(side, 0.0, 0.0))
		b.quad("paint", mat, Vector3(xi, i0.y, i0.z), Vector3(xi, i1.y, i1.z), Vector3(xi, o1.y, o1.z), Vector3(xi, o0.y, o0.z), Vector3(-side, 0.0, 0.0))
	for end: float in [0.0, 1.0]:
		var t: float = PI * end
		var dir: Vector3 = Vector3(0.0, sin(t), cos(t))
		var ii: Vector3 = center + dir * r_in
		var oo: Vector3 = center + dir * r_out
		var hint: Vector3 = Vector3(0.0, 0.0, 1.0 if end < 0.5 else -1.0)
		b.quad("paint", mat, Vector3(xi, ii.y, ii.z), Vector3(xo, ii.y, ii.z), Vector3(xo, oo.y, oo.z), Vector3(xi, oo.y, oo.z), hint)


func _side_seam(b: Builder, side: float, z: float, y0: float, y1: float, belt: float) -> void:
	var trim: Material = _mat("trim")
	if belt - y0 > 0.01:
		b.box("trim", trim, Vector3(0.008, belt - y0, 0.014), Vector3(side * 0.852, (y0 + belt) * 0.5, z), Vector3.ZERO, 0.002)
	if y1 - belt > 0.01:
		b.box("trim", trim, Vector3(0.008, y1 - belt, 0.014), Vector3(side * 0.8435, (belt + y1) * 0.5, z), Vector3.ZERO, 0.002)


func _plate(b: Builder, center: Vector3, facing: float) -> void:
	var trim: Material = _mat("trim")
	var plate: Material = _mat("plate")
	b.box("trim", trim, Vector3(0.48, 0.14, 0.018), center + Vector3(0.0, 0.0, -facing * 0.010), Vector3.ZERO, 0.006)
	b.box("plate", plate, Vector3(0.43, 0.105, 0.02), center + Vector3(0.0, 0.0, facing * 0.004), Vector3.ZERO, 0.008)
	var dash_z: float = center.z + facing * 0.0155
	for i: int in range(4):
		var dx: float = -0.13 + float(i) * 0.075
		b.box("trim", trim, Vector3(0.042, 0.052, 0.006), Vector3(center.x + dx, center.y, dash_z), Vector3.ZERO, 0.002)
	b.box("trim", trim, Vector3(0.06, 0.052, 0.006), Vector3(center.x + 0.155, center.y, dash_z), Vector3.ZERO, 0.002)


# --- Detachable parts ------------------------------------------------------

func _part(b: Builder, id: String) -> void:
	if not _detached.has(id):
		_build_part_geometry(b, id, Vector3.ZERO)


## Builds one detachable piece around `o`: the body uses the model origin,
## the debris mesh is shifted so its bounds centre sits on the rigid body.
func _build_part_geometry(b: Builder, id: String, o: Vector3) -> void:
	match id:
		"mirror_left":
			_build_mirror(b, -1.0, o)
		"mirror_right":
			_build_mirror(b, 1.0, o)
		"roof_item":
			_build_roof_item(b, o)
		"bumper_front":
			_build_bumper(b, -1.0, o)
		"bumper_rear":
			_build_bumper(b, 1.0, o)
		"exhaust":
			_build_exhaust(b, o)


func _build_mirror(b: Builder, side: float, o: Vector3) -> void:
	var paint: Material = _mat("paint")
	var trim: Material = _mat("trim")
	var chrome: Material = _mat("chrome")
	match body_style:
		BodyStyle.PICKUP:
			b.box("trim", trim, Vector3(0.10, 0.03, 0.07), Vector3(side * 0.86, 0.445, -0.60) + o, Vector3.ZERO, 0.01)
			b.box("trim", trim, Vector3(0.11, 0.15, 0.075), Vector3(side * 0.955, 0.49, -0.585) + o, Vector3.ZERO, 0.03)
			b.box("chrome", chrome, Vector3(0.088, 0.12, 0.012), Vector3(side * 0.955, 0.49, -0.545) + o, Vector3.ZERO, 0.004)
		BodyStyle.VAN:
			b.box("trim", trim, Vector3(0.10, 0.03, 0.07), Vector3(side * 0.86, 0.445, -0.78) + o, Vector3.ZERO, 0.01)
			b.box("trim", trim, Vector3(0.11, 0.17, 0.075), Vector3(side * 0.955, 0.50, -0.765) + o, Vector3.ZERO, 0.03)
			b.box("chrome", chrome, Vector3(0.088, 0.13, 0.012), Vector3(side * 0.955, 0.50, -0.725) + o, Vector3.ZERO, 0.004)
		BodyStyle.HATCH:
			b.box("trim", trim, Vector3(0.10, 0.03, 0.06), Vector3(side * 0.855, 0.335, -0.70) + o, Vector3.ZERO, 0.01)
			b.box("paint", paint, Vector3(0.135, 0.09, 0.075), Vector3(side * 0.935, 0.38, -0.68) + o, Vector3.ZERO, 0.03)
			b.box("chrome", chrome, Vector3(0.103, 0.06, 0.012), Vector3(side * 0.935, 0.38, -0.64) + o, Vector3.ZERO, 0.004)
		_:
			b.box("trim", trim, Vector3(0.10, 0.03, 0.06), Vector3(side * 0.855, 0.335, -0.70) + o, Vector3.ZERO, 0.01)
			b.box("paint", paint, Vector3(0.14, 0.095, 0.075), Vector3(side * 0.935, 0.385, -0.68) + o, Vector3.ZERO, 0.03)
			b.box("chrome", chrome, Vector3(0.108, 0.064, 0.012), Vector3(side * 0.935, 0.385, -0.64) + o, Vector3.ZERO, 0.004)


func _build_roof_item(b: Builder, o: Vector3) -> void:
	var paint: Material = _mat("paint")
	var accent: Material = _mat("accent")
	var trim: Material = _mat("trim")
	match body_style:
		BodyStyle.PICKUP:
			for side: float in [-1.0, 1.0]:
				b.box("accent", accent, Vector3(0.035, 0.016, 0.86), Vector3(side * 0.44, 0.928, 0.235) + o, Vector3.ZERO, 0.006)
		BodyStyle.HATCH:
			b.box("paint", paint, Vector3(1.20, 0.035, 0.16), Vector3(0.0, 0.878, 1.40) + o, Vector3(-10.0, 0.0, 0.0), 0.014)
			b.box("paint", paint, Vector3(0.07, 0.075, 0.17), Vector3(0.0, 0.915, 1.18) + o, Vector3(-14.0, 0.0, 0.0), 0.024)
		BodyStyle.VAN:
			for side: float in [-1.0, 1.0]:
				b.box("trim", trim, Vector3(0.045, 0.04, 1.24), Vector3(side * 0.55, 1.085, 1.15) + o, Vector3.ZERO, 0.012)
				for post_z: float in [0.60, 1.70]:
					b.box("trim", trim, Vector3(0.06, 0.05, 0.07), Vector3(side * 0.55, 1.065, post_z) + o, Vector3.ZERO, 0.012)
			for i: int in range(3):
				b.box("trim", trim, Vector3(1.14, 0.035, 0.05), Vector3(0.0, 1.10, 0.62 + float(i) * 0.53) + o, Vector3.ZERO, 0.012)
		_:
			b.cyl("trim", trim, 0.010, 0.54, Vector3(0.70, 0.57, 1.38) + o, Vector3(28.0, 0.0, 0.0), 6)
			b.cyl("trim", trim, 0.028, 0.05, Vector3(0.70, 0.345, 1.25) + o, Vector3(28.0, 0.0, 0.0), 8)


func _build_exhaust(b: Builder, o: Vector3) -> void:
	var chrome: Material = _mat("chrome")
	var trim: Material = _mat("trim")
	match body_style:
		BodyStyle.HATCH:
			b.cyl("chrome", chrome, 0.04, 0.20, Vector3(-0.48, -0.30, 1.87) + o, Vector3(90.0, 0.0, 0.0), 14)
			b.cyl("trim", trim, 0.03, 0.02, Vector3(-0.48, -0.30, 1.975) + o, Vector3(90.0, 0.0, 0.0), 12)
		BodyStyle.PICKUP, BodyStyle.VAN:
			b.cyl("chrome", chrome, 0.045, 0.22, Vector3(0.52, -0.30, 1.99) + o, Vector3(90.0, 0.0, 0.0), 14)
			b.cyl("trim", trim, 0.033, 0.02, Vector3(0.52, -0.30, 2.108) + o, Vector3(90.0, 0.0, 0.0), 12)
		_:
			for side: float in [-1.0, 1.0]:
				b.cyl("chrome", chrome, 0.045, 0.24, Vector3(side * 0.42, -0.30, 1.985) + o, Vector3(90.0, 0.0, 0.0), 14)
				b.cyl("trim", trim, 0.033, 0.02, Vector3(side * 0.42, -0.30, 2.108) + o, Vector3(90.0, 0.0, 0.0), 12)


## `facing` is -1 for the front bar and +1 for the rear bar.
func _build_bumper(b: Builder, facing: float, o: Vector3) -> void:
	var accent: Material = _mat("accent")
	var trim: Material = _mat("trim")
	var chrome: Material = _mat("chrome")
	match body_style:
		BodyStyle.PICKUP:
			b.box("accent", accent, Vector3(1.82, 0.18, 0.18), Vector3(0.0, -0.145, facing * 1.975) + o, Vector3.ZERO, 0.05)
			for side: float in [-1.0, 1.0]:
				b.box("accent", accent, Vector3(0.10, 0.18, 0.26), Vector3(side * 0.86, -0.145, facing * 1.87) + o, Vector3.ZERO, 0.04)
			b.box("trim", trim, Vector3(1.82, 0.05, 0.022), Vector3(0.0, -0.145, facing * 2.07) + o, Vector3.ZERO, 0.008)
			b.box("trim", trim, Vector3(1.58, 0.10, 0.16), Vector3(0.0, -0.285, facing * 1.93) + o, Vector3.ZERO, 0.025)
			if facing < 0.0:
				b.box("chrome", chrome, Vector3(0.80, 0.03, 0.18), Vector3(0.0, -0.335, -1.90) + o, Vector3.ZERO, 0.01)
				_plate(b, Vector3(0.0, -0.145, -2.078) + o, -1.0)
			else:
				b.box("trim", trim, Vector3(0.62, 0.03, 0.14), Vector3(0.0, -0.045, 1.99) + o, Vector3.ZERO, 0.012)
				b.box("trim", trim, Vector3(0.10, 0.10, 0.16), Vector3(0.0, -0.30, 2.02) + o, Vector3.ZERO, 0.025)
				_plate(b, Vector3(0.0, 0.45, 1.915) + o, 1.0)
		BodyStyle.VAN:
			b.box("accent", accent, Vector3(1.82, 0.18, 0.18), Vector3(0.0, -0.145, facing * 1.975) + o, Vector3.ZERO, 0.05)
			for side: float in [-1.0, 1.0]:
				b.box("accent", accent, Vector3(0.10, 0.18, 0.26), Vector3(side * 0.86, -0.145, facing * 1.87) + o, Vector3.ZERO, 0.04)
			b.box("trim", trim, Vector3(1.82, 0.05, 0.022), Vector3(0.0, -0.145, facing * 2.07) + o, Vector3.ZERO, 0.008)
			b.box("trim", trim, Vector3(1.58, 0.10, 0.16), Vector3(0.0, -0.285, facing * 1.93) + o, Vector3.ZERO, 0.025)
			if facing < 0.0:
				_plate(b, Vector3(0.0, -0.145, -2.078) + o, -1.0)
			else:
				_plate(b, Vector3(0.0, 0.20, 1.94) + o, 1.0)
		BodyStyle.HATCH:
			if facing < 0.0:
				b.box("accent", accent, Vector3(1.78, 0.17, 0.16), Vector3(0.0, -0.15, -1.97) + o, Vector3.ZERO, 0.05)
				for side: float in [-1.0, 1.0]:
					b.box("accent", accent, Vector3(0.10, 0.17, 0.24), Vector3(side * 0.855, -0.15, -1.87) + o, Vector3.ZERO, 0.04)
				b.box("trim", trim, Vector3(1.78, 0.05, 0.022), Vector3(0.0, -0.15, -2.055) + o, Vector3.ZERO, 0.008)
				b.box("trim", trim, Vector3(1.56, 0.09, 0.14), Vector3(0.0, -0.275, -1.91) + o, Vector3.ZERO, 0.025)
				_plate(b, Vector3(0.0, -0.15, -2.062) + o, -1.0)
			else:
				b.box("accent", accent, Vector3(1.78, 0.17, 0.16), Vector3(0.0, -0.15, 1.88) + o, Vector3.ZERO, 0.05)
				for side: float in [-1.0, 1.0]:
					b.box("accent", accent, Vector3(0.10, 0.17, 0.24), Vector3(side * 0.855, -0.15, 1.78) + o, Vector3.ZERO, 0.04)
				b.box("trim", trim, Vector3(1.78, 0.05, 0.022), Vector3(0.0, -0.15, 1.965) + o, Vector3.ZERO, 0.008)
				b.box("trim", trim, Vector3(1.56, 0.09, 0.14), Vector3(0.0, -0.275, 1.80) + o, Vector3.ZERO, 0.025)
		_:
			b.box("accent", accent, Vector3(1.78, 0.17, 0.16), Vector3(0.0, -0.15, facing * 1.97) + o, Vector3.ZERO, 0.05)
			for side: float in [-1.0, 1.0]:
				b.box("accent", accent, Vector3(0.10, 0.17, 0.24), Vector3(side * 0.855, -0.15, facing * 1.87) + o, Vector3.ZERO, 0.04)
			b.box("trim", trim, Vector3(1.78, 0.05, 0.022), Vector3(0.0, -0.15, facing * 2.055) + o, Vector3.ZERO, 0.008)
			b.box("trim", trim, Vector3(1.56, 0.09, 0.14), Vector3(0.0, -0.275, facing * 1.91) + o, Vector3.ZERO, 0.025)
			if facing < 0.0:
				_plate(b, Vector3(0.0, -0.15, -2.062) + o, -1.0)
			else:
				_plate(b, Vector3(0.0, 0.19, 1.945) + o, 1.0)


# --- Coupe -----------------------------------------------------------------

func _build_coupe(b: Builder) -> void:
	var paint: Material = _mat("paint")
	var accent: Material = _mat("accent")
	var trim: Material = _mat("trim")
	var chrome: Material = _mat("chrome")
	var glass: Material = _mat("glass")
	var dark_glass: Material = _mat("dark_glass")
	var belt: float = 0.10
	_lower_body(b, belt, 0.45, 0.54)

	# Hood, power bulge, shut lines, cowl and wipers.
	b.box("paint", paint, Vector3(1.46, 0.07, 1.00), Vector3(0.0, 0.335, -1.34), Vector3(-2.0, 0.0, 0.0), 0.03)
	b.box("paint", paint, Vector3(0.58, 0.05, 0.90), Vector3(0.0, 0.365, -1.33), Vector3(-2.0, 0.0, 0.0), 0.03)
	for side: float in [-1.0, 1.0]:
		b.box("trim", trim, Vector3(0.016, 0.014, 0.88), Vector3(side * 0.43, 0.373, -1.33), Vector3(-2.0, 0.0, 0.0), 0.005)
		b.box("trim", trim, Vector3(0.012, 0.012, 0.98), Vector3(side * 0.742, 0.332, -1.34), Vector3(-2.0, 0.0, 0.0), 0.003)
	b.box("trim", trim, Vector3(1.46, 0.012, 0.018), Vector3(0.0, 0.333, -0.848), Vector3.ZERO, 0.003)
	b.box("trim", trim, Vector3(1.42, 0.035, 0.13), Vector3(0.0, 0.325, -0.80), Vector3.ZERO, 0.012)
	for side: float in [-1.0, 1.0]:
		b.box("trim", trim, Vector3(0.30, 0.014, 0.022), Vector3(side * 0.34, 0.352, -0.795), Vector3(0.0, side * 14.0, 0.0), 0.004)
		b.box("trim", trim, Vector3(0.40, 0.016, 0.02), Vector3(side * 0.26, 0.39, -0.782), Vector3(0.0, side * 14.0, 0.0), 0.004)

	# Greenhouse: sloped pillars, tinted glass, cream roof with sunroof.
	for side: float in [-1.0, 1.0]:
		b.beam("paint", paint, Vector3(side * 0.745, 0.32, -0.85), Vector3(side * 0.595, 0.845, -0.255), 0.075, 0.085, 0.022)
		b.beam("trim", trim, Vector3(side * 0.752, 0.32, 0.345), Vector3(side * 0.605, 0.835, 0.345), 0.075, 0.05, 0.012)
		b.beam("paint", paint, Vector3(side * 0.745, 0.32, 1.16), Vector3(side * 0.60, 0.845, 0.73), 0.115, 0.085, 0.028)
		b.box("chrome", chrome, Vector3(0.018, 0.028, 1.96), Vector3(side * 0.762, 0.325, 0.16), Vector3.ZERO, 0.006)
	b.quad("glass", glass, Vector3(-0.745, 0.335, -0.845), Vector3(0.745, 0.335, -0.845), Vector3(0.59, 0.83, -0.27), Vector3(-0.59, 0.83, -0.27), Vector3(0.0, 0.6, -0.75))
	b.quad("glass", glass, Vector3(-0.70, 0.335, 1.20), Vector3(0.70, 0.335, 1.20), Vector3(0.585, 0.825, 0.755), Vector3(-0.585, 0.825, 0.755), Vector3(0.0, 0.6, 0.75))
	for side: float in [-1.0, 1.0]:
		b.quad("glass", glass, Vector3(side * 0.752, 0.338, -0.80), Vector3(side * 0.752, 0.338, 0.31), Vector3(side * 0.612, 0.82, 0.31), Vector3(side * 0.612, 0.82, -0.262), Vector3(side, 0.25, 0.0))
		b.quad("glass", glass, Vector3(side * 0.752, 0.338, 0.385), Vector3(side * 0.752, 0.338, 1.12), Vector3(side * 0.612, 0.82, 0.715), Vector3(side * 0.612, 0.82, 0.385), Vector3(side, 0.25, 0.0))
	b.box("accent", accent, Vector3(1.30, 0.08, 1.06), Vector3(0.0, 0.855, 0.24), Vector3.ZERO, 0.035)
	b.box("dark_glass", dark_glass, Vector3(0.64, 0.014, 0.42), Vector3(0.0, 0.897, 0.12), Vector3.ZERO, 0.006)
	b.box("paint", paint, Vector3(1.22, 0.035, 0.16), Vector3(0.0, 0.875, 0.80), Vector3(-10.0, 0.0, 0.0), 0.014)

	# Trunk lid and ducktail.
	b.box("paint", paint, Vector3(1.46, 0.07, 0.64), Vector3(0.0, 0.335, 1.55), Vector3(-1.8, 0.0, 0.0), 0.03)
	b.box("paint", paint, Vector3(1.42, 0.045, 0.14), Vector3(0.0, 0.39, 1.88), Vector3(-18.0, 0.0, 0.0), 0.02)
	for side: float in [-1.0, 1.0]:
		b.box("trim", trim, Vector3(0.012, 0.012, 0.63), Vector3(side * 0.742, 0.334, 1.55), Vector3(-1.8, 0.0, 0.0), 0.003)
	b.box("trim", trim, Vector3(1.46, 0.012, 0.018), Vector3(0.0, 0.335, 1.232), Vector3.ZERO, 0.003)

	# Front fascia: grille, bezels, indicators, bumper and plate.
	b.box("chrome", chrome, Vector3(0.84, 0.20, 0.04), Vector3(0.0, 0.195, -1.94), Vector3.ZERO, 0.02)
	b.box("trim", trim, Vector3(0.76, 0.145, 0.045), Vector3(0.0, 0.195, -1.95), Vector3.ZERO, 0.012)
	for i: int in range(4):
		b.box("chrome", chrome, Vector3(0.72, 0.013, 0.022), Vector3(0.0, 0.143 + float(i) * 0.035, -1.978), Vector3.ZERO, 0.004)
	b.box("chrome", chrome, Vector3(0.085, 0.06, 0.022), Vector3(0.0, 0.195, -1.994), Vector3.ZERO, 0.008)
	for side: float in [-1.0, 1.0]:
		b.cyl("chrome", chrome, 0.128, 0.03, Vector3(side * 0.565, 0.195, -1.945), Vector3(90.0, 0.0, 0.0), 20)
		b.box("amber", _mat("amber"), Vector3(0.10, 0.05, 0.03), Vector3(side * 0.745, 0.20, -1.94), Vector3.ZERO, 0.012)
	_part(b, "bumper_front")

	# Rear fascia: lamp frames, plate, bumper, dual exhaust.
	for side: float in [-1.0, 1.0]:
		b.box("trim", trim, Vector3(0.44, 0.15, 0.03), Vector3(side * 0.50, 0.195, 1.943), Vector3.ZERO, 0.014)
		b.box("chrome", chrome, Vector3(0.40, 0.016, 0.02), Vector3(side * 0.50, 0.195, 1.98), Vector3.ZERO, 0.004)
		b.box("plate", _mat("plate"), Vector3(0.06, 0.06, 0.022), Vector3(side * 0.335, 0.165, 1.972), Vector3.ZERO, 0.008)
	b.box("chrome", chrome, Vector3(1.20, 0.02, 0.02), Vector3(0.0, 0.285, 1.938), Vector3.ZERO, 0.006)
	_part(b, "bumper_rear")
	_part(b, "exhaust")
	_plate(b, Vector3(0.0, 0.19, 1.945), 1.0)

	# Mirrors, handles, seams, fuel cap and antenna.
	for side: float in [-1.0, 1.0]:
		_side_seam(b, side, -0.885, -0.13, 0.33, belt)
		_side_seam(b, side, 0.385, -0.13, 0.33, belt)
		b.box("chrome", chrome, Vector3(0.035, 0.038, 0.16), Vector3(side * 0.858, 0.27, 0.22), Vector3.ZERO, 0.012)
		_part(b, "mirror_left" if side < 0.0 else "mirror_right")
	b.cyl("chrome", chrome, 0.062, 0.018, Vector3(-0.847, 0.215, 1.60), Vector3(0.0, 0.0, 90.0), 16)
	_part(b, "roof_item")

	_build_coupe_interior(b)


func _build_coupe_interior(b: Builder) -> void:
	var interior: Material = _mat("interior")
	var seat: Material = _mat("seat")
	var chrome: Material = _mat("chrome")
	var plate: Material = _mat("plate")

	# Cabin floor, window sills and parcel shelf.
	b.box("interior", interior, Vector3(1.46, 0.05, 1.96), Vector3(0.0, 0.355, 0.18), Vector3.ZERO, 0.02)
	for side: float in [-1.0, 1.0]:
		b.box("interior", interior, Vector3(0.055, 0.024, 1.92), Vector3(side * 0.738, 0.336, 0.18), Vector3.ZERO, 0.008)
		b.box("interior_chrome", chrome, Vector3(0.022, 0.026, 0.13), Vector3(side * 0.722, 0.395, 0.30), Vector3.ZERO, 0.006)
	b.box("interior", interior, Vector3(1.18, 0.03, 0.16), Vector3(0.0, 0.50, 0.94), Vector3.ZERO, 0.012)

	# Dashboard, binnacle, gauges, center stack.
	b.box("interior", interior, Vector3(1.42, 0.17, 0.34), Vector3(0.0, 0.405, -0.66), Vector3.ZERO, 0.04)
	b.box("interior", interior, Vector3(1.40, 0.035, 0.30), Vector3(0.0, 0.50, -0.64), Vector3.ZERO, 0.015)
	b.box("interior", interior, Vector3(0.38, 0.07, 0.16), Vector3(-0.34, 0.545, -0.60), Vector3.ZERO, 0.025)
	for gauge_x: float in [-0.405, -0.275]:
		b.cyl("interior_chrome", chrome, 0.052, 0.02, Vector3(gauge_x, 0.528, -0.525), Vector3(90.0, 0.0, 0.0), 14)
		b.cyl("interior_plate", plate, 0.040, 0.012, Vector3(gauge_x, 0.528, -0.512), Vector3(90.0, 0.0, 0.0), 14)
	b.box("interior", interior, Vector3(0.22, 0.20, 0.10), Vector3(0.0, 0.42, -0.55), Vector3.ZERO, 0.03)
	b.box("interior_chrome", chrome, Vector3(0.16, 0.06, 0.02), Vector3(0.0, 0.47, -0.492), Vector3.ZERO, 0.008)
	for side: float in [-1.0, 1.0]:
		b.cyl("interior_chrome", chrome, 0.016, 0.025, Vector3(side * 0.062, 0.41, -0.49), Vector3(90.0, 0.0, 0.0), 10)

	# Center console, armrest and shifter.
	b.box("interior", interior, Vector3(0.18, 0.15, 0.74), Vector3(0.0, 0.43, -0.13), Vector3.ZERO, 0.03)
	b.box("seat", seat, Vector3(0.19, 0.05, 0.32), Vector3(0.0, 0.52, 0.06), Vector3.ZERO, 0.02)
	b.cyl("interior_chrome", chrome, 0.014, 0.10, Vector3(0.0, 0.53, -0.24), Vector3(12.0, 0.0, 0.0), 8)
	b.torus("interior_chrome", chrome, 0.014, 0.036, Vector3(0.0, 0.578, -0.248), Vector3(12.0, 0.0, 0.0), 10, 5)

	# Bucket seats, rear bench, steering wheel and mirror.
	for x_pos: float in [-0.34, 0.34]:
		_bucket_seat(b, x_pos, 0.425, -0.04, 0.38)
	b.box("seat", seat, Vector3(1.06, 0.12, 0.42), Vector3(0.0, 0.42, 0.56), Vector3.ZERO, 0.045)
	b.box("seat", seat, Vector3(1.06, 0.34, 0.12), Vector3(0.0, 0.575, 0.76), Vector3(20.0, 0.0, 0.0), 0.045)
	for x_pos: float in [-0.30, 0.30]:
		b.box("seat", seat, Vector3(0.24, 0.10, 0.09), Vector3(x_pos, 0.775, 0.69), Vector3(20.0, 0.0, 0.0), 0.035)
	_steering_wheel(b, Vector3(-0.34, 0.57, -0.36), 66.0)
	b.cyl("interior", interior, 0.024, 0.22, Vector3(-0.34, 0.535, -0.455), Vector3(66.0, 0.0, 0.0), 8)
	b.box("interior", interior, Vector3(0.20, 0.05, 0.03), Vector3(0.0, 0.755, -0.255), Vector3.ZERO, 0.012)
	b.box("interior", interior, Vector3(0.025, 0.06, 0.03), Vector3(0.0, 0.795, -0.255), Vector3.ZERO, 0.008)


# --- Hatch -----------------------------------------------------------------

func _build_hatch(b: Builder) -> void:
	var paint: Material = _mat("paint")
	var accent: Material = _mat("accent")
	var trim: Material = _mat("trim")
	var chrome: Material = _mat("chrome")
	var glass: Material = _mat("glass")
	var belt: float = 0.10
	_lower_body(b, belt, 0.45, 0.54)

	# Short bonnet with shut lines, cowl and wipers.
	b.box("paint", paint, Vector3(1.46, 0.07, 0.98), Vector3(0.0, 0.335, -1.36), Vector3(-2.0, 0.0, 0.0), 0.03)
	for side: float in [-1.0, 1.0]:
		b.box("trim", trim, Vector3(0.012, 0.012, 0.96), Vector3(side * 0.742, 0.332, -1.36), Vector3(-2.0, 0.0, 0.0), 0.003)
	b.box("trim", trim, Vector3(1.46, 0.012, 0.018), Vector3(0.0, 0.333, -0.872), Vector3.ZERO, 0.003)
	b.box("trim", trim, Vector3(1.42, 0.035, 0.13), Vector3(0.0, 0.325, -0.84), Vector3.ZERO, 0.012)
	for side: float in [-1.0, 1.0]:
		b.box("trim", trim, Vector3(0.30, 0.014, 0.022), Vector3(side * 0.34, 0.352, -0.835), Vector3(0.0, side * 14.0, 0.0), 0.004)
		b.box("trim", trim, Vector3(0.40, 0.016, 0.02), Vector3(side * 0.26, 0.39, -0.822), Vector3(0.0, side * 14.0, 0.0), 0.004)

	# Greenhouse: swept windshield, two door windows, quarter glass and a
	# steep tailgate pillar.
	for side: float in [-1.0, 1.0]:
		b.beam("paint", paint, Vector3(side * 0.745, 0.32, -0.86), Vector3(side * 0.598, 0.845, -0.27), 0.075, 0.085, 0.022)
		b.beam("trim", trim, Vector3(side * 0.752, 0.325, 0.17), Vector3(side * 0.607, 0.835, 0.17), 0.075, 0.045, 0.012)
		b.beam("trim", trim, Vector3(side * 0.752, 0.325, 0.90), Vector3(side * 0.607, 0.835, 0.90), 0.07, 0.04, 0.012)
		b.beam("paint", paint, Vector3(side * 0.748, 0.325, 1.90), Vector3(side * 0.60, 0.84, 1.47), 0.10, 0.10, 0.026)
		b.box("chrome", chrome, Vector3(0.018, 0.028, 2.60), Vector3(side * 0.762, 0.325, 0.46), Vector3.ZERO, 0.006)
	b.quad("glass", glass, Vector3(-0.74, 0.335, -0.86), Vector3(0.74, 0.335, -0.86), Vector3(0.59, 0.83, -0.285), Vector3(-0.59, 0.83, -0.285), Vector3(0.0, 0.6, -0.75))
	for side: float in [-1.0, 1.0]:
		b.quad("glass", glass, Vector3(side * 0.752, 0.338, -0.80), Vector3(side * 0.752, 0.338, 0.13), Vector3(side * 0.612, 0.82, 0.13), Vector3(side * 0.612, 0.82, -0.285), Vector3(side, 0.25, 0.0))
		b.quad("glass", glass, Vector3(side * 0.752, 0.338, 0.21), Vector3(side * 0.752, 0.338, 0.86), Vector3(side * 0.612, 0.82, 0.86), Vector3(side * 0.612, 0.82, 0.21), Vector3(side, 0.25, 0.0))
		b.quad("glass", glass, Vector3(side * 0.752, 0.338, 0.94), Vector3(side * 0.752, 0.338, 1.84), Vector3(side * 0.612, 0.82, 1.44), Vector3(side * 0.612, 0.82, 0.94), Vector3(side, 0.25, 0.0))
	b.quad("glass", glass, Vector3(-0.735, 0.34, 1.86), Vector3(0.735, 0.34, 1.86), Vector3(0.585, 0.83, 1.465), Vector3(-0.585, 0.83, 1.465), Vector3(0.0, 0.55, 0.83))
	b.box("accent", accent, Vector3(1.24, 0.075, 1.76), Vector3(0.0, 0.845, 0.565), Vector3.ZERO, 0.035)
	for side: float in [-1.0, 1.0]:
		b.box("trim", trim, Vector3(0.035, 0.022, 1.30), Vector3(side * 0.50, 0.892, 0.52), Vector3.ZERO, 0.008)
	_part(b, "roof_item")

	# Front fascia: compact grille, round bezels, indicators, bumper, plate.
	b.box("chrome", chrome, Vector3(0.80, 0.17, 0.04), Vector3(0.0, 0.20, -1.94), Vector3.ZERO, 0.02)
	b.box("trim", trim, Vector3(0.72, 0.12, 0.045), Vector3(0.0, 0.20, -1.95), Vector3.ZERO, 0.012)
	for i: int in range(3):
		b.box("chrome", chrome, Vector3(0.68, 0.012, 0.022), Vector3(0.0, 0.16 + float(i) * 0.04, -1.978), Vector3.ZERO, 0.004)
	for side: float in [-1.0, 1.0]:
		b.cyl("chrome", chrome, 0.118, 0.03, Vector3(side * 0.57, 0.20, -1.945), Vector3(90.0, 0.0, 0.0), 20)
		b.box("amber", _mat("amber"), Vector3(0.09, 0.05, 0.03), Vector3(side * 0.74, 0.20, -1.94), Vector3.ZERO, 0.012)
	_part(b, "bumper_front")

	# Rear: tight bumper, single exhaust, plate tucked under the tailgate.
	for side: float in [-1.0, 1.0]:
		b.box("trim", trim, Vector3(0.22, 0.32, 0.05), Vector3(side * 0.66, 0.40, 1.80), Vector3(-13.0, 0.0, 0.0), 0.02)
	_part(b, "bumper_rear")
	_part(b, "exhaust")
	_plate(b, Vector3(0.0, 0.20, 1.945), 1.0)

	# Five-door seams, handles, mirrors and fuel cap.
	for side: float in [-1.0, 1.0]:
		_side_seam(b, side, -0.875, -0.13, 0.33, belt)
		_side_seam(b, side, 0.17, -0.13, 0.33, belt)
		_side_seam(b, side, 0.915, -0.13, 0.33, belt)
		b.box("chrome", chrome, Vector3(0.035, 0.038, 0.15), Vector3(side * 0.858, 0.26, 0.02), Vector3.ZERO, 0.012)
		b.box("chrome", chrome, Vector3(0.035, 0.038, 0.15), Vector3(side * 0.858, 0.26, 0.76), Vector3.ZERO, 0.012)
		_part(b, "mirror_left" if side < 0.0 else "mirror_right")
	b.cyl("chrome", chrome, 0.062, 0.018, Vector3(-0.842, 0.215, 1.62), Vector3(0.0, 0.0, 90.0), 16)

	_build_hatch_interior(b)


func _build_hatch_interior(b: Builder) -> void:
	var interior: Material = _mat("interior")
	var seat: Material = _mat("seat")
	var chrome: Material = _mat("chrome")
	var plate: Material = _mat("plate")

	# Cabin floor, sills, dashboard and parcel shelf over the boot.
	b.box("interior", interior, Vector3(1.46, 0.05, 2.06), Vector3(0.0, 0.355, 0.22), Vector3.ZERO, 0.02)
	for side: float in [-1.0, 1.0]:
		b.box("interior", interior, Vector3(0.055, 0.024, 1.90), Vector3(side * 0.738, 0.336, 0.16), Vector3.ZERO, 0.008)
		b.box("interior_chrome", chrome, Vector3(0.022, 0.026, 0.13), Vector3(side * 0.722, 0.395, 0.28), Vector3.ZERO, 0.006)
	b.box("interior", interior, Vector3(1.18, 0.03, 0.42), Vector3(0.0, 0.50, 1.12), Vector3.ZERO, 0.012)
	b.box("interior", interior, Vector3(1.42, 0.17, 0.34), Vector3(0.0, 0.405, -0.66), Vector3.ZERO, 0.04)
	b.box("interior", interior, Vector3(1.40, 0.035, 0.30), Vector3(0.0, 0.50, -0.64), Vector3.ZERO, 0.015)
	b.box("interior", interior, Vector3(0.38, 0.07, 0.16), Vector3(-0.34, 0.545, -0.60), Vector3.ZERO, 0.025)
	for gauge_x: float in [-0.405, -0.275]:
		b.cyl("interior_chrome", chrome, 0.052, 0.02, Vector3(gauge_x, 0.528, -0.525), Vector3(90.0, 0.0, 0.0), 14)
		b.cyl("interior_plate", plate, 0.040, 0.012, Vector3(gauge_x, 0.528, -0.512), Vector3(90.0, 0.0, 0.0), 14)
	b.box("interior", interior, Vector3(0.22, 0.20, 0.10), Vector3(0.0, 0.42, -0.55), Vector3.ZERO, 0.03)
	b.box("interior_chrome", chrome, Vector3(0.16, 0.06, 0.02), Vector3(0.0, 0.47, -0.492), Vector3.ZERO, 0.008)
	for side: float in [-1.0, 1.0]:
		b.cyl("interior_chrome", chrome, 0.016, 0.025, Vector3(side * 0.062, 0.41, -0.49), Vector3(90.0, 0.0, 0.0), 10)

	# Console, bucket seats, rear bench and steering wheel.
	b.box("interior", interior, Vector3(0.18, 0.15, 0.74), Vector3(0.0, 0.43, -0.13), Vector3.ZERO, 0.03)
	b.box("seat", seat, Vector3(0.19, 0.05, 0.32), Vector3(0.0, 0.52, 0.06), Vector3.ZERO, 0.02)
	b.cyl("interior_chrome", chrome, 0.014, 0.10, Vector3(0.0, 0.53, -0.24), Vector3(12.0, 0.0, 0.0), 8)
	b.torus("interior_chrome", chrome, 0.014, 0.036, Vector3(0.0, 0.578, -0.248), Vector3(12.0, 0.0, 0.0), 10, 5)
	for x_pos: float in [-0.34, 0.34]:
		_bucket_seat(b, x_pos, 0.425, -0.04, 0.38)
	b.box("seat", seat, Vector3(1.06, 0.12, 0.42), Vector3(0.0, 0.42, 0.56), Vector3.ZERO, 0.045)
	b.box("seat", seat, Vector3(1.06, 0.34, 0.12), Vector3(0.0, 0.575, 0.76), Vector3(20.0, 0.0, 0.0), 0.045)
	for x_pos: float in [-0.30, 0.30]:
		b.box("seat", seat, Vector3(0.24, 0.10, 0.09), Vector3(x_pos, 0.775, 0.69), Vector3(20.0, 0.0, 0.0), 0.035)
	_steering_wheel(b, Vector3(-0.34, 0.57, -0.36), 66.0)
	b.cyl("interior", interior, 0.024, 0.22, Vector3(-0.34, 0.535, -0.455), Vector3(66.0, 0.0, 0.0), 8)
	b.box("interior", interior, Vector3(0.20, 0.05, 0.03), Vector3(0.0, 0.755, -0.255), Vector3.ZERO, 0.012)
	b.box("interior", interior, Vector3(0.025, 0.06, 0.03), Vector3(0.0, 0.795, -0.255), Vector3.ZERO, 0.008)


# --- Pickup ----------------------------------------------------------------

func _build_pickup(b: Builder) -> void:
	var paint: Material = _mat("paint")
	var accent: Material = _mat("accent")
	var trim: Material = _mat("trim")
	var chrome: Material = _mat("chrome")
	var glass: Material = _mat("glass")
	var dark_glass: Material = _mat("dark_glass")
	var belt: float = 0.12
	_lower_body(b, belt, 0.46, 0.56)

	# Two-tone belt band on the slab, shut lines, hood and cowl.
	for side: float in [-1.0, 1.0]:
		b.box("accent", accent, Vector3(0.014, 0.08, 3.84), Vector3(side * 0.845, 0.22, 0.0), Vector3.ZERO, 0.005)
	b.box("paint", paint, Vector3(1.50, 0.075, 0.96), Vector3(0.0, 0.372, -1.36), Vector3(-1.5, 0.0, 0.0), 0.03)
	b.box("paint", paint, Vector3(0.62, 0.045, 0.88), Vector3(0.0, 0.405, -1.36), Vector3(-1.5, 0.0, 0.0), 0.03)
	for side: float in [-1.0, 1.0]:
		b.box("trim", trim, Vector3(0.016, 0.012, 0.84), Vector3(side * 0.44, 0.428, -1.36), Vector3(-1.5, 0.0, 0.0), 0.004)
		b.box("trim", trim, Vector3(0.012, 0.012, 0.95), Vector3(side * 0.757, 0.352, -1.36), Vector3(-1.5, 0.0, 0.0), 0.003)
	b.box("trim", trim, Vector3(1.50, 0.012, 0.018), Vector3(0.0, 0.350, -0.872), Vector3.ZERO, 0.003)
	b.box("trim", trim, Vector3(1.44, 0.035, 0.13), Vector3(0.0, 0.345, -0.80), Vector3.ZERO, 0.012)
	for side: float in [-1.0, 1.0]:
		b.box("trim", trim, Vector3(0.30, 0.014, 0.022), Vector3(side * 0.34, 0.385, -0.655), Vector3(0.0, side * 12.0, 0.0), 0.004)
		b.box("trim", trim, Vector3(0.40, 0.016, 0.02), Vector3(side * 0.26, 0.425, -0.63), Vector3(0.0, side * 12.0, 0.0), 0.004)

	# Cab: upright windshield, pillars, solid rear quarter and roof.
	for side: float in [-1.0, 1.0]:
		b.beam("paint", paint, Vector3(side * 0.755, 0.37, -0.67), Vector3(side * 0.61, 0.855, -0.275), 0.08, 0.09, 0.024)
		b.beam("trim", trim, Vector3(side * 0.757, 0.37, 0.30), Vector3(side * 0.615, 0.845, 0.30), 0.08, 0.055, 0.014)
		b.box("chrome", chrome, Vector3(0.018, 0.028, 0.98), Vector3(side * 0.762, 0.375, -0.185), Vector3.ZERO, 0.006)
		_panel_quad(b, "paint", paint,
			Vector3(side * 0.755, 0.375, 0.30), Vector3(side * 0.755, 0.375, 0.74),
			Vector3(side * 0.615, 0.845, 0.74), Vector3(side * 0.615, 0.845, 0.30), Vector3(side, 0.25, 0.0))
	b.quad("glass", glass, Vector3(-0.74, 0.40, -0.655), Vector3(0.74, 0.40, -0.655), Vector3(0.595, 0.845, -0.285), Vector3(-0.595, 0.845, -0.285), Vector3(0.0, 0.55, -0.83))
	for side: float in [-1.0, 1.0]:
		b.quad("glass", glass, Vector3(side * 0.753, 0.39, -0.62), Vector3(side * 0.753, 0.39, 0.265), Vector3(side * 0.618, 0.835, 0.265), Vector3(side * 0.618, 0.835, -0.285), Vector3(side, 0.25, 0.0))
	b.box("accent", accent, Vector3(1.34, 0.08, 1.02), Vector3(0.0, 0.885, 0.235), Vector3.ZERO, 0.035)
	_part(b, "roof_item")
	b.box("paint", paint, Vector3(1.52, 0.50, 0.08), Vector3(0.0, 0.61, 0.77), Vector3.ZERO, 0.03)
	b.box("dark_glass", dark_glass, Vector3(0.90, 0.24, 0.02), Vector3(0.0, 0.70, 0.814), Vector3.ZERO, 0.02)

	# Front fascia: tall grille, lamp bezels, indicator strips, bumper, skid plate.
	b.box("chrome", chrome, Vector3(0.92, 0.25, 0.045), Vector3(0.0, 0.225, -1.94), Vector3.ZERO, 0.02)
	b.box("trim", trim, Vector3(0.84, 0.19, 0.045), Vector3(0.0, 0.225, -1.952), Vector3.ZERO, 0.012)
	for i: int in range(3):
		b.box("chrome", chrome, Vector3(0.80, 0.03, 0.03), Vector3(0.0, 0.165 + float(i) * 0.06, -1.975), Vector3.ZERO, 0.008)
	b.box("chrome", chrome, Vector3(0.10, 0.075, 0.025), Vector3(0.0, 0.225, -1.992), Vector3.ZERO, 0.008)
	for side: float in [-1.0, 1.0]:
		b.box("chrome", chrome, Vector3(0.245, 0.175, 0.03), Vector3(side * 0.64, 0.225, -1.94), Vector3.ZERO, 0.03)
		b.box("amber", _mat("amber"), Vector3(0.19, 0.05, 0.03), Vector3(side * 0.64, 0.105, -1.95), Vector3.ZERO, 0.012)
	_part(b, "bumper_front")

	# Cargo bed: floor, walls, rails, tailgate, spare wheel and toolbox.
	b.box("trim", trim, Vector3(1.50, 0.05, 1.06), Vector3(0.0, 0.37, 1.35), Vector3.ZERO, 0.02)
	for side: float in [-1.0, 1.0]:
		b.box("paint", paint, Vector3(0.12, 0.30, 1.08), Vector3(side * 0.78, 0.47, 1.35), Vector3.ZERO, 0.035)
		b.box("trim", trim, Vector3(0.14, 0.035, 1.10), Vector3(side * 0.78, 0.6375, 1.35), Vector3.ZERO, 0.012)
	b.box("paint", paint, Vector3(1.56, 0.30, 0.06), Vector3(0.0, 0.47, 0.84), Vector3.ZERO, 0.02)
	b.box("paint", paint, Vector3(1.56, 0.30, 0.08), Vector3(0.0, 0.47, 1.86), Vector3.ZERO, 0.03)
	b.box("trim", trim, Vector3(1.56, 0.035, 0.10), Vector3(0.0, 0.6375, 1.86), Vector3.ZERO, 0.012)
	b.box("chrome", chrome, Vector3(0.24, 0.045, 0.025), Vector3(0.0, 0.57, 1.907), Vector3.ZERO, 0.010)
	b.box("trim", trim, Vector3(0.62, 0.20, 0.26), Vector3(0.42, 0.495, 0.98), Vector3.ZERO, 0.03)
	b.box("chrome", chrome, Vector3(0.10, 0.03, 0.02), Vector3(0.42, 0.58, 1.112), Vector3.ZERO, 0.008)
	b.box("accent", accent, Vector3(0.15, 0.24, 0.28), Vector3(-0.52, 0.51, 0.99), Vector3.ZERO, 0.03)

	# Rear fascia: bumper with step pad, tailgate plate, exhaust and hitch.
	_part(b, "bumper_rear")
	_part(b, "exhaust")
	_plate(b, Vector3(0.0, 0.45, 1.915), 1.0)

	# Mirrors, handles, seams and antenna.
	for side: float in [-1.0, 1.0]:
		_side_seam(b, side, -0.76, -0.13, 0.365, belt)
		_side_seam(b, side, 0.30, -0.13, 0.365, belt)
		b.box("chrome", chrome, Vector3(0.035, 0.042, 0.17), Vector3(side * 0.858, 0.30, 0.10), Vector3.ZERO, 0.012)
		_part(b, "mirror_left" if side < 0.0 else "mirror_right")
	b.cyl("trim", trim, 0.010, 0.56, Vector3(0.72, 0.60, -0.74), Vector3(26.0, 0.0, 0.0), 6)
	b.cyl("trim", trim, 0.028, 0.05, Vector3(0.72, 0.368, -0.851), Vector3(26.0, 0.0, 0.0), 8)

	_build_pickup_interior(b)


func _build_pickup_interior(b: Builder) -> void:
	var interior: Material = _mat("interior")
	var seat: Material = _mat("seat")
	var chrome: Material = _mat("chrome")
	var plate: Material = _mat("plate")

	b.box("interior", interior, Vector3(1.46, 0.05, 1.42), Vector3(0.0, 0.365, 0.02), Vector3.ZERO, 0.02)
	for side: float in [-1.0, 1.0]:
		b.box("interior", interior, Vector3(0.055, 0.024, 1.34), Vector3(side * 0.738, 0.386, -0.02), Vector3.ZERO, 0.008)
		b.box("interior_chrome", chrome, Vector3(0.022, 0.026, 0.13), Vector3(side * 0.722, 0.44, 0.10), Vector3.ZERO, 0.006)
	# Dashboard with binnacle, center stack and passenger grab handle.
	b.box("interior", interior, Vector3(1.42, 0.17, 0.30), Vector3(0.0, 0.435, -0.55), Vector3.ZERO, 0.04)
	b.box("interior", interior, Vector3(1.40, 0.035, 0.26), Vector3(0.0, 0.53, -0.53), Vector3.ZERO, 0.015)
	b.box("interior", interior, Vector3(0.38, 0.07, 0.16), Vector3(-0.36, 0.575, -0.50), Vector3.ZERO, 0.025)
	for gauge_x: float in [-0.425, -0.295]:
		b.cyl("interior_chrome", chrome, 0.052, 0.02, Vector3(gauge_x, 0.558, -0.425), Vector3(90.0, 0.0, 0.0), 14)
		b.cyl("interior_plate", plate, 0.040, 0.012, Vector3(gauge_x, 0.558, -0.412), Vector3(90.0, 0.0, 0.0), 14)
	b.box("interior", interior, Vector3(0.24, 0.18, 0.10), Vector3(0.0, 0.44, -0.45), Vector3.ZERO, 0.03)
	b.box("interior_chrome", chrome, Vector3(0.30, 0.028, 0.03), Vector3(0.36, 0.555, -0.37), Vector3.ZERO, 0.01)
	for side: float in [-1.0, 1.0]:
		b.box("interior_chrome", chrome, Vector3(0.03, 0.03, 0.10), Vector3(0.36 + side * 0.14, 0.555, -0.41), Vector3.ZERO, 0.008)
	# Bench seat with headrests.
	b.box("seat", seat, Vector3(1.16, 0.13, 0.50), Vector3(0.0, 0.43, 0.02), Vector3.ZERO, 0.045)
	b.box("seat", seat, Vector3(1.16, 0.40, 0.13), Vector3(0.0, 0.63, 0.245), Vector3(14.0, 0.0, 0.0), 0.045)
	for x_pos: float in [-0.34, 0.34]:
		b.box("seat", seat, Vector3(0.25, 0.11, 0.095), Vector3(x_pos, 0.80, 0.30), Vector3(14.0, 0.0, 0.0), 0.035)
	# Steering wheel, column, shifter and mirror.
	_steering_wheel(b, Vector3(-0.36, 0.60, -0.29), 60.0)
	b.cyl("interior", interior, 0.024, 0.20, Vector3(-0.36, 0.565, -0.375), Vector3(60.0, 0.0, 0.0), 8)
	b.box("interior", interior, Vector3(0.18, 0.16, 0.62), Vector3(0.0, 0.44, -0.14), Vector3.ZERO, 0.03)
	b.cyl("interior_chrome", chrome, 0.014, 0.12, Vector3(0.0, 0.55, -0.22), Vector3(12.0, 0.0, 0.0), 8)
	b.torus("interior_chrome", chrome, 0.014, 0.036, Vector3(0.0, 0.61, -0.233), Vector3(12.0, 0.0, 0.0), 10, 5)
	b.box("interior", interior, Vector3(0.22, 0.055, 0.035), Vector3(0.0, 0.77, -0.24), Vector3.ZERO, 0.012)


# --- Van -------------------------------------------------------------------

func _build_van(b: Builder) -> void:
	var paint: Material = _mat("paint")
	var accent: Material = _mat("accent")
	var trim: Material = _mat("trim")
	var chrome: Material = _mat("chrome")
	var glass: Material = _mat("glass")
	var dark_glass: Material = _mat("dark_glass")
	var belt: float = 0.10
	_lower_body(b, belt, 0.45, 0.54)

	# Stubby bonnet, shut line, cowl and wipers.
	b.box("paint", paint, Vector3(1.46, 0.08, 0.78), Vector3(0.0, 0.34, -1.46), Vector3(-2.0, 0.0, 0.0), 0.03)
	for side: float in [-1.0, 1.0]:
		b.box("trim", trim, Vector3(0.012, 0.012, 0.74), Vector3(side * 0.742, 0.337, -1.46), Vector3(-2.0, 0.0, 0.0), 0.003)
	b.box("trim", trim, Vector3(1.46, 0.012, 0.018), Vector3(0.0, 0.338, -1.078), Vector3.ZERO, 0.003)
	b.box("trim", trim, Vector3(1.42, 0.035, 0.13), Vector3(0.0, 0.33, -1.02), Vector3.ZERO, 0.012)
	for side: float in [-1.0, 1.0]:
		b.box("trim", trim, Vector3(0.30, 0.014, 0.022), Vector3(side * 0.34, 0.357, -1.015), Vector3(0.0, side * 14.0, 0.0), 0.004)
		b.box("trim", trim, Vector3(0.40, 0.016, 0.02), Vector3(side * 0.26, 0.395, -1.002), Vector3(0.0, side * 14.0, 0.0), 0.004)

	# Cab: upright windshield, door glass and a flat roof meeting the box.
	for side: float in [-1.0, 1.0]:
		b.beam("paint", paint, Vector3(side * 0.748, 0.33, -1.04), Vector3(side * 0.625, 0.985, -0.68), 0.075, 0.085, 0.022)
		b.beam("trim", trim, Vector3(side * 0.752, 0.33, 0.30), Vector3(side * 0.635, 0.975, 0.30), 0.075, 0.05, 0.014)
		b.box("chrome", chrome, Vector3(0.018, 0.028, 1.30), Vector3(side * 0.762, 0.335, -0.37), Vector3.ZERO, 0.006)
	b.quad("glass", glass, Vector3(-0.74, 0.345, -1.035), Vector3(0.74, 0.345, -1.035), Vector3(0.612, 0.975, -0.685), Vector3(-0.612, 0.975, -0.685), Vector3(0.0, 0.45, -0.89))
	for side: float in [-1.0, 1.0]:
		b.quad("glass", glass, Vector3(side * 0.752, 0.345, -1.00), Vector3(side * 0.752, 0.345, 0.26), Vector3(side * 0.637, 0.965, 0.26), Vector3(side * 0.637, 0.965, -0.685), Vector3(side, 0.2, 0.0))
	b.box("accent", accent, Vector3(1.28, 0.07, 1.04), Vector3(0.0, 1.01, -0.17), Vector3.ZERO, 0.03)

	# Cargo box: tall slab sides, flat roof and closed rear doors.
	b.box("paint", paint, Vector3(1.67, 0.67, 1.58), Vector3(0.0, 0.655, 1.13), Vector3.ZERO, 0.05)
	b.box("accent", accent, Vector3(1.70, 0.08, 1.60), Vector3(0.0, 1.015, 1.13), Vector3.ZERO, 0.035)
	b.box("trim", trim, Vector3(0.022, 0.62, 0.014), Vector3(0.0, 0.65, 1.925), Vector3.ZERO, 0.004)
	b.box("chrome", chrome, Vector3(1.50, 0.03, 0.02), Vector3(0.0, 0.36, 1.928), Vector3.ZERO, 0.006)
	for side: float in [-1.0, 1.0]:
		b.box("dark_glass", dark_glass, Vector3(0.42, 0.26, 0.02), Vector3(side * 0.36, 0.76, 1.925), Vector3.ZERO, 0.02)
		b.box("chrome", chrome, Vector3(0.05, 0.16, 0.03), Vector3(side * 0.07, 0.56, 1.935), Vector3.ZERO, 0.01)

	# Sliding door seams, track rail and handle on both cargo flanks.
	for side: float in [-1.0, 1.0]:
		b.box("trim", trim, Vector3(0.014, 0.60, 0.022), Vector3(side * 0.840, 0.64, 0.44), Vector3.ZERO, 0.004)
		b.box("trim", trim, Vector3(0.014, 0.60, 0.022), Vector3(side * 0.840, 0.64, 1.38), Vector3.ZERO, 0.004)
		b.box("trim", trim, Vector3(0.018, 0.035, 1.00), Vector3(side * 0.842, 0.89, 0.91), Vector3.ZERO, 0.006)
		b.box("chrome", chrome, Vector3(0.03, 0.05, 0.16), Vector3(side * 0.852, 0.58, 0.54), Vector3.ZERO, 0.01)

	# Roof rack: two rails, posts and three crossbars.
	_part(b, "roof_item")

	# Front fascia: tall grille, block lamp bezels, bumper and plate.
	b.box("chrome", chrome, Vector3(0.86, 0.22, 0.045), Vector3(0.0, 0.20, -1.94), Vector3.ZERO, 0.02)
	b.box("trim", trim, Vector3(0.78, 0.16, 0.045), Vector3(0.0, 0.20, -1.952), Vector3.ZERO, 0.012)
	for i: int in range(3):
		b.box("chrome", chrome, Vector3(0.74, 0.022, 0.03), Vector3(0.0, 0.155 + float(i) * 0.045, -1.975), Vector3.ZERO, 0.008)
	for side: float in [-1.0, 1.0]:
		b.box("chrome", chrome, Vector3(0.235, 0.155, 0.03), Vector3(side * 0.60, 0.205, -1.94), Vector3.ZERO, 0.03)
		b.box("amber", _mat("amber"), Vector3(0.18, 0.045, 0.03), Vector3(side * 0.60, 0.10, -1.95), Vector3.ZERO, 0.012)
	_part(b, "bumper_front")
	_plate(b, Vector3(0.0, -0.145, -2.078), -1.0)

	# Rear bumper, plate and a single workhorse exhaust.
	_part(b, "bumper_rear")
	_part(b, "exhaust")
	_plate(b, Vector3(0.0, 0.20, 1.94), 1.0)

	# Door seams, tall mirrors and a long van antenna.
	for side: float in [-1.0, 1.0]:
		_side_seam(b, side, -0.895, -0.13, 0.33, belt)
		_side_seam(b, side, 0.305, -0.13, 0.33, belt)
		b.box("chrome", chrome, Vector3(0.035, 0.038, 0.16), Vector3(side * 0.858, 0.26, 0.06), Vector3.ZERO, 0.012)
		_part(b, "mirror_left" if side < 0.0 else "mirror_right")
	b.cyl("trim", trim, 0.010, 0.56, Vector3(0.72, 0.42, -1.14), Vector3(22.0, 0.0, 0.0), 6)
	b.cyl("trim", trim, 0.028, 0.05, Vector3(0.72, 0.34, -1.25), Vector3(22.0, 0.0, 0.0), 8)

	_build_van_interior(b)


func _build_van_interior(b: Builder) -> void:
	var interior: Material = _mat("interior")
	var seat: Material = _mat("seat")
	var chrome: Material = _mat("chrome")
	var plate: Material = _mat("plate")

	# Cab floor, sills, firewall trim and bulkhead behind the bench.
	b.box("interior", interior, Vector3(1.46, 0.05, 1.56), Vector3(0.0, 0.355, -0.36), Vector3.ZERO, 0.02)
	for side: float in [-1.0, 1.0]:
		b.box("interior", interior, Vector3(0.055, 0.024, 1.30), Vector3(side * 0.738, 0.35, -0.37), Vector3.ZERO, 0.008)
		b.box("interior_chrome", chrome, Vector3(0.022, 0.026, 0.13), Vector3(side * 0.722, 0.41, -0.24), Vector3.ZERO, 0.006)
	b.box("interior", interior, Vector3(1.42, 0.62, 0.05), Vector3(0.0, 0.66, 0.32), Vector3.ZERO, 0.02)
	b.box("interior", interior, Vector3(1.42, 0.17, 0.30), Vector3(0.0, 0.435, -0.72), Vector3.ZERO, 0.04)
	b.box("interior", interior, Vector3(1.40, 0.035, 0.26), Vector3(0.0, 0.53, -0.70), Vector3.ZERO, 0.015)
	b.box("interior", interior, Vector3(0.38, 0.07, 0.16), Vector3(-0.36, 0.575, -0.66), Vector3.ZERO, 0.025)
	for gauge_x: float in [-0.425, -0.295]:
		b.cyl("interior_chrome", chrome, 0.052, 0.02, Vector3(gauge_x, 0.558, -0.585), Vector3(90.0, 0.0, 0.0), 14)
		b.cyl("interior_plate", plate, 0.040, 0.012, Vector3(gauge_x, 0.558, -0.572), Vector3(90.0, 0.0, 0.0), 14)
	b.box("interior", interior, Vector3(0.24, 0.18, 0.10), Vector3(0.0, 0.44, -0.61), Vector3.ZERO, 0.03)
	b.box("interior_chrome", chrome, Vector3(0.16, 0.06, 0.02), Vector3(0.0, 0.48, -0.552), Vector3.ZERO, 0.008)

	# Bench seat with headrests, steering wheel, column and shifter.
	b.box("seat", seat, Vector3(1.16, 0.13, 0.50), Vector3(0.0, 0.43, -0.04), Vector3.ZERO, 0.045)
	b.box("seat", seat, Vector3(1.16, 0.40, 0.13), Vector3(0.0, 0.63, 0.185), Vector3(14.0, 0.0, 0.0), 0.045)
	for x_pos: float in [-0.34, 0.34]:
		b.box("seat", seat, Vector3(0.25, 0.11, 0.095), Vector3(x_pos, 0.80, 0.24), Vector3(14.0, 0.0, 0.0), 0.035)
	_steering_wheel(b, Vector3(-0.36, 0.60, -0.45), 60.0)
	b.cyl("interior", interior, 0.024, 0.20, Vector3(-0.36, 0.565, -0.535), Vector3(60.0, 0.0, 0.0), 8)
	b.box("interior", interior, Vector3(0.18, 0.16, 0.62), Vector3(0.0, 0.44, -0.22), Vector3.ZERO, 0.03)
	b.cyl("interior_chrome", chrome, 0.014, 0.12, Vector3(0.0, 0.55, -0.29), Vector3(12.0, 0.0, 0.0), 8)
	b.torus("interior_chrome", chrome, 0.014, 0.036, Vector3(0.0, 0.61, -0.303), Vector3(12.0, 0.0, 0.0), 10, 5)
	b.box("interior", interior, Vector3(0.22, 0.055, 0.035), Vector3(0.0, 0.77, -0.36), Vector3.ZERO, 0.012)


# --- Shared interior pieces ------------------------------------------------

func _bucket_seat(b: Builder, x: float, cushion_y: float, cushion_z: float, back_height: float) -> void:
	var seat: Material = _mat("seat")
	var interior: Material = _mat("interior")
	var lean: float = 16.0
	var sin_l: float = sin(deg_to_rad(lean))
	var cos_l: float = cos(deg_to_rad(lean))
	b.box("interior", interior, Vector3(0.40, 0.06, 0.42), Vector3(x, cushion_y - 0.085, cushion_z), Vector3.ZERO, 0.02)
	b.box("seat", seat, Vector3(0.46, 0.13, 0.52), Vector3(x, cushion_y, cushion_z), Vector3.ZERO, 0.045)
	var back_center: Vector3 = Vector3(x, cushion_y + 0.065 + back_height * 0.5 * cos_l, cushion_z + 0.24 + back_height * 0.5 * sin_l)
	b.box("seat", seat, Vector3(0.46, back_height, 0.13), back_center, Vector3(lean, 0.0, 0.0), 0.045)
	var head_z: float = cushion_z + 0.24 + back_height * sin_l + 0.025
	b.box("seat", seat, Vector3(0.25, 0.115, 0.10), Vector3(x, 0.78, head_z), Vector3(lean, 0.0, 0.0), 0.035)


func _steering_wheel(b: Builder, at: Vector3, tilt_deg: float) -> void:
	var interior: Material = _mat("interior")
	var chrome: Material = _mat("chrome")
	b.torus("interior", interior, 0.112, 0.146, at, Vector3(tilt_deg, 0.0, 0.0), 18, 6)
	var basis: Basis = Basis.from_euler(Vector3(deg_to_rad(tilt_deg), 0.0, 0.0))
	b.orient_box("interior", interior, Vector3(0.27, 0.022, 0.03), Transform3D(basis, at), 0.008)
	b.orient_box("interior", interior, Vector3(0.03, 0.022, 0.115), Transform3D(basis, at + basis * Vector3(0.0, -0.065, 0.0)), 0.008)
	b.cyl("interior_chrome", chrome, 0.038, 0.05, at, Vector3(tilt_deg, 0.0, 0.0), 12)


# --- Wheels ----------------------------------------------------------------

func _build_wheels() -> void:
	var wheel_mesh: ArrayMesh = _make_wheel_mesh()
	for i: int in range(4):
		var root: Node3D = Node3D.new()
		root.name = "Wheel%d" % i
		root.position = WHEEL_MOUNTS[i] - Vector3(0.0, REST_LENGTH, 0.0)
		add_child(root)
		var spinner: Node3D = Node3D.new()
		spinner.name = "Spin"
		root.add_child(spinner)
		var tire: MeshInstance3D = MeshInstance3D.new()
		tire.name = "Wheel"
		tire.mesh = wheel_mesh
		spinner.add_child(tire)
		_wheel_roots.append(root)
		_wheel_spinners.append(spinner)
	if body_style == BodyStyle.PICKUP:
		var spare: MeshInstance3D = MeshInstance3D.new()
		spare.name = "SpareTire"
		spare.mesh = wheel_mesh
		spare.position = Vector3(-0.30, 0.515, 1.44)
		spare.rotation.z = deg_to_rad(90.0)
		add_child(spare)


func _make_wheel_mesh() -> ArrayMesh:
	var rubber: Material = _mat("rubber")
	var rim: Material = _mat("rim")
	var rim_dark: Material = _mat("rim_dark")
	var chrome: Material = _mat("chrome")
	var b: Builder = Builder.new()
	var half_w: float = WHEEL_WIDTH * 0.5
	var profile: Array[Vector2] = [
		Vector2(0.0, WHEEL_RADIUS),
		Vector2(0.070, WHEEL_RADIUS),
		Vector2(0.098, WHEEL_RADIUS - 0.004),
		Vector2(half_w - 0.004, WHEEL_RADIUS - 0.022),
		Vector2(half_w, WHEEL_RADIUS - 0.055),
		Vector2(half_w - 0.006, 0.235),
		Vector2(half_w - 0.018, 0.195),
	]
	var mirror: Array[Vector2] = []
	for point: Vector2 in profile:
		mirror.append(Vector2(-point.x, point.y))
	b.lathe("rubber", rubber, 0.0, profile, 20)
	b.lathe("rubber", rubber, 0.0, mirror, 20)
	var chunky: bool = body_style == BodyStyle.PICKUP
	var tread_count: int = 16 if chunky else 18
	for i: int in range(tread_count):
		var angle: float = TAU * float(i) / float(tread_count)
		var rot_x: float = 90.0 - rad_to_deg(angle)
		for s: float in [-1.0, 1.0]:
			var offset: float = 0.044 if chunky else 0.040
			var block_w: float = 0.064 if chunky else 0.054
			var block_l: float = 0.090 if chunky else 0.076
			b.box("rubber", rubber, Vector3(block_w, 0.024, block_l), Vector3(s * offset, sin(angle) * 0.342, cos(angle) * 0.342), Vector3(rot_x, 0.0, 0.0), 0.006)
	# Rim barrel, lip rings, recessed discs, spokes, hub, lugs.
	b.cyl("rim_dark", rim_dark, 0.220, 0.19, Vector3.ZERO, Vector3(0.0, 0.0, 90.0), 20)
	var spokes: int = 6 if chunky else 5
	var spoke_len: float = 0.165
	var spoke_cross: float = 0.060 if chunky else 0.048
	for s: float in [-1.0, 1.0]:
		b.torus("rim", rim, 0.198, 0.232, Vector3(s * (half_w - 0.018), 0.0, 0.0), Vector3(0.0, 0.0, 90.0), 20, 6)
		b.cyl("rim_dark", rim_dark, 0.200, 0.016, Vector3(s * 0.078, 0.0, 0.0), Vector3(0.0, 0.0, 90.0), 20)
		for k: int in range(spokes):
			var a: float = TAU * float(k) / float(spokes) + 0.15
			b.box("rim", rim, Vector3(0.030, spoke_len, spoke_cross), Vector3(s * 0.098, sin(a) * 0.125, cos(a) * 0.125), Vector3(90.0 - rad_to_deg(a), 0.0, 0.0), 0.010)
		for k: int in range(spokes):
			var a2: float = TAU * float(k) / float(spokes) + 0.15 + PI / float(spokes)
			b.cyl("chrome", chrome, 0.011, 0.022, Vector3(s * 0.118, sin(a2) * 0.042, cos(a2) * 0.042), Vector3(0.0, 0.0, 90.0), 6)
	b.cyl("chrome", chrome, 0.064, 0.246, Vector3.ZERO, Vector3(0.0, 0.0, 90.0), 16)
	for s: float in [-1.0, 1.0]:
		b.cyl("rim_dark", rim_dark, 0.030, 0.014, Vector3(s * 0.126, 0.0, 0.0), Vector3(0.0, 0.0, 90.0), 12)
	return b.commit(["rubber", "rim_dark", "rim", "chrome"])


# --- Lamps -----------------------------------------------------------------

func _build_lamps() -> void:
	for side: float in [-1.0, 1.0]:
		var suffix: String = "L" if side < 0.0 else "R"
		var head_builder: Builder = Builder.new()
		var tail_builder: Builder = Builder.new()
		var head_pos: Vector3 = Vector3.ZERO
		var tail_pos: Vector3 = Vector3.ZERO
		match body_style:
			BodyStyle.PICKUP:
				head_builder.box("lens", _headlight_material, Vector3(0.19, 0.125, 0.035), Vector3.ZERO, Vector3.ZERO, 0.03)
				head_builder.box("lens", _headlight_material, Vector3(0.09, 0.075, 0.02), Vector3(0.0, 0.0, -0.022), Vector3.ZERO, 0.02)
				head_builder.cyl("lens", _headlight_material, 0.046, 0.035, Vector3(-side * 0.08, -0.37, -0.106), Vector3(90.0, 0.0, 0.0), 16)
				head_pos = Vector3(side * 0.64, 0.225, -1.96)
				tail_builder.box("lens", _taillight_material, Vector3(0.105, 0.24, 0.045), Vector3.ZERO, Vector3.ZERO, 0.025)
				tail_builder.box("lens", _taillight_material, Vector3(0.05, 0.24, 0.11), Vector3(side * 0.05, 0.0, -0.06), Vector3.ZERO, 0.02)
				tail_pos = Vector3(side * 0.80, 0.47, 1.905)
			BodyStyle.HATCH:
				head_builder.cyl("lens", _headlight_material, 0.10, 0.035, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 20)
				head_builder.cyl("lens", _headlight_material, 0.045, 0.022, Vector3(0.0, 0.0, -0.024), Vector3(90.0, 0.0, 0.0), 14)
				head_pos = Vector3(side * 0.57, 0.20, -1.955)
				tail_builder.box("lens", _taillight_material, Vector3(0.14, 0.30, 0.05), Vector3.ZERO, Vector3.ZERO, 0.022)
				tail_builder.box("lens", _taillight_material, Vector3(0.05, 0.26, 0.11), Vector3(side * 0.085, 0.0, -0.05), Vector3.ZERO, 0.02)
				tail_pos = Vector3(side * 0.66, 0.43, 1.86)
			BodyStyle.VAN:
				head_builder.box("lens", _headlight_material, Vector3(0.20, 0.13, 0.035), Vector3.ZERO, Vector3.ZERO, 0.03)
				head_builder.box("lens", _headlight_material, Vector3(0.10, 0.075, 0.02), Vector3(0.0, 0.0, -0.022), Vector3.ZERO, 0.02)
				head_pos = Vector3(side * 0.60, 0.205, -1.955)
				tail_builder.box("lens", _taillight_material, Vector3(0.14, 0.26, 0.05), Vector3.ZERO, Vector3.ZERO, 0.022)
				tail_builder.box("lens", _taillight_material, Vector3(0.05, 0.26, 0.10), Vector3(side * 0.09, 0.0, -0.05), Vector3.ZERO, 0.02)
				tail_pos = Vector3(side * 0.72, 0.42, 1.935)
			_:
				head_builder.cyl("lens", _headlight_material, 0.105, 0.035, Vector3.ZERO, Vector3(90.0, 0.0, 0.0), 20)
				head_builder.cyl("lens", _headlight_material, 0.048, 0.022, Vector3(0.0, 0.0, -0.024), Vector3(90.0, 0.0, 0.0), 14)
				head_pos = Vector3(side * 0.565, 0.195, -1.955)
				tail_builder.box("lens", _taillight_material, Vector3(0.40, 0.115, 0.045), Vector3.ZERO, Vector3.ZERO, 0.022)
				tail_builder.box("lens", _taillight_material, Vector3(0.05, 0.115, 0.24), Vector3(side * 0.35, 0.0, -0.10), Vector3.ZERO, 0.02)
				tail_pos = Vector3(side * 0.50, 0.195, 1.955)
		head_builder.instance(self, "Headlight%s" % suffix, ["lens"]).position = head_pos
		tail_builder.instance(self, "TailLight%s" % suffix, ["lens"]).position = tail_pos


# --- Wheel animation -------------------------------------------------------

func apply_wheels(steer_angle: float, rolls: PackedFloat32Array, grounded: Array[bool], compression: PackedFloat32Array) -> void:
	for i: int in range(_wheel_roots.size()):
		var comp: float = compression[i] if i < compression.size() else 0.0
		if not grounded[i]:
			comp = 0.0
		var drop: float = REST_LENGTH * (1.0 - comp)
		_wheel_roots[i].position = WHEEL_MOUNTS[i] - Vector3(0.0, drop, 0.0)
		_wheel_roots[i].rotation.y = steer_angle if i < 2 else 0.0
		_wheel_spinners[i].rotation.x = rolls[i] if i < rolls.size() else 0.0


func _panel_quad(b: Builder, key: String, mat: Material, a: Vector3, bb: Vector3, c: Vector3, d: Vector3, hint: Vector3) -> void:
	b.quad(key, mat, a, bb, c, d, hint)
	b.quad(key, mat, a, bb, c, d, -hint)


# --- Mesh batching ---------------------------------------------------------

class Builder:
	var tools: Dictionary = {}
	var materials: Dictionary = {}

	func tool(key: String, material: Material) -> SurfaceTool:
		if not tools.has(key):
			var st: SurfaceTool = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[key] = st
			materials[key] = material
		return tools[key] as SurfaceTool

	func box(key: String, material: Material, size: Vector3, at: Vector3, rot_deg: Vector3 = Vector3.ZERO, bevel: float = 0.03) -> void:
		orient_box(key, material, size, Transform3D(Basis.from_euler(rot_deg * (PI / 180.0)), at), bevel)

	func orient_box(key: String, material: Material, size: Vector3, xform: Transform3D, bevel: float = 0.03) -> void:
		var mesh: ArrayMesh = MeshKit.bevel_box(size, bevel, null)
		append_mesh(key, material, mesh, xform)

	## Appends any primitive or array mesh (indexed or not) with transformed normals.
	func append_mesh(key: String, material: Material, mesh: Mesh, xform: Transform3D) -> void:
		var st: SurfaceTool = tool(key, material)
		var arrays: Array = (mesh as ArrayMesh).surface_get_arrays(0) if mesh is ArrayMesh else mesh.get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var count: int = indices.size() if indices.size() > 0 else verts.size()
		var n_basis: Basis = xform.basis.inverse().transposed()
		for k: int in range(count):
			var idx: int = indices[k] if indices.size() > 0 else k
			var normal: Vector3 = normals[idx] if idx < normals.size() else Vector3.UP
			st.set_normal((n_basis * normal).normalized())
			st.set_uv(Vector2.ZERO)
			st.set_color(Color.WHITE)
			st.add_vertex(xform * verts[idx])

	func cyl(key: String, material: Material, radius: float, height: float, at: Vector3, rot_deg: Vector3 = Vector3.ZERO, segments: int = 12) -> void:
		var mesh: CylinderMesh = CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = height
		mesh.radial_segments = segments
		mesh.rings = 1
		var basis: Basis = Basis.from_euler(rot_deg * (PI / 180.0))
		append_mesh(key, material, mesh, Transform3D(basis, at))

	func torus(key: String, material: Material, inner: float, outer: float, at: Vector3, rot_deg: Vector3 = Vector3.ZERO, rings: int = 16, ring_segments: int = 6) -> void:
		var mesh: TorusMesh = TorusMesh.new()
		mesh.inner_radius = inner
		mesh.outer_radius = outer
		mesh.rings = rings
		mesh.ring_segments = ring_segments
		var basis: Basis = Basis.from_euler(rot_deg * (PI / 180.0))
		append_mesh(key, material, mesh, Transform3D(basis, at))

	func beam(key: String, material: Material, a: Vector3, b: Vector3, width: float, depth: float, bevel: float = 0.02) -> void:
		var dir: Vector3 = b - a
		var length: float = dir.length()
		if length < 0.0001:
			return
		dir /= length
		var up: Vector3 = Vector3.UP - dir * dir.y
		if up.length() < 0.001:
			up = Vector3.RIGHT - dir * dir.x
		up = up.normalized()
		var x_axis: Vector3 = up.cross(dir).normalized()
		var mesh: ArrayMesh = MeshKit.bevel_box(Vector3(width, depth, length), bevel, null)
		append_mesh(key, material, mesh, Transform3D(Basis(x_axis, up, dir), (a + b) * 0.5))

	func quad(key: String, material: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3) -> void:
		MeshMerge.quad(tool(key, material), a, b, c, d, hint, Color.WHITE)

	func panel(key: String, material: Material, side: float, x: float, y0: float, y1: float, z00: float, z01: float, z10: float, z11: float) -> void:
		if absf(z01 - z00) < 0.0005 and absf(z11 - z10) < 0.0005:
			return
		var a: Vector3 = Vector3(x, y0, z00)
		var bb: Vector3 = Vector3(x, y0, z01)
		var c: Vector3 = Vector3(x, y1, z11)
		var d: Vector3 = Vector3(x, y1, z10)
		quad(key, material, a, bb, c, d, Vector3(side, 0.0, 0.0))
		quad(key, material, a, bb, c, d, Vector3(-side, 0.0, 0.0))

	## Revolves a profile of (x, radius) points around the X axis with smooth normals.
	func lathe(key: String, material: Material, x_offset: float, profile: Array[Vector2], segments: int) -> void:
		var st: SurfaceTool = tool(key, material)
		var count: int = profile.size()
		var normals: Array[Vector2] = []
		for k: int in range(count):
			var prev: Vector2 = profile[maxi(k - 1, 0)]
			var next: Vector2 = profile[mini(k + 1, count - 1)]
			var dir: Vector2 = (next - prev).normalized()
			normals.append(Vector2(-dir.y, dir.x))
		for k: int in range(count - 1):
			var p0: Vector2 = profile[k]
			var p1: Vector2 = profile[k + 1]
			var n0: Vector2 = normals[k]
			var n1: Vector2 = normals[k + 1]
			for i: int in range(segments):
				var a0: float = TAU * float(i) / float(segments)
				var a1: float = TAU * float(i + 1) / float(segments)
				var v00: Vector3 = Vector3(x_offset + p0.x, p0.y * sin(a0), p0.y * cos(a0))
				var v01: Vector3 = Vector3(x_offset + p0.x, p0.y * sin(a1), p0.y * cos(a1))
				var v10: Vector3 = Vector3(x_offset + p1.x, p1.y * sin(a0), p1.y * cos(a0))
				var v11: Vector3 = Vector3(x_offset + p1.x, p1.y * sin(a1), p1.y * cos(a1))
				var n00: Vector3 = Vector3(n0.x, n0.y * sin(a0), n0.y * cos(a0)).normalized()
				var n01: Vector3 = Vector3(n0.x, n0.y * sin(a1), n0.y * cos(a1)).normalized()
				var n10: Vector3 = Vector3(n1.x, n1.y * sin(a0), n1.y * cos(a0)).normalized()
				var n11: Vector3 = Vector3(n1.x, n1.y * sin(a1), n1.y * cos(a1)).normalized()
				var hint: Vector3 = (n00 + n11).normalized()
				_tri(st, v00, n00, v10, n10, v11, n11, hint)
				_tri(st, v00, n00, v11, n11, v01, n01, hint)

	func _tri(st: SurfaceTool, a: Vector3, na: Vector3, b: Vector3, nb: Vector3, c: Vector3, nc: Vector3, hint: Vector3) -> void:
		if (b - a).cross(c - a).dot(hint) > 0.0:
			_vertex(st, c, nc)
			_vertex(st, b, nb)
			_vertex(st, a, na)
		else:
			_vertex(st, a, na)
			_vertex(st, b, nb)
			_vertex(st, c, nc)

	func _vertex(st: SurfaceTool, point: Vector3, normal: Vector3) -> void:
		st.set_normal(normal)
		st.set_uv(Vector2.ZERO)
		st.set_color(Color.WHITE)
		st.add_vertex(point)

	## Commits the named batches into one mesh (one surface per material).
	func commit(keys: Array[String]) -> ArrayMesh:
		var result: ArrayMesh = ArrayMesh.new()
		for key: String in keys:
			if not tools.has(key):
				continue
			var st: SurfaceTool = tools[key] as SurfaceTool
			var mesh: ArrayMesh = st.commit()
			tools.erase(key)
			if mesh == null or mesh.get_surface_count() == 0:
				continue
			result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(0))
			result.surface_set_material(result.get_surface_count() - 1, materials[key] as Material)
		return result

	func instance(parent: Node3D, node_name: String, keys: Array[String]) -> MeshInstance3D:
		var instance_node: MeshInstance3D = MeshInstance3D.new()
		instance_node.name = node_name
		instance_node.mesh = commit(keys)
		parent.add_child(instance_node)
		return instance_node
