class_name BuildModeRules
extends RefCounted
## The rules of build mode on this side of the network (SPEC 11.5): which tiles a drawn line
## covers, whether a piece fits on a tile as seen from the predicted position, and which
## pieces were sent and are not answered yet. Static and pure but for Pending. The core has
## the last word (Building.build_check()); this only keeps the ghost honest and the commands
## that would be refused at home.

## Pieces sent per tick: a drawn line runs along quickly, but as a line. The host takes
## BuildCommand.MAX_PER_TICK from a friend.
const PER_TICK: int = 3
## A piece without an answer after this long is forgotten (the host lost or refused it).
const PENDING_TICKS: int = 60


## The pieces on their way to the host.
class Pending:
	extends RefCounted
	## Tile -> [structure id, ticks to wait], in the order they were sent.
	var _tiles: Dictionary[Vector2i, Array] = {}

	func add(tile: Vector2i, id: StringName) -> void:
		_tiles[tile] = [id, PENDING_TICKS]

	func has(tile: Vector2i) -> bool:
		return _tiles.has(tile)

	func size() -> int:
		return _tiles.size()

	func count_of(id: StringName) -> int:
		var n: int = 0
		for entry: Array in _tiles.values():
			if entry[0] == id:
				n += 1
		return n

	func tiles() -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		out.assign(_tiles.keys())
		return out

	func id_on(tile: Vector2i) -> StringName:
		return _tiles[tile][0] if _tiles.has(tile) else &""

	func clear() -> void:
		_tiles.clear()

	## A piece of ours stands on `tile`: it, and every one sent before it, is answered.
	func placed(tile: Vector2i) -> void:
		if not _tiles.has(tile):
			return
		for sent: Vector2i in _tiles.keys():
			_tiles.erase(sent)
			if sent == tile:
				return

	## One was refused; answers come in the order the pieces were sent.
	func refused() -> void:
		if not _tiles.is_empty():
			_tiles.erase(_tiles.keys()[0])

	## One tick; forgets what waited too long.
	func tick() -> void:
		for tile: Vector2i in _tiles.keys():
			_tiles[tile][1] -= 1
			if _tiles[tile][1] <= 0:
				_tiles.erase(tile)


## The tiles of a line from `from` to `to`, both included, each next to the one before (no
## steps over a corner, so a wall drawn aslant has no holes).
static func line(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = [from]
	var size: Vector2i = (to - from).abs()
	var step: Vector2i = (to - from).sign()
	var at: Vector2i = from
	var walked: Vector2i = Vector2i.ZERO
	while walked.x < size.x or walked.y < size.y:
		# The axis that is behind the straight line goes next.
		if (1 + 2 * walked.x) * size.y < (1 + 2 * walked.y) * size.x:
			at.x += step.x
			walked.x += 1
		else:
			at.y += step.y
			walked.y += 1
		out.append(at)
	return out


## "" when `player_id`, standing at `position` (predicted feet), can build piece `id` on
## `tile` next to what is `pending`; else the core's reason.
static func check(state: GameState, player_id: int, id: StringName, tile: Vector2i, position: Vector2,
		pending: Pending) -> String:
	var reason: String = Building.check_actor(state, player_id)
	if not reason.is_empty():
		return reason
	var def: StructureDef = ContentDB.structure(id)
	if def == null or def.category.is_empty():
		return "unknown structure"
	if not Building.is_in_build_reach(position, tile):
		return "out of reach"
	if pending.has(tile):
		return "structure in the way"
	reason = Building.tile_check(state, def, tile)
	if not reason.is_empty():
		return reason
	if def.blocks and Collision.tiles_under(position, Collision.PLAYER_BOX).has(tile):
		return "something is in the way"
	var player: PlayerState = state.players[player_id]
	reason = Building.cost_check(state, player, def)
	if reason.is_empty() and pending.count_of(id) > 0:
		var entry: BuildMenu.Entry = BuildMenu.entry_for(state, player, def)
		if BuildMenuModel.pieces_left(entry, player.inventory) <= pending.count_of(id):
			return "missing materials"
	return reason


## True for the reasons that are about the price, not about the tile.
static func is_price_reason(reason: String) -> bool:
	return reason == "missing materials" or reason == "no recipe" or reason == "recipe locked" \
			or reason.begins_with("needs a ") and not reason.begins_with("needs a wall")
