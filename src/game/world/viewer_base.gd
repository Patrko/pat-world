extends RefCounted
## Dev (world viewer `base` shot): view-side test setup that writes a small base directly
## into a fresh GameState, so WorldView can be checked against every structure and crop
## look. Not game rules: it skips the commands on purpose (state written by hand, like a
## loaded save).
##
## Layout, tile offsets from `origin` (top-left of the room):
##   x 0..6, y 0..5   wood walls; open E-W door at (3, 5), closed N-S door at (6, 2);
##                    floor inside and on the doorway; bed, chest, workbench, furnace on
##                    the back row, torch at (1, 4)
##   x 9..15, y 0..5  fence ring with a gap at (12, 5); inside, tilled soil: row 1 dry
##                    wheat stages 0..3, row 2 wet carrot, row 3 dry berry bush (each
##                    with an empty tile at x 14), row 4 empty soil dry and wet
##   (4, 7)           campfire; torch at (8, 5)
## Player 1 stands north of the gap between room and farm holding a wall (green ghost
## at (7, 0), joining the wall at (6, 0)); player 2 stands in the fence gap holding a
## campfire (red ghost on the tilled soil at (11, 4)). Resource nodes on the layout are removed for good
## (WorldState.removed_nodes), as placing on cleared nodes does.

const ROOM: Rect2i = Rect2i(0, 0, 7, 6)
const FARM: Rect2i = Rect2i(9, 0, 7, 6)
## Whole layout plus a margin, for the site search.
const AREA: Rect2i = Rect2i(-1, -2, 18, 11)
const GREEN_GHOST: Vector2i = Vector2i(7, 0)
const RED_GHOST: Vector2i = Vector2i(11, 4)
## Feet positions (px from the origin tile's top-left) of the two players with state.
const PLAYER_1_FEET: Vector2i = Vector2i(7 * 16 + 8, -2)
const PLAYER_2_FEET: Vector2i = Vector2i(12 * 16 + 8, 5 * 16 + 14)
## Feet of extra player sprites without state (sorting checks): in the open doorway,
## inside the room right below the top wall, south of the room's bottom wall, and west
## of the left wall hugging it (in front of the wall tile above, behind the one beside).
const EXTRA_FEET: Array[Vector2i] = [Vector2i(3 * 16 + 8, 5 * 16 + 10), Vector2i(3 * 16 + 8, 1 * 16 + 7),
		Vector2i(5 * 16 + 8, 6 * 16 + 7), Vector2i(-5, 2 * 16 + 8)]
const CROP_ROWS: Array[StringName] = [&"wheat", &"carrot", &"berry_bush"]


## Top-left room tile for the layout: the site nearest to `map.spawn_tile` whose whole
## AREA is grassland (grass or dirt, so it can be tilled) outside dwellings and the lair,
## preferring sites with trees right above and below the room's walls (sorting checks).
static func find_origin(map: WorldMap) -> Vector2i:
	var best: Vector2i = map.spawn_tile
	var best_score: int = -(1 << 30)
	for oy: int in range(map.spawn_tile.y - 30, map.spawn_tile.y + 31):
		for ox: int in range(map.spawn_tile.x - 30, map.spawn_tile.x + 31):
			var origin: Vector2i = Vector2i(ox, oy)
			if not _site_ok(map, origin):
				continue
			var trees: int = 0
			for x: int in range(ROOM.position.x, ROOM.end.x):
				for y: int in [ROOM.position.y - 1, ROOM.end.y]:
					if NodeTypes.is_tree(map.node_at(origin + Vector2i(x, y))):
						trees += 1
			var score: int = mini(trees, 3) * 1000 - (origin - map.spawn_tile).length_squared()
			if score > best_score:
				best_score = score
				best = origin
	return best


static func _site_ok(map: WorldMap, origin: Vector2i) -> bool:
	for y: int in range(AREA.position.y, AREA.end.y):
		for x: int in range(AREA.position.x, AREA.end.x):
			var tile: Vector2i = origin + Vector2i(x, y)
			if not map.in_bounds(tile) or not Terrain.is_grassland(map.terrain_at(tile)) or map.is_footprint(tile):
				return false
	return true


## Writes the layout at `origin` into `state` (players 1 and 2 included).
static func setup(state: GameState, origin: Vector2i) -> void:
	var world: WorldState = state.world
	for y: int in range(ROOM.position.y, ROOM.end.y):
		for x: int in range(ROOM.position.x, ROOM.end.x):
			var edge: bool = x == ROOM.position.x or x == ROOM.end.x - 1 or y == ROOM.position.y \
					or y == ROOM.end.y - 1
			if edge:
				_put(world, origin + Vector2i(x, y), &"wall")
			else:
				_floor(world, origin + Vector2i(x, y))
	_put(world, origin + Vector2i(3, 5), &"door")
	world.structures[origin + Vector2i(3, 5)][WorldState.KEY_OPEN] = true
	_floor(world, origin + Vector2i(3, 5))
	_put(world, origin + Vector2i(6, 2), &"door")
	_put(world, origin + Vector2i(1, 1), &"bed")
	_put(world, origin + Vector2i(2, 1), &"chest")
	_put(world, origin + Vector2i(4, 1), &"workbench")
	_put(world, origin + Vector2i(5, 1), &"furnace")
	_put(world, origin + Vector2i(1, 4), &"torch")
	_put(world, origin + Vector2i(4, 7), &"campfire")
	_put(world, origin + Vector2i(8, 5), &"torch")
	for y: int in range(FARM.position.y, FARM.end.y):
		for x: int in range(FARM.position.x, FARM.end.x):
			var tile: Vector2i = origin + Vector2i(x, y)
			var edge: bool = x == FARM.position.x or x == FARM.end.x - 1 or y == FARM.position.y \
					or y == FARM.end.y - 1
			if edge:
				if Vector2i(x, y) != Vector2i(12, 5):
					_put(world, tile, &"fence")
				continue
			var row: int = y - 1
			var wet: bool = row == 1 or (row == 3 and x >= 12)
			_clear_node(world, tile)
			world.tile_overrides[tile] = Terrain.TILLED_WET if wet else Terrain.TILLED_DRY
			if row < CROP_ROWS.size() and x - 10 < 4:
				world.crops[tile] = WorldState.make_crop_entry(CROP_ROWS[row], x - 10, 0, wet)
	_add_player(state, 1, origin, PLAYER_1_FEET, &"wall")
	_add_player(state, 2, origin, PLAYER_2_FEET, &"campfire")


## World position of `feet` (px from the origin tile's top-left).
static func feet_position(origin: Vector2i, feet: Vector2i) -> Vector2:
	return Vector2(origin * WorldMap.TILE_SIZE + feet)


static func _put(world: WorldState, tile: Vector2i, id: StringName) -> void:
	_clear_node(world, tile)
	world.structures[tile] = WorldState.make_structure_entry(id)


static func _floor(world: WorldState, tile: Vector2i) -> void:
	_clear_node(world, tile)
	world.floors[tile] = &"floor"


static func _clear_node(world: WorldState, tile: Vector2i) -> void:
	if not world.node_id_at(tile).is_empty():
		world.remove_node(tile)


static func _add_player(state: GameState, id: int, origin: Vector2i, feet: Vector2i, held: StringName) -> void:
	var player: PlayerState = PlayerState.new(id)
	player.position = feet_position(origin, feet)
	player.spawn_point = player.position
	player.hotbar_index = 0
	player.inventory.set_slot(0, ItemStack.new(held, 1))
	state.players[id] = player
