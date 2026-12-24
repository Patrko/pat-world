class_name PlantedTrees
extends RefCounted
## How trees planted by players look while they grow (SPEC 11.4): STAGES pictures, one per
## third of the time from planting (WorldState.planted "planted_tick") to being grown (the
## node's "regrow_tick"). Pure; used by WorldView.

const ART: String = "res://assets/placeholder/nodes/sapling.png"
const STAGES: int = 3
## Events that plant a resource node or take one away for good on their "tile".
const EVENTS: Array[StringName] = [&"sapling_planted", &"sapling_removed", &"stump_removed"]


## Growth stage (0 .. STAGES - 1) at `now` of a tree planted at `planted` that is grown at
## `grown`.
static func stage_at(planted: int, grown: int, now: int) -> int:
	if grown <= planted:
		return STAGES - 1
	return clampi(int(float(now - planted) / float(grown - planted) * float(STAGES)), 0, STAGES - 1)


static func stage_of(world: WorldState, tile: Vector2i, now: int) -> int:
	var entry: Dictionary = world.planted.get(tile, {})
	var node: Dictionary = world.node_state.get(tile, {})
	return stage_at(SerialUtil.to_int(entry.get("planted_tick"), 0), SerialUtil.to_int(node.get("regrow_tick"), 0), now)
