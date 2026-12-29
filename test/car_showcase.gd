extends Node3D

const CarScene: PackedScene = preload("res://scenes/car.tscn")

enum Shot { FRONT, SIDE, REAR }

var car: DriveCar
var cam: Camera3D
var shot: int = 0
var timer: float = 0.0


func _ready() -> void:
	var ground: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(120.0, 120.0)
	ground.mesh = plane
	var ground_mat: StandardMaterial3D = StandardMaterial3D.new()
	ground_mat.albedo_color = Color("8d9b86")
	ground_mat.roughness = 0.95
	ground.material_override = ground_mat
	add_child(ground)
	var floor_body: StaticBody3D = StaticBody3D.new()
	var floor_shape: CollisionShape3D = CollisionShape3D.new()
	var floor_box: BoxShape3D = BoxShape3D.new()
	floor_box.size = Vector3(120.0, 1.0, 120.0)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	floor_body.set_meta("surface", "asphalt")
	add_child(floor_body)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)
	var env: WorldEnvironment = WorldEnvironment.new()
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky: Sky = Sky.new()
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("3f6fa8")
	sky_mat.sky_horizon_color = Color("f3d5b0")
	sky_mat.ground_bottom_color = Color("4c5a66")
	sky_mat.ground_horizon_color = Color("d9c4a8")
	sky.sky_material = sky_mat
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.6
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = environment
	add_child(env)
	car = CarScene.instantiate() as DriveCar
	add_child(car)
	car.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.64, 0.0)))
	cam = Camera3D.new()
	cam.fov = 38.0
	add_child(cam)
	cam.current = true
	_aim(0)
	var out_path: String = "user://car_showcase_%d.png"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_path = arg.substr(6)
	set_meta("out_path", out_path)


func _aim(index: int) -> void:
	match index:
		0:
			cam.position = Vector3(2.9, 1.6, -4.4)
		1:
			cam.position = Vector3(4.6, 1.2, 0.6)
		2:
			cam.position = Vector3(-2.6, 1.7, 4.6)
	cam.look_at(Vector3(0.0, 0.55, 0.0), Vector3.UP)


func _process(delta: float) -> void:
	timer += delta
	if timer > 1.2:
		timer = 0.0
		var image: Image = get_viewport().get_texture().get_image()
		var out_path: String = str(get_meta("out_path"))
		var final_path := out_path.replace("%d", str(shot))
		image.save_png(final_path)
		print("CAPTURE %s" % final_path)
		shot += 1
		if shot >= 3:
			get_tree().quit(0)
		else:
			_aim(shot)
