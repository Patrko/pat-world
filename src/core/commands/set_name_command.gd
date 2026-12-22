class_name SetNameCommand
extends Command
## The host sets the name of player `player_id` (the owner's, when the world is opened to
## friends; friends get theirs from JoinCommand). Only the host creates this command
## (host_only()). Rejected for an unknown player or a name that is not valid
## (Presence.is_valid_name).

const TYPE: StringName = &"set_name"

var player_name: String = ""


func _init(p_player_name: String = "") -> void:
	player_name = p_player_name


func type_name() -> StringName:
	return TYPE


func host_only() -> bool:
	return true


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	if not Presence.is_valid_name(player_name):
		return "bad name"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	state.players[player_id].name = player_name
	return [GameEvent.new(&"player_renamed", {"name": player_name}, player_id)]


func _args_to_dict() -> Dictionary:
	return {"name": player_name}


func _args_from_dict(args: Dictionary) -> void:
	var value: Variant = args.get("name")
	player_name = value if value is String else ""
