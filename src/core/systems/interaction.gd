class_name Interaction
extends RefCounted
## What a player would interact with (gather, build, talk): the tile in front of its
## feet. Static and pure: reads GameState, never changes it.
##
## The feet centre is the centre of the player's collision box (Collision.PLAYER_BOX);
## the target tile is the tile next to the one under the feet centre, in the facing
## direction. Contents are checked in this order: an NPC whose feet centre is on the
## tile (Npcs.at_tile), a structure, a crop, a resource node
## that is not depleted, an NPC dwelling footprint, else nothing. A depleted node
## (stump, picked bush, gathered rock) counts as nothing until it regrows. Tilled soil
## without a crop is plain ground (nothing). A boss lair footprint counts as nothing
## for now.

const KIND_NODE: StringName = &"node"
const KIND_STRUCTURE: StringName = &"structure"
const KIND_CROP: StringName = &"crop"
const KIND_DWELLING: StringName = &"dwelling"
const KIND_NPC: StringName = &"npc"
const KIND_NONE: StringName = &"none"


## Feet centre of a body at `pos` with the player's collision box.
static func feet_center(pos: Vector2) -> Vector2:
	return pos - Vector2(0.0, Collision.PLAYER_BOX.y * 0.5)


## {tile: Vector2i, kind: KIND_*, id: StringName} for the player's target tile.
## `id` is the node id, the structure's "id" value, the crop id, or the dwelling's NPC
## id, or the NPC id; &"" for KIND_NONE. KIND_CROP results also have "stage": int
## (growth stage); KIND_NPC results also have "entity_id": int.
## An unknown player gives {tile: Vector2i.ZERO, kind: KIND_NONE, id: &""}.
static func target(state: GameState, player_id: int) -> Dictionary:
	if not state.players.has(player_id):
		return _result(Vector2i.ZERO, KIND_NONE, &"")
	var player: PlayerState = state.players[player_id]
	var tile: Vector2i = WorldMap.world_to_tile(feet_center(player.position)) + player.facing
	return contents(state, tile)


## {tile, kind, id} describing what `tile` holds (see target()).
static func contents(state: GameState, tile: Vector2i) -> Dictionary:
	var npc_body: EntityState = Npcs.at_tile(state, tile)
	if npc_body != null:
		var npc_result: Dictionary = _result(tile, KIND_NPC, npc_body.def_id)
		npc_result["entity_id"] = npc_body.id
		return npc_result
	if state.world.structures.has(tile):
		var structure: Dictionary = state.world.structures[tile]
		return _result(tile, KIND_STRUCTURE, SerialUtil.to_string_name(structure.get("id")))
	if state.world.crops.has(tile):
		var crop: Dictionary = state.world.crops[tile]
		var result: Dictionary = _result(tile, KIND_CROP, SerialUtil.to_string_name(crop.get("crop_id")))
		result["stage"] = SerialUtil.to_int(crop.get("stage"), 0)
		return result
	var map: WorldMap = state.world.map
	if map != null:
		var node_id: StringName = state.world.live_node_at(tile)
		if not node_id.is_empty():
			return _result(tile, KIND_NODE, node_id)
		for npc: StringName in map.dwellings:
			if map.dwellings[npc].has_point(tile):
				var house: Dictionary = _result(tile, KIND_DWELLING, npc)
				if not NpcLife.inside_at(state, tile).is_empty():
					house["knock"] = true
				return house
	return _result(tile, KIND_NONE, &"")


static func _result(tile: Vector2i, kind: StringName, id: StringName) -> Dictionary:
	return {"tile": tile, "kind": kind, "id": id}
