class_name InfiniteLandmarkField
extends RefCounted
## Deterministic villages, farms and landmarks along the infinite road. Sites
## sit every ~720 m (jittered) on either side of the road; the biome at the
## site picks the set: vale farms and hamlets, alpine cabins, coast houses with
## a windmill. Everything is flat-shaded vertex colour geometry cached by chunk.

const SPACING: float = 720.0
const JITTER: float = 140.0
const SITE_RADIUS: float = 52.0
## Repair shops along the road (one every ~1.6 km, alternating sides).
const SERVICE_SPACING: float = 1650.0
const TOWN_SPACING: float = 2300.0
const LOOKOUT_SPACING: float = 3100.0
const TOWN_RADIUS: float = 60.0
const SERVICE_RADIUS: float = 15.0
const WINDOW_COLOR: Color = Color(0.72, 0.82, 0.9, 0.45)

## Highway furniture spacing (metres from the start of the stretch).
const HW_FOOTBRIDGE_FIRST: float = 320.0
const HW_FOOTBRIDGE_SPACING: float = 1180.0
const HW_OVERPASS_FIRST: float = 820.0
const HW_OVERPASS_SPACING: float = 2360.0
const HW_SIGNAL_FIRST: float = 150.0
const HW_SIGNAL_SPACING: float = 1730.0
const HW_POLICE_FIRST: float = 520.0
const HW_POLICE_SPACING: float = 2630.0
const HW_KM_FIRST: float = 260.0
const HW_KM_SPACING: float = 500.0
const HW_EXIT_FIRST: float = 2900.0
const HW_EXIT_SPACING: float = 5200.0
const HW_STATION_FIRST: float = 4300.0
const HW_STATION_SPACING: float = 7100.0
const HW_WORK_FIRST: float = 6200.0
const HW_WORK_SPACING: float = 9400.0
const HW_TUNNEL_FIRST: float = 8600.0
const HW_TUNNEL_SPACING: float = 17000.0
const HW_ORANGE: Color = Color(0.96, 0.46, 0.10)
const HW_CONCRETE: Color = Color(0.74, 0.73, 0.70)
const HW_STEEL: Color = Color(0.55, 0.59, 0.63)
const HW_ASPHALT: Color = Color(0.38, 0.40, 0.43)
const HW_WHITE: Color = Color(0.95, 0.95, 0.92)
const HW_GREEN: Color = Color(0.10, 0.42, 0.24)
const HW_BLUE: Color = Color(0.13, 0.30, 0.62)

var road: InfiniteRoadField = InfiniteRoadField.new()
var biomes: InfiniteBiomeField = InfiniteBiomeField.new()
var _body_tris: int = 0


## Deterministic site layout for one index: z position and hash seed.
func site_z(index: int) -> float:
	return float(index) * SPACING + (_hash01(index * 7919 + 13) - 0.5) * 2.0 * JITTER


func site_biome(index: int) -> String:
	var z: float = site_z(index)
	return biomes.biome_at(road.road_x(z), z)


## True when (x, z) is close enough to a landmark site that scenery should stay
## out of its yard.
func near_site(x: float, z: float) -> bool:
	var index: int = int(round(z / SPACING))
	for i: int in range(index - 1, index + 2):
		var sz: float = site_z(i)
		var sx: float = road.road_x(sz)
		if Vector2(x - sx, z - sz).length() < 40.0:
			return true
	return false


## Builds every landmark that belongs to the chunk spanning `chunk_min` with
## `chunk_size`, returning the collision boxes (world space) it created.
func lookout_z(index: int) -> float:
	return float(index) * LOOKOUT_SPACING + 1900.0


func town_z(index: int) -> float:
	return float(index) * TOWN_SPACING + 1150.0


func service_z(index: int) -> float:
	return float(index) * SERVICE_SPACING + 420.0


func service_side(index: int) -> float:
	return 1.0 if posmod(index, 2) == 0 else -1.0


## World position of the service bay for a shop index (pad centre + road axes).
func service_point(index: int) -> Dictionary:
	var z: float = service_z(index)
	var point: Dictionary = road.road_point(z)
	var pos: Vector3 = point["pos"] as Vector3
	var right: Vector3 = point["right"] as Vector3
	var tangent: Vector3 = point["tangent"] as Vector3
	var side: float = service_side(index)
	var center: Vector3 = pos + right * side * (road.half_at(z) + 11.0) + tangent * 2.0
	return {"pos": center, "road_pos": pos, "right": right, "tangent": tangent, "side": side, "z": z}


func build_chunk(root: Node3D, chunk_min: Vector2, chunk_size: float, height_fn: Callable, landmark_material: Material) -> Array[AABB]:
	var center_z: float = chunk_min.y + chunk_size * 0.5
	var first: int = int(floor((center_z - SITE_RADIUS) / SPACING)) - 1
	var last: int = int(ceil((center_z + SITE_RADIUS) / SPACING)) + 1
	var boxes: Array[AABB] = []
	for index: int in range(first, last + 1):
		var z: float = site_z(index)
		if z < chunk_min.y - 20.0 or z > chunk_min.y + chunk_size + 20.0:
			continue
		if road.highway_factor(z) > 0.02:
			continue
		_build_site(root, index, z, chunk_min.x, chunk_min.x + chunk_size, chunk_min.y, chunk_min.y + chunk_size, height_fn, landmark_material, boxes)
	var first_service: int = int(floor((center_z - SERVICE_RADIUS) / SERVICE_SPACING)) - 1
	var last_service: int = int(ceil((center_z + SERVICE_RADIUS) / SERVICE_SPACING)) + 1
	for index: int in range(first_service, last_service + 1):
		var z2: float = service_z(index)
		if z2 < chunk_min.y - 20.0 or z2 > chunk_min.y + chunk_size + 20.0:
			continue
		_build_service(root, index, chunk_min.x, chunk_min.x + chunk_size, chunk_min.y, chunk_min.y + chunk_size, height_fn, landmark_material, boxes)
	var first_town: int = int(floor((center_z - TOWN_RADIUS) / TOWN_SPACING)) - 1
	var last_town: int = int(ceil((center_z + TOWN_RADIUS) / TOWN_SPACING)) + 1
	for index: int in range(first_town, last_town + 1):
		var z3: float = town_z(index)
		if z3 < chunk_min.y - 30.0 or z3 > chunk_min.y + chunk_size + 30.0:
			continue
		if road.highway_factor(z3) > 0.02:
			continue
		_build_town(root, index, z3, chunk_min.x, chunk_min.x + chunk_size, chunk_min.y, chunk_min.y + chunk_size, height_fn, landmark_material, boxes)
	var first_lookout: int = int(floor((center_z - 30.0) / LOOKOUT_SPACING)) - 1
	var last_lookout: int = int(ceil((center_z + 30.0) / LOOKOUT_SPACING)) + 1
	for index: int in range(first_lookout, last_lookout + 1):
		var z4: float = lookout_z(index)
		if z4 < chunk_min.y - 30.0 or z4 > chunk_min.y + chunk_size + 30.0:
			continue
		if road.highway_factor(z4) > 0.02:
			continue
		_build_lookout(root, index, z4, chunk_min.x, chunk_min.x + chunk_size, chunk_min.y, chunk_min.y + chunk_size, height_fn, landmark_material, boxes)
	_build_highway(root, chunk_min.x, chunk_min.y, chunk_size, height_fn, landmark_material, boxes)
	return boxes


func _build_site(root: Node3D, index: int, z: float, x_min: float, x_max: float, z_min: float, z_max: float, height_fn: Callable, landmark_material: Material, boxes: Array[AABB]) -> void:
	_body_tris = 0
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var biome: String = site_biome(index)
	var point: Dictionary = road.road_point(z)
	var pos: Vector3 = point["pos"] as Vector3
	var right: Vector3 = point["right"] as Vector3
	var tangent: Vector3 = point["tangent"] as Vector3
	var yaw: float = atan2(tangent.x, tangent.z)
	var side: float = 1.0 if _hash01(index * 31 + 5) > 0.5 else -1.0
	var seed_value: int = index * 131 + 7
	var palette: Dictionary = _palette(biome)
	var count: int = 3 + int(_hash01(seed_value + 3) * 3.0)
	for i: int in range(count):
		var dz: float = (float(i) - float(count - 1) * 0.5) * 15.0 + (_hash01(seed_value + i * 17) - 0.5) * 6.0
		var lateral: float = side * (15.0 + _hash01(seed_value + i * 23) * 17.0)
		var spot: Vector3 = pos + tangent * dz + right * lateral
		var size: Vector3 = Vector3(7.0 + _hash01(seed_value + i * 41) * 2.5, 3.0 + _hash01(seed_value + i * 43) * 1.2, 8.0 + _hash01(seed_value + i * 47) * 3.0)
		var house_yaw: float = yaw + (_hash01(seed_value + i * 53) - 0.5) * 0.5
		_house(st, spot, house_yaw, size, height_fn, palette, seed_value + i * 59, boxes, x_min, x_max, z_min, z_max)
	# A landmark feature per biome: silo+barn on the vale, windmill on the coast,
	# a big hay barn in the mountains.
	var feature_dz: float = (float(count) * 0.5) * 15.0 + 10.0
	var feature_lateral: float = side * (17.0 + _hash01(seed_value + 71) * 12.0)
	var feature_spot: Vector3 = pos + tangent * feature_dz + right * feature_lateral
	if biome == "vale_sereno":
		_barn(st, feature_spot, yaw, height_fn, palette, boxes, x_min, x_max, z_min, z_max)
		_silo(st, feature_spot + right * side * 8.0 + tangent * 7.0, height_fn, palette, boxes, x_min, x_max, z_min, z_max)
	elif biome == "costa_dourada":
		_windmill(st, feature_spot, yaw, height_fn, palette, boxes, x_min, x_max, z_min, z_max)
	else:
		_barn(st, feature_spot, yaw, height_fn, palette, boxes, x_min, x_max, z_min, z_max)
	_fences(st, pos, right, tangent, side, count, palette, height_fn)
	if _body_tris > 0:
		var node: MeshInstance3D = MeshInstance3D.new()
		node.name = "Landmarks"
		node.mesh = st.commit()
		if landmark_material != null:
			node.material_override = landmark_material
		root.add_child(node)



