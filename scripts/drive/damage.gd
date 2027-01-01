class_name DriveDamage
extends Node
## Progressive crash damage for the player car. Impacts drain health, parts
## drop off at thresholds, handling degrades as health falls, and repair()
## puts the car, its parts and the debris back to a clean state.

signal health_changed(health: float)
signal part_broken(part_id: String)

const MAX_HEALTH: float = 100.0
## Impacts softer than this (parking knocks, light scrapes) do nothing.
const MIN_HIT: float = 160.0
## Impulse strength that takes the largest allowed chunk of health.
const HEAVY_HIT: float = 820.0
const MIN_HIT_DAMAGE: float = 2.0
const MAX_HIT_DAMAGE: float = 26.0
const HIT_COOLDOWN: float = 0.30
const KIND_DAMAGE: Dictionary = {
	"prop": 0.55,
	"landing": 0.80,
	"boundary": 0.80,
	"traffic": 1.0,
	"solid": 1.0,
}
## Seconds a piece of debris stays in the world before it is freed.
const DEBRIS_LIFETIME: float = 14.0
## Oldest debris is recycled past this many bodies.
const MAX_DEBRIS: int = 4
## Pieces that can fall off. Each one keeps its own health: impacts wear down
## the parts near the hit, and a piece only drops when its own health is
## nearly gone or a very hard blow lands right on it.
const PARTS: Array[Dictionary] = [
	{"id": "mirror_left"},
	{"id": "mirror_right"},
	{"id": "roof_item"},
	{"id": "bumper_front"},
	{"id": "exhaust"},
	{"id": "bumper_rear"},
	{"id": "door_left"},
	{"id": "door_right"},
	{"id": "hood"},
	{"id": "trunk"},
]
## Part health at or below which it tears loose.
const PART_BREAK_HEALTH: float = 14.0
## Impact weight that can rip a part off in one blow when it lands close.
const PART_DIRECT_HIT: float = 0.9
## Hit proximity (0 far .. 1 point blank) needed for that direct tear.
const PART_DIRECT_REACH: float = 0.6
## Distance over which an impact still wears a part down.
const PART_REACH: float = 2.6
## Handling scales at zero health: weak engine, worn tires, capped top speed
## and a steady steering pull. The car still drives.
const WRECK_POWER: float = 0.45
const WRECK_GRIP: float = 0.80
const WRECK_FRONT_GRIP: float = 0.62
const WRECK_STEER_PULL: float = 0.30
const WRECK_SPEED_CAP: float = 0.58

var health: float = MAX_HEALTH
var car: DriveCar
var parts: Array[Dictionary] = []

var _broken: Array[String] = []
var _part_health: Dictionary = {}
var _debris: Array[Dictionary] = []
var _hit_cooldown: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 20261229


func setup(target: DriveCar) -> void:
	car = target
	parts.clear()
	var model: Node = target.get_node_or_null("Model") if target != null else null
	for entry: Dictionary in PARTS:
		var id: String = str(entry["id"])
		if model != null and model.has_method("supports_part") and not bool(model.call("supports_part", id)):
			continue
		parts.append(entry)
	if parts.is_empty():
		parts = PARTS.duplicate(true)
	health = MAX_HEALTH
	_hit_cooldown = 0.0
	_broken.clear()
	_reset_part_health()
	_refresh_hull()
	if model != null and model.has_signal("body_rebuilt") and not model.is_connected("body_rebuilt", _refresh_hull):
		model.connect("body_rebuilt", _refresh_hull)
	_apply_handling()
	health_changed.emit(health)


func _reset_part_health() -> void:
	_part_health.clear()
	for entry: Dictionary in parts:
		_part_health[str(entry["id"])] = MAX_HEALTH


func damage_ratio() -> float:
	return 1.0 - health / MAX_HEALTH


func is_wrecked() -> bool:
	return health <= 0.0


func broken_parts() -> Array[String]:
	var broken: Array[String] = []
	broken.assign(_broken)
	return broken


func debris_count() -> int:
	return _debris.size()


## Converts one car impact into damage. Soft hits are ignored, a single hit
## never costs more than MAX_HIT_DAMAGE and health floors at zero.
func apply_hit(strength: float, position: Vector3, kind: String) -> void:
	if strength < MIN_HIT or _hit_cooldown > 0.0:
		return
	_hit_cooldown = HIT_COOLDOWN
	var weight: float = clampf((strength - MIN_HIT) / maxf(HEAVY_HIT - MIN_HIT, 1.0), 0.0, 1.0)
	var amount: float = clampf(lerpf(MIN_HIT_DAMAGE, MAX_HIT_DAMAGE, weight) * float(KIND_DAMAGE.get(kind, 1.0)), 0.0, MAX_HIT_DAMAGE)
	_dent(position, clampf(weight, 0.2, 1.0))
	_wear_parts(position, weight, amount)
	_set_health(health - amount)


## Restores full health, puts every part back and clears the debris.
func repair() -> void:
	health = MAX_HEALTH
	_hit_cooldown = 0.0
	_broken.clear()
	_reset_part_health()
	cleanup()
	if car != null:
		var model: Node = car.get_node_or_null("Model")
		if model != null and model.has_method("restore_parts"):
			model.call("restore_parts")
	_apply_handling()
	health_changed.emit(health)


## Frees every debris body; used on repair, reset and restart.
func cleanup() -> void:
	for entry: Dictionary in _debris:
		_free_body(entry["body"] as Node)
	_debris.clear()


func _process(delta: float) -> void:
	if _hit_cooldown > 0.0:
		_hit_cooldown = maxf(_hit_cooldown - delta, 0.0)
	var index: int = _debris.size() - 1
	while index >= 0:
		var entry: Dictionary = _debris[index]
		entry["age"] = float(entry["age"]) + delta
		if float(entry["age"]) >= DEBRIS_LIFETIME:
			_release_debris(index)
		index -= 1


