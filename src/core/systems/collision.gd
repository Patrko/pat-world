class_name Collision
extends RefCounted
## Tile-grid collision for bodies on the map. Static and pure: reads GameState, never
## changes it. The server (MoveCommand validation) and the client view (movement
## prediction) run these exact functions, so both agree on where a body may stand.
##
## A body is an axis-aligned box at its feet: `box` = size in pixels, centred
## horizontally on `position.x`, bottom edge at `position.y`. The box covers the
## half-open rectangle [x - w/2, x + w/2) x [y - h, y), so a box whose edge lies exactly
## on a tile border does not touch the tile beyond it.
##
## A tile is blocked when it is outside the map, not land, in the solid part of a dwelling
## (not its roof row: WorldMap.is_solid_footprint) or the lair footprint, holds a resource node that blocks in its current state
## (WorldState.node_blocks(): a live tree/rock/bush, a picked bush; not a stump or a
## gathered rock), or holds an object-layer structure that blocks
## (WorldState.structure_blocks(): its StructureDef blocks; an open door does not).
## Floors, crops and tilled soil (WorldState.floors, crops, tile_overrides) never
## block: soil is only tilled on walkable land, so the generated terrain already decides.
##
## Flying bodies (EnemyDef.MOVE_FLY, e.g. cave bats) use is_tile_blocked_flying(): the
## same rules except that water does not block (the `flying` parameter of
## move_and_slide and is_box_blocked).

## Player body: 10 x 6 px at the feet.
const PLAYER_BOX: Vector2 = Vector2(10.0, 6.0)

const _TILE: float = float(WorldMap.TILE_SIZE)


## True when a body cannot stand on `tile`. Hot path (movement, AI, line of sight): few calls,
## and the node and structure rules are only asked for tiles that have one.
static func is_tile_blocked(state: GameState, tile: Vector2i) -> bool:
	var world: WorldState = state.world
	var map: WorldMap = world.map
	if map == null or tile.x < 0 or tile.y < 0 or tile.x >= map.width or tile.y >= map.height:
		return true
	var ground: int = map.terrain[tile.y * map.width + tile.x]
	if ground != Terrain.GRASS and not Terrain.is_land(ground):
		return true
	# _blocked_by_things() written out.
	if (map.nodes.has(tile) or world.planted.has(tile)) and world.node_blocks(tile):
		return true
	if world.structures.has(tile) and world.structure_blocks(tile):
		return true
	return map.solid_footprints().has(tile)


## True when a flying body cannot be over `tile`: outside the map, the solid part of a
## dwelling or the lair footprint, a blocking node or a blocking structure. Water does not block. The same
## tiles block sight (EnemyAI.has_line_of_sight) and projectiles.
static func is_tile_blocked_flying(state: GameState, tile: Vector2i) -> bool:
	var map: WorldMap = state.world.map
	if map == null or tile.x < 0 or tile.y < 0 or tile.x >= map.width or tile.y >= map.height:
		return true
	return _blocked_by_things(state.world, map, tile)


## Footprints, blocking nodes and blocking structures on an in-bounds `tile`.
static func _blocked_by_things(world: WorldState, map: WorldMap, tile: Vector2i) -> bool:
	if (map.nodes.has(tile) or world.planted.has(tile)) and world.node_blocks(tile):
		return true
	if world.structures.has(tile) and world.structure_blocks(tile):
		return true
	return map.solid_footprints().has(tile)


## is_tile_blocked(), or is_tile_blocked_flying() for a flying body.
static func is_tile_blocked_for(state: GameState, tile: Vector2i, flying: bool) -> bool:
	return is_tile_blocked_flying(state, tile) if flying else is_tile_blocked(state, tile)


## True when the body of a player (any, fainted too) or of an enemy or NPC entity
## (enemies and animals: Enemies.box_of(); NPCs: Collision.PLAYER_BOX for now) overlaps `tile`.
## Ground items and projectiles are not bodies.
static func is_tile_under_body(state: GameState, tile: Vector2i) -> bool:
	for player_id: int in state.players:
		if tiles_under(state.players[player_id].position, PLAYER_BOX).has(tile):
			return true
	for entity_id: int in state.entities:
		var e: EntityState = state.entities[entity_id]
		if e.kind == EntityState.KIND_GROUND_ITEM or e.kind == EntityState.KIND_PROJECTILE:
			continue
		var box: Vector2 = PLAYER_BOX if e.kind == EntityState.KIND_NPC else Enemies.box_of(e)
		if tiles_under(e.position, box).has(tile):
			return true
	return false


## The box of a body at `pos`, as a Rect2 in pixels.
static func body_rect(pos: Vector2, box: Vector2) -> Rect2:
	return Rect2(pos.x - box.x * 0.5, pos.y - box.y, box.x, box.y)