## Small town: two rows of houses facing the road plus a paved square with a
## market hall, a sign and street lamps, at a much coarser spacing than villages.
func _build_town(root: Node3D, index: int, z: float, x_min: float, x_max: float, z_min: float, z_max: float, height_fn: Callable, landmark_material: Material, boxes: Array[AABB]) -> void:
	_body_tris = 0
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var biome: String = site_biome(index)
	var point: Dictionary = road.road_point(z)
	var pos: Vector3 = point["pos"] as Vector3
	var right: Vector3 = point["right"] as Vector3
	var tangent: Vector3 = point["tangent"] as Vector3
	var yaw: float = atan2(tangent.x, tangent.z)
	var palette: Dictionary = _palette(biome)
	var seed_value: int = index * 733 + 11
	for side: float in [-1.0, 1.0]:
		for i: int in range(4):
			var dz: float = (float(i) - 1.5) * 17.0 + (_hash01(seed_value + i * 13 + int(side)) - 0.5) * 3.0
			var lateral: float = side * (18.0 + _hash01(seed_value + i * 29) * 6.0)
			var spot: Vector3 = pos + tangent * dz + right * lateral
			var size: Vector3 = Vector3(8.5 + _hash01(seed_value + i * 37) * 2.0, 3.6 + _hash01(seed_value + i * 43) * 1.4, 9.0 + _hash01(seed_value + i * 47) * 2.4)
			_house(st, spot, yaw + (_hash01(seed_value + i * 53) - 0.5) * 0.3, size, height_fn, palette, seed_value + i * 61, boxes, x_min, x_max, z_min, z_max)
	if z >= z_min and z < z_max:
		var square: Vector3 = pos + tangent * 34.0
		var square_y: float = float(height_fn.call(square.x, square.z))
		_box(st, Vector3(square.x, square_y + 0.05, square.z), Vector3(26.0, 0.10, 16.0), yaw, Color(0.52, 0.50, 0.47))
		var hall_spot: Vector3 = square + right * 17.0 + tangent * 1.0
		_house(st, hall_spot, yaw, Vector3(12.0, 4.4, 8.0), height_fn, palette, seed_value + 91, boxes, x_min, x_max, z_min, z_max)
		_town_label(root, hall_spot + Vector3(0.0, 5.6, 0.0) - tangent * 4.8, right, tangent, "MERCADO")
		for i: int in range(4):
			var a: float = TAU * float(i) / 4.0 + 0.4
			var lp: Vector3 = square + Vector3(cos(a) * 11.0, 0.0, sin(a) * 7.0)
			var ly: float = float(height_fn.call(lp.x, lp.z))
			_box(st, Vector3(lp.x, ly + 2.2, lp.z), Vector3(0.16, 4.4, 0.16), yaw, Color(0.24, 0.26, 0.29))
			_box(st, Vector3(lp.x, ly + 4.5, lp.z), Vector3(0.5, 0.2, 0.5), yaw, Color(1.0, 0.92, 0.68))
	if _body_tris > 0:
		var node: MeshInstance3D = MeshInstance3D.new()
		node.name = "Town"
		node.mesh = st.commit()
		if landmark_material != null:
			node.material_override = landmark_material
		root.add_child(node)


func _town_label(root: Node3D, at: Vector3, right: Vector3, tangent: Vector3, text: String) -> void:
	var label: Label3D = Label3D.new()
	label.name = "TownSign"
	label.text = text
	label.font_size = 96
	label.pixel_size = 0.9 / 96.0
	label.modulate = Color(0.98, 0.96, 0.9)
	label.outline_size = 12
	label.outline_modulate = Color(0.08, 0.10, 0.14, 0.9)
	label.shaded = false
	label.transform = Transform3D(Basis(-right, Vector3.UP, -tangent), at)
	root.add_child(label)



## Hillside lookout: a gravel pad off the shoulder with a rail, a bench and a sign.
func _build_lookout(root: Node3D, index: int, z: float, x_min: float, x_max: float, z_min: float, z_max: float, height_fn: Callable, landmark_material: Material, boxes: Array[AABB]) -> void:
	_body_tris = 0
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var point: Dictionary = road.road_point(z)
	var pos: Vector3 = point["pos"] as Vector3
	var right: Vector3 = point["right"] as Vector3
	var tangent: Vector3 = point["tangent"] as Vector3
	var yaw: float = atan2(tangent.x, tangent.z)
	var side: float = 1.0 if _hash01(index * 41 + 3) > 0.5 else -1.0
	var half: float = road.half_at(z)
	var spot: Vector3 = pos + right * (side * (half + 9.0))
	if spot.x < x_min or spot.x >= x_max or spot.z < z_min or spot.z >= z_max:
		return
	var ground: float = maxf(float(height_fn.call(spot.x, spot.z)), pos.y - 0.4)
	var base: Vector3 = Vector3(spot.x, ground, spot.z)
	var wood: Color = Color(0.62, 0.48, 0.32)
	var stone: Color = Color(0.58, 0.56, 0.52)
	# Pad with a skirt so it never floats on a slope.
	_box(st, base + Vector3(0.0, -1.2, 0.0), Vector3(9.0, 2.4, 11.0), yaw, stone.darkened(0.2))
	_box(st, base + Vector3(0.0, 0.05, 0.0), Vector3(9.0, 0.12, 11.0), yaw, Color(0.56, 0.54, 0.49))
	# Rail along the far edge of the pad, facing the view.
	var far_side: float = side * 4.2
	for i: int in range(5):
		var dz: float = (float(i) - 2.0) * 2.4
		var post: Vector3 = base + right * far_side + tangent * dz
		_box(st, post + Vector3(0.0, 0.55, 0.0), Vector3(0.12, 1.1, 0.12), yaw, wood)
		if i > 0:
			var prev: Vector3 = base + right * far_side + tangent * ((float(i) - 3.0) * 2.4)
			var mid: Vector3 = (prev + post) * 0.5
			_box(st, mid + Vector3(0.0, 0.92, 0.0), Vector3(0.08, 0.10, 2.4), yaw, wood)
	# Bench looking out.
	var bench: Vector3 = base + right * (side * 2.6)
	_box(st, bench + Vector3(0.0, 0.42, 0.0), Vector3(0.52, 0.08, 1.7), yaw, wood)
	_box(st, bench + Vector3(0.0, 0.70, 0.0) - right * side * 0.22, Vector3(0.08, 0.52, 1.7), yaw, wood.lightened(0.1))
	for bz: float in [-0.62, 0.62]:
		_box(st, bench + tangent * bz + Vector3(0.0, 0.2, 0.0), Vector3(0.44, 0.4, 0.1), yaw, stone)
	# Sign post at the road side.
	var sign_spot: Vector3 = base - right * side * 4.4 + tangent * 3.6
	_box(st, sign_spot + Vector3(0.0, 1.05, 0.0), Vector3(0.09, 2.1, 0.09), yaw, Color(0.55, 0.59, 0.63))
	_box(st, sign_spot + Vector3(0.0, 2.32, 0.0), Vector3(1.4, 0.7, 0.07), yaw, Color(0.10, 0.30, 0.52))
	_town_label(root, sign_spot + Vector3(0.0, 2.32, 0.0) - tangent * 0.1, right, tangent, "MIRANTE")
	boxes.append(AABB(base - Vector3(4.5, 0.0, 5.5), Vector3(9.0, 2.0, 11.0)))
	if _body_tris > 0:
		var node: MeshInstance3D = MeshInstance3D.new()
		node.name = "Lookout"
		node.mesh = st.commit()
		if landmark_material != null:
			node.material_override = landmark_material
		root.add_child(node)


