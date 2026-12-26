class_name MapGlyphs
extends RefCounted
## The small pictures on the map screen (SPEC 9.3): where a wood is thick enough stands a
## tree of its kind, on rocky ground stand hills. A few pictures on an even, slightly shaken
## grid instead of a dot for every tree and rock. Static and pure; the same for the same
## world. Woods that were cleared for good are gone from the map too.

enum Kind { OAK, PINE, SNOW_PINE, BARE, HILL }

const SHEET: Texture2D = preload("res://assets/placeholder/ui/map_glyphs.png")
## Sheet cell; a picture stands on its bottom row, centred on FOOT.x.
const CELL: Vector2i = Vector2i(14, 10)
const FOOT: Vector2i = Vector2i(7, 10)
## Map pixels between two trees and between two hills.
const TREE_STEP: int = 8
const HILL_STEP: Vector2i = Vector2i(16, 12)
## This part of the tiles needs a tree.
const THICK: float = 0.11
## This part of the places for hills stays empty.
const NO_HILL: float = 0.3


## The pictures of `world` at `zoom` pixels per tile, back to front: x and y of the foot in map
## pixels, z the Kind.
static func of(world: WorldState, zoom: int) -> Array[Vector3i]:
	var out: Array[Vector3i] = _hills(world.map, zoom)
	out.append_array(_trees(world, zoom))
	out.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x))
	return out


## The Kind of tree on a tile, or -1 when the node there is none.
static func tree_kind(node_id: StringName, terrain: int) -> int:
	var def: NodeDef = ContentDB.node(node_id)
	if def == null or def.tool_kind != &"axe":
		return -1
	if terrain == Terrain.SNOW:
		return Kind.SNOW_PINE
	if Terrain.is_wastes(terrain):
		return Kind.BARE
	return Kind.OAK if String(node_id).begins_with("oak") else Kind.PINE


static func _trees(world: WorldState, zoom: int) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var map: WorldMap = world.map
	var side: int = maxi(floori(float(TREE_STEP) / zoom), 1)
	# Trees per grid cell and kind; every other row is moved half a cell.
	var cells: Dictionary[Vector2i, PackedInt32Array] = {}
	for tile: Vector2i in map.nodes:
		if world.removed_nodes.has(tile) or not map.in_bounds(tile):
			continue
		var kind: int = tree_kind(map.nodes[tile], map.terrain_at(tile))
		if kind < 0:
			continue
		var row: int = floori(float(tile.y) / side)
		var cell: Vector2i = Vector2i(floori(float(tile.x + (row & 1) * floori(side / 2.0)) / side), row)
		if not cells.has(cell):
			cells[cell] = PackedInt32Array([0, 0, 0, 0])
		cells[cell][kind] += 1
	var needed: int = maxi(ceili(side * side * THICK), 1)
	for cell: Vector2i in cells:
		var most: int = 0
		var sum: int = 0
		for kind: int in 4:
			sum += cells[cell][kind]
			if cells[cell][kind] > cells[cell][most]:
				most = kind
		if sum < needed:
			continue
		var foot: Vector2i = Vector2i(cell.x * side - (cell.y & 1) * floori(side / 2.0), cell.y * side) * zoom
		foot += Vector2i(floori(TREE_STEP / 2.0), TREE_STEP - 1) + _shake(cell)
		out.append(Vector3i(foot.x, foot.y, most))
	return out


static func _hills(map: WorldMap, zoom: int) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for row: int in floori(float(map.height * zoom) / HILL_STEP.y):
		for column: int in floori(float(map.width * zoom) / HILL_STEP.x):
			var cell: Vector2i = Vector2i(column, row)
			var at: Vector2i = cell * HILL_STEP + Vector2i((row & 1) * floori(HILL_STEP.x / 2.0), 0)
			var rocky: bool = true
			for corner: Vector2i in [Vector2i(1, 2), Vector2i(HILL_STEP.x - 2, 2), Vector2i(1, HILL_STEP.y - 1),
					Vector2i(HILL_STEP.x - 2, HILL_STEP.y - 1), Vector2i(floori(HILL_STEP.x / 2.0), 6)]:
				var tile: Vector2i = Vector2i((Vector2(at + corner) / zoom).floor())
				if not map.in_bounds(tile) or map.terrain_at(tile) != Terrain.ROCKY:
					rocky = false
					break
			if rocky and _hash(cell, 5) > NO_HILL:
				var foot: Vector2i = at + Vector2i(floori(HILL_STEP.x / 2.0), HILL_STEP.y - 1) + _shake(cell)
				out.append(Vector3i(foot.x, foot.y, Kind.HILL))
	return out


## Up to a pixel to each side.
static func _shake(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(_hash(cell, 1) * 3.0) - 1, floori(_hash(cell, 2) * 3.0) - 1)


static func _hash(cell: Vector2i, salt: int) -> float:
	return float(hash(Vector3i(cell.x, cell.y, salt)) & 0xffff) / 65536.0
