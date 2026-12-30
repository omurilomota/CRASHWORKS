class_name ArtistKit
extends RefCounted
## Bakes the CC0/CC-BY artist car GLBs (models/cars/extra) onto OPEN DRIVE's
## wheel plant and material palette, mirroring the dictionary contract of
## CarKit.bake(): triangle batches for the body and glass, the two wheel
## batches, bounds and anchors. Each model is fitted so its own wheel centres
## land on the game's WHEEL_MOUNTS, then its source materials are mapped to the
## game's batches (paint, trim, chrome, plate, amber, glass), keeping the
## artist's smooth normals. Clusters of faces inside the door/hood/trunk/bumper
## regions are split into their own batches so CarModel can dent and detach
## them as panels.

const DIR: String = "res://models/cars/extra/"
const PANEL_KEYS: Array[String] = ["door_left", "door_right", "hood", "trunk", "bumper_front", "bumper_rear"]

## Source GLBs with their wheel node groups (one entry per wheel, front first),
## orientation and material mapping. `yaw` rotates the model so its front
## faces -Z; nodes listed in `skip` are dropped (shadow decals, loose mirrors).
const MODELS: Dictionary = {
	"coupe": {
		"file": "challenger.glb",
		"yaw": PI,
		"wheels": [["Wheel_001"], ["Wheel_002"], ["Wheel_003"], ["Wheel_004"]],
		"skip": ["Plane_001"],
		"materials": {
			"Body": "paint",
			"Windows.002": "glass",
			"Sidelights": "amber",
			"Headlights": "chrome",
			"Long Headlights": "chrome",
			"Tailights.002": "amber",
			"Brakelights": "amber",
			"Details 2": "chrome",
			"DefaultMaterial": "chrome",
		},
		"default": "trim",
		"panels": {"door_left": [0.20, 0.62, 0.56, 0.86], "door_right": [0.20, 0.62, 0.56, 0.86], "hood": [0.0, 0.30, 0.42, 1.0], "trunk": [0.74, 1.0, 0.55, 1.0]},
	},
	"pickup": {
		"file": "l200.glb",
		"yaw": PI,
		"wheels": [["Mesh3 Model"], ["Mesh6 Model"], ["Mesh5 Model"], ["Mesh7 Model"]],
		"skip": ["Mesh2 Model", "Mesh4 Model"],
		"materials": {
			"M_0136_Charcoal": "paint",
			"Color_M08": "trim",
			"M_0135_DarkGray": "trim",
			"M_0132_LightGray": "glass",
			"FrontColor": "plate",
			"Color_M02": "chrome",
			"M_0130_Gainsboro": "chrome",
			"M_0134_DimGray": "chrome",
			"Color_A05": "amber",
			"Color_D05": "amber",
			"M_0010_Snow": "plate",
			"Color_M00": "plate",
		},
		"default": "trim",
		"wheel_materials": {"Color_M08": "rubber", "M_0137_Black": "rubber", "Color_L05": "rubber", "M_0132_LightGray": "rim", "M_0134_DimGray": "rim_dark"},
		"panels": {"door_left": [0.14, 0.40, 0.55, 0.88], "door_right": [0.14, 0.40, 0.55, 0.88], "hood": [0.0, 0.26, 0.42, 1.0], "trunk": [0.74, 1.0, 0.55, 1.0]},
	},
	"hatch": {
		"file": "hatch.glb",
		"yaw": PI,
		"wheels": [["Rim1", "Rubber"], ["Rim1_001", "Rubber_010"], ["Rim1_002", "Rubber_011"], ["Rim1_003", "Rubber_012"]],
		"skip": ["Mirror001", "Mirror002"],
		"materials": {
			"Mat_M3Body": "paint",
			"Window glass": "glass",
			"Mat_Lights": "amber",
			"Material.002": "trim",
		},
		"default": "trim",
		"panels": {"door_left": [0.22, 0.66, 0.58, 0.88], "door_right": [0.22, 0.66, 0.58, 0.88], "hood": [0.0, 0.30, 0.42, 1.0], "trunk": [0.74, 1.0, 0.55, 1.0]},
	},
}

static var _cache: Dictionary = {}


static func has_model(style_id: String) -> bool:
	return MODELS.has(style_id)


