class_name SnapshotPackJob
extends SnapshotJob
## Makes the snapshot of a running game: on the main thread it only copies the state
## (WorldState.frozen_copy()), the thread turns the copy into bytes and compresses them.

## The simulation tick of the copy: the client goes on with the frame of this tick.
var tick: int = 0
var packed: PackedByteArray = PackedByteArray()
var raw_size: int = 0

var _dict: Dictionary = {}
var _world: WorldState = null


func _init(state: GameState) -> void:
	tick = state.tick
	_dict = state.to_dict({"pending": true})
	_world = state.world.frozen_copy()
	_start(_run)


func _run() -> void:
	_dict["world"] = _world.to_dict()
	var raw: PackedByteArray = var_to_bytes(_dict)
	raw_size = raw.size()
	packed = raw.compress(NetSnapshot.COMPRESSION)
	_dict = {}
	_world = null
