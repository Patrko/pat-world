class_name CloseDialogueCommand
extends Command
## Leaves the open dialogue (the player closed the dialogue box). Emits
## `dialogue_closed` {npc} for the player. Rejected when the player is unknown or not
## in a dialogue.

const TYPE: StringName = &"close_dialogue"


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	if state.players[player_id].dialogue_npc == 0:
		return "not in a dialogue"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	return [Npcs.close_dialogue(state.players[player_id])]
