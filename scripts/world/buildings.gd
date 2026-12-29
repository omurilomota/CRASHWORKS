class_name DriveBuildings
extends Node3D
## Hand-placed landmarks: a denser village along the spawn curve (three house
## styles with plinths, porches, framed windows, chimneys, low walls and
## paths), a small chapel, a plaza with a stone fountain, a barn with a silo,
## fences, signposts, a paved pad and a hilltop windmill.

var WALLS: Array[Color] = [Color("f0e4cd"), Color("e7cfa9"), Color("cfdcd2"), Color("e8c9b0"), Color("dbd3c1")]
var ROOFS: Array[Color] = [Color("b5533c"), Color("7d4b3a"), Color("5e6a6d"), Color("8f5a3c"), Color("4f5d52")]
var SHUTTERS: Array[Color] = [Color("5f7d6d"), Color("778a9c"), Color("8c6a4f"), Color("6b7f5a"), Color("9a6b55")]
var STONE: Color = Color("a8a195")
var STONE_DARK: Color = Color("8d877b")
var STONE_LIGHT: Color = Color("c6c0b2")
var WOOD: Color = Color("7d6247")
var WOOD_DARK: Color = Color("5f4a36")
var WOOD_LIGHT: Color = Color("a08158")
var TRIM: Color = Color("f6efe0")
const GLASS: Color = Color("2a3d4a")
const METAL: Color = Color("6b7078")
var BRICK: Color = Color("9c6a52")
const DARK: Color = Color("1f262b")

const SURFACES: Array[String] = ["plaster", "roof", "stone", "wood", "plain"]

# Village houses along the loop: fraction, offset (+ right of travel), style,
# width, height, depth, wall index, roof index, seed.
const VILLAGE_SPECS: Array = [
	[0.028, 12.4, "solar", 8.8, 3.0, 5.8, 0, 0, 0],
	[0.046, -11.8, "cottage", 6.8, 2.9, 5.4, 1, 1, 1],
	[0.085, 13.2, "cottage", 7.2, 3.0, 5.6, 2, 2, 2],
	[0.135, 13.0, "sobrado", 7.4, 5.4, 6.2, 4, 1, 4],
	[0.150, -13.2, "cottage", 6.6, 2.8, 5.2, 3, 3, 3],
	[0.195, 13.0, "cottage", 7.0, 2.9, 5.4, 0, 2, 5],
	[0.205, -12.6, "solar", 8.2, 3.0, 5.6, 2, 0, 6],
	[0.878, 12.6, "cottage", 6.8, 2.9, 5.4, 1, 2, 7],
	[0.905, -12.4, "solar", 8.4, 3.0, 5.6, 3, 1, 8],
	[0.935, 12.4, "sobrado", 7.2, 5.2, 6.0, 4, 0, 9],
]

const CHAPEL_FRACTION: float = 0.128
const CHAPEL_OFFSET: float = -15.0
const CHAPEL_W: float = 6.2
const CHAPEL_D: float = 9.4
const PLAZA_FRACTION: float = 0.100
const PLAZA_OFFSET: float = -13.0
const PLAZA_RADIUS: float = 6.2

var world: DriveWorld
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var material: StandardMaterial3D
var _materials: Dictionary = {}
var _tools: Dictionary = {}
var _spots: Array[Dictionary] = []
var _reserved: Array[Dictionary] = []
var _chapel: Dictionary = {}
var _plaza: Dictionary = {}
var glass_panes: Array[Dictionary] = []
var colliders: StaticBody3D
var blades: Node3D
var pad_center: Vector2 = DriveWorld.PAD_CENTER


## Computes house/chapel/plaza placements and tree-free zones before scenery
## and props are generated.
func apply_region(region_id: String) -> void:
	WALLS = DriveRegion.colors(region_id, "walls")
	ROOFS = DriveRegion.colors(region_id, "roofs")
	SHUTTERS = DriveRegion.colors(region_id, "shutters")
	STONE = DriveRegion.color(region_id, "stone")
	STONE_DARK = DriveRegion.color(region_id, "stone_dark")
	STONE_LIGHT = DriveRegion.color(region_id, "stone_light")
	WOOD = DriveRegion.color(region_id, "wood")
	WOOD_DARK = DriveRegion.color(region_id, "wood_dark")
	WOOD_LIGHT = DriveRegion.color(region_id, "wood_light")
	TRIM = DriveRegion.color(region_id, "trim")
	BRICK = DriveRegion.color(region_id, "brick")


func prepare(p_world: DriveWorld) -> void:
	world = p_world
	apply_region(world.region_id)
	_spots.clear()
	_reserved.clear()
	for spec: Array in VILLAGE_SPECS:
		var fraction: float = float(spec[0])
		var offset: float = float(spec[1])
		var w: float = float(spec[3])
		var d: float = float(spec[5])
		var spot: Dictionary = _spot_at(0, fraction, offset, w, d)
		spot["style"] = str(spec[2])
		spot["w"] = w
		spot["d"] = d
		spot["h"] = float(spec[4])
		spot["wall"] = int(spec[6])
		spot["roof"] = int(spec[7])
		spot["seed"] = int(spec[8])
		_spots.append(spot)
		var yard: float = clampf(absf(offset) - d * 0.5 - 6.7, 1.2, 3.8)
		var face_dir: Vector3 = spot["face"] as Vector3
		var origin: Vector3 = spot["origin"] as Vector3
		var zone: Vector3 = Vector3(origin.x, 0.0, origin.z) + face_dir * (d * 0.5 + yard * 0.5)
		var reach: float = d * 0.5 + yard * 0.5 + 0.6
		_reserved.append({"x": zone.x, "z": zone.z, "r": sqrt((w * 0.5 + 1.8) * (w * 0.5 + 1.8) + reach * reach) + 0.8})
	_chapel = _spot_at(0, CHAPEL_FRACTION, CHAPEL_OFFSET, CHAPEL_W, CHAPEL_D)
	_plaza = _spot_at(0, PLAZA_FRACTION, PLAZA_OFFSET, PLAZA_RADIUS * 2.0, PLAZA_RADIUS * 2.0)
	_reserved.append({"x": (_chapel["origin"] as Vector3).x, "z": (_chapel["origin"] as Vector3).z, "r": 8.6})
	_reserved.append({"x": (_plaza["origin"] as Vector3).x, "z": (_plaza["origin"] as Vector3).z, "r": PLAZA_RADIUS + 2.2})
	_reserved.append({"x": 146.0, "z": 152.0, "r": 12.0})
	_reserved.append({"x": -174.0, "z": -130.0, "r": 5.0})


func _spot_at(road_index: int, fraction: float, offset: float, w: float, d: float) -> Dictionary:
	var sample: Dictionary = world.network.sample_at(road_index, fraction)
	var road_pos: Vector3 = sample["pos"] as Vector3
	var right: Vector3 = sample["right"] as Vector3
	var spot: Vector3 = road_pos + right * offset
	var face_dir: Vector3 = (-right * signf(offset)).normalized()
	var yaw: float = atan2(face_dir.x, face_dir.z)
	var basis: Basis = Basis(Vector3.UP, yaw)
	var ground_y: float = _highest_ground(spot, basis, w * 0.5 + 0.6, d * 0.5 + 0.6)
	return {"origin": Vector3(spot.x, ground_y, spot.z), "basis": basis, "yaw": yaw, "face": face_dir, "offset": offset}


func _highest_ground(center: Vector3, basis: Basis, half_w: float, half_d: float) -> float:
	var best: float = world.terrain_height(center.x, center.z)
	for sx: float in [-1.0, 0.0, 1.0]:
		for sz: float in [-1.0, 0.0, 1.0]:
			var wp: Vector3 = center + basis * Vector3(sx * half_w, 0.0, sz * half_d)
			best = maxf(best, world.terrain_height(wp.x, wp.z))
	return best


func is_reserved(x: float, z: float) -> bool:
	for zone: Dictionary in _reserved:
		var dx: float = x - float(zone["x"])
		var dz: float = z - float(zone["z"])
		var r: float = float(zone["r"])
		if dx * dx + dz * dz < r * r:
			return true
	if world != null:
		var spec: Dictionary = world.network.stream_spec()
		if not spec.is_empty():
			var center: Vector3 = spec["center"] as Vector3
			var dir: Vector3 = spec["dir"] as Vector3
			var normal: Vector3 = spec["normal"] as Vector3
			var rel: Vector3 = Vector3(x - center.x, 0.0, z - center.z)
			var u: float = rel.dot(dir)
			if absf(u) > 4.5 and absf(u) < 30.0 and absf(rel.dot(normal)) < RoadNetwork.stream_half_width(u) + 1.0:
				return true
	return false


func build(p_world: DriveWorld) -> void:
	world = p_world
	rng.seed = 77123
	if _spots.is_empty():
		prepare(p_world)
	glass_panes.clear()
	material = MeshMerge.vertex_color_material(0.82)
	_materials.clear()
	_tools.clear()
	for key: String in SURFACES:
		_materials[key] = ProcTex.material(key) if key != "plain" else material
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = st
	colliders = StaticBody3D.new()
	colliders.name = "BuildingColliders"
	colliders.set_meta("surface", "grass")
	colliders.set_meta("kind", "building")
	add_child(colliders)
	for spot: Dictionary in _spots:
		_build_house(spot)
	_build_chapel()
	_build_plaza()
	_build_barn()
	_build_fences()
	_build_signposts()
	_build_pad()
	_build_windmill_tower()
	_finish_structures("Structures")
	_build_windmill_blades()