func _build_service(root: Node3D, index: int, x_min: float, x_max: float, z_min: float, z_max: float, height_fn: Callable, landmark_material: Material, boxes: Array[AABB]) -> void:
	var info: Dictionary = service_point(index)
	var center: Vector3 = info["pos"] as Vector3
	if center.x < x_min - 16.0 or center.x > x_max + 16.0 or center.z < z_min - 16.0 or center.z > z_max + 16.0:
		return
	var right: Vector3 = info["right"] as Vector3
	var tangent: Vector3 = info["tangent"] as Vector3
	var side: float = float(info["side"])
	var yaw: float = atan2(tangent.x, tangent.z)
	var ground: float = _base_height(height_fn, center, Vector2(8.0, 6.0))
	var base: Vector3 = Vector3(center.x, ground, center.z)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Tarmac pad the car drives onto to get repaired, with a deep skirt so it
	# never floats over a slope.
	_box(st, base + Vector3(0.0, -1.6, 0.0), Vector3(13.1, 3.2, 9.1), yaw, Color("3b3f44"))
	_box(st, base + Vector3(0.0, 0.04, 0.0), Vector3(13.0, 0.08, 9.0), yaw, Color("4a4f55"))
	_box(st, base + Vector3(0.0, 0.11, 0.0), Vector3(9.0, 0.06, 5.6), yaw, Color("5a6068"))
	# Canopy on four posts, back wall with a roller door, lift frame and sign.
	var basis: Basis = Basis(Vector3.UP, yaw)
	for px: float in [-4.6, 4.6]:
		for pz: float in [-3.0, 3.0]:
			_box(st, base + basis * Vector3(px, 2.2, pz), Vector3(0.3, 4.4, 0.3), yaw, Color("8b9198"))
	_box(st, base + basis * Vector3(0.0, 4.6, 0.0), Vector3(11.4, 0.32, 8.4), yaw, Color("c8452f"))
	_box(st, base + basis * Vector3(0.0, 4.82, 0.0), Vector3(11.6, 0.12, 8.6), yaw, Color("f2efe6"))
	var back: Vector3 = base + basis * Vector3(0.0, 0.0, -3.6)
	_box(st, back + Vector3(0.0, 2.0, 0.0), Vector3(8.4, 4.0, 0.28), yaw, Color("d9d3c5"))
	_box(st, back + basis * Vector3(0.0, 1.6, 0.18), Vector3(4.2, 3.0, 0.1), yaw, Color("7d858c"))
	for lx: float in [-1.1, 1.1]:
		_box(st, base + basis * Vector3(lx, 0.9, 0.2), Vector3(0.22, 1.5, 0.22), yaw, Color("f0b429"))
	_box(st, base + basis * Vector3(0.0, 1.72, 0.2), Vector3(2.4, 0.18, 0.3), yaw, Color("f0b429"))
	var sign_spot: Vector3 = base + basis * Vector3(side * 6.6, 0.0, 3.6)
	_box(st, sign_spot + Vector3(0.0, 1.5, 0.0), Vector3(0.16, 3.0, 0.16), yaw, Color("5a5f66"))
	_box(st, sign_spot + Vector3(0.0, 3.2, 0.0), Vector3(1.6, 1.0, 0.12), yaw, Color("2f7fb8"))
	_box(st, sign_spot + Vector3(0.0, 3.2, 0.09), Vector3(0.9, 0.16, 0.05), yaw, Color("f6f3ea"))
	_box(st, sign_spot + Vector3(0.0, 3.05, 0.09), Vector3(0.9, 0.16, 0.05), yaw, Color("f6f3ea"))
	if st.get_aabb().size.length() > 0.0:
		var node: MeshInstance3D = MeshInstance3D.new()
		node.name = "ServiceShop"
		node.mesh = st.commit()
		if landmark_material != null:
			node.material_override = landmark_material
		root.add_child(node)
	boxes.append(AABB(back - Vector3(4.2, 0.2, 0.3), Vector3(8.4, 4.2, 0.6)))


## Highway furniture -------------------------------------------------------

func _hw_frame(z: float) -> Dictionary:
	var point: Dictionary = road.road_point(z)
	var pos: Vector3 = point["pos"] as Vector3
	var tangent: Vector3 = point["tangent"] as Vector3
	var right: Vector3 = point["right"] as Vector3
	return {"pos": pos, "right": right, "tangent": tangent, "yaw": atan2(tangent.x, tangent.z), "half": road.half_at(z)}


func _hw_on(z: float) -> bool:
	return road.highway_factor(z) >= 0.999


func _hw_lattice(first: float, spacing: float, z_min: float, z_max: float, origin: float) -> Array[float]:
	var out: Array[float] = []
	var k0: int = int(floor((z_min - 20.0 - (origin + first)) / spacing))
	var k1: int = int(ceil((z_max + 20.0 - (origin + first)) / spacing))
	for k: int in range(k0, k1 + 1):
		var z: float = origin + first + float(k) * spacing
		if z >= z_min - 20.0 and z <= z_max + 20.0:
			out.append(z)
	return out


func _hw_owns_x(z: float, x_min: float, x_max: float) -> bool:
	var rx: float = road.road_x(z)
	return rx >= x_min and rx < x_max


func _hw_box(st: SurfaceTool, base: Vector3, right: Vector3, tangent: Vector3, lx: float, ly: float, lz: float, sx: float, sy: float, sz: float, color: Color, yaw: float) -> void:
	_box(st, base + right * lx + tangent * lz + Vector3(0.0, ly, 0.0), Vector3(sx, sy, sz), yaw, color)


func _hw_label(root: Node3D, at: Vector3, right: Vector3, tangent: Vector3, text: String, height: float, color: Color) -> void:
	var label: Label3D = Label3D.new()
	label.name = "HwSign"
	label.text = text
	label.font_size = 96
	label.pixel_size = height / 96.0
	label.modulate = color
	label.outline_size = 10
	label.outline_modulate = Color(0.02, 0.10, 0.04, 0.9)
	label.shaded = false
	label.transform = Transform3D(Basis(-right, Vector3.UP, -tangent), at)
	root.add_child(label)


func _build_highway(root: Node3D, x_min: float, z_min: float, size: float, height_fn: Callable, landmark_material: Material, boxes: Array[AABB]) -> void:
	if not (InfiniteRoadField.HIGHWAY_ALWAYS or InfiniteRoadField.HIGHWAY_ENABLED):
		return
	var z_max: float = z_min + size
	var x_max: float = x_min + size
	var origin: float = 0.0 if InfiniteRoadField.HIGHWAY_ALWAYS else InfiniteRoadField.HIGHWAY_START_Z
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_body_tris = 0
	if not InfiniteRoadField.HIGHWAY_ALWAYS:
		var start_z: float = InfiniteRoadField.HIGHWAY_START_Z
		var end_z: float = InfiniteRoadField.HIGHWAY_END_Z
		var signs: Array = [
			[start_z - 420.0, "RODOVIA 500 m", false],
			[start_z - 70.0, "RODOVIA", false],
			[start_z + InfiniteRoadField.HIGHWAY_RAMP + 40.0, "RODOVIA", true],
			[end_z - 430.0, "FIM DA RODOVIA", false],
		]
		for entry: Array in signs:
			var sz: float = float(entry[0])
			if sz < z_min or sz >= z_max:
				continue
			if not _hw_owns_x(sz, x_min, x_max):
				continue
			_build_road_sign(root, st, sz, str(entry[1]), bool(entry[2]), height_fn, boxes)
	for z: float in _hw_lattice(1340.0, 3100.0, z_min, z_max, origin):
		if _hw_on(z) and _hw_owns_x(z, x_min, x_max) and z >= z_min and z < z_max:
			_build_road_sign(root, st, z, "RODOVIA", true, height_fn, boxes)
	for z: float in _hw_lattice(HW_FOOTBRIDGE_FIRST, HW_FOOTBRIDGE_SPACING, z_min, z_max, origin):
		if _hw_on(z) and _hw_owns_x(z, x_min, x_max) and z >= z_min and z < z_max:
			_build_footbridge(st, z, height_fn, boxes)
	for z: float in _hw_lattice(HW_OVERPASS_FIRST, HW_OVERPASS_SPACING, z_min, z_max, origin):
		if _hw_on(z) and _hw_owns_x(z, x_min, x_max) and z >= z_min and z < z_max:
			_build_overpass(st, z, height_fn, boxes)
	for z: float in _hw_lattice(HW_SIGNAL_FIRST, HW_SIGNAL_SPACING, z_min, z_max, origin):
		if _hw_on(z) and _hw_owns_x(z, x_min, x_max) and z >= z_min and z < z_max:
			_build_signal(st, z, height_fn, boxes)
	for z: float in _hw_lattice(HW_POLICE_FIRST, HW_POLICE_SPACING, z_min, z_max, origin):
		if _hw_on(z) and _hw_owns_x(z, x_min, x_max) and z >= z_min and z < z_max:
			_build_police_post(root, st, z, height_fn, boxes)
	for z: float in _hw_lattice(HW_KM_FIRST, HW_KM_SPACING, z_min, z_max, origin):
		if _hw_on(z) and _hw_owns_x(z, x_min, x_max) and z >= z_min and z < z_max:
			_build_km_sign(root, st, z, int(round((z - origin) / 1000.0)) + 1, height_fn, boxes)
	var exit_index: int = 1
	for z: float in _hw_lattice(HW_EXIT_FIRST, HW_EXIT_SPACING, z_min, z_max, origin):
		exit_index = int(round((z - origin - HW_EXIT_FIRST) / HW_EXIT_SPACING)) + 1
		if _hw_on(z) and _hw_owns_x(z, x_min, x_max) and z >= z_min and z < z_max:
			_build_exit_sign(root, st, z, exit_index, height_fn, boxes)
	for z: float in _hw_lattice(HW_STATION_FIRST, HW_STATION_SPACING, z_min, z_max, origin):
		if _hw_on(z) and _hw_owns_x(z, x_min, x_max) and z > z_min - 30.0 and z < z_max + 30.0:
			_build_gas_station(root, st, z, height_fn, boxes)
	for z: float in _hw_lattice(HW_WORK_FIRST, HW_WORK_SPACING, z_min, z_max, origin):
		if _hw_on(z) and _hw_owns_x(z, x_min, x_max) and z >= z_min - 10.0 and z < z_max:
			_build_roadwork(root, st, z, height_fn, boxes)
	for z: float in _hw_lattice(HW_TUNNEL_FIRST, HW_TUNNEL_SPACING, z_min, z_max, origin):
		if _hw_on(z) and _hw_owns_x(z, x_min, x_max) and z > z_min - 60.0 and z < z_max + 60.0:
			_build_tunnel(st, z)
	if _body_tris > 0:
		var node: MeshInstance3D = MeshInstance3D.new()
		node.name = "HighwayProps"
		node.mesh = st.commit()
		if landmark_material != null:
			node.material_override = landmark_material
		root.add_child(node)


