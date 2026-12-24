class_name TrampleSystem
extends System
## A player with a trampling buff (BuffDef.tramples: the giant potion) walks down what is in
## its way: tree stumps, and nodes that are gathered by hand (bushes, flowers, grass). Their
## drops land on the ground (NodeBreaking). Only on ticks it walked. Runs after the commands.

## How far around the feet box things are trampled: a bush stops the feet at its edge.
const MARGIN_PX: float = 2.0


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player_ids: Array[int] = []
	player_ids.assign(state.players.keys())
	player_ids.sort()
	for player_id: int in player_ids:
		var player: PlayerState = state.players[player_id]
		if player.fainted or player.last_move_tick != state.tick or not Buffs.tramples(player):
			continue
		var box: Vector2 = Collision.PLAYER_BOX + Vector2(MARGIN_PX, MARGIN_PX) * 2.0
		for tile: Vector2i in Collision.tiles_under(player.position + Vector2(0.0, MARGIN_PX), box):
			var node_id: StringName = state.world.node_id_at(tile)
			if node_id.is_empty():
				continue
			var node: NodeDef = ContentDB.node(node_id)
			if node != null and node.tool_kind.is_empty():
				events.append_array(NodeBreaking.break_node(state, player_id, tile, ItemDef.TIER_NONE))
				# Trodden flat: no longer in the way (WorldState.is_trodden).
				if node.depleted_blocks and state.world.is_node_depleted(tile):
					state.world.node_state[tile][WorldState.KEY_STUMP_HITS] = 1
			events.append_array(NodeBreaking.break_stump(state, player_id, tile))
	return events
