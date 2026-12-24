class_name DigCommand
extends Command
## Digs on `tile` with the hoe for the treasure of a map the player carries (SPEC 11.3;
## rules in Treasure). Costs what tilling costs.

const TYPE: StringName = &"dig"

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
	var def: ItemDef = Gathering.held_item(player)
	if def == null or def.tool_kind != &"hoe":
		return "needs a hoe"
	return "nothing to dig up here" if Treasure.map_slot(player, tile) < 0 else ""


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	Farming.spend_action(player)
	return Treasure.dig(state, player, Treasure.map_slot(player, tile))


func _args_to_dict() -> Dictionary:
	return {"tile": SerialUtil.vec2i_to(tile)}


func _args_from_dict(args: Dictionary) -> void:
	# A malformed tile becomes one far off the map, which validate() rejects.
	tile = SerialUtil.vec2i_from(args.get("tile"), Vector2i(-1000000, -1000000))
