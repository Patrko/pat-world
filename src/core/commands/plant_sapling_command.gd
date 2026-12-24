class_name PlantSaplingCommand
extends Command
## Plants the held sapling on `tile` (SPEC 11.4; rules in Stumps.plant_check). Applied:
## spends a farming action and one item; the tree of that ground stands there as a sapling
## until it has grown. Emits `sapling_planted` {tile, node_id, grow_tick} and
## `inventory_changed`; when it is grown RegrowSystem emits `node_regrown`.

const TYPE: StringName = &"plant_sapling"

var tile: Vector2i = Vector2i.ZERO


func _init(p_tile: Vector2i = Vector2i.ZERO) -> void:
	tile = p_tile


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	return Stumps.plant_check(state, player_id, tile)


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var node_id: StringName = Stumps.tree_for(state.world, Gathering.held_item(player), tile)
	Farming.spend_action(player)
	player.inventory.take(player.hotbar_index, 1)
	var now: int = state.clock.total_ticks()
	var grow_tick: int = now + roundi(ContentDB.node(node_id).regrow_days * ClockState.TICKS_PER_DAY)
	state.world.plant_node(tile, node_id, now, grow_tick)
	return [
		GameEvent.new(&"sapling_planted", {"tile": tile, "node_id": node_id, "grow_tick": grow_tick}, player_id),
		GameEvent.new(&"inventory_changed", {}, player_id),
	]


func _args_to_dict() -> Dictionary:
	return {"tile": SerialUtil.vec2i_to(tile)}


func _args_from_dict(args: Dictionary) -> void:
	# A malformed tile becomes one far off the map, which validate() rejects.
	tile = SerialUtil.vec2i_from(args.get("tile"), Vector2i(-1000000, -1000000))
