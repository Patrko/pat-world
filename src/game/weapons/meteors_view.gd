class_name MeteorsView
extends Node2D
## Falling rocks with a tail of fire, over everything: begin(), add() for each one, finish(),
## every frame. The rock comes down from the upper right, like its tail. View only.

## Where a rock is at the start of its fall, from the place it hits.
const FALL_FROM: Vector2 = Vector2(92, -168)
## Seconds the fall takes on the screen.
const FALL_SECONDS: float = 0.42

var _places: PackedVector2Array = PackedVector2Array()
var _was: int = 0
var _time: float = 0.0


func _init() -> void:
	name = "Meteors"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var light: CanvasItemMaterial = CanvasItemMaterial.new()
	light.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = light


func begin(delta: float) -> void:
	_time += delta
	_was = _places.size()
	_places.clear()


## A rock that hits `target` in `seconds_left`; it shows in the last FALL_SECONDS. Returns
## where it is drawn (Vector2.INF: not yet).
func add(target: Vector2, seconds_left: float) -> Vector2:
	if seconds_left >= FALL_SECONDS:
		return Vector2.INF
	var at: Vector2 = InterpolatedBody.pixel_round(target + FALL_FROM * clampf(seconds_left / FALL_SECONDS, 0.0, 1.0))
	_places.append(at)
	return at


func finish() -> void:
	if not _places.is_empty() or _was > 0:
		queue_redraw()


func count() -> int:
	return _places.size()


func _draw() -> void:
	if _places.is_empty():
		return
	var sheet: FxSheet = FxSheet.of(&"meteor")
	for at: Vector2 in _places:
		draw_texture_rect_region(sheet.texture, Rect2(at - Vector2(sheet.anchor), Vector2(sheet.cell)),
				sheet.region(int(_time * sheet.fps) % sheet.frames))
