extends Node3D
class_name PoliceUnit
## Highway speed trap: a patrol cruiser appears behind the player when they
## hold a very high speed inside the highway stretch. Slowing down pays a fine
## and ends the chase; leaving the highway or outrunning the cruiser also ends
## it. After a chase the unit rests before it can trigger again.

signal chase_started()
signal chase_ended(fined: bool)

enum State { IDLE, CHASING, COOLDOWN }

const SPEED_LIMIT_KMH: float = 190.0
const TRIGGER_TIME: float = 2.0
const FINE_KMH: float = 60.0
const FINE_TIME: float = 2.0
const START_GAP: float = 38.0
const CLOSE_GAP: float = 11.0
const CLOSE_SPEED: float = 4.5
const ESCAPE_KMH: float = 235.0
const ESCAPE_GROW: float = 0.35
const LOSE_DISTANCE: float = 120.0
const LOSE_TIME: float = 8.0
const COOLDOWN_TIME: float = 45.0
const RIDE_HEIGHT: float = 0.645
const WHEEL_REST: float = 0.34
const BLINK_HZ: float = 5.0

var world: DriveWorld
var car: DriveCar
var traffic: DriveTraffic
var state: int = State.IDLE
var cruiser: Node3D

var _fast_time: float = 0.0
var _fine_time: float = 0.0
var _away_time: float = 0.0
var _cooldown: float = 0.0
var _gap: float = START_GAP
var _blink: float = 0.0
var _lights: Array[MeshInstance3D] = []


func setup(world_value: DriveWorld, car_value: DriveCar, traffic_value: DriveTraffic) -> void:
	world = world_value
	car = car_value
	traffic = traffic_value
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_build_cruiser()
	_set_cruiser_visible(false)


func is_chasing() -> bool:
	return state == State.CHASING


## Seconds until the unit can start another chase (0 while idle or chasing).
func cooldown_left() -> float:
	return _cooldown if state == State.COOLDOWN else 0.0


func _process(delta: float) -> void:
	if world == null or car == null or world.infinite == null:
		return
	match state:
		State.IDLE:
			_update_idle(delta)
		State.CHASING:
			_update_chase(delta)
		State.COOLDOWN:
			_cooldown = maxf(0.0, _cooldown - delta)
			if _cooldown <= 0.0:
				state = State.IDLE


func _update_idle(delta: float) -> void:
	if not _on_highway(car.global_position.z):
		_fast_time = 0.0
		return
	if car.speed_kmh() > SPEED_LIMIT_KMH:
		_fast_time += delta
	else:
		_fast_time = maxf(0.0, _fast_time - delta * 2.0)
	if _fast_time >= TRIGGER_TIME:
		_begin_chase()


func _begin_chase() -> void:
	state = State.CHASING
	_gap = START_GAP
	_fine_time = 0.0
	_away_time = 0.0
	_blink = 0.0
	_set_cruiser_visible(true)
	chase_started.emit()


func _update_chase(delta: float) -> void:
	_blink += delta
	var coord: Dictionary = world.infinite.nearest_road(car.global_position)
	if not bool(coord.get("valid", false)):
		_end_chase(false)
		return
	var player_z: float = float(coord["z"])
	var lateral: float = _lateral_of(car.global_position, coord)
	var speed_kmh: float = car.speed_kmh()
	var gap_rate: float = -CLOSE_SPEED
	if speed_kmh > ESCAPE_KMH:
		gap_rate += (speed_kmh - ESCAPE_KMH) * ESCAPE_GROW
	_gap = clampf(_gap + gap_rate * delta, CLOSE_GAP, LOSE_DISTANCE + 5.0)
	_move_cruiser(player_z - _gap, lateral)
	if not _on_highway(player_z):
		_away_time += delta
		_fine_time = 0.0
	elif speed_kmh <= FINE_KMH:
		_fine_time += delta
		_away_time = 0.0
	else:
		_fine_time = maxf(0.0, _fine_time - delta)
		_away_time = 0.0
	if _gap >= LOSE_DISTANCE:
		_away_time += delta
	if _fine_time >= FINE_TIME:
		_end_chase(true)
	elif _away_time >= LOSE_TIME:
		_end_chase(false)


func _end_chase(fined: bool) -> void:
	state = State.COOLDOWN
	_cooldown = COOLDOWN_TIME
	_set_cruiser_visible(false)
	chase_ended.emit(fined)


func _on_highway(z: float) -> bool:
	return float(world.infinite.highway_factor(z)) > 0.5


func _lateral_of(point: Vector3, coord: Dictionary) -> float:
	var pos: Vector3 = coord["pos"] as Vector3
	var right: Vector3 = coord["right"] as Vector3
	var rel: Vector3 = point - pos
	return rel.x * right.x + rel.z * right.z


func _move_cruiser(progress: float, lateral: float) -> void:
	var point: Dictionary = world.infinite.road_point(progress)
	var center: Vector3 = point["pos"] as Vector3
	var right: Vector3 = point["right"] as Vector3
	var tangent: Vector3 = point["tangent"] as Vector3
	var position: Vector3 = center + right * lateral + Vector3(0.0, RIDE_HEIGHT, 0.0)
	var yaw: float = atan2(-tangent.x, -tangent.z)
	cruiser.global_transform = Transform3D(Basis(Vector3.UP, yaw), position)
	var flash: bool = int(_blink * BLINK_HZ) % 2 == 0
	for i: int in range(_lights.size()):
		_lights[i].visible = flash if i == 0 else not flash


func _set_cruiser_visible(on: bool) -> void:
	if cruiser != null:
		cruiser.visible = on


func _build_cruiser() -> void:
	cruiser = Node3D.new()
	cruiser.name = "Cruiser"
	add_child(cruiser)
	var shell: MeshInstance3D = MeshInstance3D.new()
	shell.name = "Body"
	if traffic != null:
		shell.mesh = traffic.police_cruiser_mesh()
	cruiser.add_child(shell)
	var wheel_mesh: Mesh = traffic.cruiser_wheel_mesh() if traffic != null else null
	if wheel_mesh != null:
		for mount: Vector3 in DriveTraffic.WHEEL_MOUNTS:
			var wheel: MeshInstance3D = MeshInstance3D.new()
			wheel.mesh = wheel_mesh
			wheel.position = mount - Vector3(0.0, WHEEL_REST, 0.0)
			wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cruiser.add_child(wheel)
	if shell.mesh != null:
		_build_lights(shell.mesh.get_aabb())


## Red/blue roof bar on top of the coupe shell.
func _build_lights(aabb: AABB) -> void:
	var bar: BoxMesh = BoxMesh.new()
	bar.size = Vector3(0.3, 0.09, 0.16)
	var roof: float = aabb.position.y + aabb.size.y + 0.05
	for i: int in range(2):
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color("ff2a2a") if i == 0 else Color("2f6bff")
		var light: MeshInstance3D = MeshInstance3D.new()
		light.name = "Red" if i == 0 else "Blue"
		light.mesh = bar
		light.material_override = material
		light.position = Vector3(-0.17 if i == 0 else 0.17, roof, aabb.get_center().z - 0.1)
		light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cruiser.add_child(light)
		_lights.append(light)
