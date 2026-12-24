class_name FishCommand
extends Command
## The click with a fishing rod (SPEC 11.3; rules in Fishing): throws the line onto the
## water on `tile`; while fishing it pulls the line in (`tile` does not matter then), with
## the fish when one bites.

const TYPE: StringName = &"fish"

var tile: Vector2i = Vector2i.ZERO


func _init(p_tile: Vector2i = Vector2i.ZERO) -> void:
	tile = p_tile


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if player.fainted or player.hp <= 0:
		return "player fainted"
	if player.fishing:
		return ""
	if not Fishing.holds_rod(player):
		return "needs a fishing rod"
	if player.mount != 0:
		return "you are riding"
	if player.forced_ticks_left > 0:
		return "not now"
	return Fishing.tile_check(state, player, tile)


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	if player.fishing:
		return Fishing.pull(state, player)
	return [Fishing.start(state, player, tile)]


func _args_to_dict() -> Dictionary:
	return {"tile": SerialUtil.vec2i_to(tile)}


func _args_from_dict(args: Dictionary) -> void:
	# A malformed tile becomes one far off the map, which validate() rejects.
	tile = SerialUtil.vec2i_from(args.get("tile"), Vector2i(-1000000, -1000000))
