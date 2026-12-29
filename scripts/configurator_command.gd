class_name ConfiguratorCommand
extends RefCounted
## Executable/undoable configuration command. Callables capture stable obstacle
## uids rather than freed node references, so delete undo/redo is safe.

var label: String = ""
var execute_callback: Callable
var undo_callback: Callable


func _init(p_label: String = "", p_execute: Callable = Callable(), p_undo: Callable = Callable()) -> void:
	label = p_label
	execute_callback = p_execute
	undo_callback = p_undo


func execute() -> void:
	if execute_callback.is_valid():
		execute_callback.call()


func undo() -> void:
	if undo_callback.is_valid():
		undo_callback.call()
