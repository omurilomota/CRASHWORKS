class_name ProcTex
extends RefCounted
## Tiny procedural albedo textures (128 px, generated once and cached) and
## the handful of shared materials that roads and buildings use.

const SIZE: int = 128

const ROUGHNESS: Dictionary = {
	"plaster": 0.93,
	"roof": 0.88,
	"stone": 0.95,
	"wood": 0.86,
	"asphalt": 0.93,
	"dirt": 0.98,
	"concrete": 0.9,
	"water": 0.08,
}

static var _textures: Dictionary = {}
static var _materials: Dictionary = {}


static func material(key: String) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if key == "water":
		mat.albedo_color = Color(0.16, 0.34, 0.38, 0.9)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.metallic = 0.25
	else:
		mat.albedo_texture = texture(key)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.roughness = float(ROUGHNESS.get(key, 0.9))
	_materials[key] = mat
	return mat


static func texture(key: String) -> ImageTexture:
	if _textures.has(key):
		return _textures[key] as ImageTexture
	var data: PackedByteArray = PackedByteArray()
	data.resize(SIZE * SIZE * 4)
	var cursor: int = 0
	for y: int in range(SIZE):
		for x: int in range(SIZE):
			var c: Color = _pixel(key, x, y)
			data[cursor] = clampi(int(c.r * 255.0), 0, 255)
			data[cursor + 1] = clampi(int(c.g * 255.0), 0, 255)
			data[cursor + 2] = clampi(int(c.b * 255.0), 0, 255)
			data[cursor + 3] = 255
			cursor += 4
	var image: Image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, data)
	image.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(image)
	_textures[key] = tex
	return tex


static func _hash2(x: int, y: int, seed_value: int) -> float:
	var v: int = (x * 374761393 + y * 668265263 + seed_value * 1442695041) & 0x7fffffff
	v = ((v ^ (v >> 13)) * 1274126177) & 0x7fffffff
	v = v ^ (v >> 16)
	return float(v & 0xffff) / 65535.0


static func _pixel(key: String, x: int, y: int) -> Color:
	match key:
		"plaster":
			var n: float = _hash2(x, y, 1)
			var blotch: float = _hash2(x / 8, y / 8, 2)
			var b: float = 0.93 + 0.045 * n + 0.035 * (blotch - 0.5)
			return Color(b, b * 0.995, b * 0.975)
		"asphalt":
			var n: float = _hash2(x, y, 3)
			var speck: float = 1.0 if _hash2(x / 2, y / 2, 4) > 0.93 else 0.0
			var b: float = 0.84 + 0.12 * n + 0.09 * speck
			return Color(b, b, minf(b * 1.03, 1.0))
		"dirt":
			var n: float = _hash2(x, y, 5)
			var clump: float = _hash2(x / 5, y / 5, 6)
			var b: float = 0.86 + 0.10 * n + 0.10 * (clump - 0.5)
			return Color(b, b * 0.98, b * 0.95)
		"concrete":
			var n: float = _hash2(x, y, 7)
			var stain: float = _hash2(x / 16, y / 4, 8)
			var b: float = 0.9 + 0.07 * n + 0.06 * (stain - 0.5)
			return Color(b, b, b * 0.99)
		"roof":
			var row: int = y / 16
			var sx: int = x + (row % 2) * 8
			var col: int = sx / 16
			var tile: float = 0.80 + 0.16 * _hash2(row, col, 11)
			if y % 16 < 2:
				tile *= 0.70
			elif sx % 16 < 2:
				tile *= 0.82
			tile += (_hash2(x, y, 12) - 0.5) * 0.06
			return Color(tile, tile * 0.95, tile * 0.9)
		"stone":
			var row_h: int = 21
			var row: int = mini(y / row_h, 6)
			var shift: int = int(_hash2(row, 0, 21) * 16.0)
			var block_w: int = 22 + int(_hash2(row, 1, 23) * 16.0)
			var sx: int = x + shift
			var col: int = sx / block_w
			var tone: float = 0.80 + 0.16 * _hash2(row, col, 29)
			var gy: int = y - row * row_h
			if gy == 0 or gy == row_h - 1 or (sx % block_w) == 0 or (sx % block_w) == block_w - 1:
				tone *= 0.70
			tone += (_hash2(x, y, 30) - 0.5) * 0.05
			return Color(tone, tone * 0.985, tone * 0.955)
		"wood":
			var plank: int = 14
			var col: int = x / plank
			var tone: float = 0.83 + 0.09 * _hash2(col, 0, 31)
			var grain: float = _hash2(col, y / 9, 37)
			tone += (grain - 0.5) * 0.10
			if x % plank == 0:
				tone *= 0.72
			return Color(tone, tone * 0.96, tone * 0.9)
		_:
			return Color(0.95, 0.95, 0.95)
