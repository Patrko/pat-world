class_name KnockCommand
extends Command
## Knocks on the door on `tile` (the E key on the door of a house whose NPC is inside;
## SPEC 11.8). The NPC comes to the door, half asleep, and the talk opens like with
## TalkCommand, so quests, jobs and trades work at night too. Rules in NpcLife.

const TYPE: StringName = &"knock"

var tile: Vector2i = Vector2i.ZERO


func _init(p_tile: Vector2i = Vector2i.ZERO) -> void:
	tile = p_tile


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	return NpcLife.knock_check(state, player_id, tile)


func apply(state: GameState) -> Array[GameEvent]:
	return NpcLife.knock(state, player_id, tile)


func _args_to_dict() -> Dictionary:
	return {"tile": SerialUtil.vec2i_to(tile)}


func _args_from_dict(args: Dictionary) -> void:
	# A malformed tile becomes one far off the map, which validate() rejects.
	tile = SerialUtil.vec2i_from(args.get("tile"), Vector2i(-1000000, -1000000))
