extends Node
## Windowed showcase capture for the car bodies. Renders front, side, rear and
## hood views of the coupe and the pickup in the real world (default) or in a
## neutral studio, optionally with the lights on. Usage:
##   godot --path . --resolution 1280x720 test/car_showcase_runner.tscn -- --out=C:/tmp/car/shot_%d.png
## Options: --mode=world|studio  --styles=0,1  --views=front,side,rear,hood
##          --lights=0|1  --paint=3f7f86

const CarScene: PackedScene = preload("res://scenes/car.tscn")
const VIEWS: Dictionary = {
	"front": {"pos": Vector3(2.75, 1.40, -4.55), "look": Vector3(0.0, 0.50, -0.20), "fov": 38.0},
	"side": {"pos": Vector3(5.35, 1.10, -0.05), "look": Vector3(0.0, 0.50, -0.05), "fov": 30.0},
	"rear": {"pos": Vector3(-2.85, 1.45, 4.65), "look": Vector3(0.0, 0.50, 0.15), "fov": 38.0},
	"hood": {"pos": Vector3(0.0, 1.02, -0.30), "look": Vector3(0.0, 0.90, -12.0), "fov": 69.0},
}
const STYLE_PAINT: Dictionary = {0: "e0653f", 1: "3f7f86"}

var out_path: String = "user://car_%d.png"
var mode: String = "world"
var styles: Array[int] = [0, 1]
var view_names: Array[String] = ["front", "side", "rear", "hood"]
var lights: bool = false
var paint_override: Color = Color(0, 0, 0, 0)
var shot_index: int = 0
var main: Node
var car: DriveCar
var model: CarModel
var camera: Camera3D


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_path = arg.substr(6)
		elif arg.begins_with("--mode="):
			mode = arg.substr(7)
		elif arg.begins_with("--styles="):
			styles = []
			for token: String in arg.substr(9).split(","):
				styles.append(int(token))
		elif arg.begins_with("--views="):
			view_names = []
			for token: String in arg.substr(8).split(","):
				view_names.append(token)
		elif arg.begins_with("--lights="):
			lights = arg.substr(9) == "1"
		elif arg.begins_with("--paint="):
			paint_override = Color(arg.substr(8))
	if mode == "studio":
		await _run_studio()
	else:
		await _run_world()


func _run_world() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	main = scene.instantiate()
	add_child(main)
	car = main.car as DriveCar
	model = car.get_node("Model") as CarModel
	await _frames(10)
	main.hud.dismiss_intro()
	main.hud.visible = false
	main.camera_rig.set_process(false)
	main.camera_rig.camera.current = false
	camera = Camera3D.new()
	camera.name = "ShowcaseCamera"
	camera.near = 0.1
	camera.far = 900.0
	add_child(camera)
	camera.make_current()
	await _seconds(0.9)
	await _capture_all()


func _run_studio() -> void:
	var studio: Node3D = Node3D.new()
	studio.name = "Studio"
	add_child(studio)
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("b9c4c9")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("dfe6ea")
	environment.ambient_light_energy = 0.55
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.environment = environment
	studio.add_child(world_env)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	studio.add_child(sun)
	var fill: DirectionalLight3D = DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25.0, 140.0, 0.0)
	fill.light_energy = 0.35
	studio.add_child(fill)
	var floor_mesh: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(40.0, 40.0)
	floor_mesh.mesh = plane
	var floor_mat: StandardMaterial3D = StandardMaterial3D.new()
	floor_mat.albedo_color = Color("9aa4a8")
	floor_mat.roughness = 0.9
	floor_mesh.material_override = floor_mat
	studio.add_child(floor_mesh)
	var ground: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(40.0, 1.0, 40.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position = Vector3(0.0, -0.5, 0.0)
	studio.add_child(ground)
	car = CarScene.instantiate() as DriveCar
	studio.add_child(car)
	model = car.get_node("Model") as CarModel
	car.collision_mask = 1
	car.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.9, 0.0)))
	camera = Camera3D.new()
	camera.near = 0.1
	camera.far = 200.0
	studio.add_child(camera)
	camera.make_current()
	await _seconds(1.0)
	await _capture_all()


func _capture_all() -> void:
	for style: int in styles:
		if model.body_style != style:
			model.set_body_style(style)
		if paint_override.a > 0.0:
			model.set_paint_color(paint_override)
		elif style == 1 and model.paint_color.is_equal_approx(Color("e0653f")):
			model.set_paint_color(Color(str(STYLE_PAINT[style])))
		model.set_lights(lights)
		await _seconds(0.35)
		for view_name: String in view_names:
			var view: Dictionary = VIEWS[view_name]
			var xf: Transform3D = car.global_transform
			camera.position = xf * (view["pos"] as Vector3)
			camera.look_at(xf * (view["look"] as Vector3), Vector3.UP)
			camera.fov = float(view["fov"])
			await _frames(3)
			_capture("%s_%s" % ["coupe" if style == 0 else "pickup", view_name])
	print("SHOWCASE_SUMMARY style=%d shots=%d mode=%s" % [model.body_style, shot_index, mode])
	get_tree().quit(0)


func _frames(count: int) -> void:
	for i: int in range(count):
		await get_tree().process_frame


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _capture(tag: String) -> void:
	var image: Image = get_viewport().get_texture().get_image()
	var path: String = out_path.replace("%d", "%02d_%s" % [shot_index, tag])
	image.save_png(path)
	print("CAPTURE %s" % path)
	shot_index += 1
