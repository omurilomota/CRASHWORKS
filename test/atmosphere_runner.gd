extends Node
## Headless checks for the atmosphere profiles, smooth transitions, color
## grade layer ordering, night window glow and the F4 dev shortcut.

var failures: int = 0
var main: Node
var atmosphere: DriveAtmosphere


func _ready() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	main = scene.instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	main.start_menu.dismiss()
	atmosphere = main.world.atmosphere
	_run()
	print("ATMOSPHERE_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _run() -> void:
	_check("atmosphere_node", atmosphere != null and atmosphere.sun != null and atmosphere.environment != null, "present")
	if atmosphere == null:
		return
	var names: Array[String] = atmosphere.profile_names()
	for expected: String in ["morning", "golden", "overcast", "dusk", "night"]:
		_check("profile_%s" % expected, names.has(expected) and atmosphere.has_profile(expected), "listed")
	_check("pt_aliases", atmosphere.has_profile("manhã") and atmosphere.has_profile("crepúsculo") and atmosphere.has_profile("noite"), "aliases")
	_check("default_profile", atmosphere.current_profile == DriveAtmosphere.DEFAULT_PROFILE, "profile=%s" % atmosphere.current_profile)
	_check("default_tonemap_aces", atmosphere.environment.tonemap_mode == Environment.TONE_MAPPER_ACES, "mode=%d" % atmosphere.environment.tonemap_mode)
	_check("default_sun_shadows", atmosphere.sun.shadow_enabled and atmosphere.sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "splits=2")
	_check("default_fog", atmosphere.environment.fog_enabled and atmosphere.environment.fog_density > 0.0, "density=%.4f" % atmosphere.environment.fog_density)
	_check("grade_layer_below_ui", atmosphere.grade != null and atmosphere.grade.layer < main.get_node("UI").layer, "grade=%d ui=%d" % [atmosphere.grade.layer if atmosphere.grade != null else -99, main.get_node("UI").layer])
	_check("grade_shader_params", atmosphere.grade != null and atmosphere.grade.material != null and is_equal_approx(float(atmosphere.grade.material.get_shader_parameter("contrast")), float(atmosphere.profile_params("golden")["grade_contrast"])), "contrast set")
	_check("cloud_override", atmosphere.cloud_override != null, "cloud material bound")
	_check("window_glow_off_day", not atmosphere.window_glow_node.visible, "hidden in golden")
	_check("window_glow_mesh", atmosphere.window_glow_node.mesh != null and atmosphere.window_glow_node.mesh.get_surface_count() == 0, "no panes in the open world")

	var golden_sun: float = atmosphere.sun.light_energy
	var golden_exposure: float = atmosphere.environment.tonemap_exposure
	var golden_fog: Color = atmosphere.environment.fog_light_color
	_check("apply_night", atmosphere.apply_profile("night", true), "instant")
	_check("night_profile", atmosphere.current_profile == "night", "profile=%s" % atmosphere.current_profile)
	_check("night_darker_sun", atmosphere.sun.light_energy < golden_sun, "%.2f < %.2f" % [atmosphere.sun.light_energy, golden_sun])
	_check("night_exposure", atmosphere.environment.tonemap_exposure > golden_exposure, "%.2f" % atmosphere.environment.tonemap_exposure)
	_check("night_fog_color", not atmosphere.environment.fog_light_color.is_equal_approx(golden_fog), "changed")
	_check("night_glow_enabled", atmosphere.environment.glow_enabled and atmosphere.environment.glow_intensity > 0.5, "intensity=%.2f" % atmosphere.environment.glow_intensity)
	_check("night_windows_lit", atmosphere.window_glow_node.visible and atmosphere.window_glow_material.albedo_color.a > 0.8, "alpha=%.2f" % atmosphere.window_glow_material.albedo_color.a)

	# Smooth transition: intermediate values after half the duration, exact target at the end.
	atmosphere.apply_profile("golden", true)
	atmosphere.apply_profile("night", false)
	_check("transition_started", atmosphere.is_transitioning(), "started")
	_check("transition_starts_from_current", is_equal_approx(atmosphere.environment.tonemap_exposure, golden_exposure), "exposure=%.2f" % atmosphere.environment.tonemap_exposure)
	atmosphere.advance(atmosphere.transition_seconds * 0.5)
	var mid_energy: float = atmosphere.sun.light_energy
	_check("transition_midway", mid_energy < golden_sun and mid_energy > float(atmosphere.profile_params("night")["sun_energy"]), "sun=%.2f" % mid_energy)
	atmosphere.advance(atmosphere.transition_seconds)
	_check("transition_finished", not atmosphere.is_transitioning(), "done")
	_check("transition_target_sun", is_equal_approx(atmosphere.sun.light_energy, float(atmosphere.profile_params("night")["sun_energy"])), "sun=%.2f" % atmosphere.sun.light_energy)
	_check("transition_target_fog", is_equal_approx(atmosphere.environment.fog_density, float(atmosphere.profile_params("night")["fog_density"])), "fog=%.4f" % atmosphere.environment.fog_density)

	# Invalid names are rejected without changing state.
	_check("invalid_profile", not atmosphere.apply_profile("nope", true), "rejected")
	_check("invalid_keeps_state", atmosphere.current_profile == "night", "profile=%s" % atmosphere.current_profile)

	# Every profile applies with sane numbers.
	for profile: String in names:
		var ok: bool = atmosphere.apply_profile(profile, true)
		var exposure: float = atmosphere.environment.tonemap_exposure
		var ambient: float = atmosphere.environment.ambient_light_energy
		var sun_energy: float = atmosphere.sun.light_energy
		var fog: float = atmosphere.environment.fog_density
		var valid: bool = ok and exposure >= 0.8 and exposure <= 1.3 and ambient >= 0.25 and ambient <= 0.9 and sun_energy >= 0.25 and sun_energy <= 1.6 and fog > 0.0
		_check("profile_sane_%s" % profile, valid, "exposure=%.2f ambient=%.2f sun=%.2f fog=%.4f" % [exposure, ambient, sun_energy, fog])

	# PT alias resolves to the canonical profile.
	atmosphere.apply_profile("crepúsculo", true)
	_check("alias_dusk", atmosphere.current_profile == "dusk", "profile=%s" % atmosphere.current_profile)

	# F6 shortcut cycles the profiles through main.gd without breaking its input handling.
	var before_cycle: String = atmosphere.current_profile
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = KEY_F6
	event.keycode = KEY_F6
	event.pressed = true
	main._unhandled_input(event)
	var expected_next: String = DriveAtmosphere.PROFILE_ORDER[(DriveAtmosphere.PROFILE_ORDER.find(before_cycle) + 1) % DriveAtmosphere.PROFILE_ORDER.size()]
	_check("f6_cycles_profile", atmosphere.current_profile == expected_next, "%s -> %s" % [before_cycle, atmosphere.current_profile])
	_check("f6_keeps_game_running", not main.paused, "paused=%s" % str(main.paused))
