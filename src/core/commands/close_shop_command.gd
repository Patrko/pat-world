class_name CloseShopCommand
extends Command
## Closes the open shop (the player closed the trade window in any way): the NPC goes on
## with its day (Trading). Emits `shop_closed` {npc} for the player. Rejected when the
## player is unknown or has no shop open.

const TYPE: StringName = &"close_shop"


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	if state.players[player_id].trading_npc == 0:
		return "no shop open"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	return [Trading.close(state.players[player_id])]
