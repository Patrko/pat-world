class_name NpcPaths
extends RefCounted
## Short walks of NPCs around their house (SPEC 11.8): a breadth-first search over the
## tiles of a small box, so at most (2 * radius + 1) squared of them. Pure and without
## randomness.

const DIRECTIONS: Array[Vector2i] = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]


## The tiles from `from` to `to` (both included; 4 directions; only free ones within
## `radius` of `center` on each axis). When `to` cannot be reached: to the tile nearest to
## it that can. `from` is left out when nothing can stand on its middle.
static func find(state: GameState, from: Vector2i, to: Vector2i, center: Vector2i, radius: int) -> Array[Vector2i]:
	var came_from: Dictionary[Vector2i, Vector2i] = {from: from}
	var queue: Array[Vector2i] = [from]
	var best: Vector2i = from
	var head: int = 0
	while head < queue.size() and best != to:
		var tile: Vector2i = queue[head]
		head += 1
		for direction: Vector2i in DIRECTIONS:
			var next: Vector2i = tile + direction
			if came_from.has(next) or not in_box(next, center, radius) or not is_free(state, next):
				continue
			came_from[next] = tile
			queue.append(next)
			if next.distance_squared_to(to) < best.distance_squared_to(to):
				best = next
	var path: Array[Vector2i] = []
	var step: Vector2i = best
	while step != from:
		path.push_front(step)
		step = came_from[step]
	if is_free(state, from):
		path.push_front(from)
	return path


static func in_box(tile: Vector2i, center: Vector2i, radius: int) -> bool:
	return maxi(absi(tile.x - center.x), absi(tile.y - center.y)) <= radius


## True when an NPC can stand in the middle of `tile`: on the map, not part of a house or
## lair, nothing in the way.
static func is_free(state: GameState, tile: Vector2i) -> bool:
	var map: WorldMap = state.world.map
	if map == null or not map.in_bounds(tile) or map.is_footprint(tile):
		return false
	return not Collision.is_box_blocked(state, LairBoss.feet_on_tile(tile, Collision.PLAYER_BOX), Collision.PLAYER_BOX)


## The tile about `distance` tiles from `from` that is farthest from `danger`, free and in
## the box; `from` when none is better.
static func away_from(state: GameState, from: Vector2i, danger: Vector2i, center: Vector2i, radius: int,
		distance: int) -> Vector2i:
	var best: Vector2i = from
	for y: int in range(-1, 2):
		for x: int in range(-1, 2):
			var tile: Vector2i = from + Vector2i(x, y) * distance
			tile = tile.clamp(center - Vector2i(radius, radius), center + Vector2i(radius, radius))
			if tile.distance_squared_to(danger) > best.distance_squared_to(danger) and is_free(state, tile):
				best = tile
	return best
