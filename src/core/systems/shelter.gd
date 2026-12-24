class_name Shelter
extends RefCounted
## Shelter from the weather (SPEC 11.5, 11.7). Static and pure.
##
## A tile is sheltered when a roof is over it (WorldState.roofs), or when it is inside a room:
## a flood fill from it that only walls, windows, doors in walls (open or closed) and the
## solid part of a dwelling stop ends before MAX_TILES tiles. Fences, hedges, trees and water
## close no room: rain falls into a pasture and on an island. (Enclosure is the other
## question: whether anything can walk in.)

const MAX_TILES: int = 256

const _NEIGHBOURS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]


static func is_sheltered(state: GameState, tile: Vector2i) -> bool:
	return state.world.roofs.has(tile) or is_in_room(state, tile)


## The same for the feet of a body at `position` (pixels).
static func is_position_sheltered(state: GameState, position: Vector2) -> bool:
	return is_sheltered(state, WorldMap.world_to_tile(Interaction.feet_center(position)))


static func is_in_room(state: GameState, tile: Vector2i) -> bool:
	if state.world.map == null or not state.world.map.in_bounds(tile) or _closes_room(state, tile):
		return false
	var seen: Dictionary[Vector2i, bool] = {tile: true}
	var frontier: Array[Vector2i] = [tile]
	var next: int = 0
	while next < frontier.size():
		var current: Vector2i = frontier[next]
		next += 1
		for offset: Vector2i in _NEIGHBOURS:
			var neighbour: Vector2i = current + offset
			if seen.has(neighbour) or _closes_room(state, neighbour):
				continue
			seen[neighbour] = true
			if seen.size() >= MAX_TILES or not state.world.map.in_bounds(neighbour):
				return false
			frontier.append(neighbour)
	return true


static func _closes_room(state: GameState, tile: Vector2i) -> bool:
	return Building.is_wall_at(state.world, tile) or state.world.map.is_solid_footprint(tile)
