class_name RemoveStructureCommand
extends Command
## Picks up the structure on `tile` with the held hammer (SPEC 4.7): the object if
## there is one, else the floor.
##
## Rejected when: the player is unknown, fainted or at 0 HP; the held item is not a
## hammer; the tile is out of reach; there is no structure or floor on it.
##
## Applied: removes the object (or the floor); its item (StructureDef.item_id) goes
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
	if not state.world.has_structure_or_floor(tile):
		return "nothing to remove"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player: PlayerState = state.players[player_id]
	var world: WorldState = state.world
	var drop_position: Vector2 = WorldMap.tile_to_world(tile)
	var id: StringName
	if world.structures.has(tile):
		id = world.structure_id_at(tile)
		var container: Inventory = world.container_at(tile)
		world.structures.erase(tile)
		if container != null:
			for stack: ItemStack in container.slots:
				if stack != null and stack.count > 0:
					GroundItems.spawn(state, stack.item_id, stack.count, drop_position, 0, stack.data)
	else:
		id = world.floor_at(tile)
		world.floors.erase(tile)
	events.append(GameEvent.new(&"structure_removed", {"tile": tile, "id": id}, player_id))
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
