class_name Enclosure
extends RefCounted
## Closed rooms (SPEC 4.7, 4.9: enemies never spawn inside them). Static and pure.
##
## A tile is enclosed when a 4-neighbour flood fill from it, over tiles a body can stand
## on (not Collision.is_tile_blocked(): walls, closed doors, water, blocking nodes and
## the map edge stop it; open doors, floors and bodies do not), ends before reaching
## MAX_TILES tiles. A fill that reaches MAX_TILES gives up: the area counts as open. A
## blocked start tile is not inside a room: false.
##
## One call visits at most MAX_TILES tiles. A spawning system that asks for many tiles per tick
## passes the same `known` every time (structures only change when commands are applied, before
## the systems run): a fill answers for every tile it went over, and one that comes to a tile
## known as open ends there.

const MAX_TILES: int = 512

const _NEIGHBOURS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]


static func is_enclosed(state: GameState, tile: Vector2i, known: Dictionary[Vector2i, bool] = {}) -> bool:
	if known.has(tile):
		return known[tile]
	if Collision.is_tile_blocked(state, tile):
		return false
	# Tiles of the area, with the answer for them: open until the fill ends.
	var seen: Dictionary[Vector2i, bool] = {tile: false}
	var frontier: Array[Vector2i] = [tile]
	var next: int = 0
	while next < frontier.size():
		var current: Vector2i = frontier[next]
		next += 1
		for offset: Vector2i in _NEIGHBOURS:
			var neighbour: Vector2i = current + offset
			if seen.has(neighbour) or Collision.is_tile_blocked(state, neighbour):
				continue
			seen[neighbour] = false
			if seen.size() >= MAX_TILES or known.has(neighbour):
				known.merge(seen)
				return false
			frontier.append(neighbour)
	for inside: Vector2i in seen:
		known[inside] = true
	return true
