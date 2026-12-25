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
## An animal (or a weak enemy that can be tamed) in reach, see target_at().
const KIND_ANIMAL: StringName = &"animal"
## A tree stump, or a planted sapling, that can be dug out with an axe.
const KIND_STUMP: StringName = &"stump"
const KIND_SAPLING: StringName = &"sapling"

const VERB_DISMOUNT: String = "Get off"
const VERB_DIG_OUT_STUMP: String = "Dig out stump"
const VERB_DIG_OUT_SAPLING: String = "Dig out sapling"
const VERB_NEEDS_AXE: String = "Needs an axe"
const ACTION_DISMOUNT: StringName = &"dismount"


## Feet centre of a body at `pos` with the player's collision box.
static func feet_center(pos: Vector2) -> Vector2:
	return pos - Vector2(0.0, Collision.PLAYER_BOX.y * 0.5)


## {tile: Vector2i, kind: KIND_*, id: StringName} for the player's target tile.
## `id` is the node id, the structure's "id" value, the crop id, or the dwelling's NPC
## id, or the NPC id; &"" for KIND_NONE. KIND_CROP results also have "stage": int
## (growth stage); KIND_NPC results also have "entity_id": int.
## KIND_ANIMAL results have "entity_id": int, "action": StringName (Animals.ACTION_*, or
## ACTION_DISMOUNT for the ridden horse) and "verb": String; KIND_STUMP and KIND_SAPLING
## results have "verb".
## An unknown player gives {tile: Vector2i.ZERO, kind: KIND_NONE, id: &""}.
static func target(state: GameState, player_id: int) -> Dictionary:
	if not state.players.has(player_id):
		return _result(Vector2i.ZERO, KIND_NONE, &"")
	var player: PlayerState = state.players[player_id]
	var tile: Vector2i = WorldMap.world_to_tile(feet_center(player.position)) + player.facing
	return target_at(state, player_id, tile)


## What the interact key means for player `player_id` with target tile `tile` (a co-op
## client asks for the tile in front of its predicted position); HeldItemActions.
## interact_for() makes the command from it. First that applies:
## 1. riding: the horse (get off);
## 2. an NPC on the tile, a structure with an interaction, a mature crop, the house of an
##    NPC who is inside (knock);
## 3. an animal in front of the player (Animals.in_front) to feed, collect from, saddle or
##    ride;
## 4. a live resource node on the tile;
## 5. a stump, or with an axe in hand a sapling, on the tile;
## 6. an animal in front to pet or to tell to stay or follow;
## 7. an NPC close by (the result is what the tile holds, contents());
## 8. a wild animal in front that can be tamed, to look what it likes;
## 9. with nothing there, the teleporter under the feet;
## 10. whatever else the tile holds.
static func target_at(state: GameState, player_id: int, tile: Vector2i) -> Dictionary:
	var player: PlayerState = state.players.get(player_id, null)
	var there: Dictionary = contents(state, tile)
	if player == null:
		return there
	if player.mount != 0:
		var horse: EntityState = Riding.mount_of(state, player)
		if horse != null:
			return _animal_result(tile, horse, ACTION_DISMOUNT, VERB_DISMOUNT)
	if comes_first(state, there):
		return there
	var animal: EntityState = Animals.in_front(state, player, Animals.USEFUL)
	if animal == null:
		if there["kind"] == KIND_NODE:
			return there
		if there["kind"] == KIND_NONE:
			var digging: Dictionary = _digging_result(state, player, tile)
			if not digging.is_empty():
				return digging
		animal = Animals.in_front(state, player, Animals.SOCIAL)
		if animal == null and Npcs.nearest_in_reach(state, player) == null:
			animal = Animals.in_front(state, player, Animals.LOOKING)
	if animal == null:
		return _under_feet(state, player, there)
	var action: StringName = Animals.action_for(state, player, animal)
	return _animal_result(tile, animal, action, Animals.verb_of(animal, action))


## `there`, or the teleporter `player` stands on when there is nothing in front and nobody to
## talk to: after a jump the same key goes back.
static func _under_feet(state: GameState, player: PlayerState, there: Dictionary) -> Dictionary:
	var feet: Vector2i = WorldMap.world_to_tile(feet_center(player.position))
	if there["kind"] != KIND_NONE or Teleporters.link_of(state.world, feet) == Teleporters.NO_LINK \
			or Npcs.nearest_in_reach(state, player) != null:
		return there
	return contents(state, feet)


## True when what is on a tile (a contents() result) goes before the animals: an NPC, a
## structure with an interaction, a mature crop or a door to knock on.
static func comes_first(state: GameState, there: Dictionary) -> bool:
	match there["kind"]:
		KIND_NPC:
			return true
		KIND_STRUCTURE:
			var def: StructureDef = ContentDB.structure(SerialUtil.to_string_name(there["id"]))
			var on: Vector2i = there["tile"]
			return def != null and (def.interact != StructureDef.INTERACT_NONE or Campfires.is_out(state.world, on))
		KIND_CROP:
			var tile: Vector2i = there["tile"]
			return Farming.is_mature(state, tile)
		KIND_DWELLING:
			return SerialUtil.to_bool(there.get("knock"), false)
	return false


## The result for a stump or sapling on `tile`; {} when there is nothing to dig out.
static func _digging_result(state: GameState, player: PlayerState, tile: Vector2i) -> Dictionary:
	var with_axe: bool = Stumps.holds_axe(player)
	var result: Dictionary = {}
	if state.world.is_sapling(tile) and with_axe:
		result = _result(tile, KIND_SAPLING, state.world.node_id_at(tile))
		result["verb"] = VERB_DIG_OUT_SAPLING
	elif Stumps.stump_at(state.world, tile) != null:
		result = _result(tile, KIND_STUMP, state.world.node_id_at(tile))
		result["verb"] = VERB_DIG_OUT_STUMP if with_axe else VERB_NEEDS_AXE
	return result


static func _animal_result(tile: Vector2i, animal: EntityState, action: StringName, verb: String) -> Dictionary:
	var result: Dictionary = _result(tile, KIND_ANIMAL, animal.def_id)
	result["entity_id"] = animal.id
	result["action"] = action
	result["verb"] = verb
	return result


## {tile, kind, id} describing what `tile` holds (see target()).
static func contents(state: GameState, tile: Vector2i) -> Dictionary:
	var npc_body: EntityState = Npcs.at_tile(state, tile)
	if npc_body != null:
		var npc_result: Dictionary = _result(tile, KIND_NPC, npc_body.def_id)
		npc_result["entity_id"] = npc_body.id
		return npc_result
	if state.world.structures.has(tile):
		var structure: Dictionary = state.world.structures[tile]
		var built: Dictionary = _result(tile, KIND_STRUCTURE, SerialUtil.to_string_name(structure.get("id")))
		if Campfires.is_out(state.world, tile):
			built["verb"] = Campfires.VERB_RELIGHT
		return built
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
