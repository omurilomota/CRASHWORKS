class_name InfiniteRoadProxy
extends RefCounted
## Compatibility shim so the systems written for the old fixed RoadNetwork keep
## working with the analytic infinite road: nearest(), the shared asphalt/dirt
## materials and their weather look.

var infinite: InfiniteWorld
var asphalt_material: StandardMaterial3D
var dirt_material: StandardMaterial3D


func setup(p_infinite: InfiniteWorld) -> void:
	infinite = p_infinite
	asphalt_material = p_infinite.asphalt_material
	dirt_material = p_infinite.dirt_material


func nearest(x: float, z: float) -> Dictionary:
	var near: Dictionary = infinite.nearest_road(Vector3(x, 0.0, z))
	near["half"] = infinite.road.half_at(float(near["z"]))
	return near


func set_weather_look(wet: float, snow: float) -> void:
	if asphalt_material != null:
		asphalt_material.albedo_color = Color("69707a").lerp(Color("3f4550"), wet * 0.6).lerp(Color("c4cdd8"), snow * 0.6)
		asphalt_material.roughness = lerpf(lerpf(0.92, 0.28, wet), 0.78, snow)
		asphalt_material.metallic = 0.18 * wet * (1.0 - snow)
	if dirt_material != null:
		dirt_material.albedo_color = Color("a3855f").lerp(Color("6b563c"), wet * 0.55).lerp(Color("ccd5df"), snow * 0.7)
		dirt_material.roughness = lerpf(lerpf(0.97, 0.6, wet), 0.88, snow)
