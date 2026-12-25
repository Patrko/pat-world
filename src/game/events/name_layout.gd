class_name NameLayout
extends RefCounted
## Which names of elites show, and where (NameTag): whole on the screen, never over one
## another and clear of the HUD. A name in the way of a nearer enemy's name goes up by whole
## lines, at most MAX_LIFT; without room it is hidden. Works in world pixels; no nodes.
##
## Nothing flickers: a name keeps its line while there is room for it, a hidden one waits REST
## seconds and comes back only when there is ROOM to spare, and two names change places only
## when one enemy is NEARER to the player by that much.

## Pixels of the screen that stay free at its edges.
const MARGIN: int = 4
const MAX_LIFT: int = 2
const ROOM: float = 3.0
const NEARER: float = 16.0
const REST: float = 0.5
## Seconds between two looks at who is nearest.
const SORT_SECONDS: float = 0.1


## One name. The caller sets `box` (where it belongs, over its enemy) and `distance` (from the
## player to the enemy); place() sets `is_shown` and `spot`, its top-left corner.
class Name:
	extends RefCounted
	var box: Rect2 = Rect2()
	var distance: float = 0.0
	var is_shown: bool = false
	var spot: Vector2 = Vector2.ZERO
	## The line it has or had, and how long it still waits after it had to go.
	var line: int = 0
	var rest: float = 0.0
	## The last call it was in.
	var call: int = -1


## The names of the last call by who chooses first, and how long ago they were put in order.
var _order: Array[Name] = []
var _age: float = 0.0
var _call: int = 0


## Places `names`, those whose enemies are on the screen. `view`: the part of the world names
## may use; `taken`: the places of the HUD; `delta`: seconds since the last call.
func place(names: Array[Name], view: Rect2, taken: Array[Rect2], delta: float) -> void:
	_age += delta
	_sort(names)
	var used: Array[Rect2] = taken.duplicate()
	var low: Vector2 = view.position.ceil()
	view = Rect2(low, view.end - low)
	for n: Name in _order:
		if not n.is_shown and n.rest > delta:
			n.rest -= delta
			continue
		var box: Rect2 = n.box
		if not view.encloses(box):
			box.position = box.position.min((view.end - box.size).floor()).max(low)
		var line: int = n.line if n.is_shown and _is_free(box, n.line, low.y, used) else -1
		if line < 0:
			# A new name has no rest: it need not wait for more room than it takes.
			var room: float = ROOM if n.rest > 0.0 else 0.0
			for lift: int in MAX_LIFT + 1:
				if _is_free(box, lift, low.y, used, room):
					line = lift
					break
		n.is_shown = line >= 0
		n.rest = 0.0 if n.is_shown else REST
		if n.is_shown:
			n.line = line
			box.position.y -= box.size.y * line
			used.append(box)
			n.spot = box.position


func clear() -> void:
	_order.clear()


## Nearest first, but starting from the last order: only a clear difference changes it.
func _sort(names: Array[Name]) -> void:
	_call += 1
	var fresh: Array[Name] = []
	for n: Name in names:
		if n.call != _call - 1:
			fresh.append(n)
			n.is_shown = false
			n.rest = 0.0
			n.line = 0
		n.call = _call
	if fresh.is_empty() and names.size() == _order.size() and (_age < SORT_SECONDS or _is_sorted()):
		return
	_age = 0.0
	var last: Array[Name] = _order
	last.append_array(fresh)
	_order = []
	var farthest: float = 0.0
	for n: Name in last:
		if n.call != _call:
			continue
		if farthest <= n.distance + NEARER:
			farthest = maxf(farthest, n.distance)
			_order.append(n)
			continue
		var at: int = 0
		while _order[at].distance <= n.distance + NEARER:
			at += 1
		_order.insert(at, n)


func _is_sorted() -> bool:
	_age = 0.0
	var farthest: float = 0.0
	for n: Name in _order:
		if farthest > n.distance:
			if farthest > n.distance + NEARER:
				return false
		else:
			farthest = n.distance
	return true


## True when the `line`th line above `box` is not above `top` and clear of `used` by `room`.
static func _is_free(box: Rect2, line: int, top: float, used: Array[Rect2], room: float = 0.0) -> bool:
	box.position.y -= box.size.y * line
	if box.position.y < top:
		return false
	if room > 0.0:
		box = box.grow(room)
	for other: Rect2 in used:
		if box.intersects(other):
			return false
	return true
