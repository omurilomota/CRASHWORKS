@tool
class_name CarModel
extends Node3D
## Low-poly car bodies for OPEN DRIVE: the CC0 Kenney Car Kit shells
## (models/cars/kenney), refitted to the game's wheel plant and flat palette
## by CarKit, then dressed with the game's own wheels, cabin, lamps and
## detachable parts. Geometry is merged per material into a few meshes,
## wheels spin and steer through apply_wheels(), and the lamps are separate
## named nodes (HeadlightL/R, TailLightL/R) driven by set_lights() /
## set_brake_lights(). Origin sits at axle-mount height: the ground is 0.64 m
## below the root.

const MeshKit = preload("res://scripts/art/mesh_kit.gd")

const WHEEL_MOUNTS: Array[Vector3] = [
	Vector3(0.80, 0.0, -1.34),
	Vector3(-0.80, 0.0, -1.34),
	Vector3(0.80, 0.0, 1.36),
	Vector3(-0.80, 0.0, 1.36),
]
const REST_LENGTH: float = 0.30
const WHEEL_RADIUS: float = 0.34

const BODY_HALF_WIDTH: float = 0.84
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
var _kit: Dictionary = {}
var _body_bounds: AABB = AABB()
var _glass_bounds: AABB = AABB()
var _built: bool = false
const DENT_DEPTH: float = 0.16
const DENT_RADIUS: float = 1.05

signal body_rebuilt

var _detached: Dictionary = {}
var _dents: Array[Dictionary] = []
var _dent_base: Array = []
var _dent_arrays: Array = []
var _dent_mesh_arrays: Array = []
var _dent_materials: Array = []
var _part_centers: Dictionary = {}


func _ready() -> void:
	build()


func build() -> void:
	if _built:
		return
	_built = true
	_create_materials()
	_kit = CarKit.bake(STYLES[clampi(body_style, 0, STYLES.size() - 1)], WHEEL_MOUNTS, WHEEL_RADIUS, REST_LENGTH, BODY_HALF_WIDTH)
	_body_bounds = _kit.get("bounds", AABB()) as AABB
	_glass_bounds = _kit.get("glass_bounds", AABB()) as AABB
	_emit_body(true)
	var glass: Builder = Builder.new()
	_append_batches(glass, _kit.get("glass", {}) as Dictionary, {"glass": _mat("glass")})
	glass.instance(self, "Glass", ["glass"])
	var interior: Builder = Builder.new()
	_build_interior(interior)
	interior.instance(self, "Interior", ["interior", "seat", "interior_chrome", "interior_plate"])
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
	_part_centers.clear()
	_built = false
	if is_inside_tree():
		build()
		body_rebuilt.emit()


## Removes one detachable piece from the body and returns the debris recipe:
## world transform, mesh centred on its own bounds, box size and mass.
## Unknown or already detached ids return an empty dictionary.
func detach_part(id: String) -> Dictionary:
	if not _built or _detached.has(id):
		return {}
	if _panel_batches(id).size() > 0:
		return _detach_panel(id)
	if not PART_IDS.has(id):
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
	var had_dents: bool = not _dents.is_empty()
	if _detached.is_empty() and not had_dents:
		return
	_detached.clear()
	if had_dents:
		_repair_dents()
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
	_emit_body(false)
	if not _dents.is_empty():
		_reapply_dents()


func set_lights(enabled: bool) -> void:
	lights_on = enabled
	_apply_light_state()


var _glass_damage: float = -1.0
var _glass_material: StandardMaterial3D = null
var _glass_original: Color = Color("2b4a58")


## Glass state: cracks from ~55% damage, shattered (dark) above ~80%.
func set_glass_damage(ratio: float) -> void:
	var r: float = clampf(ratio, 0.0, 1.0)
	if absf(r - _glass_damage) < 0.01:
		return
	_glass_damage = r
	var glass: MeshInstance3D = get_node_or_null("Glass") as MeshInstance3D
	if glass == null or glass.mesh == null:
		return
	if _glass_material == null:
		var source: Material = glass.get_active_material(0)
		if not (source is StandardMaterial3D):
			return
		_glass_material = (source as StandardMaterial3D).duplicate() as StandardMaterial3D
		_glass_original = _glass_material.albedo_color
		glass.set_surface_override_material(0, _glass_material)
	if r >= 0.8:
		_glass_material.albedo_color = Color(0.07, 0.08, 0.09, 1.0)
		_glass_material.roughness = 0.92
	elif r >= 0.55:
		_glass_material.albedo_color = Color(0.64, 0.72, 0.78, 0.80)
		_glass_material.roughness = 0.75
	else:
		_glass_material.albedo_color = _glass_original
		_glass_material.roughness = 0.45


const RIM_COLORS: Array[Color] = [Color("cfc9ba"), Color("2b2e33"), Color("c9a24a")]


## Rim tint from the garage: 0 stock, 1 graphite, 2 gold.
func set_rim_style(index: int) -> void:
	var style: int = clampi(index, 0, RIM_COLORS.size() - 1)
	var rim: StandardMaterial3D = _mats.get("rim") as StandardMaterial3D
	if rim != null:
		rim.albedo_color = RIM_COLORS[style]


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


