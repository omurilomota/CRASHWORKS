class_name DriveBuildings
extends Node3D
## Hand-placed landmarks: village houses, a barn with a silo, fences, a paved
## pad, signposts and a hilltop windmill.

const WALLS: Array[Color] = [Color("f0e4cd"), Color("e7cfa9"), Color("cfdcd2"), Color("e8c9b0"), Color("dbd3c1")]
const ROOFS: Array[Color] = [Color("b5533c"), Color("7d4b3a"), Color("5e6a6d"), Color("8f5a3c"), Color("4f5d52")]
const WOOD: Color = Color("7d6247")
const WOOD_DARK: Color = Color("5f4a36")
const TRIM: Color = Color("f6efe0")
const GLASS: Color = Color("2a3d4a")

var world: DriveWorld
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var material: StandardMaterial3D
var st: SurfaceTool
var colliders: StaticBody3D
var blades: Node3D
var pad_center: Vector2 = DriveWorld.PAD_CENTER


func build(p_world: DriveWorld) -> void:
	world = p_world
	rng.seed = 77123
	material = MeshMerge.vertex_color_material(0.88)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	colliders = StaticBody3D.new()
	colliders.name = "BuildingColliders"
	colliders.set_meta("surface", "grass")
	colliders.set_meta("kind", "building")
	add_child(colliders)
	_build_village()
	_build_barn()
	_build_fences()
	_build_signposts()
	_build_pad()
	var mesh: ArrayMesh = MeshMerge.finish(st, material)
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = "Structures"
	instance.mesh = mesh
	add_child(instance)
	_build_windmill()


func _build_village() -> void:
	var specs: Array = [
		[0.032, 15.0, 7.4, 3.2, 6.0, 0, 0],
		[0.072, -16.0, 6.4, 2.9, 5.6, 1, 1],
		[0.112, 15.5, 8.2, 3.4, 6.4, 2, 2],
		[0.865, 16.0, 6.8, 3.0, 5.8, 3, 3],
		[0.905, -15.5, 7.6, 3.2, 6.2, 4, 0],
		[0.945, 15.5, 6.2, 2.8, 5.4, 0, 2],
	]
	for spec: Array in specs:
		var fraction: float = float(spec[0])
		var offset: float = float(spec[1])
		var sample: Dictionary = world.network.sample_at(0, fraction)
		var road_pos: Vector3 = sample["pos"] as Vector3
		var right: Vector3 = sample["right"] as Vector3
		var spot: Vector3 = road_pos + right * offset
		var ground: Vector3 = Vector3(spot.x, world.terrain_height(spot.x, spot.z), spot.z)
		var face_dir: Vector3 = -right * signf(offset)
		var yaw: float = atan2(face_dir.x, face_dir.z)
		_house(ground, yaw, float(spec[2]), float(spec[3]), float(spec[4]), WALLS[int(spec[5])], ROOFS[int(spec[6])])


func _local(basis: Basis, origin: Vector3, offset: Vector3) -> Transform3D:
	return Transform3D(basis, origin + basis * offset)


