class_name CarKit
extends RefCounted
## Refits the CC0 Kenney Car Kit bodies (models/cars/kenney) onto OPEN DRIVE's
## wheel plant and flat palette. Each style bakes once into triangle batches
## (paint, trim, chrome, plate) plus a glass batch, the two mirrored wheel
## meshes and the bounds CarModel uses for its lamps, cabin and add-on parts.
##
## The kit ships every body as one textured shell whose colour lives in the
## shared colormap atlas. Faces are classified by sampled palette colour and
## re-emitted as flat-shaded triangles in the game's own materials, so paint
## swaps stay free and no kit texture is drawn at runtime.

const KIT_DIR: String = "res://models/cars/kenney/"
const KIT_MODELS: Dictionary = {
	"coupe": "sedan-sports.glb",
	"pickup": "truck.glb",
	"hatch": "hatchback-sports.glb",
	"van": "van.glb",
}
const COLORMAP: String = KIT_DIR + "Textures/colormap.png"
## Fitted wheel width relative to the kit wheel; keeps the stance close to the
## old procedural cars without the tyres overhanging the arches.
const WHEEL_WIDTH_SCALE: float = 0.80
## Fitted wheel radius never drops below this, whatever the kit mesh reports.
const FALLBACK_WHEEL_RADIUS: float = 0.30

static var _cache: Dictionary = {}
static var _palette: Image


## Bakes the kit body for `style_id`, fitted to the wheel plant described by
## `wheel_mounts` (front pair first), `wheel_radius`, `rest_length` and
## `half_width`. Returns {} when the style has no kit model.
static func bake(style_id: String, wheel_mounts: Array[Vector3], wheel_radius: float, rest_length: float, half_width: float) -> Dictionary:
	var key: String = "%s|%.3f|%.3f|%.3f" % [style_id, wheel_radius, rest_length, half_width]
	if _cache.has(key):
		return _cache[key] as Dictionary
	if ArtistKit.has_model(style_id):
		var artist: Dictionary = ArtistKit.bake(style_id, wheel_mounts, wheel_radius, rest_length)
		if not artist.is_empty():
			_cache[key] = artist
			return artist
	if not KIT_MODELS.has(style_id):
		return {}
	var scene: PackedScene = load(KIT_DIR + str(KIT_MODELS[style_id])) as PackedScene
	if scene == null:
		return {}
	var root: Node = scene.instantiate()
	var parts: Array[Dictionary] = []
	var wheels: Array[Dictionary] = []
	_collect(root, Transform3D.IDENTITY, parts, wheels)
	if parts.is_empty() or wheels.is_empty():
		root.free()
		return {}
	var front_mount: float = minf(wheel_mounts[0].z, wheel_mounts[1].z)
	var rear_mount: float = maxf(wheel_mounts[2].z, wheel_mounts[3].z)
	var fit: Dictionary = _fit_frame(parts, wheels, front_mount, rear_mount, wheel_radius, rest_length, half_width)
	var z_min: float = float(fit["z_min"])
	var z_max: float = float(fit["z_max"])
	var body_half: float = float(fit["half_k"])
	var body: Dictionary = {}
	var glass: Dictionary = {}
	var bounds: AABB = AABB()
	var first: bool = true
	var anchor_sum: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var anchor_count: Array[int] = [0, 0, 0, 0]
	for part: Dictionary in parts:
		var mesh: Mesh = part["mesh"] as Mesh
		var xform: Transform3D = part["xform"] as Transform3D
		for surface: int in range(mesh.get_surface_count()):
			var arrays: Array = mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var count: int = indices.size() if indices.size() > 0 else verts.size()
			for k: int in range(0, count - 2, 3):
				var i0: int = indices[k] if indices.size() > 0 else k
				var i1: int = indices[k + 1] if indices.size() > 0 else k + 1
				var i2: int = indices[k + 2] if indices.size() > 0 else k + 2
				var a: Vector3 = xform * verts[i0]
				var b: Vector3 = xform * verts[i1]
				var c: Vector3 = xform * verts[i2]
				var batch: String = _face_key(a, b, c, uvs, i0, z_min, z_max, body_half)
				var p0: Vector3 = _fit_point(a, fit)
				var p1: Vector3 = _fit_point(b, fit)
				var p2: Vector3 = _fit_point(c, fit)
				var normal: Vector3 = (p2 - p0).cross(p1 - p0)
				if normal.length_squared() < 1e-12:
					continue
				normal = normal.normalized()
				_add_tri(glass if batch == "glass" else body, batch, p0, p1, p2, normal, normal, normal)
				if batch != "glass":
					var tri_box: AABB = AABB(p0, Vector3.ZERO).expand(p1).expand(p2)
					bounds = tri_box if first else bounds.merge(tri_box)
					first = false
				var lamp: int = _lamp_kind(_palette_color(uvs[i0] if i0 < uvs.size() else Vector2.ZERO))
				if lamp != 0:
					var centre: Vector3 = (p0 + p1 + p2) / 3.0
					var slot: int = (0 if lamp > 0 else 2) + (0 if centre.x < 0.0 else 1)
					anchor_sum[slot] += centre
					anchor_count[slot] += 1
	var wheel_left: Dictionary = {}
	var wheel_right: Dictionary = {}
	_bake_wheel(wheels[0]["mesh"] as Mesh, float(fit["s"]), wheel_left, wheel_right)
	root.free()
	var glass_bounds: AABB = _batch_bounds(glass)
	var anchors: Array[Vector3] = []
	for i: int in range(4):
		anchors.append(anchor_sum[i] / float(maxi(anchor_count[i], 1)))
	var result: Dictionary = {
		"body": body,
		"glass": glass,
		"wheel_left": wheel_left,
		"wheel_right": wheel_right,
		"bounds": bounds,
		"glass_bounds": glass_bounds,
		"anchors": anchors,
	}
	_cache[key] = result
	return result


