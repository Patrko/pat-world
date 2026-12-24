class_name DismountCommand
extends Command
## Gets off the horse (SPEC 11.3; Riding.dismount): the interact key while riding.

const TYPE: StringName = &"dismount"


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	return "not riding" if state.players[player_id].mount == 0 else ""


func apply(state: GameState) -> Array[GameEvent]:
	return Riding.dismount(state, state.players[player_id], "off")

