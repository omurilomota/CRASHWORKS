extends Node3D
## Headless checks for the procedural car bodies (coupe, pickup, hatch and van):
## named parts, mesh sanity, footprint, paint/body switching, interior volume,
## surface counts, wheels and lamp toggles.
## Prints CAR_MODEL_FAILURES=N and exits non-zero when any assertion fails.

const CarScene: PackedScene = preload("res://scenes/car.tscn")
const REQUIRED_PARTS: Array[String] = [
	"Body", "Glass", "Interior",
	"HeadlightL", "HeadlightR", "TailLightL", "TailLightR",
	"Wheel0", "Wheel1", "Wheel2", "Wheel3",
]
## Roof height above the axle mounts per kit shell: the coupe and hatch are
## low sports bodies, the pickup and van carry their roofs higher.
const TOP_RANGE: Dictionary = {
	"coupe": Vector2(0.60, 0.95),
	"pickup": Vector2(0.80, 1.20),
	"hatch": Vector2(0.70, 1.00),
	"van": Vector2(0.90, 1.05),
}

var failures: int = 0
var car: DriveCar
var model: CarModel


func _ready() -> void:
	_build_ground()
	car = CarScene.instantiate() as DriveCar
	add_child(car)
	model = car.get_node("Model") as CarModel
	car.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.9, 0.0)))
	await get_tree().physics_frame
	await _wait(1.0)
	await _run()
	print("CAR_MODEL_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _build_ground() -> void:
	var ground: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(60.0, 1.0, 60.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position = Vector3(0.0, -0.5, 0.0)
	add_child(ground)


func _wait(seconds: float) -> void:
	var frames: int = int(round(seconds * Engine.physics_ticks_per_second))
	for i: int in range(frames):
		await get_tree().physics_frame


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _run() -> void:
	_check("styles_list", CarModel.STYLES == ["coupe", "pickup", "hatch", "van"] and CarModel.STYLES.size() == CarModel.BodyStyle.size(), "styles=%s" % str(CarModel.STYLES))
	_check("style_id_lookup", CarModel.style_from_id("hatch") == CarModel.BodyStyle.HATCH and CarModel.style_from_id("van") == CarModel.BodyStyle.VAN and CarModel.style_from_id("bogus") == CarModel.BodyStyle.COUPE, "lookup=%d,%d" % [CarModel.style_from_id("hatch"), CarModel.style_from_id("van")])
	_check("style_labels", CarModel.style_label(CarModel.BodyStyle.HATCH) == "Hatch" and CarModel.style_label(CarModel.BodyStyle.VAN) == "Van", "labels=%s/%s" % [CarModel.style_label(CarModel.BodyStyle.HATCH), CarModel.style_label(CarModel.BodyStyle.VAN)])
	await _check_body("coupe", 0)
	_interior_volume("coupe")
	_check_draw_surfaces("coupe", 30)
	var coupe_bounds: AABB = _body_bounds()
	# Lights: independent headlight / tail / brake toggles on the shared lenses.
	var head: MeshInstance3D = model.get_node("HeadlightL") as MeshInstance3D
	var tail: MeshInstance3D = model.get_node("TailLightR") as MeshInstance3D
	var head_mat: StandardMaterial3D = head.mesh.surface_get_material(0) as StandardMaterial3D
	var tail_mat: StandardMaterial3D = tail.mesh.surface_get_material(0) as StandardMaterial3D
	var head_off: float = head_mat.emission_energy_multiplier
	var tail_off: float = tail_mat.emission_energy_multiplier
	model.set_lights(true)
	var head_on: float = head_mat.emission_energy_multiplier
	var tail_on: float = tail_mat.emission_energy_multiplier
	model.set_brake_lights(true)
	var tail_brake: float = tail_mat.emission_energy_multiplier
	_check("lights_headlight_on", head_on > head_off + 0.5, "off=%.2f on=%.2f" % [head_off, head_on])
	_check("lights_tail_on", tail_on > tail_off + 0.3, "off=%.2f on=%.2f" % [tail_off, tail_on])
	_check("lights_tail_brake", tail_brake > tail_on + 0.3, "on=%.2f brake=%.2f" % [tail_on, tail_brake])
	model.set_brake_lights(false)
	model.set_lights(false)
	_check("lights_off_again", is_equal_approx(head_mat.emission_energy_multiplier, head_off) and is_equal_approx(tail_mat.emission_energy_multiplier, tail_off), "head=%.2f tail=%.2f" % [head_mat.emission_energy_multiplier, tail_mat.emission_energy_multiplier])

	# Wheels follow steering, compression and roll.
	var rolls: PackedFloat32Array = PackedFloat32Array([0.1, 0.2, 0.3, 0.4])
	model.apply_wheels(0.3, rolls, [true, true, true, true], PackedFloat32Array([0.5, 0.5, 0.5, 0.5]))
	var w0: Node3D = model.get_node("Wheel0") as Node3D
	var w1: Node3D = model.get_node("Wheel1") as Node3D
	_check("wheel_steer", absf(w0.rotation.y - 0.3) < 0.001 and absf(w1.rotation.y - 0.3) < 0.001, "yaw=%.2f" % w0.rotation.y)
	_check("wheel_compress", absf(w0.position.y - CarModel.WHEEL_MOUNTS[0].y + 0.15) < 0.01, "y=%.3f" % w0.position.y)
	var spin: Node3D = w0.get_node("Spin") as Node3D
	_check("wheel_roll", absf(spin.rotation.x - 0.1) < 0.001, "roll=%.2f" % spin.rotation.x)
	await _wait(0.2)

	# Second body: pickup rebuilds cleanly and keeps the wheel plant.
	model.set_body_style(CarModel.BodyStyle.PICKUP)
	await _wait(0.4)
	_check("pickup_style_set", model.body_style == CarModel.BodyStyle.PICKUP, "style=%d" % model.body_style)
	_check("pickup_spare", model.get_node_or_null("SpareTire") != null, "spare=%s" % str(model.get_node_or_null("SpareTire") != null))
	await _check_body("pickup", 1)
	_interior_volume("pickup")
	_check_draw_surfaces("pickup", 30)
	_check("pickup_grounded", car.grounded_count == 4, "grounded=%d" % car.grounded_count)

	# Hatch: shorter tail than the pickup, no spare, steep tailgate keeps the lamps by the glass.
	var pickup_bounds: AABB = _body_bounds()
	model.set_body_style(CarModel.BodyStyle.HATCH)
	await _wait(0.4)
	_check("hatch_style_set", model.body_style == CarModel.BodyStyle.HATCH, "style=%d" % model.body_style)
	_check("hatch_no_spare", model.get_node_or_null("SpareTire") == null, "spare=%s" % str(model.get_node_or_null("SpareTire") != null))
	await _check_body("hatch", 2)
	_interior_volume("hatch")
	_check_draw_surfaces("hatch", 30)
	var hatch_bounds: AABB = _body_bounds()
	_check("hatch_short_tail", hatch_bounds.size.z < pickup_bounds.size.z - 0.02, "hatch_len=%.2f pickup_len=%.2f" % [hatch_bounds.size.z, pickup_bounds.size.z])
	_check_paint_swap("hatch", Color("d8a03a"))
	_check("hatch_grounded", car.grounded_count == 4, "grounded=%d" % car.grounded_count)

	# Van: taller boxy body, roof rack, no spare; switch by string id.
	model.set_body_style_id("van")
	await _wait(0.4)
	_check("van_style_set", model.body_style == CarModel.BodyStyle.VAN, "style=%d" % model.body_style)
	_check("van_no_spare", model.get_node_or_null("SpareTire") == null, "spare=%s" % str(model.get_node_or_null("SpareTire") != null))
	await _check_body("van", 3)
	_interior_volume("van")
	_check_draw_surfaces("van", 26)
	var van_bounds: AABB = _body_bounds()
	_check("van_taller_body", van_bounds.end.y > coupe_bounds.end.y + 0.05, "van_top=%.2f coupe_top=%.2f" % [van_bounds.end.y, coupe_bounds.end.y])
	_check_paint_swap("van", Color("3f5f86"))
	_check("van_grounded", car.grounded_count == 4, "grounded=%d" % car.grounded_count)
	# Kit shells dent too, and restore_parts() puts the skin back.
	var van_body: MeshInstance3D = model.get_node("Body") as MeshInstance3D
	var van_top: float = (van_body.transform * van_body.mesh.get_aabb()).end.y
	model.dent_at(model.to_global(Vector3(0.86, van_top * 0.55, 0.0)), 1.0)
	_check("van_dents", model.dented_surfaces() > 0, "dented=%d" % model.dented_surfaces())
	var hull: Array[Dictionary] = model.collision_hull()
	_check("van_hull_closed", hull.size() >= 2 and (hull[0]["size"] as Vector3).y > 0.3 and (hull[1]["size"] as Vector3).y > 0.12, "boxes=%d" % hull.size())
	model.restore_parts()
	_check("van_dent_repaired", model.dented_surfaces() == 0, "dented=%d" % model.dented_surfaces())

	model.set_body_style_id("coupe")
	model.set_paint_color(Color("3f7f86"))
	await _wait(0.2)
	var body: MeshInstance3D = model.get_node("Body") as MeshInstance3D
	var paint_mat: StandardMaterial3D = body.mesh.surface_get_material(0) as StandardMaterial3D
	_check("paint_swap", paint_mat.albedo_color.is_equal_approx(Color("3f7f86")), "albedo=%s" % paint_mat.albedo_color.to_html(false))
	_check("coupe_restored", model.get_node_or_null("SpareTire") == null, "spare=%s" % str(model.get_node_or_null("SpareTire") != null))


func _check_body(label: String, style: int) -> void:
	_check("%s_style" % label, model.body_style == style, "style=%d" % model.body_style)
	for part: String in REQUIRED_PARTS:
		var node: Node = model.get_node_or_null(part)
		_check("%s_part_%s" % [label, part], node is MeshInstance3D or node is Node3D, "found=%s" % str(node != null))
	var triangles: int = 0
	var vertices: int = 0
	var surfaces: int = 0
	var nan_found: bool = false
	var total_aabb: AABB = AABB()
	var first_box: bool = true
	for child: Node in model.get_children():
		if not (child is MeshInstance3D):
			continue
		var instance: MeshInstance3D = child as MeshInstance3D
		var mesh: ArrayMesh = instance.mesh as ArrayMesh
		if mesh == null:
			continue
		surfaces += mesh.get_surface_count()
		for s: int in range(mesh.get_surface_count()):
			var arrays: Array = mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			vertices += verts.size()
			triangles += verts.size() / 3
			for v: Vector3 in verts:
				if is_nan(v.x) or is_nan(v.y) or is_nan(v.z):
					nan_found = true
					break
			var box: AABB = mesh.get_aabb()
			if instance.transform.basis.determinant() != 0.0:
				box = instance.transform * box
			if first_box:
				total_aabb = box
				first_box = false
			else:
				total_aabb = total_aabb.merge(box)
	_check("%s_meshes_valid" % label, surfaces >= 8 and triangles > 2000, "surfaces=%d triangles=%d vertices=%d" % [surfaces, triangles, vertices])
	_check("%s_no_nan" % label, not nan_found, "nan=%s" % str(nan_found))
	var size: Vector3 = total_aabb.size
	var center: Vector3 = total_aabb.get_center()
	_check("%s_footprint_width" % label, center.x > -0.05 and center.x < 0.05 and size.x > 1.4 and size.x < 2.1, "size.x=%.2f center.x=%.3f" % [size.x, center.x])
	_check("%s_footprint_length" % label, size.z > 3.8 and size.z < 5.8 and absf(center.z) < 0.4, "size.z=%.2f center.z=%.3f" % [size.z, center.z])
	var top_range: Vector2 = TOP_RANGE.get(label, Vector2(0.8, 1.15)) as Vector2
	_check("%s_footprint_height" % label, total_aabb.position.y > -0.5 and total_aabb.position.y < -0.25 and total_aabb.end.y > top_range.x and total_aabb.end.y < top_range.y, "y=%.2f..%.2f range=%.2f..%.2f" % [total_aabb.position.y, total_aabb.end.y, top_range.x, top_range.y])
	var glass: MeshInstance3D = model.get_node("Glass") as MeshInstance3D
	var glass_mat: StandardMaterial3D = glass.mesh.surface_get_material(0) as StandardMaterial3D
	_check("%s_glass_alpha" % label, glass_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and glass_mat.albedo_color.a < 0.9, "alpha=%.2f" % glass_mat.albedo_color.a)
	var head: MeshInstance3D = model.get_node("HeadlightL") as MeshInstance3D
	var head_noded: Vector3 = head.position
	_check("%s_headlight_left_side" % label, head_noded.x < -0.3 and head_noded.z < -1.5, "pos=%s" % str(head_noded))
	var tail: MeshInstance3D = model.get_node("TailLightR") as MeshInstance3D
	_check("%s_taillight_right_side" % label, tail.position.x > 0.3 and tail.position.z > 1.5, "pos=%s" % str(tail.position))


func _body_bounds() -> AABB:
	var total: AABB = AABB()
	var first: bool = true
	for child: Node in model.get_children():
		if not (child is MeshInstance3D):
			continue
		var instance: MeshInstance3D = child as MeshInstance3D
		if instance.mesh == null:
			continue
		var box: AABB = instance.transform * instance.mesh.get_aabb()
		if first:
			total = box
			first = false
		else:
			total = total.merge(box)
	return total


func _interior_volume(label: String) -> void:
	var interior: MeshInstance3D = model.get_node_or_null("Interior") as MeshInstance3D
	var found: bool = interior != null and interior.mesh != null
	var size: Vector3 = interior.mesh.get_aabb().size if found else Vector3.ZERO
	var inside: bool = found and _body_bounds().grow(0.02).encloses(interior.mesh.get_aabb())
	_check("%s_interior_volume" % label, found and size.x > 1.0 and size.x < 1.6 and size.y > 0.35 and size.y < 0.85 and size.z > 1.0 and size.z < 2.6 and inside, "size=%s inside=%s" % [str(size), str(inside)])


func _check_draw_surfaces(label: String, budget: int) -> void:
	var surfaces: int = 0
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var instance: MeshInstance3D = node as MeshInstance3D
		if instance.mesh != null:
			surfaces += instance.mesh.get_surface_count()
	_check("%s_draw_surfaces" % label, surfaces > 12 and surfaces <= budget, "surfaces=%d budget=%d" % [surfaces, budget])


func _check_paint_swap(label: String, color: Color) -> void:
	model.set_paint_color(color)
	var body: MeshInstance3D = model.get_node("Body") as MeshInstance3D
	var paint_mat: StandardMaterial3D = body.mesh.surface_get_material(0) as StandardMaterial3D
	_check("%s_paint_swap" % label, paint_mat != null and paint_mat.albedo_color.is_equal_approx(color), "albedo=%s" % paint_mat.albedo_color.to_html(false))