func _build_road_sign(root: Node3D, st: SurfaceTool, z: float, text: String, gantry: bool, height_fn: Callable, boxes: Array[AABB]) -> void:
	var frame: Dictionary = _hw_frame(z)
	var pos: Vector3 = frame["pos"] as Vector3
	var right: Vector3 = frame["right"] as Vector3
	var tangent: Vector3 = frame["tangent"] as Vector3
	var yaw: float = float(frame["yaw"])
	var half: float = float(frame["half"])
	if gantry:
		var base: Vector3 = Vector3(pos.x, float(height_fn.call(pos.x, pos.z)), pos.z)
		var span: float = half + 2.7
		for side: float in [-1.0, 1.0]:
			_hw_box(st, base, right, tangent, side * span, 3.5, 0.0, 0.34, 7.2, 0.34, HW_STEEL, yaw)
			boxes.append(AABB(base + right * (side * span) - Vector3(0.3, 0.0, 0.3), Vector3(0.6, 2.4, 0.6)))
		_hw_box(st, base, right, tangent, 0.0, 7.05, 0.0, span * 2.0 + 0.4, 0.34, 0.44, HW_STEEL, yaw)
		for side: float in [-1.0, 1.0]:
			var lx: float = side * (InfiniteRoadField.MEDIAN_HALF + InfiniteRoadField.LANE_WIDTH)
			_hw_box(st, base, right, tangent, lx, 6.1, 0.05, 5.6, 1.62, 0.10, HW_WHITE, yaw)
			_hw_box(st, base, right, tangent, lx, 6.1, -0.02, 5.3, 1.34, 0.10, HW_GREEN, yaw)
			_hw_label(root, base + right * lx + Vector3(0.0, 6.1, 0.0) - tangent * 0.10, right, tangent, text, 0.72, HW_WHITE)
		return
	var spot: Vector3 = pos + right * (half + 3.2)
	var base2: Vector3 = Vector3(spot.x, float(height_fn.call(spot.x, spot.z)), spot.z)
	for side2: float in [-1.75, 1.75]:
		_hw_box(st, base2, right, tangent, side2, 1.55, 0.0, 0.14, 3.1, 0.14, HW_STEEL, yaw)
	_hw_box(st, base2, right, tangent, 0.0, 3.30, 0.05, 5.0, 1.66, 0.10, HW_WHITE, yaw)
	_hw_box(st, base2, right, tangent, 0.0, 3.30, -0.02, 4.7, 1.36, 0.10, HW_GREEN, yaw)
	_hw_label(root, base2 + Vector3(0.0, 3.30, 0.0) - tangent * 0.10, right, tangent, text, 0.62, HW_WHITE)
	boxes.append(AABB(base2 - Vector3(0.4, 0.0, 0.4), Vector3(0.8, 2.4, 0.8)))



func _build_km_sign(root: Node3D, st: SurfaceTool, z: float, km: int, height_fn: Callable, boxes: Array[AABB]) -> void:
	var frame: Dictionary = _hw_frame(z)
	var pos: Vector3 = frame["pos"] as Vector3
	var right: Vector3 = frame["right"] as Vector3
	var tangent: Vector3 = frame["tangent"] as Vector3
	var yaw: float = float(frame["yaw"])
	var half: float = float(frame["half"])
	var spot: Vector3 = pos - right * (half + 2.4)
	var base: Vector3 = Vector3(spot.x, float(height_fn.call(spot.x, spot.z)), spot.z)
	_hw_box(st, base, right, tangent, 0.0, 1.02, 0.0, 0.09, 2.04, 0.09, HW_STEEL, yaw)
	_hw_box(st, base, right, tangent, 0.0, 2.18, 0.0, 0.94, 0.62, 0.07, HW_WHITE, yaw)
	_hw_box(st, base, right, tangent, 0.0, 2.18, 0.01, 0.82, 0.50, 0.08, Color(0.11, 0.12, 0.14), yaw)
	_hw_label(root, base + Vector3(0.0, 2.18, 0.0) - tangent * 0.11, right, tangent, "KM %d" % km, 0.30, HW_WHITE)
	boxes.append(AABB(base - Vector3(0.35, 0.0, 0.35), Vector3(0.7, 2.0, 0.7)))


func _build_exit_sign(root: Node3D, st: SurfaceTool, z: float, exit_index: int, height_fn: Callable, boxes: Array[AABB]) -> void:
	var frame: Dictionary = _hw_frame(z)
	var pos: Vector3 = frame["pos"] as Vector3
	var right: Vector3 = frame["right"] as Vector3
	var tangent: Vector3 = frame["tangent"] as Vector3
	var yaw: float = float(frame["yaw"])
	var half: float = float(frame["half"])
	var spot: Vector3 = pos - right * (half + 2.9)
	var base: Vector3 = Vector3(spot.x, float(height_fn.call(spot.x, spot.z)), spot.z)
	for side: float in [-1.9, 1.9]:
		_hw_box(st, base, right, tangent, side, 1.75, 0.0, 0.14, 3.5, 0.14, HW_STEEL, yaw)
	_hw_box(st, base, right, tangent, 0.0, 3.62, 0.05, 5.4, 1.9, 0.10, HW_WHITE, yaw)
	_hw_box(st, base, right, tangent, 0.0, 3.62, -0.02, 5.1, 1.6, 0.10, HW_GREEN, yaw)
	var label: String = "SAIDA %d  >  VALE SERENO" % exit_index
	_hw_label(root, base + Vector3(0.0, 3.62, 0.0) - tangent * 0.10, right, tangent, label, 0.46, HW_WHITE)
	boxes.append(AABB(base - Vector3(0.4, 0.0, 0.4), Vector3(0.8, 2.6, 0.8)))


## Roadside petrol station on the driver's right, with a skirted forecourt.
func _build_gas_station(root: Node3D, st: SurfaceTool, z: float, height_fn: Callable, boxes: Array[AABB]) -> void:
	var frame: Dictionary = _hw_frame(z)
	var pos: Vector3 = frame["pos"] as Vector3
	var right: Vector3 = frame["right"] as Vector3
	var tangent: Vector3 = frame["tangent"] as Vector3
	var yaw: float = float(frame["yaw"])
	var half: float = float(frame["half"])
	var spot: Vector3 = pos - right * (half + 14.0)
	var ground: float = float(height_fn.call(spot.x, spot.z))
	var base: Vector3 = Vector3(spot.x, ground, spot.z)
	var pad: Color = Color(0.42, 0.43, 0.45)
	var wall: Color = Color(0.88, 0.86, 0.80)
	var glass: Color = Color(0.32, 0.46, 0.58)
	_hw_box(st, base, right, tangent, 0.0, -1.6, 0.0, 24.0, 3.2, 17.0, pad.darkened(0.35), yaw)
	_hw_box(st, base, right, tangent, 0.0, 0.06, 0.0, 24.0, 0.12, 17.0, pad, yaw)
	# Canopy: four posts and a lit slab over the pumps.
	for px: float in [-4.6, 4.6]:
		for pz: float in [-3.2, 3.2]:
			_hw_box(st, base, right, tangent, px, 2.5, pz, 0.36, 5.0, 0.36, HW_STEEL, yaw)
	_hw_box(st, base, right, tangent, 0.0, 5.15, 0.0, 11.4, 0.42, 8.4, Color(0.90, 0.90, 0.88), yaw)
	_hw_box(st, base, right, tangent, 0.0, 4.85, 0.0, 11.0, 0.1, 8.0, Color(0.98, 0.85, 0.45), yaw)
	_hw_box(st, base, right, tangent, 0.0, 4.55, 4.25, 11.4, 0.5, 0.12, HW_GREEN, yaw)
	_hw_label(root, base + Vector3(0.0, 4.55, 0.0) - right * 0.0 - tangent * 4.3, right, tangent, "POSTO", 0.36, HW_WHITE)
	# Two pumps under the canopy.
	for pz2: float in [-1.7, 1.7]:
		_hw_box(st, base, right, tangent, 0.0, 0.72, pz2, 0.92, 1.44, 0.62, HW_WHITE, yaw)
		_hw_box(st, base, right, tangent, 0.0, 1.28, pz2 + 0.32, 0.62, 0.3, 0.04, Color(0.16, 0.17, 0.19), yaw)
		_hw_box(st, base, right, tangent, 0.0, 1.62, pz2, 0.98, 0.18, 0.68, HW_ORANGE, yaw)
	# Shop at the back of the lot.
	_hw_box(st, base, right, tangent, 8.6, 1.7, 0.0, 6.2, 3.4, 10.2, wall, yaw)
	_hw_box(st, base, right, tangent, 8.6, 3.46, 0.0, 6.6, 0.24, 10.6, Color(0.55, 0.24, 0.20), yaw)
	_hw_box(st, base, right, tangent, 5.44, 1.62, 0.0, 0.12, 1.9, 6.4, glass, yaw)
	_hw_box(st, base, right, tangent, 5.40, 1.05, 2.9, 0.1, 2.1, 1.1, Color(0.22, 0.24, 0.27), yaw)
	_hw_box(st, base, right, tangent, 5.42, 3.05, 0.0, 0.12, 0.5, 8.6, HW_GREEN, yaw)
	# Price totem near the road.
	_hw_box(st, base, right, tangent, -10.6, 1.5, -6.4, 0.2, 3.0, 0.2, HW_STEEL, yaw)
	_hw_box(st, base, right, tangent, -10.6, 3.5, -6.4, 2.6, 1.7, 0.16, HW_WHITE, yaw)
	_hw_box(st, base, right, tangent, -10.6, 3.5, -6.32, 2.4, 1.5, 0.16, HW_BLUE, yaw)
	_hw_label(root, base + right * -10.6 + tangent * -6.2 + Vector3(0.0, 3.5, 0.0), right, tangent, "POSTO", 0.42, HW_WHITE)
	boxes.append(AABB(base - Vector3(8.0, 0.0, 8.0), Vector3(16.0, 3.4, 16.0)))


