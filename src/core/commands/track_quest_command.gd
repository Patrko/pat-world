class_name TrackQuestCommand
extends Command
## Shows active quest `quest_id` in the on-screen tracker (&"" = track nothing).
## Emits `quest_tracked` {quest} for the player. Rejected when the player is unknown or
## the quest is not active for it.

const TYPE: StringName = &"track_quest"

var quest_id: StringName = &""


func _init(p_quest_id: StringName = &"") -> void:
	quest_id = p_quest_id


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	if not quest_id.is_empty() and not state.players[player_id].quests.active.has(quest_id):
		return "quest not active"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	state.players[player_id].quests.tracked = quest_id
	return [GameEvent.new(&"quest_tracked", {"quest": quest_id}, player_id)]


func _args_to_dict() -> Dictionary:
	return {"quest": String(quest_id)}


func _args_from_dict(args: Dictionary) -> void:
	quest_id = SerialUtil.to_string_name(args.get("quest"))