func _set_health(value: float) -> void:
	health = clampf(value, 0.0, MAX_HEALTH)
	_apply_handling()
	health_changed.emit(health)


## Wears down every part near the impact; a part that runs out of health or
## takes a very hard direct blow tears off.
func _wear_parts(at: Vector3, weight: float, amount: float) -> void:
	if car == null:
		return
	var model: Node = car.get_node_or_null("Model")
	for entry: Dictionary in parts:
		var id: String = str(entry["id"])
		if _broken.has(id):
			continue
		var reach: float = _part_reach(model, id, at)
		var part_hp: float = float(_part_health.get(id, MAX_HEALTH)) - amount * (0.3 + 0.9 * reach)
		_part_health[id] = maxf(part_hp, 0.0)
		if part_hp <= PART_BREAK_HEALTH or (weight >= PART_DIRECT_HIT and reach >= PART_DIRECT_REACH):
			_detach(id, at)


func _part_reach(model: Node, id: String, at: Vector3) -> float:
	var center: Vector3 = car.global_position
	if model != null and model.has_method("part_center"):
		var local_center: Vector3 = model.call("part_center", id)
		center = (model as Node3D).global_transform * local_center if model is Node3D else center + local_center
	var dist: float = Vector2(at.x - center.x, at.z - center.z).length()
	return clampf(1.0 - dist / PART_REACH, 0.0, 1.0)


## Rebuilds the car's closed collision shell from the model bounds: the lower
## body box plus the cabin box up to the roof.
func _refresh_hull() -> void:
	if car == null:
		return
	var model: Node = car.get_node_or_null("Model")
	if model == null or not model.has_method("collision_hull"):
		return
	var boxes: Array = model.call("collision_hull") as Array
	if boxes.is_empty():
		return
	for i: int in range(boxes.size()):
		var node: CollisionShape3D = null
		if i == 0:
			node = car.get_node_or_null("CollisionShape3D") as CollisionShape3D
		else:
			node = car.get_node_or_null("HullCabin") as CollisionShape3D
		if node == null:
			node = CollisionShape3D.new()
			node.name = "CollisionShape3D" if i == 0 else "HullCabin"
			car.add_child(node)
		var entry: Dictionary = boxes[i] as Dictionary
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = entry["size"] as Vector3
		node.shape = shape
		node.position = entry["center"] as Vector3
		node.disabled = false


func _dent(at: Vector3, strength: float) -> void:
	if car == null:
		return
	var model: Node = car.get_node_or_null("Model")
	if model != null and model.has_method("dent_at"):
		model.call("dent_at", at, strength)


func _detach(id: String, origin: Vector3) -> void:
	if _broken.has(id):
		return
	_broken.append(id)
	var recipe: Dictionary = {}
	if car != null:
		var model: Node = car.get_node_or_null("Model")
		if model != null and model.has_method("detach_part"):
			recipe = model.call("detach_part", id) as Dictionary
	if not recipe.is_empty():
		_spawn_debris(recipe, origin)
	part_broken.emit(id)


func _apply_handling() -> void:
	if car == null:
		return
	var ratio: float = damage_ratio()
	car.set_damage_state(
		lerpf(1.0, WRECK_POWER, ratio),
		lerpf(1.0, WRECK_GRIP, ratio),
		lerpf(0.0, WRECK_STEER_PULL, ratio),
		lerpf(1.0, WRECK_SPEED_CAP, ratio),
		lerpf(1.0, WRECK_FRONT_GRIP, ratio)
	)
	car.set_damage_visuals(ratio)


func _spawn_debris(recipe: Dictionary, origin: Vector3) -> void:
	var body: RigidBody3D = RigidBody3D.new()
	body.name = "Debris_%s" % str(recipe["id"])
	body.mass = float(recipe["mass"])
	body.collision_layer = 1
	body.collision_mask = 1
	body.set_meta("kind", "debris")
	var piece: MeshInstance3D = MeshInstance3D.new()
	piece.name = "Mesh"
	piece.mesh = recipe["mesh"] as Mesh
	body.add_child(piece)
	var box: BoxShape3D = BoxShape3D.new()
	box.size = recipe["size"] as Vector3
	var collider: CollisionShape3D = CollisionShape3D.new()
	collider.name = "Shape"
	collider.shape = box
	body.add_child(collider)
	add_child(body)
	body.global_transform = recipe["transform"] as Transform3D
	var car_velocity: Vector3 = Vector3.ZERO
	var away: Vector3 = Vector3.ZERO
	if car != null:
		body.add_collision_exception_with(car)
		car_velocity = car.linear_velocity
		away = origin - car.global_position
	away.y = 0.0
	if away.length() < 0.05:
		away = Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0))
	away = away.normalized()
	body.linear_velocity = car_velocity * 0.45 + away * _rng.randf_range(2.4, 4.2) + Vector3.UP * _rng.randf_range(1.6, 2.8)
	body.angular_velocity = Vector3(_rng.randf_range(-5.0, 5.0), _rng.randf_range(-5.0, 5.0), _rng.randf_range(-5.0, 5.0))
	_debris.append({"body": body, "age": 0.0})
	while _debris.size() > MAX_DEBRIS:
		_release_debris(0)


func _release_debris(index: int) -> void:
	if index < 0 or index >= _debris.size():
		return
	var body: Node = _debris[index]["body"] as Node
	_debris.remove_at(index)
	_free_body(body)


func _free_body(body: Node) -> void:
	if not is_instance_valid(body):
		return
	if body.get_parent() != null:
		body.get_parent().remove_child(body)
	body.queue_free()
