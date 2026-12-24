class_name SleepingHouses
extends Node2D
## A small "z z" at the door of every house whose NPC sleeps inside (SPEC 11.8). View only:
## update_houses() every frame; the letters are SleepBubble's.

## Pixels above the feet line of the door tile: over the door.
const ABOVE_DOOR: int = 14

var _bubbles: Dictionary[StringName, SleepBubble] = {}


func _init() -> void:
	name = "SleepingHouses"
	z_index = 1


func update_houses(state: GameState, delta: float) -> void:
	for npc_id: StringName in state.npcs:
		var asleep: bool = is_asleep(state, npc_id)
		if asleep and not _bubbles.has(npc_id):
			var holder: Node2D = Node2D.new()
			holder.name = String(npc_id)
			add_child(holder)
			_bubbles[npc_id] = SleepBubble.new()
			holder.add_child(_bubbles[npc_id])
		if not _bubbles.has(npc_id):
			continue
		if asleep:
			(_bubbles[npc_id].get_parent() as Node2D).position = door_point(state, npc_id)
		_bubbles[npc_id].update(asleep, -ABOVE_DOOR, delta)


## True when NPC `npc_id` is in its house because it is time to be (not to hide from an enemy
## or out of the rain).
static func is_asleep(state: GameState, npc_id: StringName) -> bool:
	var npc: NpcState = state.npcs.get(npc_id, null)
	var def: NpcDef = ContentDB.npc(npc_id)
	if npc == null or def == null or not npc.inside or state.world.map == null:
		return false
	return state.world.map.dwellings.has(def.home_dwelling) and NpcLife.activity(state, def) == NpcDef.DO_INSIDE


## Middle of the bottom edge of the door tile of NPC `npc_id`'s house, in the world.
static func door_point(state: GameState, npc_id: StringName) -> Vector2:
	var door: Vector2i = NpcLife.door_of(state.world.map.dwellings[ContentDB.npc(npc_id).home_dwelling])
	return Vector2(door * WorldMap.TILE_SIZE) + Vector2(WorldMap.TILE_SIZE / 2.0, WorldMap.TILE_SIZE)
