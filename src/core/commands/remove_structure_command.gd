class_name RemoveStructureCommand
extends Command
## Picks up the structure on `tile` with the held hammer (SPEC 4.7, 11.5): the roof if there
## is one, else the object, else the floor (Structures.top_layer()).
##
## Rejected when: the player is unknown, fainted or at 0 HP; the held item is not a
## hammer; the tile is out of reach; there is no structure or floor on it.
##
## Applied: removes it (Structures.take_away(): what a wall held up falls too); its item (StructureDef.item_id) goes
## into the inventory, or onto the tile as a ground item when it does not fit; a
## chest's contents drop on the tile as ground items (each stack keeps its data). Always
## allowed, also for a closed door with a body inside its tile (doors never trap).
## Emits `structure_removed` {tile, id}, then `items_gained` {items: {item_id: count},
## source: "structure"} and `inventory_changed` when the item went into the inventory.

const TYPE: StringName = &"remove_structure"

var tile: Vector2i = Vector2i.ZERO


func _init(p_tile: Vector2i = Vector2i.ZERO) -> void:
	tile = p_tile


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	var reason: String = Building.check_actor(state, player_id)
	if not reason.is_empty():
		return reason
	var player: PlayerState = state.players[player_id]
	if not Building.holds_hammer(player):
		return "needs a hammer"
	if not Gathering.in_reach(player.position, tile):
		return "out of reach"
	if not state.world.has_anything_built(tile):
		return "nothing to remove"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var drop_position: Vector2 = WorldMap.tile_to_world(tile)
	var layer: StringName = Structures.top_layer(state.world, tile)
	var id: StringName = Structures.id_on_layer(state.world, tile, layer)
	var events: Array[GameEvent] = Structures.take_away(state, tile, layer, player_id)
	var def: StructureDef = ContentDB.structure(id)
	if def != null and ContentDB.item(def.item_id) != null:
		var gained: int = Building.give_or_drop(state, player, def.item_id, 1, drop_position)
		if gained > 0:
			events.append(GameEvent.new(&"items_gained",
					{"items": {String(def.item_id): gained}, "source": "structure"}, player_id))
			events.append(GameEvent.new(&"inventory_changed", {}, player_id))
	return events


func _args_to_dict() -> Dictionary:
	return {"tile": SerialUtil.vec2i_to(tile)}


func _args_from_dict(args: Dictionary) -> void:
	# A malformed tile becomes one far off the map, which validate() rejects.
	tile = SerialUtil.vec2i_from(args.get("tile"), Vector2i(-1000000, -1000000))
