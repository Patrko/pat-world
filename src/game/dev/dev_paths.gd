class_name DevPaths
extends RefCounted
## Dev-scene helpers (task 8b): tile paths for scripted walks over the collision grid
## (same BFS as smoke_play) and the scripted-input steering along them. Dev only.

const SEARCH_RADIUS: int = 40
## Arrival tolerance on each axis: half a walking step.
const TOLERANCE: float = 1.6
const MOVE_ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down"]


## Feet position standing in the middle of `tile` (box centred in the tile).
static func stand_position(tile: Vector2i) -> Vector2:
	return Vector2(tile.x * WorldMap.TILE_SIZE + 8, tile.y * WorldMap.TILE_SIZE + 11)


## BFS over free tiles from `start` to the nearest tile where `is_goal(tile)`; the path
## (start first, goal last), or empty when none within SEARCH_RADIUS.
static func plan(state: GameState, start: Vector2i, is_goal: Callable) -> Array[Vector2i]:
	var came_from: Dictionary[Vector2i, Vector2i] = {start: start}
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	var goal: Vector2i = Vector2i(-1, -1)
	while head < queue.size():
		var tile: Vector2i = queue[head]
		head += 1
		if is_goal.call(tile):
			goal = tile
			break
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var next: Vector2i = tile + d
			if came_from.has(next) or (next - start).length() > SEARCH_RADIUS:
				continue
			if Collision.is_tile_blocked(state, next):
				continue
			came_from[next] = tile
			queue.append(next)
	var path: Array[Vector2i] = []
	if goal == Vector2i(-1, -1):
		return path
	path.append(goal)
	while path[0] != start:
		path.insert(0, came_from[path[0]])
	return path


## True when every tile of the `size` rectangle with top-left `tile` is free.
static func is_open_area(state: GameState, tile: Vector2i, size: Vector2i) -> bool:
	for y: int in range(tile.y, tile.y + size.y):
		for x: int in range(tile.x, tile.x + size.x):
			if Collision.is_tile_blocked(state, Vector2i(x, y)):
				return false
	return true


## Nearest tile to `start` whose `size` rectangle with top-left tile + `offset` is an
## open area. When there is none (generation 2 maps have few large clearings), makes one:
## takes the nearest where only resource nodes stand in the way and removes those nodes
## (changes state). Vector2i(-1, -1) when there is no room at all.
static func make_open_area(state: GameState, start: Vector2i, offset: Vector2i, size: Vector2i) -> Vector2i:
	var path: Array[Vector2i] = plan(state, start,
			func(tile: Vector2i) -> bool: return is_open_area(state, tile + offset, size))
	if not path.is_empty():
		return path[-1]
	path = plan(state, start, func(tile: Vector2i) -> bool: return _blocked_only_by_nodes(state, tile + offset, size))
	if path.is_empty():
		return Vector2i(-1, -1)
	var corner: Vector2i = path[-1] + offset
	for y: int in range(corner.y, corner.y + size.y):
		for x: int in range(corner.x, corner.x + size.x):
			if state.world.node_id_at(Vector2i(x, y)) != &"":
				state.world.remove_node(Vector2i(x, y))
	return path[-1]


static func _blocked_only_by_nodes(state: GameState, corner: Vector2i, size: Vector2i) -> bool:
	for y: int in range(corner.y, corner.y + size.y):
		for x: int in range(corner.x, corner.x + size.x):
			var tile: Vector2i = Vector2i(x, y)
			if Collision.is_tile_blocked(state, tile) and not state.world.node_blocks(tile):
				return false
	return true


## The move action to hold to get from `position` to the next waypoint of `path` at
## or after `index` (one axis at a time), and the waypoint index reached: [action, index].
## Action &"" = arrived at the last tile.
static func steer(path: Array[Vector2i], index: int, position: Vector2) -> Array:
	var i: int = index
	while i < path.size():
		var delta: Vector2 = stand_position(path[i]) - position
		if absf(delta.x) > TOLERANCE:
			return [&"move_right" if delta.x > 0.0 else &"move_left", i]
		if absf(delta.y) > TOLERANCE:
			return [&"move_down" if delta.y > 0.0 else &"move_up", i]
		i += 1
	return [&"", i]