## Cones closing the right lane for ~36 m, with an OBRA warning board.
func _build_roadwork(root: Node3D, st: SurfaceTool, z: float, height_fn: Callable, boxes: Array[AABB]) -> void:
	var frame0: Dictionary = _hw_frame(z)
	var pos0: Vector3 = frame0["pos"] as Vector3
	var right0: Vector3 = frame0["right"] as Vector3
	var tangent0: Vector3 = frame0["tangent"] as Vector3
	var yaw0: float = float(frame0["yaw"])
	var half0: float = float(frame0["half"])
	var sign_spot: Vector3 = pos0 - right0 * (half0 + 1.6)
	var sign_base: Vector3 = Vector3(sign_spot.x, float(height_fn.call(sign_spot.x, sign_spot.z)), sign_spot.z)
	_hw_box(st, sign_base, right0, tangent0, 0.0, 1.05, 0.0, 0.09, 2.1, 0.09, HW_STEEL, yaw0)
	_hw_box(st, sign_base, right0, tangent0, 0.0, 2.34, 0.0, 1.62, 0.92, 0.07, HW_WHITE, yaw0)
	_hw_box(st, sign_base, right0, tangent0, 0.0, 2.34, 0.01, 1.48, 0.78, 0.08, HW_ORANGE, yaw0)
	_hw_label(root, sign_base + Vector3(0.0, 2.34, 0.0) - tangent0 * 0.11, right0, tangent0, "OBRA", 0.42, HW_WHITE)
	boxes.append(AABB(sign_base - Vector3(0.4, 0.0, 0.4), Vector3(0.8, 2.2, 0.8)))
	for i: int in range(12):
		var zz: float = z + 7.0 + float(i) * 3.0
		var f: Dictionary = _hw_frame(zz)
		var pos: Vector3 = f["pos"] as Vector3
		var right: Vector3 = f["right"] as Vector3
		var tangent: Vector3 = f["tangent"] as Vector3
		var yaw: float = float(f["yaw"])
		var lateral: float = -(InfiniteRoadField.LANE_OUTER - 0.4 - float(i) * 0.12)
		var p: Vector3 = pos + right * lateral
		_hw_box(st, p, right, tangent, 0.0, 0.22, 0.0, 0.44, 0.08, 0.44, HW_ORANGE.darkened(0.2), yaw)
		_hw_box(st, p, right, tangent, 0.0, 0.44, 0.0, 0.24, 0.38, 0.24, HW_ORANGE, yaw)
		_hw_box(st, p, right, tangent, 0.0, 0.54, 0.0, 0.22, 0.10, 0.22, HW_WHITE, yaw)


## Short concrete tunnel: side walls, ceiling and portal caps around the deck.
func _build_tunnel(st: SurfaceTool, z: float) -> void:
	var length: float = 46.0
	var steps: int = 8
	var shell: Color = Color(0.60, 0.60, 0.58)
	var inner: Color = Color(0.44, 0.44, 0.43)
	for i: int in range(steps):
		var z0: float = z + float(i) * length / float(steps)
		var z1: float = z + float(i + 1) * length / float(steps)
		var f: Dictionary = _hw_frame((z0 + z1) * 0.5)
		var pos: Vector3 = f["pos"] as Vector3
		var right: Vector3 = f["right"] as Vector3
		var tangent: Vector3 = f["tangent"] as Vector3
		var yaw: float = float(f["yaw"])
		var half: float = float(f["half"])
		var seg: float = z1 - z0 + 0.4
		var side_x: float = half + 1.4
		for side: float in [-1.0, 1.0]:
			_hw_box(st, pos, right, tangent, side * side_x, 2.6, 0.0, 0.5, 5.2, seg, inner, yaw)
			_hw_box(st, pos, right, tangent, side * side_x, 5.3, 0.0, 1.4, 0.4, seg, shell, yaw)
		_hw_box(st, pos, right, tangent, 0.0, 5.7, 0.0, side_x * 2.0 + 1.6, 0.5, seg, shell, yaw)
		if i == 0 or i == steps - 1:
			for side2: float in [-1.0, 1.0]:
				_hw_box(st, pos, right, tangent, side2 * (side_x + 0.5), 2.9, 0.0, 1.0, 5.8, 1.2, shell.lightened(0.08), yaw)
			_hw_box(st, pos, right, tangent, 0.0, 6.05, 0.0, side_x * 2.0 + 3.2, 0.7, 1.2, shell.lightened(0.08), yaw)


func _build_footbridge(st: SurfaceTool, z: float, height_fn: Callable, boxes: Array[AABB]) -> void:
	var frame: Dictionary = _hw_frame(z)
	var pos: Vector3 = frame["pos"] as Vector3
	var right: Vector3 = frame["right"] as Vector3
	var tangent: Vector3 = frame["tangent"] as Vector3
	var yaw: float = float(frame["yaw"])
	var half: float = float(frame["half"])
	var base: Vector3 = Vector3(pos.x, float(height_fn.call(pos.x, pos.z)), pos.z)
	var deck_y: float = 5.7
	var off: float = half + 4.4
	var span: float = off * 2.0 + 1.2
	var rail: Color = Color(0.30, 0.50, 0.68)
	_hw_box(st, base, right, tangent, 0.0, deck_y, 0.0, span, 0.30, 2.5, HW_CONCRETE, yaw)
	_hw_box(st, base, right, tangent, 0.0, deck_y + 0.16, 0.0, span - 0.3, 0.05, 2.2, Color(0.47, 0.49, 0.52), yaw)
	for edge: float in [-1.2, 1.2]:
		_hw_box(st, base, right, tangent, 0.0, deck_y + 0.72, edge, span, 0.92, 0.10, rail, yaw)
	for side: float in [-1.0, 1.0]:
		_hw_box(st, base, right, tangent, side * off, 2.85, 0.0, 0.62, 5.7, 0.62, HW_CONCRETE, yaw)
		var ramp_center: Vector3 = base + right * (side * off) + tangent * 4.5 + Vector3(0.0, 2.85, 0.0)
		_box_rot(st, ramp_center, Vector3(1.7, 0.26, 8.6), yaw, 0.58, HW_CONCRETE.darkened(0.08))
		for rail_x: float in [-0.86, 0.86]:
			_box_rot(st, ramp_center + right * rail_x + Vector3(0.0, 0.72, 0.0), Vector3(0.08, 0.10, 8.6), yaw, 0.58, rail)
		var tpos: Vector3 = base + right * (side * off)
		boxes.append(AABB(tpos - Vector3(0.45, 0.0, 0.45), Vector3(0.9, 5.6, 0.9)))


func _build_overpass(st: SurfaceTool, z: float, height_fn: Callable, boxes: Array[AABB]) -> void:
	var frame: Dictionary = _hw_frame(z)
	var pos: Vector3 = frame["pos"] as Vector3
	var right: Vector3 = frame["right"] as Vector3
	var tangent: Vector3 = frame["tangent"] as Vector3
	var yaw: float = float(frame["yaw"])
	var half: float = float(frame["half"])
	var base: Vector3 = Vector3(pos.x, float(height_fn.call(pos.x, pos.z)), pos.z)
	var deck_y: float = 6.3
	var width: float = 9.0
	var reach: float = half + 9.0
	_hw_box(st, base, right, tangent, 0.0, deck_y, 0.0, reach * 2.0, 0.72, width, HW_CONCRETE, yaw)
	_hw_box(st, base, right, tangent, 0.0, deck_y + 0.42, 0.0, reach * 2.0 - 0.6, 0.06, width - 0.7, HW_ASPHALT, yaw)
	for edge: float in [-1.0, 1.0]:
		_hw_box(st, base, right, tangent, 0.0, deck_y + 0.88, edge * (width * 0.5 - 0.16), reach * 2.0, 0.88, 0.32, HW_CONCRETE.lightened(0.06), yaw)
	for side: float in [-1.0, 1.0]:
		var col_x: float = side * (half + 2.7)
		_hw_box(st, base, right, tangent, col_x, deck_y * 0.5, 0.0, 1.0, deck_y, 1.0, HW_CONCRETE.darkened(0.1), yaw)
		boxes.append(AABB(base + right * col_x - Vector3(0.55, 0.0, 0.55), Vector3(1.1, deck_y, 1.1)))
		var ramp_len: float = 15.0
		var slope: float = atan2(deck_y, ramp_len)
		var ramp_c: Vector3 = base + right * (side * (reach + ramp_len * 0.5 - 0.6)) + Vector3(0.0, deck_y * 0.5, 0.0)
		var rbasis: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3(0.0, 0.0, 1.0), -side * slope)
		_box_basis(st, ramp_c, Vector3(ramp_len, 0.5, width - 0.8), rbasis, HW_CONCRETE.darkened(0.12))


