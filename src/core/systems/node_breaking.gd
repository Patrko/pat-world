class_name NodeBreaking
extends RefCounted
## Resource nodes destroyed at once by something else than a tool: a bomb, a giant's feet.
## Their drops land on the ground. Static; changes state.

const RNG_STREAM: StringName = &"node_breaking"


## Breaks the live node on `tile` when its min_tier is at most `tier`: it is depleted like
## after gathering and grows back (but for a NodeDef.single_use one); `player_id` (0 = nobody) gets the XP of gathering it.
## `node_depleted` {tile, node_id, depleted_to}, then XP. Nothing for anything else.
static func break_node(state: GameState, player_id: int, tile: Vector2i, tier: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var world: WorldState = state.world
	var node_id: StringName = world.live_node_at(tile)
	var node: NodeDef = ContentDB.node(node_id) if not node_id.is_empty() else null
	if node == null or not Gathering.can_gather(node, tier):
		return events
	world.set_node_entry(tile, WorldState.make_node_entry(node.base_hits, true,
			state.clock.total_ticks() + roundi(node.regrow_days * ClockState.TICKS_PER_DAY)))
	if node.single_use:
		world.remove_node(tile)
	_drop(state, player_id, node.drops, tile)
	events.append(GameEvent.new(&"node_depleted",
			{"tile": tile, "node_id": node_id, "depleted_to": node.depleted_to}, player_id))
	events.append_array(Progression.add_xp(state, player_id, Progression.GATHER_XP, Progression.SOURCE_GATHER))
	return events


## Removes the tree stump on `tile` for good (Stumps): `stump_removed` {tile, node_id}, XP.
static func break_stump(state: GameState, player_id: int, tile: Vector2i) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var node: NodeDef = Stumps.stump_at(state.world, tile)
	if node == null:
		return events
	state.world.remove_node(tile)
	_drop(state, player_id, node.stump_drops, tile)
	events.append(GameEvent.new(&"stump_removed", {"tile": tile, "node_id": node.id}, player_id))
	events.append_array(Progression.add_xp(state, player_id, Progression.GATHER_XP, Progression.SOURCE_GATHER))
	return events


static func _drop(state: GameState, player_id: int, drops: Array[Dictionary], tile: Vector2i) -> void:
	var player: PlayerState = state.players.get(player_id, null)
	for drop: Array in Buffs.roll_drops(player, drops, state.rng.stream(RNG_STREAM)):
		var item_id: StringName = drop[0]
		var count: int = drop[1]
		GroundItems.spawn(state, item_id, count, WorldMap.tile_to_world(tile))
