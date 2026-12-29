class_name ReplayRecorder
extends Node
## Fixed-step transform/event recorder. sample() remains a binary search so
## scrubbing does not depend on frame order or linear id lookups.

enum EventType { LAUNCH, IMPACT, PART_BREAK, EJECT, EXPLOSION, REST }

const MAX_FRAMES: int = 1800
const FIXED_STEP: float = 1.0 / 60.0

var frames: Array[Dictionary] = []
var recording: bool = false
var clock: float = 0.0
var world_ref: Node
var _marker_cache: Array[Dictionary] = []
var _markers_dirty: bool = true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func start() -> void:
	frames.clear()
	_marker_cache.clear()
	_markers_dirty = true
	clock = 0.0
	recording = true
	_capture_frame()


func stop() -> void:
	recording = false


func clear() -> void:
	recording = false
	frames.clear()
	_marker_cache.clear()
	_markers_dirty = true
	clock = 0.0


func load_frames(source_frames: Array) -> void:
	# History replays are in-memory only. Keep the binary sample contract and
	# never serialize these frames into the v2 save file.
	frames.clear()
	for value: Variant in source_frames:
		if typeof(value) == TYPE_DICTIONARY:
			frames.append((value as Dictionary).duplicate(true))
	clock = duration()
	recording = false
	_marker_cache.clear()
	_markers_dirty = true


func _physics_process(_delta: float) -> void:
	if not recording:
		return
	clock += FIXED_STEP
	_capture_frame()
	if frames.size() >= MAX_FRAMES:
		recording = false


func _capture_frame() -> void:
	var entries: Array[Dictionary] = []
	for node: Node in get_tree().get_nodes_in_group("replay_body"):
		if node is RigidBody3D:
			var body: RigidBody3D = node
			if is_instance_valid(body) and body.is_visible_in_tree():
				var body_id: int = int(world_ref.call("replay_id_for", body)) if world_ref != null and world_ref.has_method("replay_id_for") else body.get_instance_id()
				entries.append({"id": body_id, "transform": body.global_transform})
	var props: Array[Dictionary] = []
	for node: Node in get_tree().get_nodes_in_group("replay_prop"):
		if node is Node3D:
			var prop: Node3D = node
			var prop_id: int = int(world_ref.call("replay_id_for", prop)) if world_ref != null and world_ref.has_method("replay_id_for") else prop.get_instance_id()
			props.append({"id": prop_id, "visible": prop.visible, "transform": prop.transform})
	var trauma: float = 0.0
	var chassis_speed: float = 0.0
	if world_ref != null and is_instance_valid(world_ref):
		var director: Node = world_ref.get("impact_director") as Node
		if director != null:
			trauma = float(director.get("trauma"))
		var vehicle: Node = world_ref.get("vehicle") as Node
		if vehicle != null:
			var chassis: RigidBody3D = vehicle.get("chassis") as RigidBody3D
			if chassis != null:
				chassis_speed = chassis.linear_velocity.length()
	frames.append({
		"time": clock,
		"entries": entries,
		"props": props,
		"events": [],
		"trauma": trauma,
		"chassis_speed": chassis_speed,
	})


func record_event(event_name: String, point: Vector3 = Vector3.ZERO, impulse: float = 0.0) -> void:
	if not recording:
		return
	if frames.is_empty():
		_capture_frame()
	var event_type: int = EventType.IMPACT
	match event_name:
		"launch":
			event_type = EventType.LAUNCH
		"impact":
			event_type = EventType.IMPACT
		"part_break":
			event_type = EventType.PART_BREAK
		"eject":
			event_type = EventType.EJECT
		"explosion":
			event_type = EventType.EXPLOSION
		"rest":
			event_type = EventType.REST
	var frame: Dictionary = frames[frames.size() - 1]
	var events: Array = frame.get("events", [])
	events.append({"type": event_type, "kind": event_name, "time": clock, "point": point, "impulse": impulse})
	frame["events"] = events
	frames[frames.size() - 1] = frame
	_markers_dirty = true


func duration() -> float:
	if frames.is_empty():
		return 0.0
	return float(frames[frames.size() - 1]["time"])


func frame_count() -> int:
	return frames.size()


func sample(time_value: float) -> Dictionary:
	if frames.is_empty():
		return {}
	if time_value <= 0.0:
		return frames[0]
	if time_value >= duration():
		return frames[frames.size() - 1]
	# Binary search keeps scrubbing cheap even at the 1800-frame cap.
	var low: int = 0
	var high: int = frames.size() - 1
	while low <= high:
		var middle: int = int((low + high) * 0.5)
		var middle_time: float = float(frames[middle]["time"])
		if middle_time < time_value:
			low = middle + 1
		elif middle_time > time_value:
			high = middle - 1
		else:
			return frames[middle]
	var index: int = clampi(high, 0, frames.size() - 1)
	return frames[index]


func markers() -> Array[Dictionary]:
	if not _markers_dirty:
		return _marker_cache
	_marker_cache.clear()
	for frame: Dictionary in frames:
		var events: Array = frame.get("events", [])
		for event_value: Variant in events:
			if typeof(event_value) == TYPE_DICTIONARY:
				_marker_cache.append((event_value as Dictionary).duplicate())
	_markers_dirty = false
	return _marker_cache


func events_between(start_time: float, end_time: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for marker: Dictionary in markers():
		var time_value: float = float(marker.get("time", 0.0))
		if time_value >= start_time and time_value <= end_time:
			result.append(marker)
	return result


func frame_at_fixed_step(step: int) -> Dictionary:
	if frames.is_empty():
		return {}
	var index: int = clampi(step, 0, frames.size() - 1)
	return frames[index]
