class_name PingCommand
extends Command
## Marks the place on `tile` for every player for a few seconds (SPEC 11.10). Nothing in the
## world changes; the views show the mark (PingBoard). Emits `pinged` {tile} for the player.
## Rejected when the player is unknown, the tile is off the map or farther than RANGE_TILES
## from the player, or its last mark is less than COOLDOWN_TICKS ago
## (PlayerState.last_ping_tick).

const TYPE: StringName = &"ping"
const RANGE_TILES: float = 40.0
const COOLDOWN_TICKS: int = ClockState.TICKS_PER_SECOND

var tile: Vector2i = Vector2i.ZERO


func _init(p_tile: Vector2i = Vector2i.ZERO) -> void:
	tile = p_tile


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	if state.world.map == null or not state.world.map.in_bounds(tile):
		return "off the map"
	var player: PlayerState = state.players[player_id]
	var from: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(player.position))
	if Vector2(tile - from).length() > RANGE_TILES:
		return "too far away"
	var since: int = state.tick - player.last_ping_tick
	if player.last_ping_tick >= 0 and since >= 0 and since < COOLDOWN_TICKS:
		return "too soon"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	state.players[player_id].last_ping_tick = state.tick
	return [GameEvent.new(&"pinged", {"tile": tile}, player_id)]


func _args_to_dict() -> Dictionary:
	return {"tile": SerialUtil.vec2i_to(tile)}


func _args_from_dict(args: Dictionary) -> void:
	# A malformed tile becomes one far off the map, which validate() rejects.
	tile = SerialUtil.vec2i_from(args.get("tile"), Vector2i(-1000000, -1000000))
