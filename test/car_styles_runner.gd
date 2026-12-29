extends Node3D
## Headless sweep over every procedural car style: style-id helpers, build
## time, required part nodes and draw-surface budget.
## Prints CAR_STYLES_FAILURES=N and exits non-zero when any assertion fails.

const BUILD_BUDGET_MS: float = 60.0
const SURFACE_BUDGET: int = 36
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
		model.queue_free()
		await get_tree().process_frame
