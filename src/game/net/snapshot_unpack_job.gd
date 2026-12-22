class_name SnapshotUnpackJob
extends SnapshotJob
## Turns a received snapshot into a GameState with its map (NetSnapshot.unpack). Generating a
## map takes about half a second; the client's own map is reused when it is the same.

## The state, or null when the data was no good (`problem` says why).
var state: GameState = null
var problem: String = ""

var _packed: PackedByteArray
var _raw_size: int
var _map: WorldMap


## `map`: the map the client already has, or null.
func _init(packed: PackedByteArray, raw_size: int, map: WorldMap) -> void:
	_packed = packed
	_raw_size = raw_size
	_map = map
	# Load the definitions here: the thread then only reads them.
	ContentDB.get_default()
	_start(_run)


func _run() -> void:
	var out: Array[GameState] = []
	problem = NetSnapshot.unpack(_packed, _raw_size, _map, out)
	if problem.is_empty():
		state = out[0]
	_packed = PackedByteArray()
