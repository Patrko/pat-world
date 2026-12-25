class_name RegrowSystem
extends System
## Regrows depleted resource nodes (WorldState.node_state) once the in-game clock
## (ClockState.total_ticks()) reaches their regrow_tick: the entry is removed, so the
## node is whole again (and blocks again if its definition blocks). Emits the global
## event `node_regrown` {tile, node_id}.
##
## A node that blocks movement never regrows onto a body: while a player's box, an
## enemy/NPC box (Collision.PLAYER_BOX for now) or a ground item or projectile (a point)
## is on its tile, regrowth is postponed by POSTPONE_TICKS and retried then.
## Tiles are processed row by row, so the event order is stable. A planted sapling
## (WorldState.is_sapling) grows the same way: from then on it is a tree.

## 1 s.
const POSTPONE_TICKS: int = 20


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var now: int = state.clock.total_ticks()
	if state.world.node_state.is_empty() or now < state.world.next_regrow_tick():
		return events
	var due: Array[Vector2i] = []
	for tile: Vector2i in state.world.node_state:
		var entry: Dictionary = state.world.node_state[tile]
		if SerialUtil.to_bool(entry.get("depleted"), false) and now >= SerialUtil.to_int(entry.get("regrow_tick"), 0):
			due.append(tile)
	due.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	for tile: Vector2i in due:
		var node_id: StringName = state.world.node_id_at(tile)
		var node: NodeDef = ContentDB.node(node_id)
		if node != null and node.blocks_movement and is_tile_occupied(state, tile):
			var later: Dictionary = state.world.node_state[tile]
			later["regrow_tick"] = now + POSTPONE_TICKS
			state.world.set_node_entry(tile, later)
			continue
		state.world.node_state.erase(tile)
		if state.world.planted.has(tile):
			state.world.planted[tile]["grown"] = true
		if not node_id.is_empty():
			events.append(GameEvent.new(&"node_regrown", {"tile": tile, "node_id": node_id}))
	return events


## True when a player's or entity's body is on `tile` (see the class comment).
static func is_tile_occupied(state: GameState, tile: Vector2i) -> bool:
	for player_id: int in state.players:
		if Collision.tiles_under(state.players[player_id].position, Collision.PLAYER_BOX).has(tile):
			return true
	for entity_id: int in state.entities:
		var e: EntityState = state.entities[entity_id]
		if e.kind == EntityState.KIND_GROUND_ITEM or e.kind == EntityState.KIND_PROJECTILE:
			if WorldMap.world_to_tile(e.position) == tile:
				return true
		elif Collision.tiles_under(e.position,
				Enemies.box_of(e) if e.kind == EntityState.KIND_ANIMAL else Collision.PLAYER_BOX).has(tile):
			return true
	return false
