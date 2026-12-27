extends Node
## Focused regression test for allocation reuse in the debris pool.

var failures: Array[String] = []
var pool: DebrisPool


func _ready() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures.append(message)
	printerr("DEBRIS_FAIL: ", message)


func _run() -> void:
	pool = DebrisPool.new()
	add_child(pool)
	pool.setup(3)
	_check(pool.bodies.size() == 3, "pool did not allocate the requested bodies")
	var first: RigidBody3D = pool.spawn(Vector3.ZERO, Vector3.ONE, Color(1.0, 0.4, 0.1))
	if first == null:
		_check(false, "first pooled spawn failed")
		await _finish()
		return
	var body_id: int = first.get_instance_id()
	var mesh: BoxMesh = pool.meshes[0].mesh as BoxMesh
	var mesh_id: int = mesh.get_instance_id() if mesh != null else 0
	_check(mesh != null, "pooled spawn has no BoxMesh")
	_check(pool.active_count() == 1, "first spawn was not active")
	pool.deactivate(first)
	_check(not bool(first.get_meta("active", true)), "deactivate left the body active")
	_check(not first.visible, "deactivate left the body visible")
	await get_tree().process_frame
	await get_tree().physics_frame
	var second: RigidBody3D = pool.spawn(Vector3(1.0, 2.0, 3.0), Vector3(2.0, 0.0, 1.0), Color(0.1, 0.5, 1.0), true)
	if second == null:
		_check(false, "pooled body was not reusable")
	else:
		_check(second.get_instance_id() == body_id, "spawn allocated a different body")
		_check(pool.meshes[0].mesh == mesh, "spawn replaced the BoxMesh resource")
		_check(mesh != null and pool.meshes[0].mesh.get_instance_id() == mesh_id, "mesh instance identity changed")
		var resized: BoxMesh = pool.meshes[0].mesh as BoxMesh
		_check(resized != null and resized.size.is_equal_approx(pool.shapes[0].size), "mesh and collision shape sizes diverged")
		_check(second.visible and bool(second.get_meta("active", false)), "reused body was not reactivated")

	# Fill the fixed allocation, verify the cap, then force oldest-first reuse.
	pool.spawn(Vector3(2.0, 1.0, 0.0), Vector3.ZERO, Color.WHITE)
	pool.spawn(Vector3(3.0, 1.0, 0.0), Vector3.ZERO, Color.WHITE)
	_check(pool.active_count() == 3, "pool exceeded its configured size")
	_check(pool.spawn(Vector3.ZERO, Vector3.ZERO, Color.WHITE) == null, "pool accepted a body above its cap")
	pool.deactivate_oldest(1)
	_check(pool.active_count() == 2, "deactivate_oldest did not free one slot")
	var reused: RigidBody3D = pool.spawn(Vector3.ZERO, Vector3.ZERO, Color.WHITE)
	_check(reused != null and reused.get_instance_id() == body_id, "freed slot was not reused")
	pool.max_active = 1
	pool.trim_to_limit()
	_check(pool.active_count() == 1, "trim_to_limit did not enforce the reduced limit")
	pool.reset_pool()
	_check(pool.active_count() == 0, "reset_pool left active bodies")
	for body: RigidBody3D in pool.bodies:
		_check(not body.visible and not bool(body.get_meta("active", true)), "reset_pool left a body visible or active")
	await _finish()


func _finish() -> void:
	await get_tree().process_frame
	if pool != null and is_instance_valid(pool):
		for mesh_instance: MeshInstance3D in pool.meshes:
			if is_instance_valid(mesh_instance):
				mesh_instance.mesh = null
		pool.free()
		pool = null
	AudioManager.stop_all()
	OS.delay_msec(250)
	await get_tree().process_frame
	await get_tree().process_frame
	print("DEBRIS_POOL_FAILURES=", failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
