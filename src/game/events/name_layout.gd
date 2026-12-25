class_name NameLayout
extends RefCounted
## Which names of elites show, and where (NameTag): whole on the screen, never over one
## another and clear of the HUD. A name in the way of a nearer enemy's name goes up by whole
## lines, at most MAX_LIFT; without room it is hidden. Works in world pixels; no nodes.
##
## Nothing flickers: a name keeps its line while there is room for it, a hidden one comes back
## only when there is ROOM to spare, and two names change places only when one enemy is NEARER
## to the player by that much.

## Pixels of the screen that stay free at its edges.
const MARGIN: int = 4
const MAX_LIFT: int = 2
const ROOM: float = 3.0
const NEARER: float = 16.0

## Enemies by who chooses first, and the line of each name that shows; as in the last frame.
var _order: Array[int] = []
var _lines: Dictionary[int, int] = {}


## Top-left corners of the names that show, by enemy id. `boxes`: the names where they belong,
## over their enemies; `distances`: from the player to the enemies; `view`: the part of the
## world names may use; `taken`: the places of the HUD.
func place(boxes: Dictionary[int, Rect2], distances: Dictionary[int, float], view: Rect2,
		taken: Array[Rect2]) -> Dictionary[int, Vector2]:
	_sort(distances)
	var out: Dictionary[int, Vector2] = {}
	var lines: Dictionary[int, int] = {}
	var used: Array[Rect2] = taken.duplicate()
	for id: int in _order:
		var box: Rect2 = boxes[id]
		var low: Vector2 = view.position.ceil()
		var high: Vector2 = (view.end - box.size).floor()
		box.position = Vector2(maxf(minf(box.position.x, high.x), low.x), maxf(minf(box.position.y, high.y), low.y))
		var line: int = _lines.get(id, -1)
		if line < 0 or not _is_free(_lifted(box, line), low.y, used, 0.0):
			var room: float = ROOM if line < 0 else 0.0
			line = -1
			for lift: int in MAX_LIFT + 1:
				if _is_free(_lifted(box, lift), low.y, used, room):
					line = lift
					break
		if line >= 0:
			var spot: Rect2 = _lifted(box, line)
			used.append(spot)
			lines[id] = line
			out[id] = spot.position
	_lines = lines
	return out


func clear() -> void:
	_order.clear()
	_lines.clear()


## Nearest first, but starting from the last order: only a clear difference changes it.
func _sort(distances: Dictionary[int, float]) -> void:
	var ids: Array[int] = []
	for id: int in _order:
		if distances.has(id):
			ids.append(id)
	if ids.size() < distances.size():
		for id: int in distances:
			if not _order.has(id):
				ids.append(id)
	_order.clear()
	var sorted: Array[float] = []
	for id: int in ids:
		var distance: float = distances[id]
		var at: int = 0
		for other: float in sorted:
			if other > distance + NEARER:
				break
			at += 1
		sorted.insert(at, distance)
		_order.insert(at, id)


static func _lifted(box: Rect2, line: int) -> Rect2:
	return Rect2(box.position - Vector2(0.0, box.size.y * line), box.size)


static func _is_free(box: Rect2, top: float, used: Array[Rect2], room: float) -> bool:
	if box.position.y < top:
		return false
	var wide: Rect2 = box.grow(room) if room > 0.0 else box
	for other: Rect2 in used:
		if wide.intersects(other):
			return false
	return true