func _house(ground: Vector3, yaw: float, w: float, h: float, d: float, wall: Color, roof: Color) -> void:
	var basis: Basis = Basis(Vector3.UP, yaw)
	var origin: Vector3 = ground
	MeshMerge.box(st, Vector3(w + 0.5, 0.55, d + 0.5), _local(basis, origin, Vector3(0.0, 0.18, 0.0)), Color("8f8a7d"))
	MeshMerge.box(st, Vector3(w, h, d), _local(basis, origin, Vector3(0.0, 0.45 + h * 0.5, 0.0)), wall)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			MeshMerge.box(st, Vector3(0.15, h, 0.15), _local(basis, origin, Vector3(sx * w * 0.5, 0.45 + h * 0.5, sz * d * 0.5)), WOOD_DARK)
	var top_y: float = 0.45 + h
	_roof(basis, origin, top_y, w, d, wall, roof)
	# Door and windows on the front (+Z) face.
	MeshMerge.box(st, Vector3(1.34, 2.18, 0.09), _local(basis, origin, Vector3(0.0, 0.45 + 1.06, d * 0.5 + 0.02)), TRIM)
	MeshMerge.box(st, Vector3(1.08, 1.98, 0.11), _local(basis, origin, Vector3(0.0, 0.45 + 0.99, d * 0.5 + 0.045)), Color("7a5233"))
	for side: float in [-1.0, 1.0]:
		var wx: float = side * w * 0.31
		MeshMerge.box(st, Vector3(1.08, 1.08, 0.08), _local(basis, origin, Vector3(wx, 0.45 + h * 0.6, d * 0.5 + 0.02)), TRIM)
		MeshMerge.box(st, Vector3(0.9, 0.9, 0.11), _local(basis, origin, Vector3(wx, 0.45 + h * 0.6, d * 0.5 + 0.04)), GLASS)
		MeshMerge.box(st, Vector3(0.1, 0.98, 0.98), _local(basis, origin, Vector3(side * (w * 0.5 + 0.03), 0.45 + h * 0.58, side * d * 0.18)), GLASS)
	MeshMerge.box(st, Vector3(0.6, 1.8, 0.6), _local(basis, origin, Vector3(w * 0.24, top_y + 0.95, d * 0.14)), Color("9c6a52"))
	MeshMerge.box(st, Vector3(0.72, 0.14, 0.72), _local(basis, origin, Vector3(w * 0.24, top_y + 1.88, d * 0.14)), Color("77736c"))
	var rise: float = 1.55 + w * 0.06
	_add_box_collider(Transform3D(basis, origin + basis * Vector3(0.0, (top_y + rise) * 0.5, 0.0)), Vector3(w + 0.2, top_y + rise, d + 0.2))


func _roof(basis: Basis, origin: Vector3, top_y: float, w: float, d: float, wall: Color, roof: Color) -> void:
	var half_w: float = w * 0.5 + 0.45
	var half_l: float = d * 0.5 + 0.38
	var rise: float = 1.55 + w * 0.06
	var ridge_y: float = top_y + rise
	var eave_y: float = top_y - 0.06
	var ridge_a: Vector3 = origin + basis * Vector3(0.0, ridge_y, -half_l)
	var ridge_b: Vector3 = origin + basis * Vector3(0.0, ridge_y, half_l)
	var er0: Vector3 = origin + basis * Vector3(half_w, eave_y, -half_l)
	var er1: Vector3 = origin + basis * Vector3(half_w, eave_y, half_l)
	var el0: Vector3 = origin + basis * Vector3(-half_w, eave_y, -half_l)
	var el1: Vector3 = origin + basis * Vector3(-half_w, eave_y, half_l)
	MeshMerge.quad(st, er0, er1, ridge_b, ridge_a, basis * Vector3(0.45, 1.0, 0.0), roof.lightened(0.05))
	MeshMerge.quad(st, el0, ridge_a, ridge_b, el1, basis * Vector3(-0.45, 1.0, 0.0), roof.darkened(0.05))
	var front_l: Vector3 = origin + basis * Vector3(-w * 0.5, top_y - 0.02, -d * 0.5)
	var front_r: Vector3 = origin + basis * Vector3(w * 0.5, top_y - 0.02, -d * 0.5)
	var front_top: Vector3 = origin + basis * Vector3(0.0, ridge_y - 0.04, -d * 0.5)
	MeshMerge.triangle(st, front_l, front_r, front_top, basis * Vector3(0.0, 0.0, -1.0), wall)
	var back_l: Vector3 = origin + basis * Vector3(-w * 0.5, top_y - 0.02, d * 0.5)
	var back_r: Vector3 = origin + basis * Vector3(w * 0.5, top_y - 0.02, d * 0.5)
	var back_top: Vector3 = origin + basis * Vector3(0.0, ridge_y - 0.04, d * 0.5)
	MeshMerge.triangle(st, back_l, back_r, back_top, basis * Vector3(0.0, 0.0, 1.0), wall)


