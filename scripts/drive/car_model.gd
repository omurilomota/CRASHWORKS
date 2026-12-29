class_name CarModel
extends Node3D
## Low-poly compact coupe built from shared procedural meshes.
## Origin sits at axle-mount height: the ground is 0.64 m below the root.

const MeshKit = preload("res://scripts/art/mesh_kit.gd")
const WHEEL_MOUNTS: Array[Vector3] = [
	Vector3(0.80, 0.0, -1.34),
	Vector3(-0.80, 0.0, -1.34),
	Vector3(0.80, 0.0, 1.36),
	Vector3(-0.80, 0.0, 1.36),
]
const REST_LENGTH: float = 0.30
const WHEEL_RADIUS: float = 0.34
const WHEEL_WIDTH: float = 0.24

@export var paint_color: Color = Color("e0653f")
@export var roof_color: Color = Color("f2e5cb")

var _wheel_roots: Array[Node3D] = []
var _wheel_spinners: Array[Node3D] = []
var _built: bool = false


func _ready() -> void:
	build()


func build() -> void:
	if _built:
		return
	_built = true
	var paint: StandardMaterial3D = _mat(paint_color, 0.25, 0.42)
	var roof: StandardMaterial3D = _mat(roof_color, 0.1, 0.55)
	var trim: StandardMaterial3D = _mat(Color("24282d"), 0.1, 0.8)
	var glass: StandardMaterial3D = _mat(Color("1c313d"), 0.55, 0.12)
	var chrome: StandardMaterial3D = _mat(Color("d7d3c8"), 0.85, 0.25)
	var rubber: StandardMaterial3D = _mat(Color("141619"), 0.0, 0.92)
	var rim: StandardMaterial3D = _mat(Color("d9d2c0"), 0.6, 0.35)
	var head: StandardMaterial3D = _mat(Color("fff1c9"), 0.0, 0.3, 1.1)
	var tail: StandardMaterial3D = _mat(Color("d8392f"), 0.0, 0.3, 0.9)
	var plate: StandardMaterial3D = _mat(Color("ece4d0"), 0.1, 0.6)

	# Body shell.
	_part(bevel(Vector3(1.70, 0.50, 3.80), 0.13, paint), Vector3(0.0, -0.10, 0.0))
	_part(bevel(Vector3(1.60, 0.20, 3.30), 0.09, paint), Vector3(0.0, 0.16, 0.02))
	var hood: MeshInstance3D = _part(bevel(Vector3(1.48, 0.12, 1.02), 0.06, paint), Vector3(0.0, 0.25, -1.30))
	hood.rotation.x = deg_to_rad(-3.0)
	var trunk: MeshInstance3D = _part(bevel(Vector3(1.48, 0.12, 0.68), 0.06, paint), Vector3(0.0, 0.25, 1.48))
	trunk.rotation.x = deg_to_rad(2.5)

	# Greenhouse: a trapezoid prism with sloped windows.
	_cabin(paint)
	_part(bevel(Vector3(1.21, 0.10, 1.19), 0.045, roof), Vector3(0.0, 0.815, 0.24))
	_glass_panels(glass)

	# Bumpers, sills and trim.
	_part(bevel(Vector3(1.80, 0.19, 0.22), 0.06, roof), Vector3(0.0, -0.23, -1.91))
	_part(bevel(Vector3(1.80, 0.19, 0.22), 0.06, roof), Vector3(0.0, -0.23, 1.91))
	_part(bevel(Vector3(1.74, 0.08, 1.60), 0.03, trim), Vector3(0.0, -0.37, 0.0))
	for side: float in [-1.0, 1.0]:
		var arch_front: MeshInstance3D = _part(bevel(Vector3(0.07, 0.20, 0.84), 0.03, trim), Vector3(side * 0.845, -0.27, -1.34))
		arch_front.name = "ArchFront"
		_part(bevel(Vector3(0.07, 0.20, 0.84), 0.03, trim), Vector3(side * 0.845, -0.27, 1.36))
		_part(bevel(Vector3(0.13, 0.08, 0.09), 0.025, trim), Vector3(side * 0.87, 0.40, -0.62))
		_part(bevel(Vector3(0.02, 0.035, 0.16), 0.008, chrome), Vector3(side * 0.862, 0.12, 0.34))

	# Front face.
	_part(bevel(Vector3(0.90, 0.17, 0.06), 0.02, trim), Vector3(0.0, 0.02, -1.90))
	_part(bevel(Vector3(0.16, 0.07, 0.025), 0.01, chrome), Vector3(0.0, 0.04, -1.935))
	for side: float in [-1.0, 1.0]:
		var lamp: MeshInstance3D = _part(_disc(0.11, 0.05), Vector3(side * 0.58, 0.13, -1.90))
		lamp.material_override = head
		lamp.rotation.x = deg_to_rad(90.0)
		var tail_lamp: MeshInstance3D = _part(bevel(Vector3(0.27, 0.12, 0.05), 0.02, tail), Vector3(side * 0.58, 0.13, 1.895))
		tail_lamp.name = "TailLamp"
	# Rear plate and exhaust.
	_part(bevel(Vector3(0.44, 0.11, 0.025), 0.008, plate), Vector3(0.0, -0.24, 2.03))
	_part(bevel(Vector3(0.44, 0.11, 0.025), 0.008, plate), Vector3(0.0, -0.24, -2.03))
	var pipe: MeshInstance3D = _part(_disc(0.045, 0.22), Vector3(0.44, -0.37, 1.90))
	pipe.material_override = trim
	pipe.rotation.x = deg_to_rad(90.0)

	for i: int in range(4):
		_wheel_roots.append(_build_wheel(i, rubber, rim, chrome))


