class_name UpdateFiles
extends RefCounted
## The few things UpdateInstaller does to the computer, one method each, so tests can let any
## of them fail or "crash". Every method says whether it worked and never raises an error.


func exists(path: String) -> bool:
	return FileAccess.file_exists(path)


## Deletes a file; true when it is gone (or was never there).
func remove(path: String) -> bool:
	if not exists(path):
		return true
	return DirAccess.remove_absolute(path) == OK and not exists(path)


## Renames a file in its folder. Never replaces one: false when `to` exists.
func move(from: String, to: String) -> bool:
	if not exists(from) or exists(to):
		return false
	return DirAccess.rename_absolute(from, to) == OK


## Starts the program at `path` on its own; it goes on when this one ends.
func start(path: String) -> bool:
	return OS.create_process(path, OS.get_cmdline_args()) > 0


func wait(milliseconds: int) -> void:
	OS.delay_msec(milliseconds)
