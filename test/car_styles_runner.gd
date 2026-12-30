extends Node3D
## Headless sweep over every car style: style-id helpers, build time, required
## part nodes, lamp/wheel/glass wiring, paint swap and draw-surface budget.
## Prints CAR_STYLES_FAILURES=N and exits non-zero when any assertion fails.

const BUILD_BUDGET_MS: float = 60.0
## The kit bodies draw fewer surfaces than the old procedural shells (31-36),
## so the sweep locks the improvement in at 30.
const SURFACE_BUDGET: int = 30
const REQUIRED_PARTS: Array[String] = [
	"Body", "Glass", "Interior",
	"HeadlightL", "HeadlightR", "TailLightL", "TailLightR",
	"Wheel0", "Wheel1", "Wheel2", "Wheel3",
]

var failures: int = 0


func _ready() -> void:
	await _run()
	print("CAR_STYLES_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _run() -> void:
	_check("styles_order", CarModel.STYLES == ["coupe", "pickup", "hatch", "van"] and CarModel.STYLES.size() == CarModel.STYLE_LABELS.size() and CarModel.STYLES.size() == CarModel.BodyStyle.size(), "styles=%s" % str(CarModel.STYLES))
	for style: int in range(CarModel.STYLES.size()):
		var id: String = CarModel.STYLES[style]
		_check("%s_id_roundtrip" % id, CarModel.style_from_id(id) == style and CarModel.style_label(style) == CarModel.STYLE_LABELS[style], "index=%d label=%s" % [style, CarModel.style_label(style)])
		var model: CarModel = CarModel.new()
		model.body_style = style
		add_child(model)
		await get_tree().process_frame
		var started: int = Time.get_ticks_usec()
		model.set_paint_color(Color("7f9a44"))
		var cold_ms: float = float(Time.get_ticks_usec() - started) / 1000.0
		started = Time.get_ticks_usec()
		model.set_paint_color(Color("e0653f"))
		var warm_ms: float = float(Time.get_ticks_usec() - started) / 1000.0
		var parts_ok: bool = true
		for part: String in REQUIRED_PARTS:
			if model.get_node_or_null(part) == null:
				parts_ok = false
		var surfaces: int = 0
		for node: Node in model.find_children("*", "MeshInstance3D", true, false):
			var instance: MeshInstance3D = node as MeshInstance3D
			if instance.mesh != null:
				surfaces += instance.mesh.get_surface_count()
		_check("%s_parts" % id, parts_ok, "parts=%s" % str(parts_ok))
		_check("%s_surfaces" % id, surfaces > 12 and surfaces <= SURFACE_BUDGET, "surfaces=%d budget=%d" % [surfaces, SURFACE_BUDGET])
		_check("%s_build_time" % id, cold_ms < BUILD_BUDGET_MS and warm_ms < BUILD_BUDGET_MS, "first=%.1fms warm=%.1fms budget=%.0fms" % [cold_ms, warm_ms, BUILD_BUDGET_MS])
		_check_lamps(id, model)
		_check_wheels(id, model)
		_check_cabin(id, model)
		_check_paint(id, model)
		model.queue_free()
		await get_tree().process_frame


func _mesh_node(model: CarModel, path: String) -> MeshInstance3D:
	var node: Node = model.get_node_or_null(path)
	if node is MeshInstance3D:
		return node as MeshInstance3D
	return null


## Four named lenses: headlights up front, tail lights at the back, both sides
## symmetric and emissive so set_lights() / set_brake_lights() can drive them.
func _check_lamps(id: String, model: CarModel) -> void:
	var head_l: MeshInstance3D = _mesh_node(model, "HeadlightL")
	var head_r: MeshInstance3D = _mesh_node(model, "HeadlightR")
	var tail_l: MeshInstance3D = _mesh_node(model, "TailLightL")
	var tail_r: MeshInstance3D = _mesh_node(model, "TailLightR")
	var lenses: Array[MeshInstance3D] = [head_l, head_r, tail_l, tail_r]
	var glowing: bool = true
	for lens: MeshInstance3D in lenses:
		if lens == null or lens.mesh == null or lens.mesh.get_surface_count() == 0:
			glowing = false
			continue
		var material: StandardMaterial3D = lens.mesh.surface_get_material(0) as StandardMaterial3D
		if material == null or not material.emission_enabled:
			glowing = false
	var placed: bool = head_l != null and head_r != null and tail_l != null and tail_r != null \
		and head_l.position.x < -0.3 and head_r.position.x > 0.3 and head_l.position.z < -1.5 and head_r.position.z < -1.5 \
		and tail_l.position.x < -0.3 and tail_r.position.x > 0.3 and tail_l.position.z > 1.5 and tail_r.position.z > 1.5
	_check("%s_lamps" % id, glowing and placed, "placed=%s emissive=%s" % [str(placed), str(glowing)])


## Four mounted wheels sharing the kit rim mesh: right diameter for the physics
## radius and a spinner child for the roll animation.
func _check_wheels(id: String, model: CarModel) -> void:
	var mounted: int = 0
	var radius_ok: bool = true
	for i: int in range(4):
		var root: Node3D = model.get_node_or_null("Wheel%d" % i) as Node3D
		var spin: Node3D = root.get_node_or_null("Spin") as Node3D if root != null else null
		var tire: MeshInstance3D = spin.get_node_or_null("Wheel") as MeshInstance3D if spin != null else null
		if tire == null or tire.mesh == null or tire.mesh.get_surface_count() < 2:
			continue
		var side: float = signf(CarModel.WHEEL_MOUNTS[i].x)
		if absf(root.position.x - CarModel.WHEEL_MOUNTS[i].x) > 0.001 or root.position.x * side < 0.0:
			radius_ok = false
		if absf(tire.mesh.get_aabb().size.y * 0.5 - CarModel.WHEEL_RADIUS) > 0.01:
			radius_ok = false
		mounted += 1
	_check("%s_wheels" % id, mounted == 4 and radius_ok, "mounted=%d radius_ok=%s" % [mounted, str(radius_ok)])


## Tinted alpha glass over a cabin volume, so the interior reads through the
## windows like the procedural shells did.
func _check_cabin(id: String, model: CarModel) -> void:
	var glass: MeshInstance3D = _mesh_node(model, "Glass")
	var interior: MeshInstance3D = _mesh_node(model, "Interior")
	var alpha: bool = false
	if glass != null and glass.mesh != null and glass.mesh.get_surface_count() > 0:
		var material: StandardMaterial3D = glass.mesh.surface_get_material(0) as StandardMaterial3D
		alpha = material != null and material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and material.albedo_color.a < 0.9
	var cabin: bool = false
	if interior != null and interior.mesh != null:
		var box: AABB = interior.mesh.get_aabb()
		cabin = box.size.x > 1.0 and box.size.z > 1.0 and box.size.y > 0.35
	_check("%s_glass_interior" % id, alpha and cabin, "glass_alpha=%s interior=%s" % [str(alpha), str(cabin)])


## set_paint_color() rebuilds the body and re-tints surface 0, the kit paint
## batch, without touching any other material.
func _check_paint(id: String, model: CarModel) -> void:
	var probe: Color = Color("3f7f86")
	model.set_paint_color(probe)
	var body: MeshInstance3D = _mesh_node(model, "Body")
	var material: StandardMaterial3D = null
	if body != null and body.mesh != null and body.mesh.get_surface_count() > 0:
		material = body.mesh.surface_get_material(0) as StandardMaterial3D
	var swapped: bool = material != null and material.resource_name == "paint" and material.albedo_color.is_equal_approx(probe)
	_check("%s_paint_swap" % id, swapped, "albedo=%s" % (material.albedo_color.to_html(false) if material != null else "none"))