func _build_barn() -> void:
	var x: float = 146.0
	var z: float = 152.0
	var ground: Vector3 = Vector3(x, world.terrain_height(x, z), z)
	var yaw: float = atan2(-1.0, -0.45)
	var basis: Basis = Basis(Vector3.UP, yaw)
	var w: float = 10.5
	var h: float = 4.8
	var d: float = 7.6
	MeshMerge.box(st, Vector3(w + 0.5, 0.6, d + 0.5), _local(basis, ground, Vector3(0.0, 0.2, 0.0)), Color("8f8a7d"))
	MeshMerge.box(st, Vector3(w, h, d), _local(basis, ground, Vector3(0.0, 0.45 + h * 0.5, 0.0)), Color("9c4a3a"))
	MeshMerge.box(st, Vector3(3.4, 3.2, 0.14), _local(basis, ground, Vector3(0.0, 0.45 + 1.6, d * 0.5 + 0.05)), Color("7f382c"))
	MeshMerge.box(st, Vector3(0.18, 3.2, 0.1), _local(basis, ground, Vector3(0.0, 0.45 + 1.6, d * 0.5 + 0.12)), TRIM)
	MeshMerge.box(st, Vector3(3.6, 0.18, 0.1), _local(basis, ground, Vector3(0.0, 0.45 + 1.55, d * 0.5 + 0.12)), TRIM)
	var top_y: float = 0.45 + h
	_roof(basis, ground, top_y, w, d, Color("9c4a3a"), Color("4a4f52"))
	_add_box_collider(Transform3D(basis, ground + basis * Vector3(0.0, (top_y + 2.6) * 0.5, 0.0)), Vector3(w + 0.2, top_y + 2.6, d + 0.2))
	# Silo beside the barn.
	var silo_offset: Vector3 = basis * Vector3(w * 0.5 + 3.2, 0.0, -1.2)
	var silo: Vector3 = ground + silo_offset
	MeshMerge.cylinder(st, 1.9, 1.9, 8.4, 10, Transform3D(Basis.IDENTITY, silo + Vector3(0.0, 4.2, 0.0)), Color("d8d0bc"))
	MeshMerge.cylinder(st, 0.25, 2.0, 1.6, 10, Transform3D(Basis.IDENTITY, silo + Vector3(0.0, 9.2, 0.0)), Color("7f7b74"))
	for ring_y: float in [2.4, 5.0, 7.4]:
		MeshMerge.cylinder(st, 1.96, 1.96, 0.18, 10, Transform3D(Basis.IDENTITY, silo + Vector3(0.0, ring_y, 0.0)), Color("a9a18d"))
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
		MeshMerge.box(st, Vector3(0.14, 1.15, 0.14), Transform3D(Basis.IDENTITY, p + Vector3(0.0, 0.57, 0.0)), WOOD)
		if i > 0:
			for rail_height: float in [0.46, 0.86]:
				var a3: Vector3 = prev + Vector3(0.0, rail_height, 0.0)
				var b3: Vector3 = p + Vector3(0.0, rail_height, 0.0)
				var dir: Vector3 = b3 - a3
				var basis: Basis = Basis.looking_at(dir.normalized(), Vector3.UP)
				MeshMerge.box(st, Vector3(0.07, 0.13, dir.length()), Transform3D(basis, (a3 + b3) * 0.5), Color("8a6c4e"))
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
	MeshMerge.box(st, Vector3(0.14, 2.7, 0.14), Transform3D(Basis.IDENTITY, ground + Vector3(0.0, 1.35, 0.0)), WOOD_DARK)
	MeshMerge.box(st, Vector3(2.25, 0.66, 0.09), Transform3D(basis, ground + Vector3(0.0, 2.32, 0.0)), Color("e9dcc0"))
	MeshMerge.box(st, Vector3(2.35, 0.76, 0.06), Transform3D(basis, ground + basis * Vector3(0.0, 2.32, -0.07)), WOOD_DARK)
	var label: Label3D = Label3D.new()
	label.text = text_value
	label.font_size = 64
	label.pixel_size = 0.0042
	label.modulate = Color("3e3327")
	label.outline_size = 0
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.double_sided = true
	label.position = ground + basis * Vector3(0.0, 2.32, 0.065)
	label.rotation.y = yaw
	add_child(label)