# --- Geometry helpers ------------------------------------------------------

func _st(surface: String) -> SurfaceTool:
	return _tools[surface] as SurfaceTool


func _box(surface: String, size_value: Vector3, xform: Transform3D, color: Color) -> void:
	MeshMerge.box(_st(surface), size_value, xform, color)


## Places a box at local X/Z (rotated by basis around origin) and absolute
## world Y given by offset.y.
func _put(surface: String, size_value: Vector3, basis: Basis, origin: Vector3, offset: Vector3, color: Color, local_basis: Basis = Basis.IDENTITY) -> void:
	var world_pos: Vector3 = origin + basis * Vector3(offset.x, 0.0, offset.z)
	world_pos.y = offset.y
	MeshMerge.box(_st(surface), size_value, Transform3D(basis * local_basis, world_pos), color)


func _world(origin: Vector3, basis: Basis, x: float, y: float, z: float) -> Vector3:
	var p: Vector3 = origin + basis * Vector3(x, 0.0, z)
	p.y = y
	return p


func _local(basis: Basis, origin: Vector3, offset: Vector3) -> Transform3D:
	return Transform3D(basis, origin + basis * offset)


func _add_box(basis: Basis, center: Vector3, size_value: Vector3) -> void:
	_add_box_collider(Transform3D(basis, center), size_value)


func _add_box_collider(xform: Transform3D, size_value: Vector3) -> void:
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size_value
	shape.shape = box
	shape.transform = xform
	colliders.add_child(shape)


func _finish_structures(node_name: String) -> void:
	var mesh: ArrayMesh = MeshMerge.finish_surfaces(_tools, SURFACES, _materials)
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	add_child(instance)


# --- Village houses --------------------------------------------------------

func _build_house(spot: Dictionary) -> void:
	var origin: Vector3 = spot["origin"] as Vector3
	var basis: Basis = spot["basis"] as Basis
	var style: String = str(spot["style"])
	var w: float = float(spot["w"])
	var h: float = float(spot["h"])
	var d: float = float(spot["d"])
	var wall: Color = WALLS[int(spot["wall"]) % WALLS.size()]
	var roof: Color = ROOFS[int(spot["roof"]) % ROOFS.size()]
	var seed_i: int = int(spot["seed"])
	var shutter: Color = SHUTTERS[seed_i % SHUTTERS.size()]
	var floor_y: float = origin.y + 0.42
	_plinth(basis, origin, w, d, floor_y, 1.6)
	match style:
		"sobrado":
			_house_sobrado(basis, origin, floor_y, w, h, d, wall, roof, shutter)
		"solar":
			_house_solar(basis, origin, floor_y, w, h, d, wall, roof, shutter)
		_:
			_house_cottage(basis, origin, floor_y, w, h, d, wall, roof, shutter, seed_i)
	_lot(spot, floor_y)


func _plinth(basis: Basis, origin: Vector3, w: float, d: float, floor_y: float, depth: float) -> void:
	var top: float = floor_y - 0.02
	var bottom: float = origin.y - depth
	var height: float = top - bottom
	_put("stone", Vector3(w + 0.56, height, d + 0.56), basis, origin, Vector3(0.0, (top + bottom) * 0.5, 0.0), STONE)
	_put("stone", Vector3(w + 0.70, 0.13, d + 0.70), basis, origin, Vector3(0.0, top - 0.04, 0.0), STONE_LIGHT)


func _house_cottage(basis: Basis, origin: Vector3, floor_y: float, w: float, h: float, d: float, wall: Color, roof: Color, shutter: Color, seed_i: int) -> void:
	var top_y: float = floor_y + h
	_put("plaster", Vector3(w, h, d), basis, origin, Vector3(0.0, floor_y + h * 0.5, 0.0), wall)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_put("wood", Vector3(0.16, h, 0.16), basis, origin, Vector3(sx * w * 0.5, floor_y + h * 0.5, sz * d * 0.5), WOOD_DARK)
	_put("plaster", Vector3(w + 0.16, 0.15, d + 0.16), basis, origin, Vector3(0.0, top_y - 0.06, 0.0), TRIM)
	var rise: float = 0.30 * d + 0.45
	_gable_roof(basis, origin, top_y, w, d, wall, roof, true, rise, 0.55, 0.46, true, floor_y)
	_door(basis, origin, floor_y, 0.0, d * 0.5, WOOD_DARK)
	var win_y: float = floor_y + h * 0.60
	_window_front(basis, origin, -w * 0.32, win_y, d * 0.5, 1.0, 1.05, shutter)
	_window_front(basis, origin, w * 0.32, win_y, d * 0.5, 1.0, 1.05, shutter)
	for side: float in [-1.0, 1.0]:
		_window_side(basis, origin, w, side, 0.0, floor_y + h * 0.58, d, 0.9, 0.95)
	_window_back(basis, origin, 0.0, win_y, d, 1.0, 0.95)
	_porch_front(basis, origin, floor_y, w, h, d, 2.1, 0.64, roof)
	if seed_i % 2 == 1:
		_chimney(basis, origin, top_y, w, d, roof, w * 0.26, -d * 0.14)
	_add_box(basis, origin + basis * Vector3(0.0, (top_y + rise - origin.y) * 0.5, 0.0), Vector3(w + 0.3, top_y + rise - origin.y, d + 0.3))


func _house_sobrado(basis: Basis, origin: Vector3, floor_y: float, w: float, h: float, d: float, wall: Color, roof: Color, shutter: Color) -> void:
	var h1: float = h * 0.5
	var mid_y: float = floor_y + h1
	var top_y: float = floor_y + h
	var door_x: float = -w * 0.20
	_put("plaster", Vector3(w, h1, d), basis, origin, Vector3(0.0, floor_y + h1 * 0.5, 0.0), wall.darkened(0.07))
	_put("plaster", Vector3(w, h - h1, d), basis, origin, Vector3(0.0, mid_y + (h - h1) * 0.5, 0.0), wall)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_put("stone", Vector3(0.28, h, 0.28), basis, origin, Vector3(sx * w * 0.5, floor_y + h * 0.5, sz * d * 0.5), STONE_LIGHT)
	_put("plaster", Vector3(w + 0.18, 0.18, d + 0.18), basis, origin, Vector3(0.0, mid_y - 0.02, 0.0), TRIM)
	_put("plaster", Vector3(w + 0.16, 0.15, d + 0.16), basis, origin, Vector3(0.0, top_y - 0.06, 0.0), TRIM)
	_door(basis, origin, floor_y, door_x, d * 0.5, WOOD_DARK)
	var low_y: float = floor_y + h1 * 0.56
	_window_front(basis, origin, w * 0.04, low_y, d * 0.5, 1.0, 1.15, shutter)
	_window_front(basis, origin, w * 0.32, low_y, d * 0.5, 1.0, 1.15, shutter)
	var up_y: float = mid_y + h1 * 0.52
	_french_door(basis, origin, mid_y, door_x, d * 0.5, WOOD_DARK)
	_window_front(basis, origin, -w * 0.36, up_y, d * 0.5, 0.9, 1.2, shutter)
	_window_front(basis, origin, w * 0.26, up_y, d * 0.5, 0.9, 1.2, shutter)
	for side: float in [-1.0, 1.0]:
		_window_side(basis, origin, w, side, 0.0, low_y, d, 0.95, 1.05)
		_window_side(basis, origin, w, side, 0.0, up_y, d, 0.95, 1.05)
	_window_back(basis, origin, -w * 0.22, low_y, d, 1.1, 1.05)
	_window_back(basis, origin, w * 0.22, low_y, d, 1.1, 1.05)
	_window_back(basis, origin, 0.0, up_y, d, 1.1, 1.05)
	# Upper-floor balcony (varanda) with posts, railing and a lean-to roof.
	var bal_w: float = w * 0.80
	var bal_d: float = 1.30
	var bal_y: float = mid_y - 0.02
	var wall_z: float = d * 0.5
	_put("stone", Vector3(bal_w + 0.12, 0.13, bal_d + 0.10), basis, origin, Vector3(0.0, bal_y - 0.12, wall_z + bal_d * 0.5), STONE_LIGHT)
	_put("wood", Vector3(bal_w, 0.14, bal_d + 0.02), basis, origin, Vector3(0.0, bal_y, wall_z + bal_d * 0.5), WOOD_LIGHT)
	for bx: float in [-bal_w * 0.5 + 0.22, 0.0, bal_w * 0.5 - 0.22]:
		_put("stone", Vector3(0.16, 0.52, 0.78), basis, origin, Vector3(bx, bal_y - 0.42, wall_z + 0.36), STONE)
	var deck_top: float = bal_y + 0.07
	var post_z: float = wall_z + bal_d - 0.14
	var post_h: float = 2.05
	for px: float in [-bal_w * 0.5 + 0.16, bal_w * 0.5 - 0.16]:
		_put("wood", Vector3(0.16, post_h, 0.16), basis, origin, Vector3(px, deck_top + post_h * 0.5, post_z), WOOD)
	_put("wood", Vector3(bal_w + 0.2, 0.16, 0.15), basis, origin, Vector3(0.0, deck_top + post_h + 0.02, post_z), WOOD_DARK)
	_rail(basis, origin, -bal_w * 0.5 + 0.18, post_z, bal_w * 0.5 - 0.18, post_z, deck_top, 0.92)
	for sx2: float in [-1.0, 1.0]:
		_rail(basis, origin, sx2 * (bal_w * 0.5 - 0.06), wall_z + 0.04, sx2 * (bal_w * 0.5 - 0.06), post_z, deck_top, 0.92)
	var y_high: float = top_y - 0.12
	var y_low: float = deck_top + post_h + 0.22
	var z_high: float = wall_z + 0.02
	var z_low: float = post_z + 0.42
	var half_pw: float = bal_w * 0.5 + 0.30
	var hl: Vector3 = _world(origin, basis, -half_pw, y_high, z_high)
	var hr: Vector3 = _world(origin, basis, half_pw, y_high, z_high)
	var lr: Vector3 = _world(origin, basis, half_pw, y_low, z_low)
	var ll: Vector3 = _world(origin, basis, -half_pw, y_low, z_low)
	MeshMerge.quad(_st("roof"), hl, hr, lr, ll, basis * Vector3(0.0, 1.0, 0.35), roof.darkened(0.05))
	_put("wood", Vector3(half_pw * 2.0, 0.13, 0.06), basis, origin, Vector3(0.0, y_low - 0.06, z_low), TRIM.darkened(0.06))
	# Hipped main roof and chimney.
	var rise: float = 0.30 * d * 0.55 + 1.55
	_hip_roof(basis, origin, top_y, w, d, roof, 0.58, rise)
	_chimney(basis, origin, top_y, w, d, roof, -w * 0.30, -d * 0.16)
	_add_box(basis, origin + basis * Vector3(0.0, (top_y + rise - origin.y) * 0.5, 0.0), Vector3(w + 0.3, top_y + rise - origin.y, d + 0.3))
	_add_box(basis, _world(origin, basis, 0.0, deck_top + 1.1, wall_z + bal_d * 0.5 + 0.1), Vector3(bal_w + 0.2, 2.6, bal_d + 0.3))