static func bake(style_id: String, wheel_mounts: Array[Vector3], wheel_radius: float, rest_length: float) -> Dictionary:
	if not MODELS.has(style_id):
		return {}
	var key: String = "%s|%.3f|%.3f" % [style_id, wheel_radius, rest_length]
	if _cache.has(key):
		return _cache[key] as Dictionary
	var config: Dictionary = MODELS[style_id] as Dictionary
	var scene: PackedScene = load(DIR + str(config["file"])) as PackedScene
	if scene == null:
		return {}
	var root: Node = scene.instantiate()
	var entries: Array[Dictionary] = []
	_collect(root, Transform3D.IDENTITY, entries)
	root.free()
	if entries.is_empty():
		return {}
	var yaw: float = float(config.get("yaw", 0.0))
	var orient: Transform3D = Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)
	for entry: Dictionary in entries:
		entry["xform"] = orient * (entry["xform"] as Transform3D)
	var skip: Array = config.get("skip", []) as Array
	var wheel_names: Dictionary = {}
	var groups: Array = config.get("wheels", []) as Array
	for group: Array in groups:
		for node_name: String in group:
			wheel_names[node_name] = true
	var wheel_centers: Array[Vector3] = []
	for group: Array in groups:
		var sum: Vector3 = Vector3.ZERO
		var count: int = 0
		for node_name: String in group:
			for entry: Dictionary in entries:
				if String(entry["name"]) == node_name:
					sum += _entry_center(entry)
					count += 1
		wheel_centers.append(sum / float(maxi(count, 1)))
	# The first wheel pair in the config is the front axle; if it landed on the
	# +Z side after the yaw, flip the whole model so the front faces -Z.
	var front_pair_z: float = (wheel_centers[0].z + wheel_centers[1].z) * 0.5
	var rear_pair_z: float = (wheel_centers[2].z + wheel_centers[3].z) * 0.5
	if front_pair_z > rear_pair_z:
		var flip: Transform3D = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		for entry: Dictionary in entries:
			entry["xform"] = flip * (entry["xform"] as Transform3D)
		for i: int in range(wheel_centers.size()):
			wheel_centers[i] = flip * wheel_centers[i]
	var body_entries: Array[Dictionary] = []
	for entry: Dictionary in entries:
		var node_name: String = String(entry["name"])
		if wheel_names.has(node_name) or skip.has(node_name):
			continue
		body_entries.append(entry)
	if body_entries.is_empty() or wheel_centers.size() < 4:
		return {}
	var model_box: AABB = _entries_bounds(body_entries)
	var front_z: float = minf(wheel_centers[0].z, wheel_centers[1].z)
	var rear_z: float = maxf(wheel_centers[2].z, wheel_centers[3].z)
	var wheelbase: float = maxf(rear_z - front_z, 0.001)
	var mount_front: float = minf(wheel_mounts[0].z, wheel_mounts[1].z)
	var mount_rear: float = maxf(wheel_mounts[2].z, wheel_mounts[3].z)
	var scale: float = (mount_rear - mount_front) / wheelbase
	var wheel_y: float = (wheel_centers[0].y + wheel_centers[1].y + wheel_centers[2].y + wheel_centers[3].y) * 0.25
	var offset: Vector3 = Vector3(
		-model_box.get_center().x * scale,
		-rest_length - wheel_y * scale,
		-((front_z + rear_z) * 0.5) * scale + (mount_front + mount_rear) * 0.5
	)
	var fit: Transform3D = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale), offset)
	var materials: Dictionary = config["materials"] as Dictionary
	var default_key: String = str(config.get("default", "trim"))
	var panel_regions: Dictionary = config.get("panels", {}) as Dictionary
	var body: Dictionary = {}
	var glass: Dictionary = {}
	var glass_box: AABB = AABB()
	var glass_first: bool = true
	for entry: Dictionary in body_entries:
		var mesh: Mesh = entry["mesh"] as Mesh
		var xform: Transform3D = fit * (entry["xform"] as Transform3D)
		var n_basis: Basis = xform.basis.inverse().transposed()
		for surface: int in range(mesh.get_surface_count()):
			var source: Material = mesh.surface_get_material(surface)
			var mat_name: String = String(source.resource_name) if source != null else ""
			var batch: String = str(materials.get(mat_name, default_key))
			var arrays: Array = mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if indices.is_empty():
				indices = PackedInt32Array()
				for i: int in range(verts.size()):
					indices.append(i)
			for k: int in range(0, indices.size() - 2, 3):
				var i0: int = indices[k]
				var i1: int = indices[k + 1]
				var i2: int = indices[k + 2]
				var p0: Vector3 = xform * verts[i0]
				var p1: Vector3 = xform * verts[i1]
				var p2: Vector3 = xform * verts[i2]
				var face_normal: Vector3 = (p2 - p0).cross(p1 - p0)
				if face_normal.length_squared() < 1e-14:
					continue
				var panel: String = _panel_of((p0 + p1 + p2) / 3.0, model_box, fit, panel_regions, batch) if batch == "paint" else ""
				var key_name: String = batch if panel == "" else "%s|%s" % [panel, batch]
				var n0: Vector3 = (n_basis * (normals[i0] if i0 < normals.size() else Vector3.UP)).normalized()
				var n1: Vector3 = (n_basis * (normals[i1] if i1 < normals.size() else Vector3.UP)).normalized()
				var n2: Vector3 = (n_basis * (normals[i2] if i2 < normals.size() else Vector3.UP)).normalized()
				if batch == "glass":
					_emit(glass, "glass", p0, p1, p2, n0, n1, n2)
					var tri_box: AABB = AABB(p0, Vector3.ZERO).expand(p1).expand(p2)
					glass_box = tri_box if glass_first else glass_box.merge(tri_box)
					glass_first = false
				else:
					_emit(body, key_name, p0, p1, p2, n0, n1, n2)
	var wheel_left: Dictionary = {}
	var wheel_right: Dictionary = {}
	_bake_wheel(entries, groups[0] as Array, fit, wheel_radius, config.get("wheel_materials", {}) as Dictionary, wheel_left, wheel_right)
	var bounds: AABB = AABB()
	var first_bounds: bool = true
	for batch_key: String in body.keys():
		var data: Dictionary = body[batch_key] as Dictionary
		var positions: PackedVector3Array = data["positions"] as PackedVector3Array
		if positions.is_empty():
			continue
		var box: AABB = AABB(positions[0], Vector3.ZERO)
		for point: Vector3 in positions:
			box = box.expand(point)
		bounds = box if first_bounds else bounds.merge(box)
		first_bounds = false
	var result: Dictionary = {
		"body": body,
		"glass": glass,
		"wheel_left": wheel_left,
		"wheel_right": wheel_right,
		"bounds": bounds,
		"glass_bounds": glass_box if not glass_first else bounds,
		"anchors": [],
		"artist": true,
	}
	_cache[key] = result
	return result


