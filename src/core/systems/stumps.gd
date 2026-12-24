class_name Stumps
extends RefCounted
## Tree stumps and saplings (SPEC 11.4). Static; the functions that change state say so.
##
## A stump is a depleted node whose NodeDef.depleted_to is "stump". With an axe it can be
## dug out (GatherCommand on its tile; hits like Gathering.hits_needed with
## NodeDef.stump_hits, counted in node_state "stump_hits"): NodeDef.stump_drops (wood, half
## of the time a sapling), and the tile is free for good (WorldState.remove_node). A stump
## left alone still grows back.
##
## A sapling (an item with ItemDef.plant_nodes) is planted on grass, dirt, forest or snow
## (PlantSaplingCommand): WorldState.planted gets the tree that grows on that ground, whose
## node starts depleted and regrows after NodeDef.regrow_days like any other. Until then
## WorldState.is_sapling(tile) is true and it does not block. An axe digs a sapling out
## again in one hit (the item comes back).

const TOOL_KIND: StringName = &"axe"
const SAPLING_ITEM: StringName = &"sapling"
## Reason of `gather_failed` without an axe.
const NEEDS_AXE: String = "needs an axe"


## Definition of the tree whose stump is on `tile`, or null when there is none (or it
## cannot be dug out).
static func stump_at(world: WorldState, tile: Vector2i) -> NodeDef:
	if not world.is_node_depleted(tile) or world.is_sapling(tile):
		return null
	var def: NodeDef = ContentDB.node(world.node_id_at(tile))
	if def == null or def.depleted_to != NodeDef.DEPLETED_STUMP or def.stump_hits < 1:
		return null
	return def


## True when an axe can dig something out of `tile`: a stump or a sapling.
static func can_dig_out(world: WorldState, tile: Vector2i) -> bool:
	return world.is_sapling(tile) or stump_at(world, tile) != null


## True when `player` holds an axe.
static func holds_axe(player: PlayerState) -> bool:
	var def: ItemDef = Gathering.held_item(player)
	return def != null and def.tool_kind == TOOL_KIND


## Axe hits the stump of `node` needs with a tool of tier `tier`.
static func hits_needed(node: NodeDef, tier: int) -> int:
	return Gathering.hits_for(node.stump_hits, node.min_tier, tier)


## One swing of `player` at the stump or sapling on `tile` (stamina and cooldown are
## GatherCommand's). Events: `gather_failed` {tile, node_id, reason} without a good enough
## axe; `sapling_removed` {tile, node_id}; `stump_hit` {tile, node_id, hits_taken,
## hits_needed}, and with the last hit `stump_removed` {tile, node_id}; then `items_gained`
## (source "gather"), `inventory_changed` and XP. Changes state.
static func dig_out(state: GameState, player: PlayerState, tile: Vector2i) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var world: WorldState = state.world
	var node_id: StringName = world.node_id_at(tile)
	var node: NodeDef = ContentDB.node(node_id)
	var tier: int = Gathering.effective_tier(node, Gathering.held_item(player))
	var reason: String = ""
	if not holds_axe(player):
		reason = NEEDS_AXE
	elif not Gathering.can_gather(node, tier):
		reason = Gathering.requirement_text(node)
	if not reason.is_empty():
		events.append(GameEvent.new(&"gather_failed", {"tile": tile, "node_id": node_id, "reason": reason}, player.id))
		return events
	var drops: Array = [[SAPLING_ITEM, 1]]
	if world.is_sapling(tile):
		world.remove_node(tile)
		events.append(GameEvent.new(&"sapling_removed", {"tile": tile, "node_id": node_id}, player.id))
	else:
		var entry: Dictionary = world.node_state[tile]
		var taken: int = SerialUtil.to_int(entry.get(WorldState.KEY_STUMP_HITS), 0) + 1
		var needed: int = hits_needed(node, tier)
		events.append(GameEvent.new(&"stump_hit",
				{"tile": tile, "node_id": node_id, "hits_taken": taken, "hits_needed": needed}, player.id))
		if taken < needed:
			entry[WorldState.KEY_STUMP_HITS] = taken
			return events
		world.remove_node(tile)
		drops = Buffs.roll_drops(player, node.stump_drops, state.rng.stream(Gathering.RNG_STREAM))
		events.append(GameEvent.new(&"stump_removed", {"tile": tile, "node_id": node_id}, player.id))
	events.append_array(give_all(state, player, drops, WorldMap.tile_to_world(tile), "gather"))
	events.append_array(Progression.add_xp(state, player.id, Progression.GATHER_XP, Progression.SOURCE_GATHER))
	return events


## Puts `drops` ([[item_id, count], ...]) into `player`'s inventory, what does not fit on
## the ground at `position`: `items_gained` {items, source} and `inventory_changed` when
## something went in. Changes state.
static func give_all(state: GameState, player: PlayerState, drops: Array, position: Vector2,
		source: String) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var gained: Dictionary = {}
	for drop: Array in drops:
		var item_id: StringName = drop[0]
		var count: int = drop[1]
		var got: int = Building.give_or_drop(state, player, item_id, count, position)
		if got > 0:
			var key: String = String(item_id)
			gained[key] = SerialUtil.to_int(gained.get(key), 0) + got
	if not gained.is_empty():
		events.append(GameEvent.new(&"items_gained", {"items": gained, "source": source}, player.id))
		events.append(GameEvent.new(&"inventory_changed", {}, player.id))
	return events


## The node item `item` would grow into on `tile`: the last of its plant_nodes that lives
## on that ground; &"" when none does.
static func tree_for(world: WorldState, item: ItemDef, tile: Vector2i) -> StringName:
	if item == null:
		return &""
	var terrain: int = world.terrain_at(tile)
	var found: StringName = &""
	for node_id: StringName in item.plant_nodes:
		var def: NodeDef = ContentDB.node(node_id)
		if def != null and def.biome_ids.has(terrain):
			found = node_id
	return found


## "" when `player_id` can plant its held sapling on `tile` now, else the reason.
static func plant_check(state: GameState, player_id: int, tile: Vector2i) -> String:
	var reason: String = Farming.check_action(state, player_id, tile)
	if not reason.is_empty():
		return reason
	var item: ItemDef = Gathering.held_item(state.players[player_id])
	if item == null or item.plant_nodes.is_empty():
		return "not a sapling"
	var world: WorldState = state.world
	if world.map == null or not world.map.in_bounds(tile):
		return "blocked"
	if world.crops.has(tile):
		return "crop in the way"
	if world.has_structure_or_floor(tile):
		return "structure in the way"
	if not world.node_id_at(tile).is_empty() and not Building.is_node_cleared(state, tile):
		return "resource node in the way"
	if world.is_tilled(tile) or tree_for(world, item, tile).is_empty():
		return "a tree cannot grow here"
	if world.map.is_footprint(tile):
		return "blocked"
	return ""
