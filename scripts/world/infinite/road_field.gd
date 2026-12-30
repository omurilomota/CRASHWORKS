class_name InfiniteRoadField
extends RefCounted
## Analytic infinite road: a smooth curve x = road_x(z) along +Z built from
## seeded sines, with elevation following the world's base terrain.
##
## The cross-section can grow into a divided highway along +Z: beyond
## `HIGHWAY_START_Z` the road widens smoothly over `HIGHWAY_RAMP` metres into
## two lanes per direction, a paved shoulder and a concrete median barrier, and
## stays like that for `HIGHWAY_LENGTH` metres. The 'highway' map uses
## `HIGHWAY_ALWAYS` so it starts inside it.

## Road half-width of the map's base road; the map sets it before the world
## builds any chunk.
static var ROAD_HALF: float = 3.6
const SHOULDER: float = 1.6
const CARVE_START: float = 5.4
const CARVE_END: float = 15.0
const NOMINAL_HALF: float = 3.6

## Divided-highway cross-section: concrete median, two 3.3 m lanes each way
## and a paved shoulder (acostamento).
const LANE_WIDTH: float = 3.3
const MEDIAN_HALF: float = 0.65
const HW_SHOULDER: float = 2.2
const LANE_OUTER: float = MEDIAN_HALF + 2.0 * LANE_WIDTH
const LANE_DIVIDER: float = MEDIAN_HALF + LANE_WIDTH
const HIGHWAY_HALF: float = LANE_OUTER + HW_SHOULDER
const LANE_CENTER: float = MEDIAN_HALF + LANE_WIDTH * 0.5

## Highway stretch on the open map: starts `HIGHWAY_OFFSET` metres after spawn.
const HIGHWAY_RAMP: float = 240.0
const HIGHWAY_LENGTH: float = 9500.0
const HIGHWAY_OFFSET: float = 2000.0
static var HIGHWAY_ALWAYS: bool = false
static var HIGHWAY_ENABLED: bool = true
static var HIGHWAY_START_Z: float = HIGHWAY_OFFSET
static var HIGHWAY_END_Z: float = HIGHWAY_OFFSET + HIGHWAY_LENGTH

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


## Applies a map profile's road width and highway behaviour to the statics.
static func configure(road_half: float, always_highway: bool, stretch: bool) -> void:
	ROAD_HALF = road_half
	HIGHWAY_ALWAYS = always_highway
	HIGHWAY_ENABLED = stretch and not always_highway
	HIGHWAY_START_Z = HIGHWAY_OFFSET
	HIGHWAY_END_Z = HIGHWAY_OFFSET + HIGHWAY_LENGTH


## Anchors the highway stretch so it opens `HIGHWAY_OFFSET` metres after spawn.
static func anchor_highway(spawn_z: float) -> void:
	if HIGHWAY_ALWAYS or not HIGHWAY_ENABLED:
		return
	HIGHWAY_START_Z = spawn_z + HIGHWAY_OFFSET
	HIGHWAY_END_Z = HIGHWAY_START_Z + HIGHWAY_LENGTH


static func highway_max_half() -> float:
	return HIGHWAY_HALF if (HIGHWAY_ALWAYS or HIGHWAY_ENABLED) else ROAD_HALF


## 0 on the normal road, 1 on the full highway, smooth over the ramp.
func highway_factor(z: float) -> float:
	if HIGHWAY_ALWAYS:
		return 1.0
	if not HIGHWAY_ENABLED:
		return 0.0
	var rise: float = smoothstep(HIGHWAY_START_Z, HIGHWAY_START_Z + HIGHWAY_RAMP, z)
	var fall: float = 1.0 - smoothstep(HIGHWAY_END_Z, HIGHWAY_END_Z + HIGHWAY_RAMP, z)
	return rise * fall


## Paved road half-width at road distance z (widens into the highway).
func half_at(z: float) -> float:
	return lerpf(ROAD_HALF, HIGHWAY_HALF, highway_factor(z))


func carve_start_at(z: float) -> float:
	return half_at(z) + 1.8


func carve_end_at(z: float) -> float:
	return carve_start_at(z) + 9.6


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
		"valid": dist < carve_end_at(zc) + 60.0,
		"dist": dist,
		"y": py,
		"half": half_at(zc),
		"z": zc,
		"pos": Vector3(px, py, zc),
		"tangent": tangent,
		"right": right,
	}
