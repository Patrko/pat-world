class_name DropJobCommand
extends Command
## Gives up the job the player took from NPC `npc_id`, from the quest log ("Give up"; SPEC
## 11.8). The same as the dialogue's drop_job action, without going there: rules and events
## in Jobs.drop_check() and Jobs.drop().

const TYPE: StringName = &"drop_job"

var npc_id: StringName = &""


func _init(p_npc_id: StringName = &"") -> void:
	npc_id = p_npc_id


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	return Jobs.drop_check(state, player_id, npc_id)


func apply(state: GameState) -> Array[GameEvent]:
	return Jobs.drop(state, player_id, npc_id)


func _args_to_dict() -> Dictionary:
	return {"npc_id": String(npc_id)}


func _args_from_dict(args: Dictionary) -> void:
	npc_id = SerialUtil.to_string_name(args.get("npc_id"))
