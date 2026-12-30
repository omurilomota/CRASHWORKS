class_name InfiniteRoadField
extends RefCounted
## Analytic infinite road: a smooth curve x = road_x(z) along +Z built from
## seeded sines, with elevation following the world's base terrain.

## Road half-width; the map sets it before the world builds any chunk.
static var ROAD_HALF: float = 3.6
const SHOULDER: float = 1.6
const CARVE_START: float = 5.4
const CARVE_END: float = 15.0
const NOMINAL_HALF: float = 3.6

const AMP_A: float = 12.0
const AMP_B: float = 8.0
const AMP_C: float = 5.0
const WAVE_A: float = TAU / 520.0
const WAVE_B: float = TAU / 380.0
const WAVE_C: float = TAU / 300.0
const PHASE_A: float = 0.7
const PHASE_B: float = 2.1
const PHASE_C: float = 4.3

var base_height: Callable = Callable()


func road_x(z: float) -> float:
	return AMP_A * sin(z * WAVE_A + PHASE_A) + AMP_B * sin(z * WAVE_B + PHASE_B) + AMP_C * sin(z * WAVE_C + PHASE_C)


func road_dx(z: float) -> float:
	return AMP_A * WAVE_A * cos(z * WAVE_A + PHASE_A) + AMP_B * WAVE_B * cos(z * WAVE_B + PHASE_B) + AMP_C * WAVE_C * cos(z * WAVE_C + PHASE_C)


func road_y(z: float) -> float:
	var x: float = road_x(z)
	if base_height.is_valid():
		return float(base_height.call(x, z))
	return 0.0


## Lateral distance to the centreline using the road's horizontal direction;
## good to ~3% because the serpentine slope stays under 0.4.
func lateral(x: float, z: float) -> float:
	var rx: float = road_x(z)
	var dx: float = road_dx(z)
	return absf(x - rx) / sqrt(1.0 + dx * dx)


## Closest sample on the road curve to a world point.
func nearest_z(x: float, z: float) -> float:
	var zc: float = z
	for _k: int in range(4):
		var dx: float = road_dx(zc)
		zc -= ((road_x(zc) - x) * dx + (zc - z)) / (1.0 + dx * dx)
	return zc


func road_point(z: float) -> Dictionary:
	var x: float = road_x(z)
	var y: float = road_y(z)
	var dx: float = road_dx(z)
	var tangent: Vector3 = Vector3(dx, 0.0, 1.0).normalized()
	var right: Vector3 = Vector3(tangent.z, 0.0, -tangent.x)
	return {"pos": Vector3(x, y, z), "tangent": tangent, "right": right, "y": y, "z": z}


func nearest_road(pos: Vector3) -> Dictionary:
	var zc: float = nearest_z(pos.x, pos.z)
	var px: float = road_x(zc)
	var py: float = road_y(zc)
	var dz: float = pos.z - zc
	var dx: float = pos.x - px
	var dist: float = sqrt(dx * dx + dz * dz)
	var slope: float = road_dx(zc)
	var tangent: Vector3 = Vector3(slope, 0.0, 1.0).normalized()
	var right: Vector3 = Vector3(tangent.z, 0.0, -tangent.x)
	return {
		"valid": dist < CARVE_END + 60.0,
		"dist": dist,
		"y": py,
		"half": NOMINAL_HALF,
		"z": zc,
		"pos": Vector3(px, py, zc),
		"tangent": tangent,
		"right": right,
	}