# --- Kit body --------------------------------------------------------------

func _emit_body(initial: bool) -> void:
	var b: Builder = Builder.new()
	_append_batches(b, _kit.get("body", {}) as Dictionary, {
		"paint": _mat("paint"),
		"trim": _mat("trim"),
		"chrome": _mat("chrome"),
		"plate": _mat("plate"),
	})
	if not _is_artist():
		_build_parts(b)
		_build_body_details(b)
	var body: MeshInstance3D = b.instance(self, "Body", _body_batch_keys(b))
	if not initial:
		move_child(body, 0)


func _append_batches(b: Builder, batches: Dictionary, materials: Dictionary) -> void:
	for key: String in batches:
		var base: String = key
		var split_at: int = key.find("|")
		if split_at >= 0:
			base = key.substr(split_at + 1)
			if _detached.has(key.substr(0, split_at)):
				continue
		if materials.has(base):
			b.batch(key, materials[base] as Material, batches[key] as Dictionary)


## Extra trim on the baked body: shadow sill, arch flares, door handles, a
## full-width rear light bar and lower valances that dress up the rear view.
func _build_body_details(b: Builder) -> void:
	var paint: Material = _mat("paint")
	var trim: Material = _mat("trim")
	var chrome: Material = _mat("chrome")
	var half: float = BODY_HALF_WIDTH
	var z0: float = _body_bounds.position.z
	var z1: float = _body_bounds.end.z
	var y0: float = _body_bounds.position.y
	for side: float in [-1.0, 1.0]:
		# Sill skirts between the wheels and flares over each arch.
		b.box("trim", trim, Vector3(0.045, 0.055, 1.15), Vector3(side * (half - 0.015), y0 + 0.06, 0.01), Vector3.ZERO, 0.012)
		for wheel_z: float in [-1.34, 1.36]:
			b.box("trim", trim, Vector3(0.05, 0.085, 0.56), Vector3(side * (half - 0.012), y0 + 0.24, wheel_z), Vector3.ZERO, 0.02)
			b.box("trim", trim, Vector3(0.055, 0.06, 0.36), Vector3(side * (half - 0.020), y0 + 0.12, wheel_z - 0.42), Vector3(0.0, 0.0, 0.0), 0.015)
			b.box("trim", trim, Vector3(0.055, 0.06, 0.36), Vector3(side * (half - 0.020), y0 + 0.12, wheel_z + 0.42), Vector3.ZERO, 0.015)
		# Door handles and a thin mirror cap line.
		b.box("chrome", chrome, Vector3(0.028, 0.028, 0.15), Vector3(side * (half + 0.004), y0 + 0.56, -0.32), Vector3.ZERO, 0.008)
		b.box("chrome", chrome, Vector3(0.028, 0.028, 0.15), Vector3(side * (half + 0.004), y0 + 0.56, 0.42), Vector3.ZERO, 0.008)
		# Paint shoulder line along the flank.
		b.box("paint", paint, Vector3(0.02, 0.035, 2.10), Vector3(side * (half - 0.004), y0 + 0.44, 0.02), Vector3.ZERO, 0.008)
	# Rear: light bar tying the lamps together, diffuser and a lip spoiler.
	var tail_y: float = float(_tail_height())
	b.box("trim", trim, Vector3(1.34, 0.045, 0.05), Vector3(0.0, tail_y, z1 - 0.055), Vector3.ZERO, 0.012)
	b.box("trim", trim, Vector3(1.26, 0.10, 0.12), Vector3(0.0, y0 + 0.085, z1 - 0.02), Vector3.ZERO, 0.025)
	b.box("paint", paint, Vector3(1.10, 0.035, 0.16), Vector3(0.0, _rear_deck_height(), z1 - 0.10), Vector3(-6.0, 0.0, 0.0), 0.015)
	# Front: lower lip and grille frame.
	b.box("trim", trim, Vector3(1.22, 0.085, 0.10), Vector3(0.0, y0 + 0.085, z0 + 0.02), Vector3.ZERO, 0.025)
	b.box("chrome", chrome, Vector3(0.62, 0.028, 0.04), Vector3(0.0, _front_grille_height(), z0 - 0.015), Vector3.ZERO, 0.01)


func _tail_height() -> float:
	var anchors: Array = _kit.get("anchors", []) as Array
	if anchors.size() >= 4:
		return (anchors[2] as Vector3).y
	return _body_bounds.position.y + _body_bounds.size.y * 0.5


func _rear_deck_height() -> float:
	return _body_bounds.position.y + _body_bounds.size.y * 0.78


func _front_grille_height() -> float:
	return _body_bounds.position.y + _body_bounds.size.y * 0.46