func _house_solar(basis: Basis, origin: Vector3, floor_y: float, w: float, h: float, d: float, wall: Color, roof: Color, shutter: Color) -> void:
	var top_y: float = floor_y + h
	var door_x: float = -w * 0.20
	_put("plaster", Vector3(w, h, d), basis, origin, Vector3(0.0, floor_y + h * 0.5, 0.0), wall)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_put("stone", Vector3(0.26, h, 0.26), basis, origin, Vector3(sx * w * 0.5, floor_y + h * 0.5, sz * d * 0.5), STONE_LIGHT)
	_put("plaster", Vector3(w + 0.16, 0.15, d + 0.16), basis, origin, Vector3(0.0, top_y - 0.06, 0.0), TRIM)
	var rise: float = 0.30 * d + 0.45
	_gable_roof(basis, origin, top_y, w, d, wall, roof, true, rise, 0.55, 0.46, true, floor_y)
	_door(basis, origin, floor_y, door_x, d * 0.5, WOOD_DARK)
	var win_y: float = floor_y + h * 0.58
	_window_front(basis, origin, w * 0.05, win_y, d * 0.5, 1.0, 1.1, shutter)
	_window_front(basis, origin, w * 0.31, win_y, d * 0.5, 1.0, 1.1, shutter)
	_window_side(basis, origin, w, -1.0, 0.0, win_y, d, 0.95, 1.0)
	_window_back(basis, origin, -w * 0.2, win_y, d, 1.05, 1.0)
	_window_back(basis, origin, w * 0.2, win_y, d, 1.05, 1.0)
	_veranda_side(basis, origin, floor_y, w, h, d, roof, 1.0, 1.95, 0.74)
	_chimney(basis, origin, top_y, w, d, roof, -w * 0.24, -d * 0.16)
	_add_box(basis, origin + basis * Vector3(0.0, (top_y + rise - origin.y) * 0.5, 0.0), Vector3(w + 0.3, top_y + rise - origin.y, d + 0.3))
	_add_box(basis, origin + basis * Vector3(w * 0.5 + 0.95, floor_y + 0.8 - origin.y, 0.0), Vector3(2.5, 2.0, d * 0.78))


func _gable_roof(basis: Basis, origin: Vector3, top_y: float, w: float, d: float, wall: Color, roof: Color, ridge_along_x: bool, rise: float, eave_ov: float, gable_ov: float, gutter: bool, floor_y: float = 0.0) -> void:
	var half_w: float = w * 0.5
	var half_d: float = d * 0.5
	var ridge_y: float = top_y + rise
	var eave_y: float = top_y - 0.06
	var roof_st: SurfaceTool = _st("roof")
	if ridge_along_x:
		var ridge_half: float = half_w + gable_ov
		var eave_half: float = half_d + eave_ov
		_put("wood", Vector3(ridge_half * 2.0 - 0.04, 0.07, eave_half * 2.0 - 0.04), basis, origin, Vector3(0.0, eave_y - 0.04, 0.0), WOOD_LIGHT.darkened(0.12))
		for side: float in [-1.0, 1.0]:
			var e0: Vector3 = _world(origin, basis, -ridge_half, eave_y, side * eave_half)
			var e1: Vector3 = _world(origin, basis, ridge_half, eave_y, side * eave_half)
			var r0: Vector3 = _world(origin, basis, -ridge_half, ridge_y, 0.0)
			var r1: Vector3 = _world(origin, basis, ridge_half, ridge_y, 0.0)
			var slope_hint: Vector3 = basis * Vector3(0.0, 1.0, side)
			if side > 0.0:
				MeshMerge.quad(roof_st, e0, e1, r1, r0, slope_hint, roof.lightened(0.06))
			else:
				MeshMerge.quad(roof_st, e0, e1, r1, r0, slope_hint, roof.darkened(0.05))
			_put("wood", Vector3(ridge_half * 2.0 + 0.02, 0.15, 0.07), basis, origin, Vector3(0.0, eave_y - 0.09, side * (eave_half - 0.03)), TRIM.darkened(0.05))
			if gutter:
				_put("plain", Vector3(ridge_half * 2.0 - 0.1, 0.10, 0.12), basis, origin, Vector3(0.0, eave_y - 0.18, side * (eave_half + 0.07)), METAL)
		_put("roof", Vector3(ridge_half * 2.0 + 0.04, 0.10, 0.28), basis, origin, Vector3(0.0, ridge_y + 0.03, 0.0), roof.darkened(0.12))
		_put("roof", Vector3(ridge_half * 2.0 + 0.04, 0.08, 0.14), basis, origin, Vector3(0.0, ridge_y + 0.11, 0.0), roof.darkened(0.18))
		for sx: float in [-1.0, 1.0]:
			MeshMerge.triangle(_st("plaster"), _world(origin, basis, sx * half_w, top_y - 0.01, -half_d), _world(origin, basis, sx * half_w, top_y - 0.01, half_d), _world(origin, basis, sx * half_w, ridge_y - 0.04, 0.0), basis * Vector3(sx, 0.0, 0.0), wall.darkened(0.04))
		if gutter and floor_y > 0.0:
			_add_downspout(basis, origin, eave_y, floor_y, ridge_half, eave_half)
	else:
		var ridge_half_z: float = half_d + gable_ov
		var eave_half_x: float = half_w + eave_ov
		_put("wood", Vector3(eave_half_x * 2.0 - 0.04, 0.07, ridge_half_z * 2.0 - 0.04), basis, origin, Vector3(0.0, eave_y - 0.04, 0.0), WOOD_LIGHT.darkened(0.12))
		for side: float in [-1.0, 1.0]:
			var e0x: Vector3 = _world(origin, basis, side * eave_half_x, eave_y, -ridge_half_z)
			var e1x: Vector3 = _world(origin, basis, side * eave_half_x, eave_y, ridge_half_z)
			var r0z: Vector3 = _world(origin, basis, 0.0, ridge_y, -ridge_half_z)
			var r1z: Vector3 = _world(origin, basis, 0.0, ridge_y, ridge_half_z)
			var slope_hint_x: Vector3 = basis * Vector3(side, 1.0, 0.0)
			if side > 0.0:
				MeshMerge.quad(roof_st, e0x, e1x, r1z, r0z, slope_hint_x, roof.lightened(0.05))
			else:
				MeshMerge.quad(roof_st, e0x, e1x, r1z, r0z, slope_hint_x, roof.darkened(0.05))
			_put("wood", Vector3(0.07, 0.15, ridge_half_z * 2.0 + 0.02), basis, origin, Vector3(side * (eave_half_x - 0.03), eave_y - 0.09, 0.0), TRIM.darkened(0.05))
			if gutter:
				_put("plain", Vector3(0.12, 0.10, ridge_half_z * 2.0 - 0.1), basis, origin, Vector3(side * (eave_half_x + 0.07), eave_y - 0.18, 0.0), METAL)
		_put("roof", Vector3(0.28, 0.10, ridge_half_z * 2.0 + 0.04), basis, origin, Vector3(0.0, ridge_y + 0.03, 0.0), roof.darkened(0.12))
		_put("roof", Vector3(0.14, 0.08, ridge_half_z * 2.0 + 0.04), basis, origin, Vector3(0.0, ridge_y + 0.11, 0.0), roof.darkened(0.18))
		for sz: float in [-1.0, 1.0]:
			MeshMerge.triangle(_st("plaster"), _world(origin, basis, -half_w, top_y - 0.01, sz * half_d), _world(origin, basis, half_w, top_y - 0.01, sz * half_d), _world(origin, basis, 0.0, ridge_y - 0.04, sz * half_d), basis * Vector3(0.0, 0.0, sz), wall.darkened(0.04))


