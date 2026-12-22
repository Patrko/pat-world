class_name LeaveCommand
extends Command
## The host takes player `player_id` out of the world (Presence.leave): it disconnected.
## Only the host creates this command; a client can never send it (host_only()).
## Rejected for a player that is not in the world and for the owner.

const TYPE: StringName = &"player_leave"


func type_name() -> StringName:
	return TYPE


func host_only() -> bool:
	return true


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	if player_id == GameState.OWNER_ID:
		return "the owner stays"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	return Presence.leave(state, player_id)
