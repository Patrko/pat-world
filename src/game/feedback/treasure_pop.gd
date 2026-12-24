class_name TreasurePop
extends Node2D
## A dug up treasure (SPEC 11.3): a small chest comes out of the ground, opens, and what was
## in it jumps out in a row above it; the finder's own things then fly to the finder (with
## the "+N <item>" lines), and the chest fades. Whole pixels; frees itself. The node origin
## is the bottom centre of the tile, its sort point. View only: the items are in the
## inventory already.

const CHEST: Texture2D = preload("res://assets/placeholder/structures/chest.png")
const CELL: int = 16
const RISE_SECONDS: float = 0.22
const OPEN_AT: float = 0.34
const FLY_SECONDS: float = 0.3
const TAKE_AT: float = 1.5
const FADE_AT: float = 1.9
const END_AT: float = 2.4
const MAX_ICONS: int = 6
const ICON_STEP: int = 17
const ICON_Y: float = -34.0
const ARC_PX: float = 10.0
const Z_INDEX: int = 14

var _icons: Array[Texture2D] = []
var _items: Dictionary = {}
## The finder's feedback, null when somebody else dug.
var _feedback: WorldFeedback = null
var _age: float = 0.0
var _taken: bool = false
var _row: Node2D = null


## The treasure on `tile` with `items` {item id: count}; `feedback` = the local finder's.
static func spawn(parent: Node, tile: Vector2i, items: Dictionary, feedback: WorldFeedback) -> TreasurePop:
	var pop: TreasurePop = TreasurePop.new()
	pop.position = Vector2(tile * CELL) + Vector2(CELL * 0.5, CELL)
	pop._items = items
	pop._feedback = feedback
	for id: String in items:
		var icon: Texture2D = AnimalBubble.icon_of(StringName(id))
		if icon != null and pop._icons.size() < MAX_ICONS:
			pop._icons.append(icon)
	parent.add_child(pop)
	return pop


func _init() -> void:
	name = "Treasure"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# The things in the air are above everything that stands around.
	_row = Node2D.new()
	_row.z_index = Z_INDEX
	_row.draw.connect(_draw_icons)
	add_child(_row)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> bool:
	_age += delta
	if _age >= TAKE_AT and not _taken:
		_taken = true
		if _feedback != null and is_instance_valid(_feedback):
			for i: int in _icons.size():
				_feedback.fx.fly(_icons[i], position + icon_at(i, _icons.size(), TAKE_AT), 0.05 * float(i))
			_feedback.show_gains(_items)
	if _age >= END_AT:
		queue_free()
		return false
	queue_redraw()
	_row.queue_redraw()
	return true


## Centre of icon `i` of `of` at `age` s, relative to the chest's bottom centre: out of the
## chest in an arc to its place in the row.
static func icon_at(i: int, of: int, age: float) -> Vector2:
	var u: float = clampf((age - OPEN_AT - 0.05 * float(i)) / FLY_SECONDS, 0.0, 1.0)
	var to: Vector2 = Vector2((float(i) - float(of - 1) * 0.5) * float(ICON_STEP), ICON_Y)
	var at: Vector2 = Vector2(0, -8).lerp(to, u) - Vector2(0, ARC_PX * 4.0 * u * (1.0 - u))
	return at.round()


func _draw() -> void:
	var up: float = clampf(_age / RISE_SECONDS, 0.0, 1.0)
	var shown: int = maxi(roundi(float(CELL) * up), 1)
	var frame: int = 1 if _age >= OPEN_AT else 0
	var lid: int = 1 if _age >= OPEN_AT and _age < OPEN_AT + 0.07 else 0
	var alpha: float = clampf((END_AT - _age) / (END_AT - FADE_AT), 0.0, 1.0)
	draw_texture_rect_region(CHEST, Rect2(-CELL * 0.5, -shown - lid, CELL, shown + lid),
			Rect2(frame * CELL, 0, CELL, shown), Color(1, 1, 1, alpha))


func _draw_icons() -> void:
	if _age < OPEN_AT or (_taken and _feedback != null):
		return
	var alpha: float = clampf((END_AT - _age) / (END_AT - TAKE_AT), 0.0, 1.0) if _taken else 1.0
	for i: int in _icons.size():
		if _age >= OPEN_AT + 0.05 * float(i):
			_row.draw_texture(_icons[i], icon_at(i, _icons.size(), _age) - Vector2(CELL, CELL) * 0.5,
					Color(1, 1, 1, alpha))
