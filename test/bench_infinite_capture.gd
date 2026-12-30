extends Node3D
## Windowed visual proof of the infinite-world research prototype: a 5x5 ring
## of 64 m chunks around the origin, built independently, plus two captures
## (overview and a road crossing a chunk seam). Run with a window:
##   godot --path . test/infinite_capture_runner.tscn -- --out=~/.capy/work/infinite/shot_%d.png

const GRID: int = 33
const RING: int = 2

var out_path: String = "user://infinite_%d.png"
var shot_index: int = 0
var camera: Camera3D
var material: StandardMaterial3D


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_path = arg.substr(6)
	_build_environment()
	_build_chunks()
	await _frames(10)
	camera.position = Vector3(205.0, 175.0, 240.0)
	camera.look_at(Vector3(0.0, 0.0, 0.0))
	await _frames(6)
	_capture()
	var road_z: float = InfiniteField.road_offset(18.0)
	camera.position = Vector3(18.0, InfiniteField.base_height(18.0, road_z) + 4.2, road_z + 1.0)
	var target_z: float = InfiniteField.road_offset(112.0)
	camera.look_at(Vector3(112.0, InfiniteField.base_height(112.0, target_z) + 1.8, target_z))
	await _frames(6)
	_capture()
	print("CAPTURE_SUMMARY fps=%d draws=%d objects=%d" % [
		int(Engine.get_frames_per_second()),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
	])
	get_tree().quit(0)


func _build_environment() -> void:
	var sky_material: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	var sky: Sky = Sky.new()
	sky.sky_material = sky_material
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.fog_enabled = true
	env.fog_density = 0.0016
	env.fog_light_color = Color(0.78, 0.84, 0.9)
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -38.0, 0.0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	add_child(sun)
	camera = Camera3D.new()
	camera.fov = 62.0
	camera.far = 900.0
	camera.current = true
	add_child(camera)


func _build_chunks() -> void:
	material = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.96
	material.metallic = 0.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var root: Node3D = Node3D.new()
	root.name = "Chunks"
	add_child(root)
	for dz: int in range(-RING, RING + 1):
		for dx: int in range(-RING, RING + 1):
			var chunk: Vector2i = Vector2i(dx, dz)
			var data: Dictionary = InfiniteField.build_mesh_data(chunk, GRID)
			var mesh_instance: MeshInstance3D = MeshInstance3D.new()
			mesh_instance.name = "Chunk_%d_%d" % [dx, dz]
			mesh_instance.mesh = data["mesh"] as ArrayMesh
			mesh_instance.material_override = material
			root.add_child(mesh_instance)


func _frames(count: int) -> void:
	for i: int in range(count):
		await get_tree().process_frame


func _capture() -> void:
	var image: Image = get_viewport().get_texture().get_image()
	var path: String = out_path.replace("%d", str(shot_index))
	var dir: String = path.get_base_dir()
	if dir != "" and not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	image.save_png(path)
	print("CAPTURE %s" % path)
	shot_index += 1