static func _collect(node: Node, parent_xform: Transform3D, entries: Array[Dictionary]) -> void:
	var xform: Transform3D = parent_xform
	if node is Node3D:
		xform = parent_xform * (node as Node3D).transform
	if node is MeshInstance3D:
		var instance: MeshInstance3D = node as MeshInstance3D
		if instance.mesh != null:
			entries.append({"name": String(instance.name), "mesh": instance.mesh, "xform": xform})
	for child: Node in node.get_children():
		_collect(child, xform, entries)


static func _entry_center(entry: Dictionary) -> Vector3:
	var mesh: Mesh = entry["mesh"] as Mesh
	var xform: Transform3D = entry["xform"] as Transform3D
	return xform * mesh.get_aabb().get_center()


static func _entries_bounds(entries: Array[Dictionary]) -> AABB:
	var result: AABB = AABB()
	var first: bool = true
	for entry: Dictionary in entries:
		var mesh: Mesh = entry["mesh"] as Mesh
		var xform: Transform3D = entry["xform"] as Transform3D
		for surface: int in range(mesh.get_surface_count()):
			var arrays: Array = mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v: Vector3 in verts:
				var p: Vector3 = xform * v
				if first:
					result = AABB(p, Vector3.ZERO)
					first = false
				else:
					result = result.expand(p)
	return result


## Panels split by where the face sits in the fitted body: doors on the flanks,
## hood and trunk at the ends, bumpers at the very bottom of each end.
static func _panel_of(center: Vector3, model_box: AABB, fit: Transform3D, regions: Dictionary, batch: String) -> String:
	if regions.is_empty() or batch == "glass":
		return ""
	var fitted_min: Vector3 = fit * model_box.position
	var fitted_max: Vector3 = fit * model_box.end
	var x0: float = minf(fitted_min.x, fitted_max.x)
	var x1: float = maxf(fitted_min.x, fitted_max.x)
	var y0: float = minf(fitted_min.y, fitted_max.y)
	var y1: float = maxf(fitted_min.y, fitted_max.y)
	var z0: float = minf(fitted_min.z, fitted_max.z)
	var z1: float = maxf(fitted_min.z, fitted_max.z)
	var u: float = (center.z - z0) / maxf(z1 - z0, 0.001)
	var v: float = (center.y - y0) / maxf(y1 - y0, 0.001)
	var half: float = (x1 - x0) * 0.5
	if v < 0.18 and batch == "trim" and (u < 0.08 or u > 0.92):
		return "bumper_front" if u < 0.5 else "bumper_rear"
	for panel: String in ["door_left", "door_right", "hood", "trunk"]:
		if not regions.has(panel):
			continue
		if not _region_hit(panel, u, v, regions):
			continue
		if panel == "door_left" and center.x > 0.0:
			continue
		if panel == "door_right" and center.x < 0.0:
			continue
		if (panel == "door_left" or panel == "door_right") and absf(center.x) < half * 0.45:
			continue
		return panel
	return ""


static func _region_hit(panel: String, u: float, v: float, regions: Dictionary) -> bool:
	if not regions.has(panel):
		return false
	var r: Array = regions[panel] as Array
	return u >= float(r[0]) and u <= float(r[1]) and v >= float(r[2]) and v <= float(r[3])


