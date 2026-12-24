class_name FallingFire
extends Node2D
## The dragon's fireballs in their last part of a second: each comes down on the middle of its
## circle (DangerRules) and is there at the strike. Over everything that stands. View only.

const BALL_ID: StringName = &"fireball"
const FALL_SECONDS: float = 0.55
const HEIGHT_PX: float = 150.0
## It comes a little from the side.
const SLANT_PX: float = 26.0
const FPS: float = 12.0

## [place of the ball, frame] of this frame.
var _balls: Array[Vector3] = []
var _was_drawn: bool = false
var _time: float = 0.0


func _init() -> void:
	name = "FallingFire"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var light: CanvasItemMaterial = CanvasItemMaterial.new()
	light.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = light


func update(areas: Array[DangerRules.Area], delta: float) -> void:
	_time += delta
	_balls.clear()
	for area: DangerRules.Area in areas:
		if not area.is_falling or area.seconds_left > FALL_SECONDS:
			continue
		var at: Vector2 = InterpolatedBody.pixel_round(place(area.center, area.seconds_left))
		_balls.append(Vector3(at.x, at.y, float((int(_time * FPS) + area.key.x) % 4)))
	if not _balls.is_empty() or _was_drawn:
		_was_drawn = not _balls.is_empty()
		queue_redraw()


## Where the ball that lands on `center` in `seconds` is now: ever faster.
static func place(center: Vector2, seconds: float) -> Vector2:
	var t: float = clampf(1.0 - seconds / FALL_SECONDS, 0.0, 1.0)
	return center + Vector2(SLANT_PX, -HEIGHT_PX) * (1.0 - t * (0.6 + 0.4 * t))


func count() -> int:
	return _balls.size()


func _draw() -> void:
	var sheet: FxSheet = FxSheet.of(BALL_ID)
	for ball: Vector3 in _balls:
		draw_texture_rect_region(sheet.texture, Rect2(Vector2(ball.x, ball.y) - Vector2(sheet.anchor), Vector2(sheet.cell)),
				sheet.region(int(ball.z)))
