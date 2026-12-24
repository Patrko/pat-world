class_name GatherCommand
extends Command
## One gathering swing at the resource node on `tile` with the held item (SPEC 4.5;
## rules in Gathering).
##
## Rejected when: the player is unknown, fainted or at 0 HP; the tile is out of reach
## (Gathering.in_reach); there is no node on it or it is depleted; the action cooldown
## is running; stamina < Gathering.STAMINA_COST.
##
## Applied: spends the stamina and starts the cooldown. When the held tool's tier is
## below the node's min_tier, emits `gather_failed` {tile, node_id, reason} and nothing
## else. Otherwise counts a hit (`node_hit` {tile, node_id, hits_taken, hits_needed});
## the hit that reaches hits_needed depletes the node: its drops are rolled (RNG stream
## Gathering.RNG_STREAM) and added to the inventory, what does not fit lands on the
## node tile as ground items, the node is marked depleted until regrowth
## (`node_depleted` {tile, node_id, depleted_to}), then `items_gained`
## {items: {item_id: count}, source: "gather"} and `inventory_changed` when anything
## went into the inventory, then Progression.GATHER_XP XP (Progression.add_xp:
## `xp_gained` {amount, source: "gather"}, level-ups). A NodeDef.single_use node is gone for good.
##
## A tool with ItemDef.mine_row > 1 (star pickaxe) also hits the nodes of its kind behind that
## tile, in a row away from the player, all with one swing.
##
## A tree stump or a planted sapling on the tile is dug out with an axe instead
## (Stumps.dig_out).

const TYPE: StringName = &"gather"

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
	if not Gathering.in_reach(player.position, tile):
		return "out of reach"
	var node_id: StringName = state.world.node_id_at(tile)
	if node_id.is_empty() or ContentDB.node(node_id) == null:
		return "no resource node"
	if state.world.is_node_depleted(tile) and not Stumps.can_dig_out(state.world, tile):
		return "node depleted"
	if player.action_cooldown_ticks > 0:
		return "action on cooldown"
	if player.stamina < Gathering.STAMINA_COST:
		return "not enough stamina"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player: PlayerState = state.players[player_id]
	var node_id: StringName = state.world.node_id_at(tile)
	var node: NodeDef = ContentDB.node(node_id)
	SurvivalSystem.spend_stamina(player, Gathering.STAMINA_COST)
	player.action_cooldown_ticks = Gathering.COOLDOWN_TICKS
	if state.world.is_node_depleted(tile):
		return Stumps.dig_out(state, player, tile)
	var tool: ItemDef = Gathering.held_item(player)
	var tier: int = Gathering.effective_tier(node, tool)
	if not Gathering.can_gather(node, tier):
		events.append(GameEvent.new(&"gather_failed",
				{"tile": tile, "node_id": node_id, "reason": Gathering.requirement_text(node)}, player_id))
		return events
	events.append_array(_hit_node(state, player, tile, node_id, node, tier))
	if tool == null or tool.mine_row <= 1 or tool.tool_kind != node.tool_kind:
		return events
	# The nodes behind it, for the star pickaxe.
	var feet_tile: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(player.position))
	var behind: Vector2i = Combat.cardinal(Vector2(tile - feet_tile)) if tile != feet_tile else player.facing
	for i: int in range(1, tool.mine_row):
		var next: Vector2i = tile + behind * i
		var next_id: StringName = state.world.live_node_at(next)
		var next_node: NodeDef = ContentDB.node(next_id) if not next_id.is_empty() else null
		if next_node != null and next_node.tool_kind == tool.tool_kind and Gathering.can_gather(next_node, tool.tool_tier):
			events.append_array(_hit_node(state, player, next, next_id, next_node, tool.tool_tier))
	return events


## One hit on the live node on `at` with a tool of tier `tier` that can gather it.
func _hit_node(state: GameState, player: PlayerState, at: Vector2i, node_id: StringName, node: NodeDef,
		tier: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var entry: Dictionary = state.world.node_state.get(at, WorldState.make_node_entry(0, false, 0))
	var hits_taken: int = SerialUtil.to_int(entry.get("hits_taken"), 0) + 1
	var hits_needed: int = Gathering.hits_needed(node, tier)
	events.append(GameEvent.new(&"node_hit",
			{"tile": at, "node_id": node_id, "hits_taken": hits_taken, "hits_needed": hits_needed}, player_id))
	if hits_taken < hits_needed:
		state.world.set_node_entry(at, WorldState.make_node_entry(hits_taken, false, 0))
		return events
	var regrow_tick: int = state.clock.total_ticks() + roundi(node.regrow_days * ClockState.TICKS_PER_DAY)
	state.world.set_node_entry(at, WorldState.make_node_entry(hits_taken, true, regrow_tick))
	if node.single_use:
		state.world.remove_node(at)
	var gained: Dictionary = {}
	var drop_position: Vector2 = WorldMap.tile_to_world(at)
	for drop: Array in Buffs.roll_drops(player, node.drops, state.rng.stream(Gathering.RNG_STREAM)):
		var item_id: StringName = drop[0]
		var count: int = drop[1]
		var leftover: int = player.inventory.add(item_id, count)
		if leftover < count:
			var key: String = String(item_id)
			gained[key] = SerialUtil.to_int(gained.get(key), 0) + count - leftover
		if leftover > 0:
			GroundItems.spawn(state, item_id, leftover, drop_position)
	events.append(GameEvent.new(&"node_depleted",
			{"tile": at, "node_id": node_id, "depleted_to": node.depleted_to}, player_id))
	if not gained.is_empty():
		events.append(GameEvent.new(&"items_gained", {"items": gained, "source": "gather"}, player_id))
		events.append(GameEvent.new(&"inventory_changed", {}, player_id))
	events.append_array(Progression.add_xp(state, player_id, Progression.GATHER_XP, Progression.SOURCE_GATHER))
	return events


func _args_to_dict() -> Dictionary:
	return {"tile": SerialUtil.vec2i_to(tile)}


func _args_from_dict(args: Dictionary) -> void:
	# A malformed tile becomes one far off the map, which validate() rejects.
	tile = SerialUtil.vec2i_from(args.get("tile"), Vector2i(-1000000, -1000000))