func _build_signal(st: SurfaceTool, z: float, height_fn: Callable, boxes: Array[AABB]) -> void:
	var frame: Dictionary = _hw_frame(z)
	var pos: Vector3 = frame["pos"] as Vector3
	var right: Vector3 = frame["right"] as Vector3
	var tangent: Vector3 = frame["tangent"] as Vector3
	var yaw: float = float(frame["yaw"])
	var half: float = float(frame["half"])
	var spot: Vector3 = pos + right * (half + 2.2)
	var base: Vector3 = Vector3(spot.x, float(height_fn.call(spot.x, spot.z)), spot.z)
	_hw_box(st, base, right, tangent, 0.0, 2.25, 0.0, 0.22, 4.5, 0.22, HW_STEEL, yaw)
	_hw_box(st, base, right, tangent, -1.65, 4.38, 0.0, 3.4, 0.16, 0.16, HW_STEEL, yaw)
	var head_x: float = -2.55
	_hw_box(st, base, right, tangent, head_x, 3.66, 0.0, 0.36, 1.10, 0.30, Color(0.09, 0.10, 0.11), yaw)
	var lens: Array[Color] = [Color(0.95, 0.20, 0.15), Color(0.98, 0.72, 0.16), Color(0.25, 0.90, 0.36)]
	for k: int in range(3):
		_hw_box(st, base, right, tangent, head_x, 3.66 + 0.34 - float(k) * 0.34, -0.17, 0.22, 0.22, 0.05, lens[k], yaw)
	boxes.append(AABB(base - Vector3(0.25, 0.0, 0.25), Vector3(0.5, 2.4, 0.5)))


func _build_police_post(root: Node3D, st: SurfaceTool, z: float, height_fn: Callable, boxes: Array[AABB]) -> void:
	var frame: Dictionary = _hw_frame(z)
	var pos: Vector3 = frame["pos"] as Vector3
	var right: Vector3 = frame["right"] as Vector3
	var tangent: Vector3 = frame["tangent"] as Vector3
	var yaw: float = float(frame["yaw"])
	var half: float = float(frame["half"])
	var base: Vector3 = Vector3(pos.x, float(height_fn.call(pos.x, pos.z)), pos.z)
	var pad_x: float = half + 2.6
	_hw_box(st, base, right, tangent, pad_x, 0.06, 0.0, 5.2, 0.15, 16.0, HW_ASPHALT, yaw)
	_hw_box(st, base, right, tangent, pad_x, 0.14, 0.0, 4.6, 0.04, 15.4, Color(0.45, 0.47, 0.50), yaw)
	var booth_x: float = half + 8.3
	var booth_spot: Vector3 = pos + right * booth_x
	var booth_base: Vector3 = Vector3(booth_spot.x, float(height_fn.call(booth_spot.x, booth_spot.z)), booth_spot.z)
	_hw_box(st, booth_base, right, tangent, 0.0, 1.40, 0.0, 3.4, 2.8, 3.8, Color(0.93, 0.93, 0.90), yaw)
	_hw_box(st, booth_base, right, tangent, 0.0, 1.72, 0.0, 3.48, 0.55, 3.88, HW_BLUE, yaw)
	_hw_box(st, booth_base, right, tangent, 0.0, 2.90, 0.0, 3.9, 0.22, 4.3, Color(0.80, 0.80, 0.78), yaw)
	_hw_box(st, booth_base, right, tangent, 0.0, 1.72, -1.93, 2.1, 1.05, 0.06, WINDOW_COLOR, yaw)
	_hw_box(st, booth_base, right, tangent, 1.2, 1.10, -1.94, 0.80, 2.0, 0.06, HW_BLUE.darkened(0.15), yaw)
	_hw_box(st, booth_base, right, tangent, 0.0, 3.55, 0.0, 3.2, 0.82, 0.14, HW_BLUE, yaw)
	_hw_label(root, booth_base + Vector3(0.0, 3.55, 0.0) - tangent * 0.09, right, tangent, "POLÍCIA", 0.46, HW_WHITE)
	boxes.append(AABB(booth_base - Vector3(1.8, 0.0, 1.8), Vector3(3.6, 2.8, 3.6)))
	var car_x: float = half + 2.5
	var car_y: float = 0.10
	_hw_box(st, base, right, tangent, car_x, car_y + 0.66, 0.0, 1.85, 0.62, 4.3, HW_WHITE, yaw)
	_hw_box(st, base, right, tangent, car_x, car_y + 1.18, -0.25, 1.62, 0.52, 2.0, HW_WHITE, yaw)
	_hw_box(st, base, right, tangent, car_x, car_y + 1.21, 0.77, 1.46, 0.38, 0.06, Color(0.10, 0.13, 0.18), yaw)
	_hw_box(st, base, right, tangent, car_x, car_y + 1.21, -1.27, 1.46, 0.36, 0.06, Color(0.10, 0.13, 0.18), yaw)
	for side: float in [-1.0, 1.0]:
		_hw_box(st, base, right, tangent, car_x + side * 0.82, car_y + 1.20, -0.25, 0.05, 0.34, 1.25, Color(0.10, 0.13, 0.18), yaw)
		_hw_box(st, base, right, tangent, car_x + side * 0.935, car_y + 0.78, 0.0, 0.04, 0.30, 3.4, HW_BLUE, yaw)
		for wz: float in [-1.32, 1.32]:
			_hw_box(st, base, right, tangent, car_x + side * 0.86, car_y + 0.32, wz, 0.24, 0.62, 0.62, Color(0.10, 0.11, 0.13), yaw)
		_hw_box(st, base, right, tangent, car_x + side * 0.58, car_y + 0.76, 2.16, 0.30, 0.12, 0.05, Color(1.0, 0.95, 0.72), yaw)
		_hw_box(st, base, right, tangent, car_x + side * 0.58, car_y + 0.82, -2.16, 0.30, 0.12, 0.05, Color(0.90, 0.16, 0.14), yaw)
	_hw_box(st, base, right, tangent, car_x, car_y + 1.50, -0.15, 1.12, 0.09, 0.30, Color(0.14, 0.15, 0.17), yaw)
	_hw_box(st, base, right, tangent, car_x - 0.30, car_y + 1.58, -0.15, 0.44, 0.15, 0.28, Color(0.95, 0.20, 0.16), yaw)
	_hw_box(st, base, right, tangent, car_x + 0.30, car_y + 1.58, -0.15, 0.44, 0.15, 0.28, Color(0.16, 0.36, 0.95), yaw)
	boxes.append(AABB(base + right * car_x - Vector3(1.0, 0.0, 2.3), Vector3(2.0, 1.5, 4.6)))


func _palette(biome: String) -> Dictionary:
	match biome:
		"alta_montanha":
			return {"wall": Color("7a5b41"), "wall_alt": Color("8d6b4c"), "roof": Color("4b3a2f"), "trim": Color("2e241c"), "accent": Color("a8703f")}
		"costa_dourada":
			return {"wall": Color("f1e7d4"), "wall_alt": Color("eadcbc"), "roof": Color("c86a3c"), "trim": Color("8c8378"), "accent": Color("d9a441")}
		_:
			return {"wall": Color("e7d7b8"), "wall_alt": Color("d8c59f"), "roof": Color("a8452f"), "trim": Color("5a4636"), "accent": Color("7fae5a")}


func _base_height(height_fn: Callable, spot: Vector3, half: Vector2) -> float:
	var best: float = -INF
	for dx: float in [-half.x, 0.0, half.x]:
		for dz: float in [-half.y, 0.0, half.y]:
			best = maxf(best, float(height_fn.call(spot.x + dx, spot.z + dz)))
	return best