func _add_downspout(basis: Basis, origin: Vector3, eave_y: float, floor_y: float, ridge_half: float, eave_half: float) -> void:
	var x: float = ridge_half - 0.14
	_put("plain", Vector3(0.09, 0.09, 0.34), basis, origin, Vector3(x, eave_y - 0.19, eave_half + 0.02), METAL)
	_put("plain", Vector3(0.09, eave_y - floor_y - 0.10, 0.09), basis, origin, Vector3(x, (eave_y - 0.20 + floor_y + 0.10) * 0.5, eave_half + 0.19), METAL)


func _hip_roof(basis: Basis, origin: Vector3, top_y: float, w: float, d: float, roof: Color, ov: float, rise: float) -> void:
	var ew: float = w * 0.5 + ov
	var ed: float = d * 0.5 + ov
	var eave_y: float = top_y - 0.06
	var ridge_y: float = top_y + rise
	var rh: float = clampf(ew - ed, 0.35, ew - 0.4)
	var roof_st: SurfaceTool = _st("roof")
	_put("wood", Vector3(ew * 2.0 - 0.06, 0.07, ed * 2.0 - 0.06), basis, origin, Vector3(0.0, eave_y - 0.04, 0.0), WOOD_LIGHT.darkened(0.12))
	# Front and back slopes.
	MeshMerge.quad(roof_st, _world(origin, basis, -ew, eave_y, ed), _world(origin, basis, ew, eave_y, ed), _world(origin, basis, rh, ridge_y, 0.0), _world(origin, basis, -rh, ridge_y, 0.0), basis * Vector3(0.0, 1.0, 0.5), roof.lightened(0.06))
	MeshMerge.quad(roof_st, _world(origin, basis, ew, eave_y, -ed), _world(origin, basis, -ew, eave_y, -ed), _world(origin, basis, -rh, ridge_y, 0.0), _world(origin, basis, rh, ridge_y, 0.0), basis * Vector3(0.0, 1.0, -0.5), roof.darkened(0.05))
	# Hip ends.
	MeshMerge.triangle(roof_st, _world(origin, basis, ew, eave_y, ed), _world(origin, basis, ew, eave_y, -ed), _world(origin, basis, rh, ridge_y, 0.0), basis * Vector3(1.0, 1.0, 0.0), roof.darkened(0.02))
	MeshMerge.triangle(roof_st, _world(origin, basis, -ew, eave_y, -ed), _world(origin, basis, -ew, eave_y, ed), _world(origin, basis, -rh, ridge_y, 0.0), basis * Vector3(-1.0, 1.0, 0.0), roof.darkened(0.07))
	for side: float in [-1.0, 1.0]:
		_put("wood", Vector3(ew * 2.0 + 0.02, 0.15, 0.07), basis, origin, Vector3(0.0, eave_y - 0.09, side * (ed - 0.03)), TRIM.darkened(0.05))
		_put("plain", Vector3(ew * 2.0 - 0.1, 0.10, 0.12), basis, origin, Vector3(0.0, eave_y - 0.18, side * (ed + 0.07)), METAL)
		_put("wood", Vector3(0.07, 0.15, ed * 2.0 + 0.02), basis, origin, Vector3(side * (ew - 0.03), eave_y - 0.09, 0.0), TRIM.darkened(0.05))
	_put("roof", Vector3(rh * 2.0 + 0.42, 0.11, 0.30), basis, origin, Vector3(0.0, ridge_y + 0.03, 0.0), roof.darkened(0.12))
	_put("roof", Vector3(rh * 2.0 + 0.42, 0.08, 0.15), basis, origin, Vector3(0.0, ridge_y + 0.12, 0.0), roof.darkened(0.18))


func _window_front(basis: Basis, origin: Vector3, cx: float, cy: float, wall_z: float, wid: float, hei: float, shutter: Variant) -> void:
	_put("plain", Vector3(wid + 0.24, hei + 0.24, 0.12), basis, origin, Vector3(cx, cy, wall_z + 0.02), TRIM)
	_put("plain", Vector3(wid, hei, 0.15), basis, origin, Vector3(cx, cy, wall_z + 0.03), GLASS)
	_record_pane(basis, origin + basis * Vector3(cx, cy, wall_z + 0.11), basis.x * wid * 0.44, basis.y * hei * 0.44)
	_put("plain", Vector3(0.06, hei + 0.04, 0.18), basis, origin, Vector3(cx, cy, wall_z + 0.04), TRIM)
	_put("plain", Vector3(wid + 0.04, 0.06, 0.18), basis, origin, Vector3(cx, cy, wall_z + 0.04), TRIM)
	_put("stone", Vector3(wid + 0.46, 0.09, 0.30), basis, origin, Vector3(cx, cy - hei * 0.5 - 0.17, wall_z + 0.11), STONE_LIGHT)
	if shutter != null:
		var sc: Color = shutter as Color
		for side: float in [-1.0, 1.0]:
			var sx: float = cx + side * (wid * 0.5 + wid * 0.3 + 0.1)
			_put("wood", Vector3(wid * 0.52, hei + 0.14, 0.06), basis, origin, Vector3(sx, cy, wall_z + 0.085), sc)
			_put("wood", Vector3(wid * 0.52, 0.05, 0.08), basis, origin, Vector3(sx, cy + hei * 0.26, wall_z + 0.09), sc.darkened(0.22))
			_put("wood", Vector3(wid * 0.52, 0.05, 0.08), basis, origin, Vector3(sx, cy - hei * 0.26, wall_z + 0.09), sc.darkened(0.22))


func _window_back(basis: Basis, origin: Vector3, cx: float, cy: float, d: float, wid: float, hei: float) -> void:
	var wall_z: float = -d * 0.5
	_put("plain", Vector3(wid + 0.22, hei + 0.22, 0.12), basis, origin, Vector3(cx, cy, wall_z - 0.02), TRIM)
	_put("plain", Vector3(wid, hei, 0.15), basis, origin, Vector3(cx, cy, wall_z - 0.03), GLASS)
	_record_pane(basis, origin + basis * Vector3(cx, cy, wall_z - 0.11), basis.x * wid * 0.44, basis.y * hei * 0.44)
	_put("plain", Vector3(0.06, hei + 0.04, 0.18), basis, origin, Vector3(cx, cy, wall_z - 0.04), TRIM)
	_put("plain", Vector3(wid + 0.04, 0.06, 0.18), basis, origin, Vector3(cx, cy, wall_z - 0.04), TRIM)
	_put("stone", Vector3(wid + 0.44, 0.09, 0.28), basis, origin, Vector3(cx, cy - hei * 0.5 - 0.16, wall_z - 0.10), STONE_LIGHT)


func _window_side(basis: Basis, origin: Vector3, w: float, side: float, z_local: float, cy: float, d: float, wid: float, hei: float) -> void:
	var wall_x: float = side * w * 0.5
	_put("plain", Vector3(0.12, hei + 0.24, wid + 0.24), basis, origin, Vector3(wall_x + side * 0.02, cy, z_local), TRIM)
	_put("plain", Vector3(0.15, hei, wid), basis, origin, Vector3(wall_x + side * 0.03, cy, z_local), GLASS)
	_record_pane(basis, origin + basis * Vector3(wall_x + side * 0.11, cy, z_local), basis.z * wid * 0.44, basis.y * hei * 0.44)
	_put("plain", Vector3(0.18, hei + 0.04, 0.06), basis, origin, Vector3(wall_x + side * 0.04, cy, z_local), TRIM)
	_put("plain", Vector3(0.18, 0.06, wid + 0.04), basis, origin, Vector3(wall_x + side * 0.04, cy, z_local), TRIM)
	_put("stone", Vector3(0.30, 0.09, wid + 0.46), basis, origin, Vector3(wall_x + side * 0.11, cy - hei * 0.5 - 0.17, z_local), STONE_LIGHT)


func _record_pane(basis: Basis, center: Vector3, half_u: Vector3, half_v: Vector3) -> void:
	glass_panes.append({"center": center, "u": half_u, "v": half_v})


func _door(basis: Basis, origin: Vector3, floor_y: float, cx: float, wall_z: float, color: Color) -> void:
	_put("plain", Vector3(1.46, 2.28, 0.14), basis, origin, Vector3(cx, floor_y + 1.14, wall_z + 0.02), TRIM)
	_put("wood", Vector3(1.14, 2.06, 0.15), basis, origin, Vector3(cx, floor_y + 1.03, wall_z + 0.045), color.lightened(0.08))
	for px: float in [-0.27, 0.27]:
		for py: float in [0.54, 1.48]:
			_put("wood", Vector3(0.38, 0.68, 0.04), basis, origin, Vector3(cx + px, floor_y + py, wall_z + 0.125), color.darkened(0.16))
	_put("plain", Vector3(0.075, 0.075, 0.07), basis, origin, Vector3(cx + 0.43, floor_y + 1.02, wall_z + 0.14), Color("c9a24a"))
	_put("stone", Vector3(1.78, 0.20, 0.62), basis, origin, Vector3(cx, floor_y - 0.10, wall_z + 0.35), STONE_LIGHT)