func _build_parts(b: Builder) -> void:
	for side: float in [-1.0, 1.0]:
		_part(b, "mirror_left" if side < 0.0 else "mirror_right")
	_part(b, "roof_item")
	_part(b, "bumper_front")
	_part(b, "bumper_rear")
	_part(b, "exhaust")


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
	var belt: float = _glass_bounds.position.y
	var z: float = _glass_bounds.position.z + 0.12
	b.box("trim", trim, Vector3(0.09, 0.03, 0.07), Vector3(side * (BODY_HALF_WIDTH - 0.03), belt + 0.02, z) + o, Vector3.ZERO, 0.01)
	b.box("paint", paint, Vector3(0.13, 0.095, 0.08), Vector3(side * (BODY_HALF_WIDTH + 0.045), belt + 0.065, z) + o, Vector3.ZERO, 0.03)
	b.box("chrome", chrome, Vector3(0.10, 0.062, 0.012), Vector3(side * (BODY_HALF_WIDTH + 0.045), belt + 0.065, z + 0.046) + o, Vector3.ZERO, 0.004)


func _build_roof_item(b: Builder, o: Vector3) -> void:
	var trim: Material = _mat("trim")
	var paint: Material = _mat("paint")
	var roof: float = _body_bounds.end.y
	match body_style:
		BodyStyle.PICKUP:
			# Roll bar behind the cab: two posts joined by a cross tube.
			var bar_z: float = _glass_bounds.end.z + 0.30
			var post_bottom: float = _body_bounds.position.y + 0.50
			var post_top: float = roof - 0.02
			for side: float in [-1.0, 1.0]:
				b.box("trim", trim, Vector3(0.075, post_top - post_bottom, 0.075), Vector3(side * 0.60, (post_top + post_bottom) * 0.5, bar_z) + o, Vector3.ZERO, 0.018)
			b.box("trim", trim, Vector3(1.26, 0.075, 0.075), Vector3(0.0, post_top - 0.005, bar_z) + o, Vector3.ZERO, 0.018)
			for side: float in [-1.0, 1.0]:
				b.cyl("chrome", trim, 0.05, 0.035, Vector3(side * 0.60, post_top + 0.005, bar_z), Vector3(0.0, 0.0, 90.0), 10)
		BodyStyle.HATCH:
			# Tailgate spoiler over the rear glass.
			var lid_z: float = _glass_bounds.end.z + 0.14
			b.box("paint", paint, Vector3(1.18, 0.035, 0.20), Vector3(0.0, roof - 0.02, lid_z) + o, Vector3(-8.0, 0.0, 0.0), 0.014)
			b.box("paint", paint, Vector3(0.72, 0.05, 0.06), Vector3(0.0, roof - 0.045, lid_z - 0.10) + o, Vector3.ZERO, 0.018)
		BodyStyle.VAN:
			# Roof rack: two rails on posts plus three crossbars.
			var rail_front: float = _glass_bounds.position.z + 0.05
			var rail_rear: float = _body_bounds.end.z - 0.35
			var rail_len: float = rail_rear - rail_front
			var rail_y: float = roof + 0.065
			for side: float in [-1.0, 1.0]:
				b.box("trim", trim, Vector3(0.045, 0.04, rail_len), Vector3(side * 0.52, rail_y, (rail_front + rail_rear) * 0.5) + o, Vector3.ZERO, 0.012)
				for post_z: float in [rail_front + 0.10, (rail_front + rail_rear) * 0.5, rail_rear - 0.10]:
					b.box("trim", trim, Vector3(0.055, 0.07, 0.06), Vector3(side * 0.52, roof + 0.025, post_z) + o, Vector3.ZERO, 0.012)
			for i: int in range(3):
				b.box("trim", trim, Vector3(1.10, 0.035, 0.05), Vector3(0.0, rail_y, lerpf(rail_front, rail_rear, 0.18 + float(i) * 0.32)) + o, Vector3.ZERO, 0.012)
		_:
			# Coupe: a short aerial on the rear deck.
			var base_z: float = _glass_bounds.end.z - 0.18
			var deck: float = roof - 0.20
			b.cyl("trim", trim, 0.010, 0.40, Vector3(0.66, deck + 0.18, base_z + 0.10) + o, Vector3(24.0, 0.0, 0.0), 6)
			b.cyl("trim", trim, 0.028, 0.05, Vector3(0.66, deck + 0.01, base_z) + o, Vector3(24.0, 0.0, 0.0), 8)


func _build_bumper(b: Builder, facing: float, o: Vector3) -> void:
	var accent: Material = _mat("paint")
	var trim: Material = _mat("trim")
	var end_z: float = (_body_bounds.position.z if facing < 0.0 else _body_bounds.end.z) - facing * 0.02
	var accent_mat: Material = _mat("accent")
	var y: float = _body_bounds.position.y + 0.085
	for side: float in [-1.0, 1.0]:
		b.box("accent", accent_mat, Vector3(0.60, 0.11, 0.16), Vector3(side * 0.585, y, end_z) + o, Vector3.ZERO, 0.035)
	b.box("trim", trim, Vector3(0.46, 0.035, 0.10), Vector3(0.0, y - 0.045, end_z + facing * 0.03) + o, Vector3.ZERO, 0.012)