func _mat(color: Color, metallic: float, roughness: float, emission: float = 0.0) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	if emission > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission
	return material


func bevel(size_value: Vector3, bevel_value: float, material: Material) -> ArrayMesh:
	return MeshKit.bevel_box(size_value, bevel_value, material)


func _disc(radius: float, height: float) -> CylinderMesh:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 14
	mesh.rings = 1
	return mesh


func _part(mesh: Mesh, at: Vector3, material: Material = null) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	if material != null:
		instance.material_override = material
	add_child(instance)
	return instance


func _cabin(paint: Material) -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(paint)
	var b_half := Vector2(0.73, 0.95)
	var t_half := Vector2(0.60, 0.59)
	var y0: float = 0.22
	var y1: float = 0.80
	var top_shift: float = 0.12
	var bottom: Array[Vector3] = [
		Vector3(-b_half.x, y0, 0.12 - b_half.y),
		Vector3(b_half.x, y0, 0.12 - b_half.y),
		Vector3(b_half.x, y0, 0.12 + b_half.y),
		Vector3(-b_half.x, y0, 0.12 + b_half.y),
	]
	var top: Array[Vector3] = [
		Vector3(-t_half.x, y1, 0.12 + top_shift - t_half.y),
		Vector3(t_half.x, y1, 0.12 + top_shift - t_half.y),
		Vector3(t_half.x, y1, 0.12 + top_shift + t_half.y),
		Vector3(-t_half.x, y1, 0.12 + top_shift + t_half.y),
	]
	var center := Vector3(0.0, (y0 + y1) * 0.5, 0.12 + top_shift * 0.5)
	_quad(st, bottom[0], bottom[1], bottom[2], bottom[3], center)
	_quad(st, top[0], top[1], top[2], top[3], center)
	for i: int in range(4):
		var j: int = (i + 1) % 4
		_quad(st, bottom[i], bottom[j], top[j], top[i], center)
	var mesh: ArrayMesh = st.commit()
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.name = "Cabin"
	add_child(instance)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, center: Vector3) -> void:
	var points: Array[Vector3] = [a, b, c, d]
	var normal: Vector3 = (b - a).cross(c - a)
	if normal.dot(a - center) < 0.0:
		points = [a, d, c, b]
		normal = (points[1] - points[0]).cross(points[2] - points[0])
	normal = normal.normalized()
	# Clockwise winding is front-facing in Godot.
	for index: int in [0, 2, 1, 0, 3, 2]:
		st.set_normal(normal)
		st.add_vertex(points[index])


