class_name ReplayRecorder
extends Node
## Fixed-step transform recorder. It records visible rigid bodies only; the
## debris pool remains allocated so bodies spawned during a run can be replayed.

const MAX_FRAMES: int = 1200
const FIXED_STEP: float = 1.0 / 60.0

var frames: Array[Dictionary] = []
var recording: bool = false
var clock: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func start() -> void:
	frames.clear()
	clock = 0.0
	recording = true
	_capture_frame()


func stop() -> void:
	recording = false


func clear() -> void:
	recording = false
	frames.clear()
	clock = 0.0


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
				entries.append({"id": body.get_instance_id(), "transform": body.global_transform})
	var props: Array[Dictionary] = []
	for node: Node in get_tree().get_nodes_in_group("replay_prop"):
		if node is Node3D:
			var prop: Node3D = node
			props.append({"id": prop.get_instance_id(), "visible": prop.visible, "transform": prop.transform})
	frames.append({"time": clock, "entries": entries, "props": props})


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
	# Binary search keeps scrubbing cheap even at the 1200-frame cap.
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
