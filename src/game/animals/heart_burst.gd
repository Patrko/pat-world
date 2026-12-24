class_name HeartBurst
extends Node2D
## A few small hearts that rise and fade (an animal was fed, petted, tamed, born), in whole
## pixels; frees itself. Unshaded. View only.

const LIFE_SECONDS: float = 0.9
const STAGGER_SECONDS: float = 0.09
const RISE_PX: float = 16.0
const Z_INDEX: int = 16
## Start columns of the hearts, in the order they come.
const SPREAD: Array[int] = [0, -8, 8, -3, 5, -11, 11]

var _count: int = 1
var _age: float = 0.0


## `count` hearts (at most SPREAD.size()) from `at` under `parent`.
static func spawn(parent: Node, at: Vector2, count: int) -> HeartBurst:
	if parent == null or count <= 0:
		return null
	var burst: HeartBurst = HeartBurst.new()
	burst._count = mini(count, SPREAD.size())
	burst.position = InterpolatedBody.pixel_round(at)
	parent.add_child(burst)
	return burst


func _init() -> void:
	name = "Hearts"
	z_index = Z_INDEX
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var unshaded: CanvasItemMaterial = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> bool:
	_age += delta
	if _age >= LIFE_SECONDS + STAGGER_SECONDS * float(_count - 1):
		queue_free()
		return false
	queue_redraw()
	return true


## Place of heart `i` (its centre, relative to the start) at `age` s after it came: up, and
## slowly from side to side.
static func heart_at(i: int, age: float) -> Vector2:
	var u: float = clampf(age / LIFE_SECONDS, 0.0, 1.0)
	var sway: float = roundf(1.4 * sin(u * TAU + float(i) * 1.7))
	return Vector2(float(SPREAD[i % SPREAD.size()]) + sway, -roundf(RISE_PX * (1.0 - (1.0 - u) * (1.0 - u))))


func _draw() -> void:
	var cell: int = AnimalBubble.HEART_CELL
	for i: int in _count:
		var age: float = _age - STAGGER_SECONDS * float(i)
		if age < 0.0 or age >= LIFE_SECONDS:
			continue
		var alpha: float = clampf((1.0 - age / LIFE_SECONDS) / 0.35, 0.0, 1.0)
		draw_texture_rect_region(AnimalBubble.HEARTS, Rect2(heart_at(i, age) - Vector2(4, 4), Vector2(cell, cell)),
				Rect2(AnimalBubble.HEART_FULL * cell, 0, cell, cell), Color(1, 1, 1, alpha))