static func _collect(node: Node, parent_xform: Transform3D, parts: Array[Dictionary], wheels: Array[Dictionary]) -> void:
	var xform: Transform3D = parent_xform
	if node is Node3D:
		xform = parent_xform * (node as Node3D).transform
	if node is MeshInstance3D:
		var instance: MeshInstance3D = node as MeshInstance3D
		if instance.mesh != null:
			var entry: Dictionary = {"mesh": instance.mesh, "xform": xform}
			if String(instance.name).to_lower().begins_with("wheel"):
				wheels.append(entry)
			else:
				parts.append(entry)
	for child: Node in node.get_children():
		_collect(child, xform, parts, wheels)


## Works out the piecewise fit that puts the kit axles on the game mounts and
## stretches only the span between the arches, so the wheel cut-outs stay
## circular and hug the tyres.
static func _fit_frame(parts: Array[Dictionary], wheels: Array[Dictionary], front_mount: float, rear_mount: float, wheel_radius: float, rest_length: float, half_width: float) -> Dictionary:
	var front_k: float = -INF
	var rear_k: float = INF
	var radius_k: float = FALLBACK_WHEEL_RADIUS
	var first_wheel: bool = true
	for wheel: Dictionary in wheels:
		var origin: Vector3 = (wheel["xform"] as Transform3D).origin
		front_k = maxf(front_k, origin.z)
		rear_k = minf(rear_k, origin.z)
		if first_wheel:
			var wheel_box: AABB = (wheel["xform"] as Transform3D) * (wheel["mesh"] as Mesh).get_aabb()
			radius_k = maxf(wheel_box.size.y * 0.5, 0.05)
			first_wheel = false
	var body_box: AABB = AABB()
	var first_part: bool = true
	for part: Dictionary in parts:
		var box: AABB = (part["xform"] as Transform3D) * (part["mesh"] as Mesh).get_aabb()
		if first_part:
			body_box = box
			first_part = false
		else:
			body_box = body_box.merge(box)
	var scale: float = wheel_radius / radius_k
	var front_game: float = -front_k * scale
	var rear_game: float = -rear_k * scale
	var band: float = maxf(minf(absf(front_game), absf(rear_game)) - (wheel_radius + 0.08), 0.12)
	var half_k: float = maxf(body_box.size.x * 0.5, 0.001)
	return {
		"s": scale,
		"sx": half_width / half_k,
		"ground": -(rest_length + wheel_radius),
		"off_f": front_mount - front_game,
		"off_r": rear_mount - rear_game,
		"band": band,
		"half_k": half_k,
		"z_min": body_box.position.z,
		"z_max": body_box.end.z,
	}


static func _fit_point(point: Vector3, fit: Dictionary) -> Vector3:
	var scale: float = float(fit["s"])
	var band: float = float(fit["band"])
	var z_game: float = -point.z * scale
	var blend: float = smoothstep(-band, band, z_game)
	return Vector3(
		-point.x * float(fit["sx"]),
		point.y * scale + float(fit["ground"]),
		z_game + lerpf(float(fit["off_f"]), float(fit["off_r"]), blend)
	)


## Picks the palette material for one kit triangle from its sampled colour:
## near-black is trim, bright bluish faces are glass (or chrome when they are
## the outboard door mirrors), white faces on the very nose or tail are plates
## and every saturated colour is body paint. Positions are in kit space.
static func _face_key(a: Vector3, b: Vector3, c: Vector3, uvs: PackedVector2Array, index: int, z_min: float, z_max: float, half_width: float) -> String:
	var color: Color = _palette_color(uvs[index] if index < uvs.size() else Vector2.ZERO)
	if color.v < 0.30:
		return "trim"
	if color.b > color.r and color.s < 0.35 and color.v > 0.72:
		var centroid: Vector3 = (a + b + c) / 3.0
		var normal: Vector3 = (b - a).cross(c - a).normalized()
		if absf(centroid.x) > half_width * 0.80 and absf(normal.z) > 0.85:
			return "chrome"
		var at_end: bool = centroid.z - z_min < 0.12 or z_max - centroid.z < 0.12
		if color.s < 0.16 and color.v > 0.80 and at_end and centroid.y < 0.5:
			return "plate"
		return "glass"
	if color.s < 0.16:
		return "chrome" if color.v > 0.60 else "trim"
	return "paint"