func _french_door(basis: Basis, origin: Vector3, base_y: float, cx: float, wall_z: float, color: Color) -> void:
	_put("plain", Vector3(1.30, 2.24, 0.14), basis, origin, Vector3(cx, base_y + 1.13, wall_z + 0.02), TRIM)
	_put("wood", Vector3(1.0, 2.02, 0.15), basis, origin, Vector3(cx, base_y + 1.02, wall_z + 0.045), color.lightened(0.1))
	for px: float in [-0.23, 0.23]:
		for py: float in [0.55, 1.45]:
			_put("wood", Vector3(0.32, 0.62, 0.04), basis, origin, Vector3(cx + px, base_y + py, wall_z + 0.125), color.darkened(0.16))


func _chimney(basis: Basis, origin: Vector3, top_y: float, w: float, d: float, roof: Color, cx: float, cz: float) -> void:
	var base_y: float = top_y + 0.85
	var height: float = 2.05
	_put("stone", Vector3(0.64, height, 0.64), basis, origin, Vector3(cx, base_y + height * 0.5, cz), BRICK)
	_put("stone", Vector3(0.72, 0.12, 0.72), basis, origin, Vector3(cx, base_y + height - 0.35, cz), STONE)
	_put("stone", Vector3(0.84, 0.14, 0.84), basis, origin, Vector3(cx, base_y + height + 0.04, cz), STONE_LIGHT)
	_put("roof", Vector3(0.34, 0.24, 0.34), basis, origin, Vector3(cx, base_y + height + 0.22, cz), roof.darkened(0.25))


func _rail(basis: Basis, origin: Vector3, ax: float, az: float, bx: float, bz: float, base_y: float, height: float = 0.92) -> void:
	var mid_x: float = (ax + bx) * 0.5
	var mid_z: float = (az + bz) * 0.5
	var dx: float = bx - ax
	var dz: float = bz - az
	var length: float = sqrt(dx * dx + dz * dz)
	if length < 0.05:
		return
	var run_basis: Basis = Basis(Vector3.UP, atan2(-dz, dx))
	_put("wood", Vector3(length, 0.08, 0.09), basis, origin, Vector3(mid_x, base_y + height, mid_z), WOOD, run_basis)
	_put("wood", Vector3(length, 0.06, 0.07), basis, origin, Vector3(mid_x, base_y + 0.11, mid_z), WOOD_DARK, run_basis)
	var count: int = maxi(1, int(round(length / 0.26)))
	for k: int in range(1, count):
		var t: float = float(k) / float(count)
		_put("wood", Vector3(0.05, height - 0.14, 0.05), basis, origin, Vector3(lerpf(ax, bx, t), base_y + height * 0.5 + 0.02, lerpf(az, bz, t)), WOOD_LIGHT, run_basis)


func _porch_front(basis: Basis, origin: Vector3, floor_y: float, w: float, h: float, d: float, depth: float, width_frac: float, roof: Color) -> void:
	var pw: float = w * width_frac
	var wall_z: float = d * 0.5
	var deck_z: float = wall_z + depth * 0.5
	_put("stone", Vector3(pw + 0.1, 0.62, depth), basis, origin, Vector3(0.0, floor_y - 0.42, deck_z), STONE)
	_put("wood", Vector3(pw, 0.14, depth + 0.04), basis, origin, Vector3(0.0, floor_y - 0.07, deck_z), WOOD_LIGHT)
	var post_h: float = 2.25
	var post_z: float = wall_z + depth - 0.16
	for px: float in [-pw * 0.5 + 0.16, pw * 0.5 - 0.16]:
		_put("wood", Vector3(0.17, post_h, 0.17), basis, origin, Vector3(px, floor_y + post_h * 0.5, post_z), WOOD)
		_put("stone", Vector3(0.30, 0.22, 0.30), basis, origin, Vector3(px, floor_y + 0.11, post_z), STONE_LIGHT)
	_put("wood", Vector3(pw + 0.22, 0.17, 0.16), basis, origin, Vector3(0.0, floor_y + post_h + 0.02, post_z), WOOD_DARK)
	var y_high: float = floor_y + h - 0.18
	var y_low: float = floor_y + post_h + 0.22
	var z_high: float = wall_z + 0.02
	var z_low: float = post_z + 0.42
	var half_pw: float = pw * 0.5 + 0.32
	var hl: Vector3 = _world(origin, basis, -half_pw, y_high, z_high)
	var hr: Vector3 = _world(origin, basis, half_pw, y_high, z_high)
	var lr: Vector3 = _world(origin, basis, half_pw, y_low, z_low)
	var ll: Vector3 = _world(origin, basis, -half_pw, y_low, z_low)
	MeshMerge.quad(_st("roof"), hl, hr, lr, ll, basis * Vector3(0.0, 1.0, 0.35), roof.darkened(0.04))
	_put("wood", Vector3(half_pw * 2.0, 0.13, 0.06), basis, origin, Vector3(0.0, y_low - 0.06, z_low), TRIM.darkened(0.06))
	var rail_from: float = 0.72
	if pw * 0.5 - 0.24 > rail_from:
		_rail(basis, origin, -pw * 0.5 + 0.22, post_z, -rail_from, post_z, floor_y, 0.9)
		_rail(basis, origin, rail_from, post_z, pw * 0.5 - 0.22, post_z, floor_y, 0.9)
	var deck_front: float = wall_z + depth
	_put("stone", Vector3(1.65, 0.22, 0.50), basis, origin, Vector3(0.0, floor_y - 0.11, deck_front + 0.26), STONE_LIGHT)
	_put("stone", Vector3(1.95, 0.20, 0.56), basis, origin, Vector3(0.0, floor_y - 0.33, deck_front + 0.78), STONE)
	_add_box(basis, _world(origin, basis, 0.0, floor_y + 0.55, deck_z + 0.15), Vector3(pw + 0.3, 2.4, depth + 0.5))


func _veranda_side(basis: Basis, origin: Vector3, floor_y: float, w: float, h: float, d: float, roof: Color, side: float, depth: float, len_frac: float) -> void:
	var wall_x: float = side * w * 0.5
	var vl: float = d * len_frac
	var post_h: float = 2.2
	var deck_cx: float = wall_x + side * depth * 0.5
	_put("stone", Vector3(depth, 0.62, vl + 0.1), basis, origin, Vector3(deck_cx, floor_y - 0.42, 0.0), STONE)
	_put("wood", Vector3(depth + 0.04, 0.14, vl), basis, origin, Vector3(deck_cx, floor_y - 0.07, 0.0), WOOD_LIGHT)
	var post_x: float = wall_x + side * (depth - 0.16)
	for pz: float in [-vl * 0.5 + 0.16, vl * 0.5 - 0.16]:
		_put("wood", Vector3(0.17, post_h, 0.17), basis, origin, Vector3(post_x, floor_y + post_h * 0.5, pz), WOOD)
		_put("stone", Vector3(0.30, 0.22, 0.30), basis, origin, Vector3(post_x, floor_y + 0.11, pz), STONE_LIGHT)
	_put("wood", Vector3(0.16, 0.17, vl + 0.22), basis, origin, Vector3(post_x, floor_y + post_h + 0.02, 0.0), WOOD_DARK)
	var y_high: float = floor_y + h - 0.18
	var y_low: float = floor_y + post_h + 0.22
	var x_high: float = wall_x + side * 0.02
	var x_low: float = wall_x + side * (depth + 0.42)
	var hz: float = vl * 0.5 + 0.34
	var hip_l: Vector3 = _world(origin, basis, x_high, y_high, -hz)
	var hip_r: Vector3 = _world(origin, basis, x_high, y_high, hz)
	var lop_r: Vector3 = _world(origin, basis, x_low, y_low, hz)
	var lop_l: Vector3 = _world(origin, basis, x_low, y_low, -hz)
	MeshMerge.quad(_st("roof"), hip_l, hip_r, lop_r, lop_l, basis * Vector3(side * 0.35, 1.0, 0.0), roof.darkened(0.04))
	_put("wood", Vector3(0.06, 0.13, hz * 2.0), basis, origin, Vector3(x_low, y_low - 0.06, 0.0), TRIM.darkened(0.06))
	_rail(basis, origin, post_x, -vl * 0.5 + 0.22, post_x, -0.72, floor_y, 0.9)
	_rail(basis, origin, post_x, 0.72, post_x, vl * 0.5 - 0.22, floor_y, 0.9)
	_put("stone", Vector3(0.50, 0.22, 1.55), basis, origin, Vector3(wall_x + side * (depth + 0.26), floor_y - 0.11, 0.0), STONE_LIGHT)
	_add_box(basis, _world(origin, basis, wall_x + side * (depth * 0.5 + 0.15), floor_y + 0.55, 0.0), Vector3(depth + 0.5, 2.4, vl + 0.3))


# --- Lot: low walls, gate pillars and stone path ---------------------------

