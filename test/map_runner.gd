extends Node
## Headless checks for the map presets: open road, crowded highway and dirt
## road. Covers the preset table, the start menu selector and persistence.
## Prints MAP_FAILURES=N and exits non-zero on failure.

var failures: int = 0


func _ready() -> void:
	await _run()
	print("MAP_FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, condition: bool, detail: String) -> void:
	if condition:
		print("PASS %s %s" % [label, detail])
	else:
		failures += 1
		print("FAIL %s %s" % [label, detail])


func _run() -> void:
	_check("map_ids", DriveMap.ids() == ["open", "highway", "dirt"], str(DriveMap.ids()))
	_check("map_resolve", DriveMap.resolve("bogus") == "open" and DriveMap.resolve("HIGHWAY") == "highway", "default + case")
	var open: Dictionary = DriveMap.profile("open")
	var highway: Dictionary = DriveMap.profile("highway")
	var dirt: Dictionary = DriveMap.profile("dirt")
	_check("open_preset", float(open["road_half"]) > 3.0 and str(open["surface"]) == "asphalt" and int(open["traffic"]) >= 4, str(open))
	_check("highway_wider", float(highway["road_half"]) > float(open["road_half"]) + 1.0, "half=%.1f" % float(highway["road_half"]))
	_check("highway_crowded", int(highway["traffic"]) >= int(open["traffic"]) * 2 and int(highway["lanes"]) == 2 and float(highway["cruise"]) > float(open["cruise"]), str(highway))
	_check("dirt_surface", str(dirt["surface"]) == "dirt" and not bool(dirt["lines"]) and int(dirt["traffic"]) > 0, str(dirt))

	var menu: Node = load("res://scripts/ui/start_menu.gd").new() as Node
	add_child(menu)
	await get_tree().process_frame
	menu.open("vale_sereno", "clear", "golden", "coupe", "open")
	_check("menu_starts_open", menu.map_id == "open", "map=%s" % menu.map_id)
	menu._cycle_map(1)
	_check("menu_cycles_highway", menu.map_id == "highway", "map=%s" % menu.map_id)
	menu._cycle_map(1)
	_check("menu_cycles_dirt", menu.map_id == "dirt", "map=%s" % menu.map_id)
	menu._cycle_map(1)
	_check("menu_wraps", menu.map_id == "open", "map=%s" % menu.map_id)

	var previous: String = Settings.map_id
	Settings.set_world_choice("vale_sereno", "clear", "golden", "dirt")
	_check("settings_store_map", Settings.map_id == "dirt", "map=%s" % Settings.map_id)
	Settings.set_world_choice("vale_sereno", "clear", "golden", previous)
	menu.queue_free()
	await get_tree().process_frame