## +1 for the amber lamp faces up front, -1 for the red ones at the tail and 0
## for body paint; the kit uses these two colours as its only lamp markers.
static func _lamp_kind(color: Color) -> int:
	if color.s < 0.5 or color.v < 0.55:
		return 0
	if color.h > 0.08 and color.h < 0.20:
		return 1
	if color.h > 0.95 or color.h < 0.02:
		return -1
	return 0


static func _palette_color(uv: Vector2) -> Color:
	if _palette == null:
		var texture: Texture2D = load(COLORMAP) as Texture2D
		if texture == null:
			return Color.WHITE
		_palette = texture.get_image()
		if _palette.is_compressed():
			_palette.decompress()
	var width: int = _palette.get_width()
	var height: int = _palette.get_height()
	var x: int = clampi(int(floorf(uv.x * float(width))), 0, width - 1)
	var y: int = clampi(int(floorf(uv.y * float(height))), 0, height - 1)
	return _palette.get_pixel(x, y)


static func _add_tri(batches: Dictionary, key: String, p0: Vector3, p1: Vector3, p2: Vector3, n0: Vector3, n1: Vector3, n2: Vector3) -> void:
	if not batches.has(key):
		batches[key] = {"positions": PackedVector3Array(), "normals": PackedVector3Array()}
	var batch: Dictionary = batches[key] as Dictionary
	var positions: PackedVector3Array = batch["positions"]
	var normals: PackedVector3Array = batch["normals"]
	positions.append(p0)
	positions.append(p1)
	positions.append(p2)
	normals.append(n0)
	normals.append(n1)
	normals.append(n2)
	batch["positions"] = positions
	batch["normals"] = normals


static func _batch_bounds(batches: Dictionary) -> AABB:
	var bounds: AABB = AABB()
	var first: bool = true
	for key: String in batches:
		var positions: PackedVector3Array = (batches[key] as Dictionary)["positions"]
		for point: Vector3 in positions:
			if first:
				bounds = AABB(point, Vector3.ZERO)
				first = false
			else:
				bounds = bounds.expand(point)
	return bounds


## Centres one kit wheel, scales it to the game's tyre radius and emits a left
## and a right copy (hub facing outwards) so the same mesh serves every mount.
static func _bake_wheel(mesh: Mesh, scale: float, left: Dictionary, right: Dictionary) -> void:
	var box: AABB = mesh.get_aabb()
	var center: Vector3 = box.get_center()
	var hub_right: bool = absf(box.end.x) >= absf(box.position.x)
	var sizes: Vector3 = Vector3(scale * WHEEL_WIDTH_SCALE, scale, scale)
	var mirror: Vector3 = Vector3(-1.0, 1.0, 1.0)
	for surface: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var count: int = indices.size() if indices.size() > 0 else verts.size()
		for k: int in range(0, count - 2, 3):
			var i0: int = indices[k] if indices.size() > 0 else k
			var i1: int = indices[k + 1] if indices.size() > 0 else k + 1
			var i2: int = indices[k + 2] if indices.size() > 0 else k + 2
			var key: String = _wheel_key(_palette_color(uvs[i0] if i0 < uvs.size() else Vector2.ZERO))
			var p0: Vector3 = (verts[i0] - center) * sizes
			var p1: Vector3 = (verts[i1] - center) * sizes
			var p2: Vector3 = (verts[i2] - center) * sizes
			if hub_right:
				_emit_tri(left, key, p0 * mirror, p2 * mirror, p1 * mirror)
				_emit_tri(right, key, p0, p1, p2)
			else:
				_emit_tri(left, key, p0, p1, p2)
				_emit_tri(right, key, p0 * mirror, p2 * mirror, p1 * mirror)


## Emits one flat-shaded triangle, oriented for Godot's clockwise front faces.
static func _emit_tri(batches: Dictionary, key: String, p0: Vector3, p1: Vector3, p2: Vector3) -> void:
	var normal: Vector3 = (p2 - p0).cross(p1 - p0)
	if normal.length_squared() < 1e-12:
		return
	normal = normal.normalized()
	_add_tri(batches, key, p0, p1, p2, normal, normal, normal)


static func _wheel_key(color: Color) -> String:
	if color.v < 0.45:
		return "rubber"
	if color.v > 0.60 and color.s < 0.45:
		return "rim"
	return "rim_dark"