func _build_exhaust(b: Builder, o: Vector3) -> void:
	var chrome: Material = _mat("chrome")
	var trim: Material = _mat("trim")
	var rear_z: float = _body_bounds.end.z
	var y: float = _body_bounds.position.y + 0.09
	var x: float = 0.46 if body_style == BodyStyle.COUPE else 0.52
	b.cyl("chrome", chrome, 0.042, 0.20, Vector3(x, y, rear_z - 0.02) + o, Vector3(90.0, 0.0, 0.0), 14)
	b.cyl("trim", trim, 0.031, 0.02, Vector3(x, y, rear_z + 0.075) + o, Vector3(90.0, 0.0, 0.0), 12)


# --- Interior --------------------------------------------------------------

func _build_interior(b: Builder) -> void:
	var interior: Material = _mat("interior")
	var seat: Material = _mat("seat")
	var chrome: Material = _mat("chrome")
	var plate: Material = _mat("plate")
	var belt: float = _glass_bounds.position.y
	var floor_y: float = belt - 0.24
	var roof_y: float = clampf(_glass_bounds.end.y - 0.03, belt + 0.14, _body_bounds.end.y - 0.05)
	var front: float = _glass_bounds.position.z + 0.04
	var rear: float = minf(_glass_bounds.end.z - 0.10, front + 2.40)
	rear = maxf(rear, front + 1.10)
	var span: float = rear - front
	var center_z: float = (front + rear) * 0.5
	var half: float = clampf(_glass_bounds.size.x * 0.5 - 0.06, 0.55, BODY_HALF_WIDTH - 0.14)
	var roof: Dictionary = _roof_span()
	var roof_z0: float = clampf(float(roof["z0"]), front + 0.10, rear - 0.30)
	var roof_z1: float = clampf(float(roof["z1"]), roof_z0 + 0.40, rear - 0.10)
	var roof_span: float = roof_z1 - roof_z0
	var roof_mid: float = (roof_z0 + roof_z1) * 0.5
	var top_half: float = clampf(float(roof["half"]) - 0.06, 0.36, half)
	var upper_h: float = roof_y - belt + 0.02
	var upper_y: float = (roof_y + belt) * 0.5
	var lower_h: float = belt - floor_y - 0.02

	# Closed cabin tub: floor, window-sill walls, narrower upper walls under
	# the roof, front and rear bulkheads and a headliner, so nothing shows
	# through the car body.
	b.box("interior", interior, Vector3(half * 2.0, 0.05, span), Vector3(0.0, floor_y + 0.025, center_z), Vector3.ZERO, 0.02)
	for side: float in [-1.0, 1.0]:
		b.box("interior", interior, Vector3(0.05, lower_h, span), Vector3(side * (half - 0.025), (belt + floor_y) * 0.5 + 0.01, center_z), Vector3.ZERO, 0.01)
		b.box("interior", interior, Vector3(0.05, upper_h, roof_span), Vector3(side * (top_half - 0.025), upper_y, roof_mid), Vector3.ZERO, 0.01)
	b.box("interior", interior, Vector3(top_half * 2.0, 0.05, roof_span), Vector3(0.0, roof_y, roof_mid), Vector3.ZERO, 0.02)
	b.box("interior", interior, Vector3(half * 2.0 - 0.02, lower_h, 0.05), Vector3(0.0, (belt + floor_y) * 0.5, front + 0.04), Vector3.ZERO, 0.01)
	b.box("interior", interior, Vector3(half * 2.0 - 0.02, lower_h, 0.05), Vector3(0.0, (belt + floor_y) * 0.5, rear - 0.04), Vector3.ZERO, 0.01)
	b.box("interior", interior, Vector3(top_half * 2.0, upper_h, 0.05), Vector3(0.0, upper_y, roof_z0 + 0.02), Vector3.ZERO, 0.01)
	b.box("interior", interior, Vector3(top_half * 2.0, upper_h, 0.05), Vector3(0.0, upper_y, roof_z1 - 0.02), Vector3.ZERO, 0.01)
	b.box("interior", interior, Vector3(half * 2.0 - 0.06, 0.04, minf(span * 0.42, 0.9)), Vector3(0.0, belt - 0.02, rear - minf(span * 0.42, 0.9) * 0.5), Vector3.ZERO, 0.015)

	# Dashboard, binnacle and gauges.
	var dash_z: float = front + 0.16
	b.box("interior", interior, Vector3(half * 2.0 - 0.04, 0.16, 0.26), Vector3(0.0, belt - 0.05, dash_z), Vector3.ZERO, 0.04)
	b.box("interior", interior, Vector3(0.36, 0.07, 0.15), Vector3(-0.33, belt + 0.025, dash_z + 0.03), Vector3.ZERO, 0.024)
	for gauge_x: float in [-0.39, -0.27]:
		b.cyl("interior_chrome", chrome, 0.048, 0.02, Vector3(gauge_x, belt + 0.005, dash_z + 0.115), Vector3(90.0, 0.0, 0.0), 14)
		b.cyl("interior_plate", plate, 0.036, 0.012, Vector3(gauge_x, belt + 0.005, dash_z + 0.13), Vector3(90.0, 0.0, 0.0), 14)
	b.box("interior", interior, Vector3(0.20, 0.16, 0.10), Vector3(0.0, belt - 0.07, dash_z + 0.06), Vector3.ZERO, 0.03)

	# Bucket seats, rear bench, steering wheel and mirror.
	var cushion_y: float = floor_y + 0.18
	var seat_z: float = dash_z + 0.62
	var back_h: float = clampf(_body_bounds.end.y - cushion_y - 0.16, 0.26, 0.42)
	for x_pos: float in [-0.33, 0.33]:
		b.box("interior", interior, Vector3(0.40, 0.06, 0.42), Vector3(x_pos, cushion_y - 0.065, seat_z), Vector3.ZERO, 0.02)
		b.box("seat", seat, Vector3(0.44, 0.11, 0.48), Vector3(x_pos, cushion_y, seat_z), Vector3.ZERO, 0.045)
		b.box("seat", seat, Vector3(0.44, back_h, 0.12), Vector3(x_pos, cushion_y + 0.06 + back_h * 0.5, seat_z + 0.22 + back_h * 0.13), Vector3(16.0, 0.0, 0.0), 0.045)
		b.box("seat", seat, Vector3(0.24, 0.10, 0.09), Vector3(x_pos, cushion_y + 0.07 + back_h, seat_z + 0.20 + back_h * 0.26), Vector3(16.0, 0.0, 0.0), 0.03)
	if rear - seat_z > 0.95:
		b.box("seat", seat, Vector3(half * 1.5, 0.11, 0.38), Vector3(0.0, cushion_y, seat_z + 0.78), Vector3.ZERO, 0.045)
		b.box("seat", seat, Vector3(half * 1.5, back_h * 0.8, 0.12), Vector3(0.0, cushion_y + 0.05 + back_h * 0.4, seat_z + 0.99 + back_h * 0.10), Vector3(16.0, 0.0, 0.0), 0.045)
	_steering_wheel(b, Vector3(-0.33, cushion_y + 0.20, seat_z - 0.24), 64.0)
	b.cyl("interior", interior, 0.024, 0.20, Vector3(-0.33, cushion_y + 0.17, seat_z - 0.335), Vector3(64.0, 0.0, 0.0), 8)
	b.box("interior", interior, Vector3(0.20, 0.05, 0.03), Vector3(0.0, belt + 0.135, front + 0.26), Vector3.ZERO, 0.012)