func _lot(spot: Dictionary, floor_y: float) -> void:
	var origin: Vector3 = spot["origin"] as Vector3
	var basis: Basis = spot["basis"] as Basis
	var w: float = float(spot["w"])
	var d: float = float(spot["d"])
	var style: String = str(spot["style"])
	var offset: float = absf(float(spot["offset"]))
	var seed_i: int = int(spot["seed"])
	var door_x: float = 0.0
	if style == "sobrado" or style == "solar":
		door_x = -w * 0.20
	var yard: float = clampf(offset - d * 0.5 - 6.7, 1.2, 3.8)
	var wall_z: float = d * 0.5 + yard
	var lot_half: float = w * 0.5 + 1.6
	var gate_half: float = 1.05
	var left_end: float = door_x - gate_half - 0.24
	var right_start: float = door_x + gate_half + 0.24
	var edges: Array[float] = [-lot_half, lerpf(-lot_half, left_end, 0.5), left_end, right_start, lerpf(right_start, lot_half, 0.5), lot_half]
	for k: int in range(0, 6, 2):
		_wall_segment(basis, origin, edges[k], edges[k + 1], wall_z)
	for gx: float in [left_end, right_start]:
		var wpos: Vector3 = _world(origin, basis, gx, 0.0, wall_z)
		var gy: float = world.terrain_height(wpos.x, wpos.z)
		_put("stone", Vector3(0.38, 1.25, 0.38), basis, origin, Vector3(gx, gy + 0.48, wall_z), STONE_DARK)
		_put("stone", Vector3(0.50, 0.10, 0.50), basis, origin, Vector3(gx, gy + 1.13, wall_z), STONE_LIGHT)
		_add_box(basis, _world(origin, basis, gx, gy + 0.58, wall_z), Vector3(0.42, 1.25, 0.42))
	# Stepping-stone path from the door to the road shoulder.
	var z_start: float = d * 0.5 + 0.78
	if style == "cottage":
		z_start = d * 0.5 + 2.95
	var z_end: float = offset - 5.0
	if z_end <= z_start + 0.5:
		return
	var steps: int = maxi(2, int(round((z_end - z_start) / 0.92)) + 1)
	for k: int in range(steps):
		var t: float = float(k) / float(steps - 1)
		var z_local: float = lerpf(z_start, z_end, t)
		var wp: Vector3 = origin + basis * Vector3(door_x, 0.0, z_local)
		var gy: float = world.terrain_height(wp.x, wp.z)
		var tone: float = 0.9 + 0.16 * _hash01(float(k) * 3.1 + float(seed_i) * 7.0)
		_put("stone", Vector3(1.22, 0.10, 0.78), basis, origin, Vector3(door_x, gy + 0.045, z_local), Color(0.84 * tone, 0.82 * tone, 0.76 * tone))


func _wall_segment(basis: Basis, origin: Vector3, x0: float, x1: float, z: float) -> void:
	var length: float = x1 - x0
	if length < 0.3:
		return
	var mid_x: float = (x0 + x1) * 0.5
	var samples: Array[float] = [x0, mid_x, x1]
	var base_y: float = origin.y
	for sx: float in samples:
		var wp: Vector3 = origin + basis * Vector3(sx, 0.0, z)
		base_y = maxf(base_y, world.terrain_height(wp.x, wp.z))
	var top_world: float = base_y + 0.86
	var box_h: float = 1.15
	_put("stone", Vector3(length, box_h, 0.30), basis, origin, Vector3(mid_x, top_world - box_h * 0.5, z), STONE)
	_put("stone", Vector3(length + 0.04, 0.10, 0.40), basis, origin, Vector3(mid_x, top_world + 0.03, z), STONE_LIGHT)
	_add_box(basis, _world(origin, basis, mid_x, top_world - box_h * 0.5, z), Vector3(length, box_h + 0.1, 0.42))


# --- Landmarks -------------------------------------------------------------

func _build_chapel() -> void:
	if _chapel.is_empty():
		return
	var origin: Vector3 = _chapel["origin"] as Vector3
	var basis: Basis = _chapel["basis"] as Basis
	var w: float = CHAPEL_W
	var d: float = CHAPEL_D
	var h: float = 4.3
	var floor_y: float = origin.y + 0.45
	var wall: Color = Color("f2ead8")
	var roof: Color = Color("8f4a3a")
	_plinth(basis, origin, w, d, floor_y, 1.8)
	_put("plaster", Vector3(w, h, d), basis, origin, Vector3(0.0, floor_y + h * 0.5, 0.0), wall)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_put("stone", Vector3(0.34, h, 0.34), basis, origin, Vector3(sx * w * 0.5, floor_y + h * 0.5, sz * d * 0.5), STONE_LIGHT)
	_put("plaster", Vector3(w + 0.20, 0.16, d + 0.20), basis, origin, Vector3(0.0, floor_y + h - 0.06, 0.0), TRIM)
	var top_y: float = floor_y + h
	var rise: float = 2.9
	_gable_roof(basis, origin, top_y, w, d, wall, roof, false, rise, 0.5, 0.45, true, floor_y)
	var wall_z: float = d * 0.5
	# Portal with double wooden door.
	_put("stone", Vector3(2.56, 3.16, 0.16), basis, origin, Vector3(0.0, floor_y + 1.56, wall_z + 0.03), STONE_LIGHT)
	_put("wood", Vector3(1.9, 2.6, 0.18), basis, origin, Vector3(0.0, floor_y + 1.3, wall_z + 0.06), WOOD_DARK.lightened(0.08))
	_put("wood", Vector3(0.07, 2.5, 0.20), basis, origin, Vector3(0.0, floor_y + 1.3, wall_z + 0.08), WOOD_LIGHT)
	for px: float in [-0.48, 0.48]:
		for py: float in [0.72, 1.86]:
			_put("wood", Vector3(0.6, 0.82, 0.05), basis, origin, Vector3(px, floor_y + py, wall_z + 0.16), WOOD_DARK)
	_put("stone", Vector3(2.8, 0.22, 0.52), basis, origin, Vector3(0.0, floor_y + 3.26, wall_z + 0.18), STONE_LIGHT)
	for st: int in range(2):
		_put("stone", Vector3(3.0 - float(st) * 0.4, 0.22, 0.62), basis, origin, Vector3(0.0, floor_y - 0.11 - float(st) * 0.22, wall_z + 0.31 + float(st) * 0.6), STONE_LIGHT)
	# Oculus window above the portal.
	var oc_y: float = top_y + 1.0
	var oc_c: Vector3 = _world(origin, basis, 0.0, oc_y, wall_z + 0.04)
	var disc_basis: Basis = basis * Basis(Vector3.RIGHT, deg_to_rad(90.0))
	MeshMerge.cylinder(_st("stone"), 0.66, 0.66, 0.16, 12, Transform3D(disc_basis, oc_c), STONE_LIGHT)
	MeshMerge.cylinder(_st("plain"), 0.46, 0.46, 0.20, 12, Transform3D(disc_basis, oc_c + basis * Vector3(0.0, 0.0, 0.02)), GLASS)
	# Tall side windows.
	for side: float in [-1.0, 1.0]:
		for wz: float in [-2.3, 2.1]:
			_window_side(basis, origin, w, side, wz, floor_y + h * 0.56, d, 0.55, 1.55)
	# Bell-gable (espadaña) with niche, bell and cross.
	var eg_y: float = top_y + rise
	_put("plaster", Vector3(1.5, 1.75, 0.36), basis, origin, Vector3(0.0, eg_y + 0.22, wall_z - 0.05), wall)
	_put("roof", Vector3(1.80, 0.15, 0.56), basis, origin, Vector3(0.0, eg_y + 1.16, wall_z - 0.05), roof)
	_put("plain", Vector3(0.70, 1.0, 0.40), basis, origin, Vector3(0.0, eg_y + 0.40, wall_z - 0.02), DARK)
	MeshMerge.cylinder(_st("plain"), 0.12, 0.22, 0.44, 8, Transform3D(basis, _world(origin, basis, 0.0, eg_y + 0.32, wall_z + 0.04)), Color("b08a3c"))
	MeshMerge.cylinder(_st("plain"), 0.045, 0.045, 0.26, 6, Transform3D(basis, _world(origin, basis, 0.0, eg_y + 0.62, wall_z + 0.04)), Color("6b5330"))
	_put("plain", Vector3(0.11, 1.05, 0.11), basis, origin, Vector3(0.0, eg_y + 1.74, wall_z - 0.05), Color("4a4640"))
	_put("plain", Vector3(0.58, 0.11, 0.11), basis, origin, Vector3(0.0, eg_y + 1.95, wall_z - 0.05), Color("4a4640"))
	_add_box(basis, origin + basis * Vector3(0.0, (top_y + rise - 0.5 - origin.y) * 0.5, 0.0), Vector3(w + 0.4, top_y + rise - 0.5 - origin.y, d + 0.4))


