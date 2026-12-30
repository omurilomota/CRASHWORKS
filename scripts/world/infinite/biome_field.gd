class_name InfiniteBiomeField
extends RefCounted
## Slow biome field: seeded low-frequency value noise picks between the three
## DriveRegion ids with smooth weight bands so biomes blend instead of cutting.

const VALE: int = 0
const ALPINE: int = 1
const COAST: int = 2
const IDS: Array[String] = ["vale_sereno", "alta_montanha", "costa_dourada"]

const NOISE_A_CELL: float = 560.0
const NOISE_B_CELL: float = 620.0
const BAND_LOW: float = 0.46
const BAND_HIGH: float = 0.64


static func hash01(ix: int, iz: int, salt: int) -> float:
	var h: int = (ix * 73856093) ^ (iz * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0


static func hash_int(ix: int, iz: int, salt: int) -> int:
	return int(hash01(ix, iz, salt) * 2147483647.0)


static func noise(x: float, z: float, cell: float, salt: int) -> float:
	var fx: float = x / cell
	var fz: float = z / cell
	var ix: int = floori(fx)
	var iz: int = floori(fz)
	var tx: float = fx - float(ix)
	var tz: float = fz - float(iz)
	tx = tx * tx * (3.0 - 2.0 * tx)
	tz = tz * tz * (3.0 - 2.0 * tz)
	var a: float = hash01(ix, iz, salt)
	var b: float = hash01(ix + 1, iz, salt)
	var c: float = hash01(ix, iz + 1, salt)
	var d: float = hash01(ix + 1, iz + 1, salt)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)


## Weights (vale, alpine, coast) that always sum to 1.
func weights(x: float, z: float) -> Vector3:
	var alpine: float = smoothstep(BAND_LOW, BAND_HIGH, noise(x, z, NOISE_A_CELL, 11))
	var coast: float = smoothstep(BAND_LOW, BAND_HIGH, noise(x, z, NOISE_B_CELL, 23)) * (1.0 - alpine)
	return Vector3(1.0 - alpine - coast, alpine, coast)


func biome_at(x: float, z: float) -> String:
	var w: Vector3 = weights(x, z)
	if w.y >= w.x and w.y >= w.z:
		return IDS[ALPINE]
	if w.z >= w.x:
		return IDS[COAST]
	return IDS[VALE]