func _house(st: SurfaceTool, spot: Vector3, yaw: float, size: Vector3, height_fn: Callable, palette: Dictionary, seed_value: int, boxes: Array[AABB], x_min: float, x_max: float, z_min: float, z_max: float) -> void:
	if spot.x < x_min - 12.0 or spot.x > x_max + 12.0 or spot.z < z_min - 14.0 or spot.z > z_max + 14.0:
		return
	var two_storey: bool = _hash01(seed_value + 11) > 0.68
	if two_storey:
		size.y = 5.1
	var base: float = _base_height(height_fn, spot, Vector2(size.x * 0.5, size.z * 0.5))
	var wall_color: Color = (palette["wall_alt"] as Color) if _hash01(seed_value) > 0.6 else (palette["wall"] as Color)
	var roof_color: Color = palette["roof"] as Color
	var trim_color: Color = palette["trim"] as Color
	var accent_color: Color = palette["accent"] as Color
	var center: Vector3 = Vector3(spot.x, base, spot.z)
	var basis: Basis = Basis(Vector3.UP, yaw)
	# Plinth down into the slope, then the walls with a stone base course.
	_box(st, center + Vector3(0.0, -0.9, 0.0), Vector3(size.x + 0.5, 2.4, size.z + 0.5), yaw, trim_color.darkened(0.25))
	_box(st, center + Vector3(0.0, 0.28, 0.0), Vector3(size.x + 0.08, 0.56, size.z + 0.08), yaw, wall_color.darkened(0.18))
	_box(st, center + Vector3(0.0, size.y * 0.5, 0.0), Vector3(size.x, size.y, size.z), yaw, wall_color)
	if two_storey:
		_box(st, center + Vector3(0.0, 2.55, 0.0), Vector3(size.x + 0.12, 0.18, size.z + 0.12), yaw, trim_color.lightened(0.15))
	_box(st, center + Vector3(0.0, 0.14, 0.0), Vector3(size.x + 0.12, 0.26, size.z + 0.12), yaw, trim_color)
	# Roof with an overhanging eave and a darker ridge cap.
	_roof(st, center + Vector3(0.0, size.y, 0.0), size.x + 0.9, size.z + 0.9, 1.9 + size.x * 0.10, yaw, roof_color)
	_box(st, center + Vector3(0.0, size.y + 1.9 + size.x * 0.10 + 0.06, 0.0), Vector3(0.34, 0.18, size.z + 0.95), yaw, trim_color.darkened(0.1))
	var road_side: float = 1.0 if basis.z.dot(Vector3(spot.x - road.road_x(spot.z), 0.0, 0.0)) < 0.0 else -1.0
	var face_z: float = road_side * (size.z * 0.5 + 0.02)
	# Door with a frame, a step and a small porch roof on two posts.
	var door_center: Vector3 = center + basis * Vector3(0.0, 1.05, face_z)
	_box(st, door_center + basis * Vector3(0.0, 0.0, -0.02), Vector3(1.34, 2.42, 0.06), yaw, trim_color.lightened(0.1))
	_box(st, door_center + basis * Vector3(0.0, 0.0, 0.02), Vector3(1.0, 2.1, 0.08), yaw, trim_color.darkened(0.1))
	_box(st, center + basis * Vector3(0.06, 0.06, road_side * (size.z * 0.5 + 0.55)), Vector3(1.7, 0.18, 0.9), yaw, trim_color.lightened(0.28))
	if _hash01(seed_value + 19) > 0.4:
		var porch_depth: float = 1.5
		for side_x: float in [-0.95, 0.95]:
			_box(st, center + basis * Vector3(side_x, 1.35, road_side * (size.z * 0.5 + porch_depth * 0.5)), Vector3(0.18, 2.5, 0.18), yaw, trim_color.lightened(0.12))
		_box(st, center + basis * Vector3(0.0, 2.62, road_side * (size.z * 0.5 + porch_depth * 0.5)), Vector3(2.5, 0.14, porch_depth + 0.3), yaw, roof_color.darkened(0.12))
	# Windows: trim frame, glass pane and shutters, on both storeys.
	var window_offset: float = size.x * 0.28
	var rows: Array[float] = [1.75]
	if two_storey:
		rows.append(3.95)
	for row_y: float in rows:
		for side_x: float in [-window_offset, window_offset]:
			for face_sign: float in [1.0, -1.0]:
				var z_at: float = face_sign * (size.z * 0.5 + 0.02)
				_box(st, center + basis * Vector3(side_x, row_y, z_at), Vector3(1.26, 1.26, 0.05), yaw, trim_color.lightened(0.22))
				_window(st, center + basis * Vector3(side_x, row_y, z_at + face_sign * 0.03), yaw, Vector2(0.98, 0.98))
				for shutter_x: float in [-0.82, 0.82]:
					_box(st, center + basis * Vector3(side_x + shutter_x, row_y, z_at), Vector3(0.3, 1.2, 0.06), yaw, accent_color.darkened(0.15))
		for side_z: float in [-size.z * 0.22, size.z * 0.22]:
			for face_sign: float in [1.0, -1.0]:
				var x_at: float = face_sign * (size.x * 0.5 + 0.02)
				_box(st, center + basis * Vector3(x_at, row_y, side_z), Vector3(0.05, 1.18, 1.16), yaw, trim_color.lightened(0.22))
				_window(st, center + basis * Vector3(x_at + face_sign * 0.03, row_y, side_z), yaw + PI * 0.5, Vector2(0.92, 0.92))
	if _hash01(seed_value + 7) > 0.45:
		var chimney_h: float = 2.0 if two_storey else 1.6
		_box(st, center + basis * Vector3(size.x * 0.28, size.y + chimney_h * 0.55 + 0.8, size.z * 0.22), Vector3(0.62, chimney_h, 0.62), yaw, trim_color.darkened(0.15))
		_box(st, center + basis * Vector3(size.x * 0.28, size.y + chimney_h + 0.85, size.z * 0.22), Vector3(0.76, 0.14, 0.76), yaw, trim_color.darkened(0.28))
	boxes.append(AABB(center + Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), Vector3(size.x, size.y + 2.2, size.z)))


func _barn(st: SurfaceTool, spot: Vector3, yaw: float, height_fn: Callable, palette: Dictionary, boxes: Array[AABB], x_min: float, x_max: float, z_min: float, z_max: float) -> void:
	if spot.x < x_min - 16.0 or spot.x > x_max + 16.0 or spot.z < z_min - 18.0 or spot.z > z_max + 18.0:
		return
	var w: float = 11.0
	var h: float = 4.8
	var d: float = 14.0
	var base: float = _base_height(height_fn, spot, Vector2(w * 0.5, d * 0.5))
	var center: Vector3 = Vector3(spot.x, base, spot.z)
	var wall: Color = (palette["accent"] as Color).lerp(Color("8b3a2c"), 0.45) if (palette["accent"] as Color).r > 0.3 else Color("8a3b2d")
	_box(st, center + Vector3(0.0, -1.0, 0.0), Vector3(w + 0.6, 2.6, d + 0.6), yaw, (palette["trim"] as Color).darkened(0.25))
	_box(st, center + Vector3(0.0, h * 0.5, 0.0), Vector3(w, h, d), yaw, wall)
	_roof(st, center + Vector3(0.0, h, 0.0), w, d, 2.8, yaw, (palette["roof"] as Color).darkened(0.1))
	var basis: Basis = Basis(Vector3.UP, yaw)
	_box(st, center + basis * Vector3(0.0, 1.4, d * 0.5 + 0.03), Vector3(3.4, 2.8, 0.1), yaw, Color("3a2c22"))
	_box(st, center + basis * Vector3(0.0, 1.4, -d * 0.5 - 0.03), Vector3(3.4, 2.8, 0.1), yaw, Color("3a2c22"))
	boxes.append(AABB(center + Vector3(-w * 0.5, 0.0, -d * 0.5), Vector3(w, h + 2.4, d)))


func _silo(st: SurfaceTool, spot: Vector3, height_fn: Callable, palette: Dictionary, boxes: Array[AABB], x_min: float, x_max: float, z_min: float, z_max: float) -> void:
	if spot.x < x_min - 8.0 or spot.x > x_max + 8.0 or spot.z < z_min - 8.0 or spot.z > z_max + 8.0:
		return
	var base: float = float(height_fn.call(spot.x, spot.z))
	var center: Vector3 = Vector3(spot.x, base, spot.z)
	var radius: float = 1.7
	var height: float = 6.6
	_cylinder(st, center + Vector3(0.0, height * 0.5, 0.0), radius, height, 12, Color("d8d2c2"))
	_cone(st, center + Vector3(0.0, height, 0.0), radius * 1.1, 1.8, 12, palette["roof"] as Color)
	boxes.append(AABB(center + Vector3(-radius, 0.0, -radius), Vector3(radius * 2.0, height + 1.8, radius * 2.0)))


func _windmill(st: SurfaceTool, spot: Vector3, yaw: float, height_fn: Callable, palette: Dictionary, boxes: Array[AABB], x_min: float, x_max: float, z_min: float, z_max: float) -> void:
	if spot.x < x_min - 12.0 or spot.x > x_max + 12.0 or spot.z < z_min - 12.0 or spot.z > z_max + 12.0:
		return
	var base: float = _base_height(height_fn, spot, Vector2(2.0, 2.0))
	var center: Vector3 = Vector3(spot.x, base, spot.z)
	var body_color: Color = palette["wall"] as Color
	_cone_cylinder(st, center, 2.4, 1.7, 8.0, 10, body_color)
	_cone(st, center + Vector3(0.0, 8.0, 0.0), 2.1, 2.0, 10, palette["roof"] as Color)
	var basis: Basis = Basis(Vector3.UP, yaw)
	var hub: Vector3 = center + Vector3(0.0, 6.6, 0.0) + basis * Vector3(0.0, 0.0, -2.0)
	_box(st, hub, Vector3(0.5, 0.5, 0.9), yaw, palette["trim"] as Color)
	for i: int in range(4):
		var angle: float = PI * 0.5 * float(i) + 0.35
		var arm: Vector3 = basis * (Vector3(cos(angle), sin(angle), 0.0) * 2.6)
		_box(st, hub + arm * 0.9, Vector3(0.32, 3.4, 0.12), yaw, Color("e6dcc4"))
		_box(st, hub + arm * 0.9, Vector3(0.06, 3.4, 0.16), yaw, palette["trim"] as Color)
	boxes.append(AABB(center + Vector3(-2.2, 0.0, -2.2), Vector3(4.4, 10.0, 4.4)))