static func _emit(batches: Dictionary, key: String, p0: Vector3, p1: Vector3, p2: Vector3, n0: Vector3, n1: Vector3, n2: Vector3) -> void:
	if not batches.has(key):
		batches[key] = {"positions": PackedVector3Array(), "normals": PackedVector3Array()}
	var data: Dictionary = batches[key] as Dictionary
	var positions: PackedVector3Array = data["positions"] as PackedVector3Array
	var normals: PackedVector3Array = data["normals"] as PackedVector3Array
	positions.append(p0)
	positions.append(p1)
	positions.append(p2)
	normals.append(n0)
	normals.append(n1)
	normals.append(n2)
	data["positions"] = positions
	data["normals"] = normals


static func _bake_wheel(entries: Array[Dictionary], group: Array, fit: Transform3D, wheel_radius: float, wheel_mats: Dictionary, left: Dictionary, right: Dictionary) -> void:
	var center: Vector3 = Vector3.ZERO
	var count: int = 0
	for entry: Dictionary in entries:
		if group.has(String(entry["name"])):
			center += _entry_center(entry)
			count += 1
	center /= float(maxi(count, 1))
	var scale: float = fit.basis.x.length()
	for entry: Dictionary in entries:
		if not group.has(String(entry["name"])):
			continue
		var mesh: Mesh = entry["mesh"] as Mesh
		var xform: Transform3D = fit * (entry["xform"] as Transform3D)
		var n_basis: Basis = xform.basis.inverse().transposed()
		for surface: int in range(mesh.get_surface_count()):
			var source: Material = mesh.surface_get_material(surface)
			var mat_name: String = String(source.resource_name).to_lower() if source != null else ""
			var key: String = "rim"
			if mat_name.contains("tire") or mat_name.contains("rubber"):
				key = "rubber"
			elif mat_name.contains("brake") or mat_name.contains("break") or mat_name.contains("caliper") or mat_name.contains("disc") or mat_name.contains("dics") or mat_name.contains("inside"):
				key = "rim_dark"
			for wheel_mat: String in wheel_mats:
				if String(source.resource_name) == wheel_mat:
					key = str(wheel_mats[wheel_mat])
			var arrays: Array = mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if indices.is_empty():
				indices = PackedInt32Array()
				for i: int in range(verts.size()):
					indices.append(i)
			for k: int in range(0, indices.size() - 2, 3):
				var i0: int = indices[k]
				var i1: int = indices[k + 1]
				var i2: int = indices[k + 2]
				var offset: Vector3 = fit * center
				var p0: Vector3 = (xform * verts[i0]) - offset
				var p1: Vector3 = (xform * verts[i1]) - offset
				var p2: Vector3 = (xform * verts[i2]) - offset
				var face_normal: Vector3 = (p2 - p0).cross(p1 - p0)
				if face_normal.length_squared() < 1e-14:
					continue
				var n0: Vector3 = (n_basis * (normals[i0] if i0 < normals.size() else Vector3.UP)).normalized()
				var n1: Vector3 = (n_basis * (normals[i1] if i1 < normals.size() else Vector3.UP)).normalized()
				var n2: Vector3 = (n_basis * (normals[i2] if i2 < normals.size() else Vector3.UP)).normalized()
				_emit(left, key, p0, p1, p2, n0, n1, n2)
				_emit(right, key, Vector3(-p0.x, p0.y, p0.z), Vector3(-p1.x, p1.y, p1.z), Vector3(-p2.x, p2.y, p2.z), Vector3(-n0.x, n0.y, n0.z), Vector3(-n1.x, n1.y, n1.z), Vector3(-n2.x, n2.y, n2.z))
	var box: AABB = _batch_box(left)
	if box.size.y > 0.001:
		var factor: float = wheel_radius / (box.size.y * 0.5)
		if absf(factor - 1.0) > 0.001:
			_scale_batches(left, factor)
			_scale_batches(right, factor)


static func _batch_box(batches: Dictionary) -> AABB:
	var result: AABB = AABB()
	var first: bool = true
	for key: String in batches:
		var positions: PackedVector3Array = (batches[key] as Dictionary)["positions"] as PackedVector3Array
		for v: Vector3 in positions:
			if first:
				result = AABB(v, Vector3.ZERO)
				first = false
			else:
				result = result.expand(v)
	return result


static func _scale_batches(batches: Dictionary, factor: float) -> void:
	for key: String in batches:
		var data: Dictionary = batches[key] as Dictionary
		var positions: PackedVector3Array = data["positions"] as PackedVector3Array
		for i: int in range(positions.size()):
			positions[i] *= factor
		data["positions"] = positions