## Roof footprint measured on the glass: the span of the window vertices near
## the top of the greenhouse, so the headliner and upper walls stay under the
## roof instead of poking out of a sloping cabin.
func _roof_span() -> Dictionary:
	var fallback: Dictionary = {
		"z0": _glass_bounds.position.z + 0.25,
		"z1": _glass_bounds.end.z - 0.25,
		"half": _glass_bounds.size.x * 0.5 - 0.14,
	}
	var glass: MeshInstance3D = get_node_or_null("Glass") as MeshInstance3D
	if glass == null or glass.mesh == null:
		return fallback
	var top: float = _glass_bounds.end.y - 0.03
	var lo: float = INF
	var hi: float = -INF
	var reach: float = 0.0
	for s: int in range(glass.mesh.get_surface_count()):
		var arrays: Array = glass.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		for v: Vector3 in verts:
			if v.y >= top:
				lo = minf(lo, v.z)
				hi = maxf(hi, v.z)
				reach = maxf(reach, absf(v.x))
	if hi - lo < 0.5:
		return fallback
	return {"z0": lo, "z1": hi, "half": reach}


func _steering_wheel(b: Builder, at: Vector3, tilt_deg: float) -> void:
	var interior: Material = _mat("interior")
	var chrome: Material = _mat("chrome")
	b.torus("interior", interior, 0.100, 0.132, at, Vector3(tilt_deg, 0.0, 0.0), 18, 6)
	var basis: Basis = Basis.from_euler(Vector3(deg_to_rad(tilt_deg), 0.0, 0.0))
	b.orient_box("interior", interior, Vector3(0.24, 0.022, 0.03), Transform3D(basis, at), 0.008)
	b.orient_box("interior", interior, Vector3(0.03, 0.022, 0.105), Transform3D(basis, at + basis * Vector3(0.0, -0.06, 0.0)), 0.008)
	b.cyl("interior_chrome", chrome, 0.034, 0.05, at, Vector3(tilt_deg, 0.0, 0.0), 12)


# --- Wheels ----------------------------------------------------------------

func _build_wheels() -> void:
	var left_mesh: ArrayMesh = _wheel_mesh(_kit.get("wheel_left", {}) as Dictionary)
	var right_mesh: ArrayMesh = _wheel_mesh(_kit.get("wheel_right", {}) as Dictionary)
	for i: int in range(WHEEL_MOUNTS.size()):
		var root: Node3D = Node3D.new()
		root.name = "Wheel%d" % i
		root.position = WHEEL_MOUNTS[i] - Vector3(0.0, REST_LENGTH, 0.0)
		add_child(root)
		var spinner: Node3D = Node3D.new()
		spinner.name = "Spin"
		root.add_child(spinner)
		var tire: MeshInstance3D = MeshInstance3D.new()
		tire.name = "Wheel"
		tire.mesh = right_mesh if WHEEL_MOUNTS[i].x > 0.0 else left_mesh
		spinner.add_child(tire)
		_wheel_roots.append(root)
		_wheel_spinners.append(spinner)
	if body_style == BodyStyle.PICKUP:
		var spare_batches: Dictionary = (_kit.get("wheel_left", {}) as Dictionary).duplicate()
		spare_batches.erase("rim_dark")
		var spare: MeshInstance3D = MeshInstance3D.new()
		spare.name = "SpareTire"
		spare.mesh = _wheel_mesh(spare_batches)
		if _is_artist():
			spare.position = Vector3(-0.15, _body_bounds.position.y + 0.62, _body_bounds.end.z - 0.95)
			spare.rotation.x = deg_to_rad(90.0)
		else:
			spare.position = Vector3(-0.22, _body_bounds.position.y + 0.90, _glass_bounds.end.z + 0.48)
			spare.rotation.z = deg_to_rad(90.0)
		add_child(spare)


