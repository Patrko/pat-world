class_name BuildCommand
extends Command
## Builds structure `structure_id` on `tile` in build mode (SPEC 11.5), without an item in
## hand: the price comes straight from the inventory (Building.pay: a finished piece if there
## is one, else the materials of its recipe). Rules in Building.build_check(), which the ghost
## preview asks too.
##
## A line is one command per tile. A friend's computer gets at most MAX_PER_TICK of them
## applied per tick (PeerInput); the others wait for the next ones.
##
## Rejected when Building.build_check() has a reason: the player is unknown, fainted or at
## 0 HP; "unknown structure"; the tile is out of build reach or not free (the same rules as
## PlaceStructureCommand, so the second of two players building on one tile is refused and
## pays nothing); a workbench is missing; "missing materials".
##
## Applied: `structure_placed` {tile, id} and `inventory_changed`.

const TYPE: StringName = &"build"
const MAX_PER_TICK: int = 8

var structure_id: StringName = &""
var tile: Vector2i = Vector2i.ZERO


func _init(p_structure_id: StringName = &"", p_tile: Vector2i = Vector2i.ZERO) -> void:
	structure_id = p_structure_id
	tile = p_tile


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	return Building.build_check(state, player_id, structure_id, tile)


func apply(state: GameState) -> Array[GameEvent]:
	var def: StructureDef = ContentDB.structure(structure_id)
	Building.pay(state, state.players[player_id], def)
	return [
		Structures.place(state, def, tile, player_id),
		GameEvent.new(&"inventory_changed", {}, player_id),
	]


func _args_to_dict() -> Dictionary:
	return {"structure_id": String(structure_id), "tile": SerialUtil.vec2i_to(tile)}


func _args_from_dict(args: Dictionary) -> void:
	structure_id = SerialUtil.to_string_name(args.get("structure_id"))
	# A malformed tile becomes one far off the map, which validate() rejects.
	tile = SerialUtil.vec2i_from(args.get("tile"), Vector2i(-1000000, -1000000))