func _glass_panels(glass: Material) -> void:
	var windshield: MeshInstance3D = _part(bevel(Vector3(1.26, 0.68, 0.04), 0.012, glass), Vector3(0.0, 0.53, -0.625))
	windshield.rotation.x = deg_to_rad(39.5)
	var rear_glass: MeshInstance3D = _part(bevel(Vector3(1.24, 0.58, 0.035), 0.012, glass), Vector3(0.0, 0.515, 0.985))
	rear_glass.rotation.x = deg_to_rad(-22.0)
	for side: float in [-1.0, 1.0]:
		var front_side: MeshInstance3D = _part(bevel(Vector3(0.035, 0.36, 0.64), 0.012, glass), Vector3(side * 0.675, 0.525, -0.33))
		front_side.rotation.z = deg_to_rad(12.5) * side
		var rear_side: MeshInstance3D = _part(bevel(Vector3(0.035, 0.36, 0.62), 0.012, glass), Vector3(side * 0.675, 0.525, 0.44))
		rear_side.rotation.z = deg_to_rad(12.5) * side


func _build_wheel(index: int, rubber: Material, rim: Material, chrome: Material) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Wheel%d" % index
	root.position = WHEEL_MOUNTS[index] - Vector3(0.0, REST_LENGTH, 0.0)
	add_child(root)
	var spinner: Node3D = Node3D.new()
	spinner.name = "Spin"
	root.add_child(spinner)
	var tire: MeshInstance3D = MeshInstance3D.new()
	tire.name = "Tire"
	var tire_mesh: CylinderMesh = CylinderMesh.new()
	tire_mesh.top_radius = WHEEL_RADIUS
	tire_mesh.bottom_radius = WHEEL_RADIUS
	tire_mesh.height = WHEEL_WIDTH
	tire_mesh.radial_segments = 18
	tire_mesh.rings = 1
	tire.mesh = tire_mesh
	tire.material_override = rubber
	tire.rotation.z = deg_to_rad(90.0)
	spinner.add_child(tire)
	var rim_mesh_instance: MeshInstance3D = MeshInstance3D.new()
	rim_mesh_instance.name = "Rim"
	var rim_cylinder: CylinderMesh = _disc(WHEEL_RADIUS * 0.62, WHEEL_WIDTH + 0.015)
	rim_mesh_instance.mesh = rim_cylinder
	rim_mesh_instance.material_override = rim
	rim_mesh_instance.rotation.z = deg_to_rad(90.0)
	spinner.add_child(rim_mesh_instance)
	for spoke_index: int in range(5):
		var angle: float = TAU * float(spoke_index) / 5.0
		var spoke: MeshInstance3D = MeshInstance3D.new()
		var spoke_mesh: BoxMesh = BoxMesh.new()
		spoke_mesh.size = Vector3(WHEEL_WIDTH + 0.03, 0.19, 0.055)
		spoke.mesh = spoke_mesh
		spoke.material_override = chrome
		spoke.position = Vector3(0.0, cos(angle) * 0.10, sin(angle) * 0.10)
		spoke.rotation.x = angle
		spinner.add_child(spoke)
	var cap: MeshInstance3D = MeshInstance3D.new()
	cap.name = "Cap"
	cap.mesh = _disc(0.055, WHEEL_WIDTH + 0.05)
	cap.material_override = chrome
	cap.rotation.z = deg_to_rad(90.0)
	spinner.add_child(cap)
	_wheel_spinners.append(spinner)
	return root


func apply_wheels(steer_angle: float, rolls: PackedFloat32Array, grounded: Array[bool], compression: PackedFloat32Array) -> void:
	for i: int in range(_wheel_roots.size()):
		var comp: float = compression[i] if i < compression.size() else 0.0
		if not grounded[i]:
			comp = 0.0
		var drop: float = REST_LENGTH * (1.0 - comp)
		_wheel_roots[i].position = WHEEL_MOUNTS[i] - Vector3(0.0, drop, 0.0)
		_wheel_roots[i].rotation.y = steer_angle if i < 2 else 0.0
		_wheel_spinners[i].rotation.x = rolls[i] if i < rolls.size() else 0.0