func _wheel_mesh(batches: Dictionary) -> ArrayMesh:
	var b: Builder = Builder.new()
	_append_batches(b, batches, {"rubber": _mat("rubber"), "rim_dark": _mat("rim_dark"), "rim": _mat("rim")})
	return b.commit(["rubber", "rim_dark", "rim"])


# --- Lamps -----------------------------------------------------------------

func _build_lamps() -> void:
	var anchors: Array = _kit.get("anchors", []) as Array
	for side: float in [-1.0, 1.0]:
		var suffix: String = "L" if side < 0.0 else "R"
		var slot: int = 0 if side < 0.0 else 1
		var head_pos: Vector3 = Vector3(side * 0.56, _body_bounds.position.y + _body_bounds.size.y * 0.49, _body_bounds.position.z + 0.03)
		var tail_pos: Vector3 = Vector3(side * 0.58, _body_bounds.position.y + _body_bounds.size.y * 0.50, _body_bounds.end.z - 0.03)
		if anchors.size() >= 4:
			var head_anchor: Vector3 = anchors[slot] as Vector3
			var tail_anchor: Vector3 = anchors[slot + 2] as Vector3
			if head_anchor != Vector3.ZERO:
				head_pos = Vector3(head_anchor.x, head_anchor.y, minf(head_anchor.z, _body_bounds.position.z + 0.06))
			if tail_anchor != Vector3.ZERO:
				tail_pos = Vector3(tail_anchor.x, tail_anchor.y, maxf(tail_anchor.z, _body_bounds.end.z - 0.06))
		var trim_scale: float = 0.62 if _is_artist() else 1.0
		var head_builder: Builder = Builder.new()
		head_builder.box("lens", _headlight_material, Vector3(0.20, 0.115, 0.04) * trim_scale, Vector3.ZERO, Vector3.ZERO, 0.03)
		head_builder.box("lens", _headlight_material, Vector3(0.10, 0.07, 0.02) * trim_scale, Vector3(0.0, 0.0, -0.022), Vector3.ZERO, 0.02)
		head_builder.instance(self, "Headlight%s" % suffix, ["lens"]).position = head_pos
		var tail_builder: Builder = Builder.new()
		tail_builder.box("lens", _taillight_material, Vector3(0.26, 0.105, 0.04) * trim_scale, Vector3.ZERO, Vector3.ZERO, 0.022)
		tail_builder.instance(self, "TailLight%s" % suffix, ["lens"]).position = tail_pos


# --- Wheel animation -------------------------------------------------------

var _pose_pitch: float = 0.0
var _pose_roll: float = 0.0


## Small visual body tilt: nose dive under braking, squat under throttle and a
## light lean into turns. Wheels are excluded so they stay on the ground.
func apply_body_pose(pitch: float, roll: float) -> void:
	if absf(pitch - _pose_pitch) < 0.0006 and absf(roll - _pose_roll) < 0.0006:
		return
	_pose_pitch = pitch
	_pose_roll = roll
	var pivot: Vector3 = Vector3(0.0, 0.55, 0.0)
	var basis: Basis = Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)
	var pose: Transform3D = Transform3D(basis, pivot - basis * pivot)
	for child: Node in get_children():
		if not (child is MeshInstance3D):
			continue
		var node_name: String = String(child.name)
		if node_name.begins_with("Wheel") or node_name == "SpareTire":
			continue
		(child as MeshInstance3D).transform = pose


func apply_wheels(steer_angle: float, rolls: PackedFloat32Array, grounded: Array[bool], compression: PackedFloat32Array) -> void:
	for i: int in range(_wheel_roots.size()):
		var comp: float = compression[i] if i < compression.size() else 0.0
		if not grounded[i]:
			comp = 0.0
		var drop: float = REST_LENGTH * (1.0 - comp)
		_wheel_roots[i].position = WHEEL_MOUNTS[i] - Vector3(0.0, drop, 0.0)
		_wheel_roots[i].rotation.y = steer_angle if i < 2 else 0.0
		_wheel_spinners[i].rotation.x = rolls[i] if i < rolls.size() else 0.0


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

	## Appends one pre-baked triangle batch (packed positions and normals).
	func batch(key: String, material: Material, data: Dictionary) -> void:
		var positions: PackedVector3Array = data["positions"]
		var normals: PackedVector3Array = data["normals"]
		if positions.is_empty():
			return
		var st: SurfaceTool = tool(key, material)
		for i: int in range(positions.size()):
			st.set_normal(normals[i] if i < normals.size() else Vector3.UP)
			st.set_uv(Vector2.ZERO)
			st.set_color(Color.WHITE)
			st.add_vertex(positions[i])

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

