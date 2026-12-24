class_name RepairStructureCommand
extends Command
## Repairs the damaged structure on `tile` with the held hammer and 1 of its main material
## (SPEC 11.5; StructureDef.repair_item, Structures.repair()).
##
## Rejected when: Farming.check_action() has a reason (player, reach, action cooldown,
## stamina); the held item is not a hammer; there is no structure on the tile or it is not
## damaged; the material is missing.
##
## Applied: spends the stamina and starts the action cooldown. Emits `structure_repaired` {tile, id, hp_left,
## max_hp} and `inventory_changed`.

const TYPE: StringName = &"repair_structure"

var tile: Vector2i = Vector2i.ZERO


func _init(p_tile: Vector2i = Vector2i.ZERO) -> void:
	tile = p_tile


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	var reason: String = Farming.check_action(state, player_id, tile)
	if not reason.is_empty():
		return reason
	var player: PlayerState = state.players[player_id]
	if not Building.holds_hammer(player):
		return "needs a hammer"
	var def: StructureDef = state.world.structure_def_at(tile)
	if def == null or not Structures.is_damaged(state.world, tile) or def.repair_item.is_empty():
		return "nothing to repair"
	if not player.inventory.has(def.repair_item):
		return "missing materials"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	player.inventory.remove(state.world.structure_def_at(tile).repair_item, 1)
	Farming.spend_action(player)
	return [
		Structures.repair(state, tile, player_id),
		GameEvent.new(&"inventory_changed", {}, player_id),
	]


func _args_to_dict() -> Dictionary:
	return {"tile": SerialUtil.vec2i_to(tile)}


func _args_from_dict(args: Dictionary) -> void:
	# A malformed tile becomes one far off the map, which validate() rejects.
	tile = SerialUtil.vec2i_from(args.get("tile"), Vector2i(-1000000, -1000000))