func _fences(st: SurfaceTool, pos: Vector3, right: Vector3, tangent: Vector3, side: float, count: int, palette: Dictionary, height_fn: Callable) -> void:
	var length: float = float(count) * 15.0 + 12.0
	var lateral: float = side * 12.5
	var steps: int = int(length / 3.0)
	var wood: Color = (palette["trim"] as Color).lightened(0.15)
	var previous: Vector3 = Vector3.INF
	for i: int in range(steps + 1):
		var dz: float = -length * 0.5 + float(i) * 3.0
		var p: Vector3 = pos + tangent * dz + right * lateral
		# Fence posts follow the ground instead of the road's height.
		p.y = maxf(float(height_fn.call(p.x, p.z)), pos.y) - 0.35
		var yaw: float = atan2(tangent.x, tangent.z)
		if previous != Vector3.INF:
			var mid: Vector3 = (previous + p) * 0.5
			var span: float = previous.distance_to(p) + 0.15
			var tilt: Vector3 = p - previous
			var pitch: float = -atan2(tilt.y, Vector2(tilt.x, tilt.z).length())
			var rail_yaw: float = atan2(tilt.x, tilt.z)
			_box_rot(st, mid + Vector3(0.0, 0.46, 0.0), Vector3(0.08, 0.10, span), rail_yaw, pitch, wood)
			_box_rot(st, mid + Vector3(0.0, 0.84, 0.0), Vector3(0.08, 0.10, span), rail_yaw, pitch, wood)
		_box(st, p + Vector3(0.0, 0.62, 0.0), Vector3(0.14, 1.15, 0.14), yaw, wood)
		previous = p


## Box with independent yaw and pitch (used for fence rails that follow slopes).
func _box_rot(st: SurfaceTool, center: Vector3, size: Vector3, yaw: float, pitch: float, color: Color) -> void:
	var basis: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	_box_basis(st, center, size, basis, color)


func _box_basis(st: SurfaceTool, center: Vector3, size: Vector3, basis: Basis, color: Color) -> void:
	var rx: Vector3 = basis.x * size.x * 0.5
	var ry: Vector3 = basis.y * size.y * 0.5
	var rz: Vector3 = basis.z * size.z * 0.5
	var p000: Vector3 = center - rx - ry - rz
	var p100: Vector3 = center + rx - ry - rz
	var p110: Vector3 = center + rx + ry - rz
	var p010: Vector3 = center - rx + ry - rz
	var p001: Vector3 = center - rx - ry + rz
	var p101: Vector3 = center + rx - ry + rz
	var p111: Vector3 = center + rx + ry + rz
	var p011: Vector3 = center - rx + ry + rz
	_quad(st, p000, p010, p110, p100, color)
	_quad(st, p001, p101, p111, p011, color)
	_quad(st, p000, p100, p101, p001, color)
	_quad(st, p010, p011, p111, p110, color)
	_quad(st, p000, p001, p011, p010, color)
	_quad(st, p100, p110, p111, p101, color)


func _window(st: SurfaceTool, center: Vector3, yaw: float, size: Vector2) -> void:
	var basis: Basis = Basis(Vector3.UP, yaw)
	var right: Vector3 = basis.x * size.x * 0.5
	var up: Vector3 = Vector3.UP * size.y * 0.5
	var normal: Vector3 = basis.z
	var a: Vector3 = center - right - up + normal * 0.015
	var b: Vector3 = center + right - up + normal * 0.015
	var c: Vector3 = center + right + up + normal * 0.015
	var d: Vector3 = center - right + up + normal * 0.015
	for tri: Array in [[a, b, c, normal], [a, c, d, normal]]:
		for point: Vector3 in [tri[0], tri[1], tri[2]]:
			st.set_normal(tri[3] as Vector3)
			st.set_color(WINDOW_COLOR)
			st.add_vertex(point)
	_body_tris += 2


func _local(basis: Basis, offset: Vector3, yaw: float, size: Vector3) -> Array:
	var half: Vector3 = size * 0.5
	var corners: Array[Vector3] = []
	for cx: float in [-1.0, 1.0]:
		for cy: float in [-1.0, 1.0]:
			for cz: float in [-1.0, 1.0]:
				corners.append(basis * Vector3(half.x * cx, half.y * cy, half.z * cz) + offset)
	return corners


func _box(st: SurfaceTool, center: Vector3, size: Vector3, yaw: float, color: Color) -> void:
	var basis: Basis = Basis(Vector3.UP, yaw)
	var rx: Vector3 = basis.x * size.x * 0.5
	var ry: Vector3 = Vector3.UP * size.y * 0.5
	var rz: Vector3 = basis.z * size.z * 0.5
	var p000: Vector3 = center - rx - ry - rz
	var p100: Vector3 = center + rx - ry - rz
	var p110: Vector3 = center + rx + ry - rz
	var p010: Vector3 = center - rx + ry - rz
	var p001: Vector3 = center - rx - ry + rz
	var p101: Vector3 = center + rx - ry + rz
	var p111: Vector3 = center + rx + ry + rz
	var p011: Vector3 = center - rx + ry + rz
	_quad(st, p000, p010, p110, p100, color)
	_quad(st, p001, p101, p111, p011, color)
	_quad(st, p000, p100, p101, p001, color)
	_quad(st, p010, p011, p111, p110, color)
	_quad(st, p000, p001, p011, p010, color)
	_quad(st, p100, p110, p111, p101, color)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(st, a, b, c, color)
	_tri(st, a, c, d, color)


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var n: Vector3 = (b - a).cross(c - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	for point: Vector3 in [a, b, c]:
		st.set_normal(n)
		st.set_color(color)
		st.add_vertex(point)
	_body_tris += 1


func _roof(st: SurfaceTool, base: Vector3, width: float, depth: float, rise: float, yaw: float, color: Color) -> void:
	var basis: Basis = Basis(Vector3.UP, yaw)
	var hw: float = width * 0.5 + 0.35
	var hd: float = depth * 0.5 + 0.35
	var l0: Vector3 = base + basis * Vector3(-hw, -0.1, -hd)
	var r0: Vector3 = base + basis * Vector3(hw, -0.1, -hd)
	var l1: Vector3 = base + basis * Vector3(-hw, -0.1, hd)
	var r1: Vector3 = base + basis * Vector3(hw, -0.1, hd)
	var t0: Vector3 = base + basis * Vector3(0.0, rise, -hd)
	var t1: Vector3 = base + basis * Vector3(0.0, rise, hd)
	var shade: Color = color.darkened(0.12)
	_quad(st, l0, l1, t1, t0, color)
	_quad(st, t0, t1, r1, r0, shade)
	_tri(st, l0, t0, r0, shade)
	_tri(st, r1, t1, l1, shade)
	# Underside so the eaves read solid from below.
	_quad(st, l0, r0, r1, l1, shade.darkened(0.2))


func _cylinder(st: SurfaceTool, center: Vector3, radius: float, height: float, segments: int, color: Color, radius_top: float = -1.0) -> void:
	var top: float = radius_top if radius_top > 0.0 else radius
	var y0: float = center.y - height * 0.5
	var y1: float = center.y + height * 0.5
	for i: int in range(segments):
		var a0: float = TAU * float(i) / float(segments)
		var a1: float = TAU * float(i + 1) / float(segments)
		var d0: Vector3 = Vector3(cos(a0), 0.0, sin(a0))
		var d1: Vector3 = Vector3(cos(a1), 0.0, sin(a1))
		var b0: Vector3 = Vector3(center.x, y0, center.z) + d0 * radius
		var b1: Vector3 = Vector3(center.x, y0, center.z) + d1 * radius
		var t0: Vector3 = Vector3(center.x, y1, center.z) + d0 * top
		var t1: Vector3 = Vector3(center.x, y1, center.z) + d1 * top
		_quad(st, b0, b1, t1, t0, color)
		_tri(st, Vector3(center.x, y0, center.z), b1, b0, color.darkened(0.25))
		_tri(st, Vector3(center.x, y1, center.z), t0, t1, color)


func _cone_cylinder(st: SurfaceTool, base: Vector3, radius_bottom: float, radius_top: float, height: float, segments: int, color: Color) -> void:
	_cylinder(st, base + Vector3(0.0, height * 0.5, 0.0), radius_bottom, height, segments, color, radius_top)


func _cone(st: SurfaceTool, base: Vector3, radius: float, height: float, segments: int, color: Color) -> void:
	var apex: Vector3 = base + Vector3(0.0, height, 0.0)
	for i: int in range(segments):
		var a0: float = TAU * float(i) / float(segments)
		var a1: float = TAU * float(i + 1) / float(segments)
		var p0: Vector3 = base + Vector3(cos(a0), 0.0, sin(a0)) * radius
		var p1: Vector3 = base + Vector3(cos(a1), 0.0, sin(a1)) * radius
		_tri(st, p0, p1, apex, color)
		_tri(st, base, p1, p0, color.darkened(0.25))


func _hash01(seed_value: int) -> float:
	var x: int = (seed_value * 374761393 + 668265263) & 0x7fffffff
	x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff
	x = x ^ (x >> 16)
	return float(x & 0xffff) / 65535.0
