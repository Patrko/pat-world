class_name PlaceStructureCommand
extends Command
## Places the structure of the held placeable item on `tile` (SPEC 4.7; rules in
## Building.place_check()).
##
## Rejected when: the player is unknown, fainted or at 0 HP; the held item is not
## placeable; the tile is out of reach; it is water or outside the map; it is a dwelling
## or lair footprint; a crop or tilled soil is on it; a resource node is on it (live,
## or a stump / picked bush); another structure of the same layer is on it; the
## structure blocks and a body overlaps the tile.
##
## Applied: takes one item from the selected hotbar slot; a fully depleted node
## (depleted_to "none") on the tile is removed for good; adds the floor
## (WorldState.floors) or the object (WorldState.structures, make_structure_entry():
## doors start closed, chests empty). Emits `structure_placed` {tile, id} and
## `inventory_changed`.

const TYPE: StringName = &"place_structure"

var tile: Vector2i = Vector2i.ZERO


func _init(p_tile: Vector2i = Vector2i.ZERO) -> void:
	tile = p_tile


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	return Building.place_check(state, player_id, tile)


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var def: StructureDef = Building.held_structure(player)
	player.inventory.take(player.hotbar_index, 1)
	var world: WorldState = state.world
	if not world.node_id_at(tile).is_empty():
		world.remove_node(tile)
	if def.is_floor():
		world.floors[tile] = def.id
	else:
		world.structures[tile] = WorldState.make_structure_entry(def.id)
		Pets.on_placed(state, player_id, tile, def.id)
	return [
		GameEvent.new(&"structure_placed", {"tile": tile, "id": def.id}, player_id),
		GameEvent.new(&"inventory_changed", {}, player_id),
	]


func _args_to_dict() -> Dictionary:
	return {"tile": SerialUtil.vec2i_to(tile)}


func _args_from_dict(args: Dictionary) -> void:
	# A malformed tile becomes one far off the map, which validate() rejects.
	tile = SerialUtil.vec2i_from(args.get("tile"), Vector2i(-1000000, -1000000))
