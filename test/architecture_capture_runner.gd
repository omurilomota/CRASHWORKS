extends Node
## Windowed architecture capture: frames the village, chapel/plaza, the
## culvert bridge, the dirt junctions, a curbed street and the trail
## guardrails. Usage:
##   godot --path . --resolution 1280x720 test/architecture_capture_runner.tscn -- --out=C:/tmp/arch_%d.png

var main: Node
var camera: Camera3D
var out_path: String = "user://architecture_%d.png"
var shot_index: int = 0


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_path = arg.substr(6)
	var scene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	main = scene.instantiate()
	add_child(main)
	await _frames(12)
	main.hud.dismiss_intro()
	main.camera_rig.set_process(false)
	camera = main.camera_rig.camera
	camera.current = true
	var world: DriveWorld = main.world as DriveWorld
	var net: RoadNetwork = world.network
	var up: Vector3 = Vector3.UP
	# 1. Village along the spawn curve.
	var s_a: Dictionary = net.sample_at(0, 0.012)
	var s_b: Dictionary = net.sample_at(0, 0.105)
	await _shot(s_a["pos"] + (s_a["tangent"] as Vector3) * -7.0 + up * 4.6, s_b["pos"] + up * 2.2)
	# 2. Solar house with side veranda and low wall.
	var s_c: Dictionary = net.sample_at(0, 0.030)
	await _shot(s_c["pos"] - (s_c["right"] as Vector3) * 2.6 + up * 2.6, s_c["pos"] + (s_c["right"] as Vector3) * 12.0 + up * 2.4)
	# 3. Sobrado with balcony.
	var s_d: Dictionary = net.sample_at(0, 0.135)
	await _shot(s_d["pos"] - (s_d["right"] as Vector3) * 2.2 + up * 3.4, s_d["pos"] + (s_d["right"] as Vector3) * 11.0 + up * 3.0)
	# 4. Chapel and plaza from the road.
	var s_e: Dictionary = net.sample_at(0, 0.112)
	var chapel_o: Vector3 = world.buildings._chapel["origin"] as Vector3
	await _shot(s_e["pos"] - (s_e["right"] as Vector3) * 3.0 + up * 5.6, chapel_o + up * 4.0)
	# 5. Culvert bridge from the stream side.
	var spec: Dictionary = net.stream_spec()
	var bc: Vector3 = spec["center"] as Vector3
	var bdir: Vector3 = spec["dir"] as Vector3
	var bnrm: Vector3 = spec["normal"] as Vector3
	await _shot(bc + bdir * 19.0 - bnrm * 9.5 + up * 6.8, bc + up * 0.2)
	# 6. Flared junction where the dirt trail leaves the loop.
	var tj: Dictionary = net.sample_at(1, 0.075)
	await _shot(tj["pos"] - (tj["tangent"] as Vector3) * 6.0 + up * 4.4, net.sample_at(1, 0.004)["pos"] + up * 0.6)
	# 7. Junction at the Lagoa end of the trail.
	var s_f: Dictionary = net.sample_at(0, 0.768)
	await _shot(s_f["pos"] - (s_f["tangent"] as Vector3) * 7.0 + up * 3.6, net.sample_at(0, 0.752)["pos"] + up * 0.5)
	# 8. Curbed street with edge lines, patches and delineator posts.
	var s_g: Dictionary = net.sample_at(0, 0.392)
	var s_h: Dictionary = net.sample_at(0, 0.422)
	await _shot(s_g["pos"] + (s_g["right"] as Vector3) * 1.4 + up * 1.85, s_h["pos"] + up * 0.6)
	# 9. Guardrails on the climbing dirt trail.
	var t_a: Dictionary = net.sample_at(1, 0.545)
	var t_b: Dictionary = net.sample_at(1, 0.64)
	await _shot(t_a["pos"] - (t_a["tangent"] as Vector3) * 6.5 + up * 3.0, t_b["pos"] + up * 1.4)
	# 10. Cottage with front porch and path from the road.
	var s_i: Dictionary = net.sample_at(0, 0.085)
	await _shot(s_i["pos"] - (s_i["right"] as Vector3) * 4.0 - (s_i["tangent"] as Vector3) * 5.0 + up * 2.4, s_i["pos"] + (s_i["right"] as Vector3) * 12.5 + (s_i["tangent"] as Vector3) * 2.0 + up * 2.0)
	print("ARCH_CAPTURE_SUMMARY shots=%d draws=%d objects=%d" % [
		shot_index,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
	])
	get_tree().quit(0)


func _frames(count: int) -> void:
	for i: int in range(count):
		await get_tree().process_frame


func _shot(eye: Vector3, target: Vector3) -> void:
	camera.global_position = eye
	camera.look_at(target, Vector3.UP)
	await _frames(4)
	var image: Image = get_viewport().get_texture().get_image()
	var path: String = out_path.replace("%d", str(shot_index))
	image.save_png(path)
	print("CAPTURE %s" % path)
	shot_index += 1
