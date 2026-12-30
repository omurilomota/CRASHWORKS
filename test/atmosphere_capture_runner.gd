extends Node
## Windowed capture harness for the atmosphere profiles. Captures a fixed
## chase view and a wide view of the spawn area for every profile.
##   godot --path . --resolution 1280x720 test/atmosphere_capture_runner.tscn -- --out=C:/tmp/atm/ --mode=after
##   ... --mode=before   # restores the pre-lighting-v2 look for comparison

var main: Node
var out_dir: String = "user://"
var mode: String = "after"
var shot_index: int = 0


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.substr(6)
			if not out_dir.ends_with("/") and not out_dir.ends_with("\\"):
				out_dir += "/"
		elif arg.begins_with("--mode="):
			mode = arg.substr(7)
	var scene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	main = scene.instantiate()
	add_child(main)
	await _frames(30)
	main.hud.dismiss_intro()
	main.start_menu.dismiss()
	await _frames(12)
	if mode == "before":
		_apply_legacy_look()
	await _frames(6)
	for profile: String in DriveAtmosphere.PROFILE_ORDER:
		if mode == "after":
			main.world.atmosphere.apply_profile(profile, true)
			await _frames(8)
		await _shoot("%s_%s_chase" % [mode, profile])
		main.camera_rig.mode_index = 1
		main.camera_rig.snap()
		await _frames(12)
		await _shoot("%s_%s_wide" % [mode, profile])
		main.camera_rig.mode_index = 0
		main.camera_rig.snap()
		await _frames(8)
	print("ATM_CAPTURE_SUMMARY fps=%d draws=%d objects=%d mode=%s" % [
		int(Engine.get_frames_per_second()),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		mode,
	])
	get_tree().quit(0)


## Reproduces the fixed environment that world.gd used before lighting v2.
func _apply_legacy_look() -> void:
	var world: DriveWorld = main.world
	var atm: DriveAtmosphere = world.atmosphere
	atm.grade.visible = false
	if atm.window_glow_node != null:
		atm.window_glow_node.visible = false
	if atm.cloud_override != null:
		atm.cloud_override.albedo_color = Color(1.0, 0.98, 0.94, 0.92)
	var sky_material: ProceduralSkyMaterial = atm.sky_material
	sky_material.sky_top_color = Color("3d6ea6")
	sky_material.sky_horizon_color = Color("f4cfa4")
	sky_material.sky_curve = 0.12
	sky_material.sky_energy_multiplier = 1.0
	sky_material.ground_bottom_color = Color("4b5a55")
	sky_material.ground_horizon_color = Color("d9bf9b")
	sky_material.ground_curve = 0.08
	sky_material.sun_angle_max = 22.0
	sky_material.sun_curve = 0.08
	var env: Environment = world.environment
	env.background_energy_multiplier = 1.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.46
	env.ambient_light_sky_contribution = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.96
	env.fog_enabled = true
	env.fog_light_color = Color("e9d3b4")
	env.fog_light_energy = 1.0
	env.fog_density = 0.0011
	env.fog_sky_affect = 0.25
	env.glow_enabled = false
	var sun: DirectionalLight3D = world.sun
	sun.rotation_degrees = Vector3(-38.0, -52.0, 0.0)
	sun.light_color = Color(1.0, 0.92, 0.78)
	sun.light_energy = 1.08
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 150.0
	sun.directional_shadow_split_1 = 0.28
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.4


func _frames(count: int) -> void:
	for i: int in range(count):
		await get_tree().process_frame


func _shoot(name_value: String) -> void:
	await _frames(4)
	var image: Image = get_viewport().get_texture().get_image()
	var path: String = out_dir + name_value + ".png"
	image.save_png(path)
	print("ATM_CAPTURE %s" % path)
	shot_index += 1
