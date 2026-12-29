extends Node3D
## Headless checks for the region presets (Vale Sereno, Alta Montanha, Costa
## Dourada) and the start menu: palettes applied to terrain, scenery and
## buildings, persisted choices, selectors and the start flow.

var failures: int = 0
var main: Node


func _ready() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	main = scene.instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	_run_checks()
	await _run_menu_checks()
	_run_second_region()
	print("REGION_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(name: String, condition: bool, detail: String = "") -> void:
	if condition:
		print("PASS %s %s" % [name, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [name, detail])


func _run_checks() -> void:
	_check("regions_three", DriveRegion.ids().size() == 3, str(DriveRegion.ids()))
	_check("region_ids_listed", DriveRegion.ids().has("vale_sereno") and DriveRegion.ids().has("alta_montanha") and DriveRegion.ids().has("costa_dourada"))
	_check("alias_resolve", DriveRegion.resolve("montanha") == "alta_montanha" and DriveRegion.resolve("Costa") == "costa_dourada")
	_check("fallback_resolve", DriveRegion.resolve("does-not-exist") == DriveRegion.DEFAULT_ID)
	_check("region_wall_differs", not DriveRegion.colors("alta_montanha", "walls")[0].is_equal_approx(DriveRegion.colors("costa_dourada", "walls")[0]))
	_check("region_grass_differs", not (DriveRegion.color("vale_sereno", "grass_a") as Color).is_equal_approx(DriveRegion.color("costa_dourada", "grass_a") as Color))
	_check("region_defaults_present", DriveRegion.default_atmosphere("alta_montanha") == "overcast" and DriveRegion.default_weather("alta_montanha") == "snow")

	var world: DriveWorld = main.world as DriveWorld
	_check("world_default_region", world.region_id == "vale_sereno", world.region_id)
	var scenery: DriveScenery = world.scenery as DriveScenery
	_check("scenery_pine_palette", scenery.pine_foliage[0].is_equal_approx(DriveRegion.colors("vale_sereno", "pine_foliage")[0]))
	var buildings: DriveBuildings = world.buildings as DriveBuildings
	_check("buildings_wall_palette", buildings.WALLS[0].is_equal_approx(DriveRegion.colors("vale_sereno", "walls")[0]))
	_check("buildings_roof_palette", buildings.ROOFS[0].is_equal_approx(DriveRegion.colors("vale_sereno", "roofs")[0]))
	_check("region_default_atmosphere", world.atmosphere.current_profile == "golden", world.atmosphere.current_profile)

	_check("start_menu_visible", main.start_menu.visible)
	_check("start_menu_hides_intro", not main.hud.intro_visible())
	_check("menu_region_label", main.start_menu._region_label.text == L10n.t("region_vale_sereno"), main.start_menu._region_label.text)
	_check("menu_weather_label", main.start_menu._weather_label.text == L10n.t("weather_clear"), main.start_menu._weather_label.text)
	_check("menu_car_label", main.start_menu._car_label.text == L10n.t("car_coupe"), main.start_menu._car_label.text)


func _run_menu_checks() -> void:
	var menu: Node = main.start_menu
	menu._cycle_weather(1)
	_check("menu_cycle_weather", menu.weather == "rain" and menu._weather_label.text == L10n.t("weather_rain"), menu._weather_label.text)
	menu._cycle_atmosphere(1)
	_check("menu_cycle_atmosphere", menu.atmosphere == "overcast", menu.atmosphere)
	menu._cycle_region(1)
	_check("menu_cycle_region", menu.region_id == "alta_montanha" and menu._weather_label.text == L10n.t("weather_snow") and menu._atmosphere_label.text == L10n.t("atm_overcast"), "%s/%s/%s" % [menu.region_id, menu.weather, menu.atmosphere])
	_check("menu_region_note", menu._region_note.text == L10n.t("region_alta_montanha_desc"))
	menu._cycle_region(-1)
	_check("menu_cycle_region_back", menu.region_id == "vale_sereno", menu.region_id)

	menu._cycle_car(1)
	menu._cycle_car(1)
	menu._cycle_car(1)
	_check("menu_cycle_car", menu.car_style == "van" and menu._car_label.text == L10n.t("car_van"), menu.car_style)
	menu.weather = "rain"
	menu._cycle_atmosphere(-1)
	menu.atmosphere = "dusk"
	menu._refresh()
	menu._on_start_pressed()
	await get_tree().physics_frame
	_check("menu_start_hides", not menu.visible)
	_check("start_applies_weather", main.weather.preset == "rain" and main.weather.rain_level > 0.9, "preset=%s level=%.2f" % [main.weather.preset, main.weather.rain_level])
	_check("start_applies_atmosphere", main.world.atmosphere.current_profile == "dusk", main.world.atmosphere.current_profile)
	_check("start_persists_choice", Settings.weather_preset == "rain" and Settings.atmosphere_profile == "dusk" and Settings.region_id == "vale_sereno", "%s/%s/%s" % [Settings.region_id, Settings.weather_preset, Settings.atmosphere_profile])
	_check("start_applies_car", Settings.car_style == "van" and main.car._model.body_style == CarModel.BodyStyle.VAN, "style=%s" % Settings.car_style)

	menu.open("vale_sereno", "clear", "golden")
	Input.action_press("drive_forward")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release("drive_forward")
	_check("driving_input_dismisses_menu", not menu.visible)

	var saved: ConfigFile = ConfigFile.new()
	var loaded: int = saved.load(Settings.PATH)
	_check("choice_saved_to_disk", loaded == OK and str(saved.get_value("world", "weather_preset", "")) == "clear" and str(saved.get_value("world", "atmosphere_profile", "")) == "golden", "load=%d" % loaded)

	Settings.set_world_choice("alta_montanha", "snow", "overcast")
	var reread: ConfigFile = ConfigFile.new()
	reread.load(Settings.PATH)
	_check("region_saved_to_disk", str(reread.get_value("world", "region_id", "")) == "alta_montanha")
	_check("camera_change_keeps_world", _camera_change_preserves_world())
	Settings.set_world_choice("vale_sereno", "", "")


func _camera_change_preserves_world() -> bool:
	# Simulates a fresh headless session: the world section on disk must survive a
	# camera change that saves without touching the world fields.
	var seed: ConfigFile = ConfigFile.new()
	seed.load(Settings.PATH)
	seed.set_value("world", "region_id", "costa_dourada")
	seed.save(Settings.PATH)
	Settings.region_id = "vale_sereno"
	Settings._world_dirty = false
	Settings.set_camera_index((Settings.camera_index + 1) % 3)
	var saved: ConfigFile = ConfigFile.new()
	saved.load(Settings.PATH)
	var ok_flag: bool = str(saved.get_value("world", "region_id", "")) == "costa_dourada"
	Settings.set_camera_index((Settings.camera_index + 2) % 3)
	return ok_flag


func _run_second_region() -> void:
	Settings.region_id = "alta_montanha"
	var world: DriveWorld = DriveWorld.new()
	add_child(world)
	_check("world_picks_region_from_settings", world.region_id == "alta_montanha", world.region_id)
	_check("alpine_atmosphere_default", world.atmosphere.current_profile == "overcast", world.atmosphere.current_profile)
	var scenery: DriveScenery = world.scenery as DriveScenery
	_check("alpine_scenery_palette", scenery.pine_foliage[0].is_equal_approx(DriveRegion.colors("alta_montanha", "pine_foliage")[0]))
	_check("alpine_pine_ratio", is_equal_approx(scenery.pine_ratio, DriveRegion.float_value("alta_montanha", "pine_ratio")))
	var buildings: DriveBuildings = world.buildings as DriveBuildings
	_check("alpine_buildings_palette", buildings.ROOFS[0].is_equal_approx(DriveRegion.colors("alta_montanha", "roofs")[0]))
	var coast_grass: Color = DriveRegion.color("costa_dourada", "grass_a")
	var alpine_grass: Color = world._terrain_color(40.0, -60.0, 3.0, 1.0)
	_check("terrain_color_from_region", not alpine_grass.is_equal_approx(coast_grass) and alpine_grass.g > alpine_grass.b)
	Settings.region_id = "vale_sereno"
	world.queue_free()
