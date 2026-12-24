class_name LavaMap
extends RefCounted
## Where the lava of a map is, worked out once per map for the views around it: a small
## picture with the nearness of lava per tile (`texture`: 1 = lava, falling to 0 over REACH
## tiles) and the lava and sulfur vents by cells of CELL tiles, to find what is on the screen
## quickly. Pure view data.

const REACH: float = 5.0
const CELL: int = 8

var map: WorldMap = null
var texture: ImageTexture = null
var size: Vector2i = Vector2i.ONE
## Cell -> middle of its lava tiles (px) and how many there are.
var lava: Dictionary[Vector2i, Vector3] = {}
## Cell -> tiles of its vents.
var vents: Dictionary[Vector2i, Array] = {}
var _near: PackedByteArray = PackedByteArray()


func build(p_map: WorldMap) -> void:
	map = p_map
	size = Vector2i(map.width, map.height)
	lava.clear()
	vents.clear()
	var near: PackedByteArray = PackedByteArray()
	near.resize(size.x * size.y)
	var stamp: Array[Vector3i] = _stamp()
	for y: int in size.y:
		for x: int in size.x:
			if map.terrain[y * size.x + x] != Terrain.LAVA:
				continue
			near[y * size.x + x] = 255
			@warning_ignore("integer_division")
			var cell: Vector2i = Vector2i(x / CELL, y / CELL)
			lava[cell] = lava.get(cell, Vector3.ZERO) + Vector3(x * 16 + 8, y * 16 + 8, 1.0)
			if _is_inside(x, y):
				continue
			for step: Vector3i in stamp:
				var at: Vector2i = Vector2i(x + step.x, y + step.y)
				if at.x >= 0 and at.y >= 0 and at.x < size.x and at.y < size.y:
					var i: int = at.y * size.x + at.x
					near[i] = maxi(near[i], step.z)
	for cell: Vector2i in lava:
		var sum: Vector3 = lava[cell]
		lava[cell] = Vector3(sum.x / sum.z, sum.y / sum.z, sum.z)
	for tile: Vector2i in map.nodes:
		if map.nodes[tile] == &"sulfur_vent":
			var cell: Vector2i = tile / CELL
			if not vents.has(cell):
				vents[cell] = []
			vents[cell].append(tile)
	texture = ImageTexture.create_from_image(Image.create_from_data(size.x, size.y, false, Image.FORMAT_R8, near))
	_near = near


## Nearness of lava at `tile`, 0..1.
func nearness(tile: Vector2i) -> float:
	if _near.is_empty() or tile.x < 0 or tile.y < 0 or tile.x >= size.x or tile.y >= size.y:
		return 0.0
	return float(_near[tile.y * size.x + tile.x]) / 255.0


## The cells that touch `rect` (px).
static func cells_in(rect: Rect2) -> Rect2i:
	var from: Vector2i = Vector2i((rect.position / float(CELL * WorldMap.TILE_SIZE)).floor())
	var to: Vector2i = Vector2i((rect.end / float(CELL * WorldMap.TILE_SIZE)).ceil())
	return Rect2i(from, to - from)


## Lava groups that touch `rect`, as in `lava`.
func groups_in(rect: Rect2) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if lava.is_empty():
		return out
	var cells: Rect2i = cells_in(rect)
	for y: int in range(cells.position.y, cells.end.y):
		for x: int in range(cells.position.x, cells.end.x):
			if lava.has(Vector2i(x, y)):
				out.append(lava[Vector2i(x, y)])
	return out


func vents_in(rect: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if vents.is_empty():
		return out
	var cells: Rect2i = cells_in(rect)
	for y: int in range(cells.position.y, cells.end.y):
		for x: int in range(cells.position.x, cells.end.x):
			if vents.has(Vector2i(x, y)):
				out.append_array(vents[Vector2i(x, y)])
	return out


func _is_inside(x: int, y: int) -> bool:
	if x == 0 or y == 0 or x == size.x - 1 or y == size.y - 1:
		return false
	var i: int = y * size.x + x
	return map.terrain[i - 1] == Terrain.LAVA and map.terrain[i + 1] == Terrain.LAVA \
			and map.terrain[i - size.x] == Terrain.LAVA and map.terrain[i + size.x] == Terrain.LAVA


## [dx, dy, value] of the tiles around one of lava.
static func _stamp() -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var reach: int = ceili(REACH)
	for y: int in range(-reach, reach + 1):
		for x: int in range(-reach, reach + 1):
			var value: int = roundi((1.0 - Vector2(x, y).length() / REACH) * 230.0)
			if value > 0:
				out.append(Vector3i(x, y, value))
	return out
