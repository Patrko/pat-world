class_name SnapshotJob
extends RefCounted
## Work on a snapshot (NetSnapshot) on another thread. Ask is_done() every frame, then read
## the result. A job must not be dropped while it runs: call finish() on one that is no
## longer wanted.

var _task: int = -1


func is_done() -> bool:
	if _task < 0:
		return true
	if not WorkerThreadPool.is_task_completed(_task):
		return false
	finish()
	return true


## Waits for the thread to end.
func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _start(work: Callable) -> void:
	_task = WorkerThreadPool.add_task(work, false, "co-op snapshot")