func _build_plaza() -> void:
	if _plaza.is_empty():
		return
	var origin: Vector3 = _plaza["origin"] as Vector3
	var basis: Basis = _plaza["basis"] as Basis
	var radius: float = PLAZA_RADIUS
	var segs: int = 22
	var center_y: float = world.terrain_height(origin.x, origin.z) + 0.11
	var center: Vector3 = Vector3(origin.x, center_y, origin.z)
	var stone_st: SurfaceTool = _st("stone")
	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var tone0: float = 0.88 + 0.16 * _hash01(float(i) * 2.7 + 1.0)
		var inner_r: float = radius * 0.52
		var p10: Vector3 = _plaza_point(origin, inner_r, a0)
		var p11: Vector3 = _plaza_point(origin, inner_r, a1)
		var p20: Vector3 = _plaza_point(origin, radius, a0)
		var p21: Vector3 = _plaza_point(origin, radius, a1)
		MeshMerge.triangle(stone_st, center, p10, p11, Vector3.UP, Color(0.54 * tone0, 0.52 * tone0, 0.46 * tone0))
		var tone1: float = 0.86 + 0.16 * _hash01(float(i) * 3.9 + 5.0)
		MeshMerge.quad_ground(stone_st, p10, p20, p21, p11, Vector3.UP, Color(0.44 * tone1, 0.42 * tone1, 0.38 * tone1))
	# Stone fountain with posts and a little tiled roof.
	var wc: Vector3 = center
	var cy: float = center.y
	MeshMerge.cylinder(_st("stone"), 1.50, 1.64, 0.86, 14, Transform3D(basis, wc + Vector3.UP * 0.43), STONE)
	MeshMerge.cylinder(_st("stone"), 1.70, 1.70, 0.15, 14, Transform3D(basis, wc + Vector3.UP * 0.93), STONE_LIGHT)
	MeshMerge.cylinder(_st("stone"), 1.36, 1.36, 0.10, 14, Transform3D(basis, wc + Vector3.UP * 0.86), STONE_DARK)
	MeshMerge.cylinder(_st("plain"), 1.24, 1.24, 0.05, 14, Transform3D(basis, wc + Vector3.UP * 0.90), Color("3b6f78"))
	MeshMerge.cylinder(_st("stone"), 0.20, 0.28, 1.82, 8, Transform3D(basis, wc + Vector3.UP * 1.80), STONE_LIGHT)
	MeshMerge.cylinder(_st("stone"), 0.56, 0.34, 0.22, 10, Transform3D(basis, wc + Vector3.UP * 2.80), STONE_LIGHT)
	MeshMerge.cylinder(_st("plain"), 0.46, 0.46, 0.04, 10, Transform3D(basis, wc + Vector3.UP * 2.92), Color("4b8790"))
	for i: int in range(4):
		var a: float = TAU * (float(i) + 0.5) / 4.0
		MeshMerge.box(_st("wood"), Vector3(0.12, 2.95, 0.12), Transform3D(basis, wc + Vector3(cos(a) * 1.06, 2.36, sin(a) * 1.06)), WOOD)
	MeshMerge.cylinder(_st("roof"), 0.04, 1.86, 1.05, 4, Transform3D(basis * Basis(Vector3.UP, PI * 0.25), wc + Vector3.UP * 4.28), Color("b5533c"))
	MeshMerge.cylinder(_st("plain"), 0.06, 0.06, 0.52, 6, Transform3D(basis, wc + Vector3.UP * 4.98), Color("6b5330"))
	_add_box(Basis.IDENTITY, wc + Vector3.UP * 0.75, Vector3(3.4, 1.5, 3.4))
	# Benches around the fountain.
	for i: int in range(3):
		var ang: float = deg_to_rad(-140.0 + float(i) * 140.0) + float(_plaza["yaw"]) + PI * 0.5
		var bx: float = origin.x + cos(ang) * 4.55
		var bz: float = origin.z + sin(ang) * 4.55
		var by: float = world.terrain_height(bx, bz) + 0.10
		var to_c: Vector3 = Vector3(origin.x - bx, 0.0, origin.z - bz).normalized()
		var bb: Basis = Basis.looking_at(to_c, Vector3.UP)
		var bc: Vector3 = Vector3(bx, by, bz)
		MeshMerge.box(_st("wood"), Vector3(1.75, 0.09, 0.46), Transform3D(bb, bc + Vector3.UP * 0.46), WOOD_LIGHT)
		MeshMerge.box(_st("wood"), Vector3(1.75, 0.44, 0.09), Transform3D(bb, bc + bb * Vector3(0.0, 0.72, 0.22)), WOOD)
		for lx: float in [-0.70, 0.70]:
			MeshMerge.box(_st("stone"), Vector3(0.14, 0.46, 0.44), Transform3D(bb, bc + bb * Vector3(lx, 0.23, 0.0)), STONE)
		_add_box(bb, bc + Vector3.UP * 0.45, Vector3(1.8, 0.9, 0.56))
	# Two lantern posts at the road-side edge of the plaza.
	for lx: float in [-4.3, 4.3]:
		var lpos: Vector3 = origin + basis * Vector3(lx, 0.0, 3.1)
		_lamp_post(lpos, basis)


func _plaza_point(origin: Vector3, r: float, angle: float) -> Vector3:
	var x: float = origin.x + cos(angle) * r
	var z: float = origin.z + sin(angle) * r
	return Vector3(x, world.terrain_height(x, z) + 0.085, z)


func _lamp_post(pos: Vector3, basis: Basis) -> void:
	var gy: float = world.terrain_height(pos.x, pos.z)
	var base: Vector3 = Vector3(pos.x, gy, pos.z)
	MeshMerge.box(_st("stone"), Vector3(0.38, 0.30, 0.38), Transform3D(basis, base + Vector3.UP * 0.15), STONE_DARK)
	MeshMerge.box(_st("wood"), Vector3(0.15, 3.2, 0.15), Transform3D(basis, base + Vector3.UP * 1.75), WOOD_DARK)
	MeshMerge.box(_st("wood"), Vector3(0.85, 0.10, 0.10), Transform3D(basis, base + basis * Vector3(0.30, 3.35, 0.0)), WOOD_DARK)
	var lc: Vector3 = base + basis * Vector3(0.62, 3.05, 0.0)
	MeshMerge.box(_st("plain"), Vector3(0.26, 0.36, 0.26), Transform3D(basis, lc), Color("f2d98a"))
	MeshMerge.box(_st("plain"), Vector3(0.34, 0.07, 0.34), Transform3D(basis, lc + Vector3.UP * 0.22), Color("3e4248"))
	MeshMerge.box(_st("plain"), Vector3(0.30, 0.05, 0.30), Transform3D(basis, lc - Vector3.UP * 0.21), Color("3e4248"))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			MeshMerge.box(_st("plain"), Vector3(0.035, 0.38, 0.035), Transform3D(basis, lc + basis * Vector3(sx * 0.135, 0.0, sz * 0.135)), Color("3e4248"))
	_add_box(basis, base + Vector3.UP * 0.7, Vector3(0.32, 1.4, 0.32))


# --- Farm, fences, signs, pad, windmill -----------------------------------

func _build_barn() -> void:
	var x: float = 146.0
	var z: float = 152.0
	var yaw: float = atan2(-1.0, -0.45)
	var basis: Basis = Basis(Vector3.UP, yaw)
	var center: Vector3 = Vector3(x, world.terrain_height(x, z), z)
	var w: float = 10.5
	var h: float = 4.8
	var d: float = 7.6
	var ground_y: float = _highest_ground(center, basis, w * 0.5 + 0.5, d * 0.5 + 0.5)
	var origin: Vector3 = Vector3(x, ground_y, z)
	var floor_y: float = origin.y + 0.35
	_plinth(basis, origin, w, d, floor_y, 1.5)
	_put("plaster", Vector3(w, h, d), basis, origin, Vector3(0.0, floor_y + h * 0.5, 0.0), Color("9c4a3a"))
	_put("wood", Vector3(3.4, 3.2, 0.14), basis, origin, Vector3(0.0, floor_y + 1.6, d * 0.5 + 0.06), Color("7f382c"))
	_put("wood", Vector3(0.18, 3.2, 0.10), basis, origin, Vector3(0.0, floor_y + 1.6, d * 0.5 + 0.13), TRIM)
	_put("wood", Vector3(3.6, 0.18, 0.10), basis, origin, Vector3(0.0, floor_y + 1.55, d * 0.5 + 0.13), TRIM)
	_put("wood", Vector3(0.18, 3.6, 0.10), basis, origin, Vector3(0.0, floor_y + 1.6, d * 0.5 + 0.13), TRIM, Basis(Vector3.BACK, deg_to_rad(39.0)))
	_put("wood", Vector3(0.18, 3.6, 0.10), basis, origin, Vector3(0.0, floor_y + 1.6, d * 0.5 + 0.13), TRIM, Basis(Vector3.BACK, deg_to_rad(-39.0)))
	var top_y: float = floor_y + h
	_gable_roof(basis, origin, top_y, w, d, Color("9c4a3a"), Color("4a4f52"), true, 2.4, 0.55, 0.45, false)
	_add_box(basis, origin + basis * Vector3(0.0, (top_y + 2.4 - origin.y) * 0.5, 0.0), Vector3(w + 0.3, top_y + 2.4 - origin.y, d + 0.3))
	# Silo beside the barn.
	var silo: Vector3 = origin + basis * Vector3(w * 0.5 + 3.2, 0.0, -1.2)
	MeshMerge.cylinder(_st("stone"), 1.9, 1.9, 8.4, 10, Transform3D(Basis.IDENTITY, silo + Vector3(0.0, 4.2, 0.0)), Color("d8d0bc"))
	MeshMerge.cylinder(_st("roof"), 0.25, 2.0, 1.6, 10, Transform3D(Basis.IDENTITY, silo + Vector3(0.0, 9.2, 0.0)), Color("7f7b74"))
	for ring_y: float in [2.4, 5.0, 7.4]:
		MeshMerge.cylinder(_st("stone"), 1.96, 1.96, 0.18, 10, Transform3D(Basis.IDENTITY, silo + Vector3(0.0, ring_y, 0.0)), Color("a9a18d"))
	var shape: CollisionShape3D = CollisionShape3D.new()
	var cylinder: CylinderShape3D = CylinderShape3D.new()
	cylinder.radius = 2.0
	cylinder.height = 8.6
	shape.shape = cylinder
	shape.position = silo + Vector3(0.0, 4.3, 0.0)
	colliders.add_child(shape)


