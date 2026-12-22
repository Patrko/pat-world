class_name JoinCommand
extends Command
## The host lets player `player_id` into the world under `player_name` (Presence.enter):
## its waiting character comes back, or a new one is made. Only the host creates this
## command; a client can never send it (host_only()).
##
## Rejected when: the player is already in the world, the world is full
## (Presence.MAX_PLAYERS), the id is not a friend's id, or the name is not valid.

const TYPE: StringName = &"player_join"

var player_name: String = ""


func _init(p_player_name: String = "") -> void:
	player_name = p_player_name


func type_name() -> StringName:
	return TYPE


func host_only() -> bool:
	return true


func validate(state: GameState) -> String:
	if player_id <= GameState.OWNER_ID:
		return "not a friend's player id"
	if state.players.has(player_id):
		return "already in the world"
	if state.players.size() >= Presence.MAX_PLAYERS:
		return "the world is full"
	if not Presence.is_valid_name(player_name):
		return "bad name"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	return Presence.enter(state, player_id, player_name)


func _args_to_dict() -> Dictionary:
	return {"name": player_name}


func _args_from_dict(args: Dictionary) -> void:
	var value: Variant = args.get("name")
	player_name = value if value is String else ""