# --- Artist panels and dents -----------------------------------------------

func _is_artist() -> bool:
	return bool(_kit.get("artist", false))


## True when this body can give up `id` as a debris piece.
func supports_part(id: String) -> bool:
	if not _built:
		return false
	if _is_artist():
		return _panel_batches(id).size() > 0
	return PART_IDS.has(id)


## Ids this body can lose, in the order damage detaches them.
func part_ids() -> Array[String]:
	var ids: Array[String] = []
	if not _built:
		return ids
	if _is_artist():
		for panel: String in ["door_left", "door_right", "hood", "trunk"]:
			if _panel_batches(panel).size() > 0:
				ids.append(panel)
		return ids
	return PART_IDS.duplicate()


## Local-space centre of a detachable piece, used to tell which part took the
## hit; falls back to the model origin for unknown ids.
func part_center(id: String) -> Vector3:
	if _part_centers.has(id):
		return _part_centers[id] as Vector3
	if not _built:
		return Vector3.ZERO
	var center: Vector3 = Vector3.ZERO
	var batches: Dictionary = _panel_batches(id)
	if not batches.is_empty():
		var box: AABB = AABB()
		var first: bool = true
		for key: String in batches:
			var positions: PackedVector3Array = (batches[key] as Dictionary)["positions"] as PackedVector3Array
			for point: Vector3 in positions:
				box = AABB(point, Vector3.ZERO) if first else box.expand(point)
				first = false
		if not first:
			center = box.get_center()
	elif PART_IDS.has(id):
		var probe: Builder = Builder.new()
		_build_part_geometry(probe, id, Vector3.ZERO)
		var mesh: ArrayMesh = probe.commit(BODY_BATCHES)
		if mesh.get_surface_count() > 0:
			center = mesh.get_aabb().get_center()
	_part_centers[id] = center
	return center


## Closed collision shell for this body, as boxes in model space: the lower
## shell from floor to belt line and a cabin box from there to the roof, so
## nothing can slip through the glass, the roof or the floor.
func collision_hull() -> Array[Dictionary]:
	var boxes: Array[Dictionary] = []
	if not _built:
		return boxes
	var y0: float = _body_bounds.position.y
	var center: Vector3 = _body_bounds.get_center()
	var half_w: float = clampf(_body_bounds.size.x * 0.5, 0.8, BODY_HALF_WIDTH + 0.03)
	var belt: float = clampf(_glass_bounds.position.y, y0 + 0.25, _body_bounds.end.y - 0.10)
	boxes.append({
		"size": Vector3(half_w * 2.0, belt - y0, _body_bounds.size.z),
		"center": Vector3(center.x, (y0 + belt) * 0.5, center.z),
	})
	var top: float = _body_bounds.end.y
	if top > belt + 0.04:
		var cabin_w: float = clampf(_glass_bounds.size.x, 1.15, half_w * 2.0)
		var z0: float = maxf(_glass_bounds.position.z, _body_bounds.position.z)
		var z1: float = minf(_glass_bounds.end.z, _body_bounds.end.z)
		if z1 - z0 < 0.8:
			z0 = _body_bounds.position.z
			z1 = _body_bounds.end.z
		boxes.append({
			"size": Vector3(cabin_w, top - belt, z1 - z0),
			"center": Vector3(center.x, (belt + top) * 0.5, (z0 + z1) * 0.5),
		})
	return boxes


func _body_materials() -> Dictionary:
	return {
		"paint": _mat("paint"),
		"accent": _mat("accent"),
		"trim": _mat("trim"),
		"chrome": _mat("chrome"),
		"plate": _mat("plate"),
		"amber": _mat("amber"),
		"dark_glass": _mat("dark_glass"),
	}


func _body_batch_keys(b: Builder) -> Array[String]:
	var keys: Array[String] = []
	for k: String in b.tools.keys():
		keys.append(k)
	for batch_key: String in BODY_BATCHES:
		if not keys.has(batch_key):
			keys.append(batch_key)
	return keys


func _panel_batches(id: String) -> Dictionary:
	var out: Dictionary = {}
	var body: Dictionary = _kit.get("body", {}) as Dictionary
	for key: String in body:
		if key.begins_with(id + "|"):
			out[key] = body[key]
	return out


func _detach_panel(id: String) -> Dictionary:
	var batches: Dictionary = _panel_batches(id)
	if batches.is_empty():
		return {}
	var probe: Builder = Builder.new()
	_append_batches(probe, batches, _body_materials())
	var keys: Array[String] = []
	for batch_key: String in batches.keys():
		keys.append(batch_key)
	var mesh: ArrayMesh = probe.commit(keys)
	if mesh.get_surface_count() == 0:
		return {}
	var bounds: AABB = mesh.get_aabb()
	var center: Vector3 = bounds.get_center()
	_detached[id] = true
	_rebuild_body()
	var shifted: ArrayMesh = _shifted_mesh(mesh, -center)
	return {
		"id": id,
		"mesh": shifted,
		"transform": global_transform * Transform3D(Basis.IDENTITY, center),
		"size": Vector3(maxf(bounds.size.x, 0.12), maxf(bounds.size.y, 0.12), maxf(bounds.size.z, 0.12)),
		"mass": float(PART_MASS.get(id, 4.0)),
	}