## Tiles the box of a body at `pos` overlaps, row by row.
static func tiles_under(pos: Vector2, box: Vector2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var r: Rect2 = body_rect(pos, box)
	for ty: int in range(_first_cell(r.position.y), _last_cell(r.end.y) + 1):
		for tx: int in range(_first_cell(r.position.x), _last_cell(r.end.x) + 1):
			out.append(Vector2i(tx, ty))
	return out


## Blocked tiles the box of a body at `pos` overlaps (empty when it stands free).
static func blocked_tiles(state: GameState, pos: Vector2, box: Vector2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for tile: Vector2i in tiles_under(pos, box):
		if is_tile_blocked(state, tile):
			out.append(tile)
	return out


## True when the box of a body at `pos` overlaps any blocked tile (flying rules when
## `flying`).
static func is_box_blocked(state: GameState, pos: Vector2, box: Vector2, flying: bool = false) -> bool:
	var r: Rect2 = body_rect(pos, box)
	for ty: int in range(_first_cell(r.position.y), _last_cell(r.end.y) + 1):
		for tx: int in range(_first_cell(r.position.x), _last_cell(r.end.x) + 1):
			if is_tile_blocked_for(state, Vector2i(tx, ty), flying):
				return true
	return false


## Moves a body from `pos` by `motion`: first along x, then along y, each axis stopping
## flush against the first blocked tile in its way, so motion into a wall slides along
## it. Returns the new position. A body that starts free never ends overlapping a
## blocked tile. Tiles the box already overlaps at the start are not re-checked, so a
## body caught in a blocked tile (e.g. a structure placed on it) can walk out of it.
## Non-finite input returns `pos` unchanged. `flying` uses is_tile_blocked_flying().
static func move_and_slide(state: GameState, pos: Vector2, motion: Vector2, box: Vector2,
		flying: bool = false) -> Vector2:
	if not (pos.is_finite() and motion.is_finite() and box.is_finite()):
		return pos
	var out: Vector2 = pos
	var r: Rect2 = Rect2(pos.x - box.x * 0.5, pos.y - box.y, box.x, box.y)
	# Most steps stay on the tiles the body is on: then nothing can be in the way.
	if ceili(r.end.x / _TILE) == ceili((r.end.x + motion.x) / _TILE) \
			and floori(r.position.x / _TILE) == floori((r.position.x + motion.x) / _TILE):
		out.x = pos.x + motion.x
	else:
		out.x = _sweep_x(state, out, motion.x, box, flying)
	if ceili(r.end.y / _TILE) == ceili((r.end.y + motion.y) / _TILE) \
			and floori(r.position.y / _TILE) == floori((r.position.y + motion.y) / _TILE):
		out.y = pos.y + motion.y
	else:
		out.y = _sweep_y(state, out, motion.y, box, flying)
	return out


## New x after moving the box at `pos` by `dx` along x.
static func _sweep_x(state: GameState, pos: Vector2, dx: float, box: Vector2, flying: bool) -> float:
	var half: float = box.x * 0.5
	var r: Rect2 = Rect2(pos.x - half, pos.y - box.y, box.x, box.y)
	if dx > 0.0:
		var right: float = r.end.x
		var col_from: int = ceili(right / _TILE)
		var col_to: int = ceili((right + dx) / _TILE) - 1
		for col: int in range(col_from, col_to + 1):
			if _column_blocked(state, col, r, flying):
				return col * _TILE - half
		return pos.x + dx
	var left: float = r.position.x
	var col_start: int = floori(left / _TILE) - 1
	var col_end: int = floori((left + dx) / _TILE)
	for col: int in range(col_start, col_end - 1, -1):
		if _column_blocked(state, col, r, flying):
			return (col + 1) * _TILE + half
	return pos.x + dx


## New y after moving the box at `pos` by `dy` along y.
static func _sweep_y(state: GameState, pos: Vector2, dy: float, box: Vector2, flying: bool) -> float:
	var r: Rect2 = Rect2(pos.x - box.x * 0.5, pos.y - box.y, box.x, box.y)
	if dy > 0.0:
		var bottom: float = r.end.y
		var row_from: int = ceili(bottom / _TILE)
		var row_to: int = ceili((bottom + dy) / _TILE) - 1
		for row: int in range(row_from, row_to + 1):
			if _row_blocked(state, row, r, flying):
				return row * _TILE
		return pos.y + dy
	var top: float = r.position.y
	var row_start: int = floori(top / _TILE) - 1
	var row_end: int = floori((top + dy) / _TILE)
	for row: int in range(row_start, row_end - 1, -1):
		if _row_blocked(state, row, r, flying):
			return (row + 1) * _TILE + box.y
	return pos.y + dy


## True when something is in the way in column `col` beside body `r`.
static func _column_blocked(state: GameState, col: int, r: Rect2, flying: bool) -> bool:
	for row: int in range(_first_cell(r.position.y), _last_cell(r.end.y) + 1):
		if is_tile_blocked_for(state, Vector2i(col, row), flying):
			return true
	return false


## True when something is in the way in row `row` above or below body `r`.
static func _row_blocked(state: GameState, row: int, r: Rect2, flying: bool) -> bool:
	for col: int in range(_first_cell(r.position.x), _last_cell(r.end.x) + 1):
		if is_tile_blocked_for(state, Vector2i(col, row), flying):
			return true
	return false


## Tile index containing the low edge `v` of a half-open interval.
static func _first_cell(v: float) -> int:
	return floori(v / _TILE)


## Tile index containing the high edge `v` of a half-open interval (the edge itself is
## excluded, so an edge exactly on a border belongs to the tile before it).
static func _last_cell(v: float) -> int:
	return ceili(v / _TILE) - 1