func _build_fences() -> void:
	_fence_line(Vector2(118.0, 124.0), Vector2(162.0, 136.0))
	_fence_line(Vector2(128.0, 168.0), Vector2(168.0, 176.0))
	_fence_line(Vector2(-58.0, 150.0), Vector2(-14.0, 156.0))


func _fence_line(a: Vector2, b: Vector2) -> void:
	var total: float = a.distance_to(b)
	var count: int = maxi(1, int(round(total / 3.1)))
	var prev: Vector3 = Vector3.ZERO
	for i: int in range(count + 1):
		var t: float = float(i) / float(count)
		var x: float = lerpf(a.x, b.x, t)
		var z: float = lerpf(a.y, b.y, t)
		var p: Vector3 = Vector3(x, world.terrain_height(x, z), z)
		MeshMerge.box(_st("wood"), Vector3(0.14, 1.15, 0.14), Transform3D(Basis.IDENTITY, p + Vector3(0.0, 0.57, 0.0)), WOOD)
		if i > 0:
			for rail_height: float in [0.46, 0.86]:
				var a3: Vector3 = prev + Vector3(0.0, rail_height, 0.0)
				var b3: Vector3 = p + Vector3(0.0, rail_height, 0.0)
				var dir: Vector3 = b3 - a3
				var rail_basis: Basis = Basis.looking_at(dir.normalized(), Vector3.UP)
				MeshMerge.box(_st("wood"), Vector3(0.07, 0.13, dir.length()), Transform3D(rail_basis, (a3 + b3) * 0.5), Color("8a6c4e"))
			var flat_dir: Vector3 = Vector3(p.x - prev.x, 0.0, p.z - prev.z)
			var col_basis: Basis = Basis.looking_at(flat_dir.normalized(), Vector3.UP)
			_add_box_collider(Transform3D(col_basis, (prev + p) * 0.5 + Vector3(0.0, 0.7, 0.0)), Vector3(0.2, 1.3, flat_dir.length()))
		prev = p


func _build_signposts() -> void:
	_signpost(0.006, 6.4, 1.0, "OPEN DRIVE")
	_signpost(0.168, -7.0, -1.0, "LAGOA")
	_signpost(0.80, 7.0, 1.0, "VILA")
	_signpost(0.70, -7.2, -1.0, "MIRANTE")


func _signpost(fraction: float, offset: float, side: float, text_value: String) -> void:
	var sample: Dictionary = world.network.sample_at(0, fraction)
	var road_pos: Vector3 = sample["pos"] as Vector3
	var right: Vector3 = sample["right"] as Vector3
	var spot: Vector3 = road_pos + right * offset
	var ground: Vector3 = Vector3(spot.x, world.terrain_height(spot.x, spot.z), spot.z)
	var face_dir: Vector3 = (-right * side).normalized()
	var yaw: float = atan2(face_dir.x, face_dir.z)
	var basis: Basis = Basis(Vector3.UP, yaw)
	MeshMerge.box(_st("wood"), Vector3(0.15, 2.75, 0.15), Transform3D(Basis.IDENTITY, ground + Vector3(0.0, 1.35, 0.0)), WOOD_DARK)
	MeshMerge.box(_st("wood"), Vector3(2.35, 0.76, 0.07), Transform3D(basis, ground + basis * Vector3(0.0, 2.32, 0.0)), WOOD_DARK)
	MeshMerge.box(_st("plain"), Vector3(2.22, 0.64, 0.05), Transform3D(basis, ground + basis * Vector3(0.0, 2.32, 0.045)), Color("e9dcc0"))
	var label: Label3D = Label3D.new()
	label.text = text_value
	label.font_size = 64
	label.pixel_size = 0.0042
	label.modulate = Color("3e3327")
	label.outline_size = 0
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.double_sided = true
	label.position = ground + basis * Vector3(0.0, 2.32, 0.08)
	label.rotation.y = yaw
	add_child(label)


func _build_pad() -> void:
	var gy: float = world.terrain_height(pad_center.x, pad_center.y)
	var top: float = gy + 0.14
	var rx: float = 14.5
	var rz: float = 10.5
	var c: Vector3 = Vector3(pad_center.x, top, pad_center.y)
	var corners: Array[Vector3] = [
		c + Vector3(-rx, 0.0, -rz), c + Vector3(rx, 0.0, -rz), c + Vector3(rx, 0.0, rz), c + Vector3(-rx, 0.0, rz),
	]
	MeshMerge.quad_ground(_st("stone"), corners[0], corners[1], corners[2], corners[3], Vector3.UP, Color(0.36, 0.38, 0.42))
	for i: int in range(4):
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		var a_dn: Vector3 = a - Vector3(0.0, 1.8, 0.0)
		var b_dn: Vector3 = b - Vector3(0.0, 1.8, 0.0)
		var hint: Vector3 = ((a + b) * 0.5 - c).normalized() + Vector3.UP * 0.2
		MeshMerge.quad(_st("stone"), a, b, b_dn, a_dn, hint, Color("5b5e63"))
	_add_box_collider(Transform3D(Basis.IDENTITY, c - Vector3(0.0, 0.9, 0.0)), Vector3(rx * 2.0, 1.8, rz * 2.0))
	# Painted ring marking on the pad.
	for i: int in range(16):
		var a0: float = TAU * float(i) / 16.0
		var a1: float = TAU * float(i + 1) / 16.0
		var radius: float = 5.6
		var inner: float = 5.2
		var p0: Vector3 = c + Vector3(cos(a0) * inner, 0.03, sin(a0) * inner)
		var p1: Vector3 = c + Vector3(cos(a0) * radius, 0.03, sin(a0) * radius)
		var p2: Vector3 = c + Vector3(cos(a1) * radius, 0.03, sin(a1) * radius)
		var p3: Vector3 = c + Vector3(cos(a1) * inner, 0.03, sin(a1) * inner)
		MeshMerge.quad_ground(_st("plain"), p0, p1, p2, p3, Vector3.UP, Color("efe6cf"))


func _build_windmill_tower() -> void:
	var x: float = -174.0
	var z: float = -130.0
	var ground: Vector3 = Vector3(x, world.terrain_height(x, z), z)
	MeshMerge.cylinder(_st("plaster"), 1.15, 2.25, 9.4, 9, Transform3D(Basis.IDENTITY, ground + Vector3(0.0, 4.7, 0.0)), Color("efe3c8"))
	MeshMerge.cylinder(_st("roof"), 0.2, 1.75, 1.9, 9, Transform3D(Basis.IDENTITY, ground + Vector3(0.0, 10.35, 0.0)), Color("b5533c"))
	MeshMerge.box(_st("wood"), Vector3(1.15, 2.0, 0.12), Transform3D(Basis.IDENTITY, ground + Vector3(0.0, 1.2, 2.1)), Color("7a5233"))
	for ring_y: float in [3.2, 6.4]:
		MeshMerge.cylinder(_st("stone"), 1.92 - float(ring_y) * 0.07, 1.92 - float(ring_y) * 0.07, 0.16, 9, Transform3D(Basis.IDENTITY, ground + Vector3(0.0, ring_y, 0.0)), Color("a9a18d"))
	var shape: CollisionShape3D = CollisionShape3D.new()
	var cylinder: CylinderShape3D = CylinderShape3D.new()
	cylinder.radius = 2.35
	cylinder.height = 10.5
	shape.shape = cylinder
	shape.position = ground + Vector3(0.0, 5.25, 0.0)
	colliders.add_child(shape)
	set_meta("windmill_ground", ground)


func _build_windmill_blades() -> void:
	var ground: Vector3 = get_meta("windmill_ground") as Vector3
	var x: float = ground.x
	var z: float = ground.z
	var to_valley: Vector3 = Vector3(-x, 0.0, -z).normalized()
	blades = Node3D.new()
	blades.name = "WindmillBlades"
	blades.position = ground + to_valley * 1.9 + Vector3(0.0, 9.0, 0.0)
	blades.rotation.y = atan2(to_valley.x, to_valley.z)
	add_child(blades)
	var blade_st: SurfaceTool = SurfaceTool.new()
	blade_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(4):
		var angle: float = TAU * float(i) / 4.0
		var blade_basis: Basis = Basis(Vector3.BACK, angle)
		var arm: Vector3 = blade_basis * Vector3(0.0, 2.5, 0.0)
		MeshMerge.box(blade_st, Vector3(0.5, 5.0, 0.1), Transform3D(blade_basis, arm), Color("f3ead6"))
		MeshMerge.box(blade_st, Vector3(0.9, 1.5, 0.1), Transform3D(blade_basis, blade_basis * Vector3(0.28, 3.9, 0.0)), Color("b5533c"))
	MeshMerge.cylinder(blade_st, 0.34, 0.34, 0.5, 8, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90.0)), Vector3.ZERO), Color("6b6255"))
	var blade_mesh: ArrayMesh = MeshMerge.finish(blade_st, material)
	var blade_instance: MeshInstance3D = MeshInstance3D.new()
	blade_instance.mesh = blade_mesh
	blades.add_child(blade_instance)


func _process(delta: float) -> void:
	if blades != null and is_instance_valid(blades):
		blades.rotate_object_local(Vector3.BACK, delta * 0.45)


func _hash01(value: float) -> float:
	var v: float = sin(value * 127.1 + 311.7) * 43758.5453
	return v - floorf(v)