func _shifted_mesh(mesh: ArrayMesh, offset: Vector3) -> ArrayMesh:
	var out: ArrayMesh = ArrayMesh.new()
	for s: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		for i: int in range(verts.size()):
			verts[i] += offset
		arrays[Mesh.ARRAY_VERTEX] = verts
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(s, mesh.surface_get_material(s))
	return out


## Dents the body around a world point: vertices inside `radius` are pushed
## inward along their normals and drawn toward the impact so the panel loses
## volume. Works on any body, successive hits add up, and the dents survive
## panel rebuilds until restore_parts() clears them.
func dent_at(world_point: Vector3, strength: float, radius: float = DENT_RADIUS) -> void:
	if not _built:
		return
	var body: MeshInstance3D = get_node_or_null("Body") as MeshInstance3D
	if body == null or body.mesh == null:
		return
	var local_point: Vector3 = body.to_local(world_point)
	var clamped: float = clampf(strength, 0.0, 1.0)
	var depth: float = clamped * DENT_DEPTH
	var reach: float = radius * lerpf(0.8, 1.15, clamped)
	_dents.append({"point": local_point, "depth": depth, "radius": reach})
	if _dent_base.is_empty():
		_cache_dent_base(body)
	_apply_dent(body, local_point, depth, reach)


func _cache_dent_base(body: MeshInstance3D) -> void:
	_dent_base.clear()
	_dent_arrays.clear()
	_dent_mesh_arrays.clear()
	_dent_materials.clear()
	for s: int in range(body.mesh.get_surface_count()):
		_dent_base.append(body.mesh.surface_get_arrays(s))
		_dent_materials.append(body.mesh.surface_get_material(s))
		_dent_arrays.append(null)
		_dent_mesh_arrays.append(null)


func _apply_dent(body: MeshInstance3D, local_point: Vector3, depth: float, radius: float) -> void:
	var changed: bool = false
	for s: int in range(_dent_base.size()):
		var base: Array = _dent_base[s] as Array
		var source_normals: PackedVector3Array = base[Mesh.ARRAY_NORMAL] as PackedVector3Array if base[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var verts: PackedVector3Array = _dent_arrays[s] as PackedVector3Array if _dent_arrays[s] != null else base[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var box: AABB = _verts_box(verts)
		if box.grow(radius + depth).has_point(local_point) == false:
			continue
		var touched: bool = false
		for i: int in range(verts.size()):
			var dist: float = verts[i].distance_to(local_point)
			if dist >= radius:
				continue
			var falloff: float = 1.0 - dist / radius
			var bulge: float = falloff * falloff
			var normal: Vector3 = source_normals[i] if i < source_normals.size() else Vector3.UP
			var push: Vector3 = normal * (-depth * bulge)
			push += (local_point - verts[i]) * (bulge * 0.35)
			verts[i] += push
			touched = true
		if touched:
			_dent_arrays[s] = verts
			_dent_mesh_arrays[s] = _recomputed(base, verts)
			changed = true
	if changed:
		_apply_dent_mesh(body)


func _reapply_dents() -> void:
	var body: MeshInstance3D = get_node_or_null("Body") as MeshInstance3D
	if body == null or body.mesh == null:
		return
	_cache_dent_base(body)
	for record: Dictionary in _dents:
		_apply_dent(body, record["point"] as Vector3, float(record["depth"]), float(record["radius"]))


func _recomputed(base: Array, verts: PackedVector3Array) -> Array:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v: Vector3 in verts:
		st.add_vertex(v)
	var indices: PackedInt32Array = base[Mesh.ARRAY_INDEX] as PackedInt32Array if base[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	for idx: int in range(indices.size()):
		st.add_index(indices[idx])
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	return mesh.surface_get_arrays(0)


func _apply_dent_mesh(body: MeshInstance3D) -> void:
	var mesh: ArrayMesh = ArrayMesh.new()
	for s: int in range(_dent_base.size()):
		var arrays: Array = _dent_mesh_arrays[s] as Array if _dent_mesh_arrays[s] != null else (_dent_base[s] as Array)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(s, _dent_materials[s] as Material)
	body.mesh = mesh


func _repair_dents() -> void:
	_dents.clear()
	_dent_base.clear()
	_dent_arrays.clear()
	_dent_mesh_arrays.clear()
	_dent_materials.clear()


func _verts_box(verts: PackedVector3Array) -> AABB:
	if verts.is_empty():
		return AABB()
	var box: AABB = AABB(verts[0], Vector3.ZERO)
	for v: Vector3 in verts:
		box = box.expand(v)
	return box


func dented_surfaces() -> int:
	var count: int = 0
	for entry: Variant in _dent_arrays:
		if entry != null:
			count += 1
	return count