func _build_pad() -> void:
	var gy: float = world.terrain_height(pad_center.x, pad_center.y)
	var top: float = gy + 0.14
	var rx: float = 14.5
	var rz: float = 10.5
	var c: Vector3 = Vector3(pad_center.x, top, pad_center.y)
	var color: Color = Color("454a52")
	var corners: Array[Vector3] = [
		c + Vector3(-rx, 0.0, -rz), c + Vector3(rx, 0.0, -rz), c + Vector3(rx, 0.0, rz), c + Vector3(-rx, 0.0, rz),
	]
	MeshMerge.quad(st, corners[0], corners[1], corners[2], corners[3], Vector3.UP, color)
	for i: int in range(4):
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		var a_dn: Vector3 = a - Vector3(0.0, 1.8, 0.0)
		var b_dn: Vector3 = b - Vector3(0.0, 1.8, 0.0)
		var hint: Vector3 = ((a + b) * 0.5 - c).normalized() + Vector3.UP * 0.2
		MeshMerge.quad(st, a, b, b_dn, a_dn, hint, Color("5b5e63"))
	_add_box_collider(Transform3D(Basis.IDENTITY, c - Vector3(0.0, 0.9, 0.0)), Vector3(rx * 2.0, 1.8, rz * 2.0))
	# Paint a simple ring marking on the pad.
	for i: int in range(16):
		var a0: float = TAU * float(i) / 16.0
		var a1: float = TAU * float(i + 1) / 16.0
		var radius: float = 5.6
		var inner: float = 5.2
		var p0: Vector3 = c + Vector3(cos(a0) * inner, 0.03, sin(a0) * inner)
		var p1: Vector3 = c + Vector3(cos(a0) * radius, 0.03, sin(a0) * radius)
		var p2: Vector3 = c + Vector3(cos(a1) * radius, 0.03, sin(a1) * radius)
		var p3: Vector3 = c + Vector3(cos(a1) * inner, 0.03, sin(a1) * inner)
		MeshMerge.quad(st, p0, p1, p2, p3, Vector3.UP, Color("efe6cf"))


func _build_windmill() -> void:
	var x: float = -174.0
	var z: float = -130.0
	var ground: Vector3 = Vector3(x, world.terrain_height(x, z), z)
	var tower_st: SurfaceTool = SurfaceTool.new()
	tower_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	MeshMerge.cylinder(tower_st, 1.15, 2.25, 9.4, 9, Transform3D(Basis.IDENTITY, ground + Vector3(0.0, 4.7, 0.0)), Color("efe3c8"))
	MeshMerge.cylinder(tower_st, 0.2, 1.75, 1.9, 9, Transform3D(Basis.IDENTITY, ground + Vector3(0.0, 10.35, 0.0)), Color("b5533c"))
	MeshMerge.box(tower_st, Vector3(1.15, 2.0, 0.12), Transform3D(Basis.IDENTITY, ground + Vector3(0.0, 1.2, 2.1)), Color("7a5233"))
	var tower_mesh: ArrayMesh = MeshMerge.finish(tower_st, material)
	var tower: MeshInstance3D = MeshInstance3D.new()
	tower.name = "WindmillTower"
	tower.mesh = tower_mesh
	add_child(tower)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var cylinder: CylinderShape3D = CylinderShape3D.new()
	cylinder.radius = 2.35
	cylinder.height = 10.5
	shape.shape = cylinder
	shape.position = ground + Vector3(0.0, 5.25, 0.0)
	colliders.add_child(shape)
	# Rotor facing the valley.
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
		var basis: Basis = Basis(Vector3.BACK, angle)
		var arm: Vector3 = basis * Vector3(0.0, 2.5, 0.0)
		MeshMerge.box(blade_st, Vector3(0.5, 5.0, 0.1), Transform3D(basis, arm), Color("f3ead6"))
		MeshMerge.box(blade_st, Vector3(0.9, 1.5, 0.1), Transform3D(basis, basis * Vector3(0.28, 3.9, 0.0)), Color("b5533c"))
	MeshMerge.cylinder(blade_st, 0.34, 0.34, 0.5, 8, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90.0)), Vector3.ZERO), Color("6b6255"))
	var blade_mesh: ArrayMesh = MeshMerge.finish(blade_st, material)
	var blade_instance: MeshInstance3D = MeshInstance3D.new()
	blade_instance.mesh = blade_mesh
	blades.add_child(blade_instance)


func _process(delta: float) -> void:
	if blades != null and is_instance_valid(blades):
		blades.rotate_object_local(Vector3.BACK, delta * 0.45)


func _add_box_collider(xform: Transform3D, size_value: Vector3) -> void:
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size_value
	shape.shape = box
	shape.transform = xform
	colliders.add_child(shape)
